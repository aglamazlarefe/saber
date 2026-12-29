import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:mutex/mutex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_created_notes.dart';
import 'package:saber/data/mcp/mcp_flashcards.dart';
import 'package:saber/data/mcp/mcp_http_server.dart';
import 'package:saber/data/mcp/mcp_note_creator.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/mcp/mcp_page_image.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';
import 'package:saber/data/mcp/mcp_tools.dart';
import 'package:saber/data/prefs.dart';

enum McpStartError { portUnavailable, failed }

/// The AI connection: a local MCP server for Claude Code, off by default.
///
/// It listens on 127.0.0.1 only, needs the token from [stows.mcpToken] on
/// every request, and shows only the folders the user allowed.
class McpService {
  // disable constructor
  new _();

  static final log = Logger('McpService');

  static final isRunning = ValueNotifier(false);
  static final lastRequest = ValueNotifier<DateTime?>(null);
  static final startError = ValueNotifier<McpStartError?>(null);

  /// The number of proposals that wait for the user.
  static final pendingProposals = ValueNotifier(0);

  /// Whether the connection was last turned off because nothing used it.
  static final stoppedWhenIdle = ValueNotifier(false);

  /// The connection turns itself off after this long without a request,
  /// since keeping the app awake in the background uses the battery.
  static const defaultIdleLimit = Duration(minutes: 15);
  @visibleForTesting
  static Duration idleLimit = defaultIdleLimit;
  static Timer? _idleTimer;

  /// False if the user refused notifications, which Android needs to keep the
  /// connection alive in the background.
  static final notificationsAllowed = ValueNotifier(true);

  static const _serviceChannel = MethodChannel(
    'com.adilhanney.saber/mcp_service',
  );

  /// Notes that Claude created, for the message in the app.
  static final createdNotes = McpCreatedNotes();

  /// Kept while the connection is off, so that turning it off and on doesn't
  /// reset the limit per hour.
  static final _noteCreator = McpNoteCreator(
    renderCover: createdNotes.renderCover,
    onCreated: createdNotes.add,
  );

  /// Kept while the connection is off, so that there is only ever one.
  static final _pageRenderer = McpPageRenderer();

  /// Flashcards that Claude added, for the message in the app.
  static final createdCards = McpCreatedCardsNotice();

  static final _flashcardCreator = McpFlashcardCreator(
    access: () => access,
    listNotes: _listNotes,
    isAllowed: () => stows.mcpCreateFlashcards.value,
    onCreated: createdCards.add,
  );

  static final _lock = Mutex();
  static McpHttpServer? _server;
  static McpProposalStore? _proposals;

  /// Turns the connection on if the user left it on.
  static Future<void> init() async {
    await Future.wait([
      stows.mcpEnabled.waitUntilRead(),
      stows.mcpPort.waitUntilRead(),
      stows.mcpToken.waitUntilRead(),
      stows.mcpAllowAll.waitUntilRead(),
      stows.mcpFolders.waitUntilRead(),
      stows.mcpCreateNotes.waitUntilRead(),
      stows.mcpViewPages.waitUntilRead(),
      stows.mcpCreateFlashcards.waitUntilRead(),
    ]);
    if (Platform.isAndroid) {
      _serviceChannel.setMethodCallHandler((call) async {
        if (call.method == 'stopRequested') await stop();
      });
    }
    try {
      await (await proposals()).all();
    } catch (e) {
      log.warning('Failed to count the proposals: ${e.runtimeType}');
    }
    if (stows.mcpEnabled.value) await start();
  }

  /// The folders and notes the connection may see, from the settings.
  static McpAccess get access => McpAccess(
    allowAll: stows.mcpAllowAll.value,
    folders: stows.mcpFolders.value,
  );

