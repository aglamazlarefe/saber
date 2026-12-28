import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';

enum McpProposalStatus { pending, applied, undone, missing, rejected }

/// A suggestion from Claude to move [notePath] into [folder].
/// Nothing moves until the user applies it.
class McpProposal {
  new({
    required this.id,
    required this.notePath,
    required this.folder,
    required this.reason,
    required this.created,
    this.status = McpProposalStatus.pending,
    this.movedTo,
  });

  factory fromJson(Map<String, dynamic> json) => McpProposal(
    id: json['id'] as String,
    notePath: json['note'] as String,
    folder: json['folder'] as String,
    reason: json['reason'] as String,
    created: DateTime.parse(json['created'] as String),
    status: McpProposalStatus.values.byName(json['status'] as String),
    movedTo: json['movedTo'] as String?,
  );

  final String id;

  /// Note path without extension, as it was when proposed.
  final String notePath;
  final String folder;

  /// Text from Claude. Always shown as plain text.
  final String reason;
  final DateTime created;
  McpProposalStatus status;

  /// Where the note is after it was applied, until it is undone.
  String? movedTo;

  Map<String, dynamic> toJson() => {
    'id': id,
    'note': notePath,
    'folder': folder,
    'reason': reason,
    'created': created.toIso8601String(),
    'status': status.name,
    'movedTo': ?movedTo,
  };
}

/// Pending and past proposals, saved as JSON outside the notes folder.
class McpProposalStore {
  new(this.file, {this.onPendingCount});

  static final log = Logger('McpProposalStore');

  final File file;

  /// Called with the number of pending proposals after loading and changes.
  final void Function(int count)? onPendingCount;
  List<McpProposal>? _items;
  Future<void> _queue = Future.value();

  Future<List<McpProposal>> all() async => List.of(await _load());

  Future<McpProposal?> find(String id) async {
    for (final item in await _load()) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Runs [action] on the stored proposals, then saves them.
  Future<T> mutate<T>(Future<T> Function(List<McpProposal> items) action) {
    final result = _queue.then((_) async {
      final items = await _load();
      final value = await action(items);
      await _save(items);
      _reportPending(items);
      return value;
    });
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  void _reportPending(List<McpProposal> items) => onPendingCount?.call(
    items.where((item) => item.status == McpProposalStatus.pending).length,
  );

  Future<List<McpProposal>> _load() async {
    final cached = _items;
    if (cached != null) return cached;
    final items = await _read();
    _reportPending(items);
    return items;
  }

  Future<List<McpProposal>> _read() async {
    if (!file.existsSync()) return _items = [];
    try {
      final json = jsonDecode(await file.readAsString()) as List;
      return _items = [
        for (final item in json)
          McpProposal.fromJson(item as Map<String, dynamic>),
      ];
    } catch (e) {
      // Keep the unreadable file for inspection instead of overwriting it.
      log.warning('Failed to read proposals: ${e.runtimeType}');
      await file.rename('${file.path}.broken');
      return _items = [];
    }
  }

  Future<void> _save(List<McpProposal> items) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode([for (final p in items) p.toJson()]));
    await temp.rename(file.path);
  }
}

/// Checks a folder name from Claude against the app's rules and the
/// allowed folders. Returns a message for the caller, or null if it is fine.
String? checkTargetFolder(String raw, McpAccess access) {
  final folder = McpAccess.normalisePath(raw);
  if (folder == null) return 'Invalid folder path.';
  if (folder != '/') {
    for (final segment in folder.substring(1).split('/')) {
      if (FileManager.validateFilename(segment) != null) {
        return 'Folder names can\'t be empty, reserved, or contain forbidden characters.';
      }
    }
  }
  if (!access.allows(folder)) return 'Folder is not allowed.';
  return null;
}

/// Applying and undoing proposals. Both use [FileManager.moveFile], which
/// never overwrites: a name clash gets a numbered suffix.
abstract final class McpProposalActions {
  static final log = Logger('McpProposalActions');

  /// Moves the notes of the pending proposals [ids] into their folders.
  static Future<List<McpActionOutcome>> apply(
    McpProposalStore store,
    Iterable<String> ids,
    McpAccess access,
  ) async {
    final outcomes = <McpActionOutcome>[];
    for (final id in ids) {
      outcomes.add(
        await store.mutate((items) async {
          final proposal = items.where((p) => p.id == id).firstOrNull;
          if (proposal == null ||
              proposal.status != McpProposalStatus.pending) {
            return McpActionOutcome(
              id,
              proposal?.status ?? McpProposalStatus.rejected,
            );
          }
          if (await McpNoteText.existingExtension(proposal.notePath) == null) {
            proposal.status = McpProposalStatus.missing;
            return McpActionOutcome(id, proposal.status);
          }
          if (checkTargetFolder(proposal.folder, access) != null) {
            proposal.status = McpProposalStatus.rejected;
            return McpActionOutcome(id, proposal.status);
          }
          final moved = await _move(
            proposal.notePath,
            _join(proposal.folder, _nameOf(proposal.notePath)),
          );
          proposal.status = McpProposalStatus.applied;
          proposal.movedTo = moved;
          return McpActionOutcome(id, proposal.status, path: moved);
        }),
      );
    }
    return outcomes;
  }

  /// Moves applied notes back to where they were.
  static Future<List<McpActionOutcome>> undo(
    McpProposalStore store,
    Iterable<String> ids,
  ) async {
    final outcomes = <McpActionOutcome>[];
    for (final id in ids) {
      outcomes.add(
        await store.mutate((items) async {
          final proposal = items.where((p) => p.id == id).firstOrNull;
          final movedTo = proposal?.movedTo;
          if (proposal == null ||
              proposal.status != McpProposalStatus.applied ||
              movedTo == null) {
            return McpActionOutcome(
              id,
              proposal?.status ?? McpProposalStatus.rejected,
            );
          }
          if (await McpNoteText.existingExtension(movedTo) == null) {
            proposal.status = McpProposalStatus.missing;
            return McpActionOutcome(id, proposal.status);
          }
          final restored = await _move(
            movedTo,
            _join(
              McpAccess.folderOf(proposal.notePath),
              _nameOf(proposal.notePath),
            ),
          );
          proposal.status = McpProposalStatus.undone;
          proposal.movedTo = null;
          return McpActionOutcome(id, proposal.status, path: restored);
        }),
      );
    }
    return outcomes;
  }

  /// Moves the note at [from] to [to] (both without extension).
  /// Returns the new path without extension.
  static Future<String> _move(String from, String to) async {
    final extension = await McpNoteText.existingExtension(from) ?? '';
    final newPath = await FileManager.moveFile(
      '$from$extension',
      '$to$extension',
    );
    return McpAccess.stripNoteExtension(newPath);
  }

  static String _join(String folder, String name) =>
      folder == '/' ? '/$name' : '$folder/$name';

  static String _nameOf(String path) =>
      path.substring(path.lastIndexOf('/') + 1);
}

/// The result of applying or undoing one proposal.
class McpActionOutcome {
  const new(this.id, this.status, {this.path});

  final String id;
  final McpProposalStatus status;

  /// Where the note is now, if it was moved.
  final String? path;
}
