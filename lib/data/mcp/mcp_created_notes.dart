import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/mcp/mcp_note_creator.dart';
import 'package:saber/pages/editor/editor.dart';

/// Tells the user about notes that Claude created.
///
/// Claude Code is usually in front while it creates a note. The app can't
/// draw then, so covers and the message wait until the app is shown again.
class McpCreatedNotes {
  static final log = Logger('McpCreatedNotes');

  /// Shows a message about new notes. Set by the app.
  void Function(List<String> paths)? showMessage;

  final _waiting = <String>[];
  AppLifecycleListener? _lifecycleListener;

  static bool get _isAppVisible =>
      switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        _ => false,
      };

  /// Draws a cover if the app is visible.
  Future<Uint8List?> renderCover(EditorCoreInfo coreInfo) async =>
      _isAppVisible ? renderNoteCover(coreInfo) : null;

  void add(String path) {
    if (_isAppVisible) {
      showMessage?.call([path]);
      return;
    }
    _waiting.add(path);
    _lifecycleListener ??= AppLifecycleListener(onShow: onAppShown);
  }

  @visibleForTesting
  Future<void> onAppShown() async {
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    final paths = [
      for (final path in _waiting)
        if (_exists(path)) path,
    ];
    _waiting.clear();
    if (paths.isEmpty) return;
    showMessage?.call(paths);
    for (final path in paths) {
      try {
        await _addCover(path);
      } catch (e) {
        // The editor makes one when the note is saved
        log.warning('Failed to add a cover: ${e.runtimeType}');
      }
    }
  }

  static bool _exists(String path, [String suffix = '']) =>
      FileManager.getFile('$path${Editor.extension}$suffix').existsSync();

  static Future<void> _addCover(String path) async {
    if (!_exists(path) || _exists(path, '.p')) return;
    final coreInfo = await EditorCoreInfo.loadFromFilePath(
      path,
      onlyFirstPage: true,
    );
    final Uint8List? cover;
    try {
      cover = await renderNoteCover(coreInfo);
    } finally {
      coreInfo.dispose();
    }
    // The editor may have saved, or the user moved or deleted the note
    if (cover == null || !_exists(path) || _exists(path, '.p')) return;
    await FileManager.writeFile(
      '$path${Editor.extension}.p',
      cover,
      awaitWrite: true,
    );
    // Makes the cards on the home screen show it
    FileManager.broadcastFileWrite(
      FileOperationType.write,
      '$path${Editor.extension}',
    );
  }
}