  static Future<void> start() => _lock.protect(() async {
    if (_server != null) return;
    startError.value = null;
    final port = stows.mcpPort.value;
    if (stows.mcpToken.value.isEmpty) {
      stows.mcpToken.value = McpSecurity.newToken();
    }

    final server = McpHttpServer();
    // text that was still being read when the connection was turned off
    await _clearTextCache();
    try {
      await server.start(port, await _endpoint(port));
    } on SocketException catch (e) {
      log.warning('Port unavailable: ${e.osError?.errorCode}');
      startError.value = McpStartError.portUnavailable;
      return;
    } catch (e) {
      log.warning('Failed to start: ${e.runtimeType}');
      startError.value = McpStartError.failed;
      return;
    }

    _server = server;
    if (Platform.isAndroid) {
      notificationsAllowed.value = await _requestNotifications();
      try {
        await _serviceChannel.invokeMethod<void>('start');
      } on PlatformException catch (e) {
        // Works while the app is in front, but not in the background.
        log.warning('Failed to start the service: ${e.code}');
      }
    }
    stows.mcpEnabled.value = true;
    stoppedWhenIdle.value = false;
    isRunning.value = true;
    _restartIdleTimer();
    log.info('AI connection on');
  });

  static void _restartIdleTimer() {
    _idleTimer?.cancel();
    if (_server == null) return;
    _idleTimer = Timer(idleLimit, () => unawaited(stop(idle: true)));
  }

  static Future<void> stop({bool idle = false}) => _lock.protect(() async {
    _idleTimer?.cancel();
    final server = _server;
    _server = null;
    await server?.close();
    if (Platform.isAndroid) {
      await _serviceChannel.invokeMethod<void>('stop');
    }
    stows.mcpEnabled.value = false;
    stoppedWhenIdle.value = idle;
    isRunning.value = false;
    await _clearTextCache();
    log.info(idle ? 'AI connection off, as it was idle' : 'AI connection off');
  });

  /// Restarts on the new port if the connection is on.
  static Future<void> setPort(int port) async {
    final wasRunning = isRunning.value;
    if (wasRunning) await stop();
    stows.mcpPort.value = port;
    if (wasRunning) await start();
  }

  /// Replaces the token. The old one stops working at once.
  static void regenerateToken() {
    stows.mcpToken.value = McpSecurity.newToken();
  }

  /// Changes what the connection may see. Cached text is removed, so
  /// nothing from folders that are no longer allowed stays on disk.
  static Future<void> setAccess({
    required bool allowAll,
    required List<String> folders,
  }) async {
    stows.mcpAllowAll.value = allowAll;
    stows.mcpFolders.value = [
      for (final folder in folders) ?McpAccess.normalisePath(folder),
    ];
    await _clearTextCache();
  }

  static Future<McpProposalStore> proposals() async {
    return _proposals ??= McpProposalStore(
      File(
        p.join(
          (await getApplicationSupportDirectory()).path,
          'mcp',
          'proposals.json',
        ),
      ),
      onPendingCount: (count) => pendingProposals.value = count,
    );
  }

  static Future<McpNoteText> noteText() async => McpNoteText(
    cacheDirectory: p.join(
      (await getApplicationCacheDirectory()).path,
      'mcp_text',
    ),
  );

  static Future<void> _clearTextCache() async {
    try {
      await (await noteText()).clear();
    } catch (e) {
      log.warning('Failed to clear cached text: ${e.runtimeType}');
    }
  }

  static Future<McpEndpoint> _endpoint(int port) async {
    final context = McpToolContext(
      access: () => access,
      listNotes: _listNotes,
      listFolders: listFolders,
      text: await noteText(),
      proposals: await proposals(),
      canCreateNotes: () => stows.mcpCreateNotes.value,
      creator: _noteCreator,
      canViewPages: () => stows.mcpViewPages.value,
      pageRenderer: _pageRenderer,
    );
    return McpEndpoint(
      port: port,
      tokenProvider: () => stows.mcpToken.value,
      tools: [...buildMcpTools(context), _flashcardCreator.tool],
      onAuthenticatedRequest: () {
        lastRequest.value = DateTime.now();
        _restartIdleTimer();
      },
    );
  }

  static Future<Map<String, DateTime>> _listNotes() async =>
      NoteIndex.notes.value ?? await NoteIndex.scan();

  static Future<List<String>> listFolders() async {
    final root = Directory(FileManager.documentsDirectory);
    final folders = <String>[];
    if (!root.existsSync()) return folders;
    try {
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! Directory) continue;
        final path = McpAccess.normalisePath(
          entity.path.substring(root.path.length),
        );
        if (path == null || path == '/' || TrashManager.isTrashPath(path)) {
          continue;
        }
        folders.add(path);
      }
    } on FileSystemException catch (e) {
      log.warning('Failed to list folders: ${e.runtimeType}');
    }
    return folders;
  }

  static Future<bool> _requestNotifications() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }
}
