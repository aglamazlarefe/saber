import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/delete_note_button.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/nextcloud/readable_bytes.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/storage/storage_cleaner.dart';
import 'package:saber/data/storage/storage_report.dart';
import 'package:saber/data/storage/storage_scanner.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/home/trash.dart';

/// Shows what takes up space, and cleans up unused files.
class StoragePage extends StatefulWidget {
  const new({super.key, @visibleForTesting this.now});

  /// Replaces the current time in tests.
  final DateTime? now;

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  static final log = Logger('StoragePage');

  static const _maxWidth = 800.0;

  /// Only the largest notes are interesting here.
  static const _maxNotes = 100;

  StorageReport? _report;
  StorageScanner? _scanner;
  var _outdated = false;
  var _scanFailed = false;
  var _busy = false;

  /// Parts of notes have to be selected by the user.
  final _selected = {CleanupKind.covers, CleanupKind.temporary};

  @override
  void initState() {
    super.initState();
    TrashManager.changes.addListener(_scan);
    _scan();
  }

  @override
  void dispose() {
    TrashManager.changes.removeListener(_scan);
    _scanner?.cancel();
    super.dispose();
  }

  /// Rescans, coalescing calls made while a scan is running.
  Future<void> _scan() async {
    _outdated = true;
    if (_scanner != null) return;
    try {
      while (_outdated && mounted) {
        _outdated = false;
        final scanner = StorageScanner(now: widget.now);
        setState(() {
          _scanner = scanner;
          _scanFailed = false;
        });
        final report = await scanner.run();
        if (!mounted) return;
        if (report != null) setState(() => _report = report);
      }
    } catch (e, st) {
      log.warning('Failed to scan the storage: $e', e, st);
      if (mounted) setState(() => _scanFailed = true);
    } finally {
      _scanner = null;
      if (mounted) setState(() {});
    }
  }

  Future<bool> _confirm(String title, List<String> messages) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(title),
        content: Text(messages.join('\n\n')),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.common.cancel),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(true),
            isDestructiveAction: true,
            child: Text(title),
          ),
        ],
      ),
    );
    return (confirmed ?? false) && mounted;
  }

  Future<void> _cleanUp(StorageReport report) async {
    final items = [
      for (final item in report.cleanup)
        if (_selected.contains(item.kind)) item,
    ];
    final parts = items.where((item) => item.kind == .parts).length;
    final confirmed = await _confirm(t.storage.cleanUp.button, [
      if (parts < items.length)
        t.storage.cleanUp.confirmDelete(size: readableBytes(_freeable(items))),
      if (parts > 0) t.storage.cleanUp.confirmParts(n: parts),
    ]);
    if (!confirmed) return;

    setState(() => _busy = true);
    try {
      final result = await StorageCleaner.clean(report, items, now: widget.now);
      if (!mounted) return;
      _selected.remove(CleanupKind.parts);
      final texts = t.storage.cleanUp;
      final message = [
        if (parts < items.length)
          texts.freed(size: readableBytes(result.freedBytes)),
        if (result.movedToTrash.isNotEmpty)
          texts.moved(n: result.movedToTrash.length),
        if (result.skipped.isNotEmpty) texts.skipped(n: result.skipped.length),
        if (result.failed.isNotEmpty) texts.failed(n: result.failed.length),
      ].join('\n');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } catch (e, st) {
      log.severe('Failed to clean up: $e', e, st);
      if (mounted) await showTrashError(context, t.home.trash.deleteFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) unawaited(_scan());
  }

  Future<void> _emptyTrash() async {
    // Only delete what was in the trash when the user pressed the button
    final ids = [for (final item in await TrashManager.listItems()) item.id];
    if (!mounted) return;
    final confirmed = await _confirm(t.home.trash.emptyTrash, [
      t.home.trash.confirmEmpty,
    ]);
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await TrashManager.deleteForever(ids);
    } catch (e, st) {
      log.severe('Failed to empty the trash: $e', e, st);
      if (mounted) await showTrashError(context, t.home.trash.deleteFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openNote(StoredNote note) async {
    await context.push(RoutePaths.editFilePath(note.path));
    if (mounted) unawaited(_scan());
  }

  static int _freeable(Iterable<CleanupItem> items) => items
      .where((item) => item.kind != .parts)
      .fold(0, (sum, item) => sum + item.size);

  static Color _colorOf(StorageCategory category) => switch (category) {
    .notes => Colors.blue,
    .assets => Colors.orange,
    .covers => Colors.teal,
    .trash => Colors.red,
    .temporary => Colors.purple,
    .backups => Colors.green,
    .other => Colors.grey,
  };

  static String _labelOf(StorageCategory category) => switch (category) {
    .notes => t.storage.categories.notes,
    .assets => t.storage.categories.assets,
    .covers => t.storage.categories.covers,
    .trash => t.storage.categories.trash,
    .temporary => t.storage.categories.temporary,
    .backups => t.storage.categories.backups,
    .other => t.storage.categories.other,
  };

  Widget _buildCard({required String title, required List<Widget> children}) =>
      Card(
        margin: const .symmetric(horizontal: 16, vertical: 8),
        child: Padding(
          padding: const .symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: .stretch,
            children: [
              Padding(
                padding: const .symmetric(horizontal: 16),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      );

  Widget _buildBreakdown(StorageReport report) {
    final shown = [
      for (final category in StorageCategory.values)
        if (report.sizeOf(category) > 0 ||
            (category != .backups && category != .other))
          category,
    ];
    return _buildCard(
      title: '${t.storage.total}: ${readableBytes(report.total)}',
      children: [
        Padding(
          padding: const .symmetric(horizontal: 16, vertical: 8),
          child: ClipRRect(
            borderRadius: .circular(6),
            child: SizedBox(
              height: 12,
              child: Row(
                crossAxisAlignment: .stretch,
                children: [
                  for (final category in shown)
                    if (report.sizeOf(category) > 0)
                      Expanded(
                        // Large sizes would overflow the sum of the flexes
                        flex:
                            1 +
                            (report.sizeOf(category) / report.total * 1000)
                                .round(),
                        child: ColoredBox(color: _colorOf(category)),
                      ),
                ],
              ),
            ),
          ),
        ),
        for (final category in shown)
          ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 16, color: _colorOf(category)),
            title: Text(_labelOf(category)),
            trailing: Text(readableBytes(report.sizeOf(category))),
          ),
        if (report.incomplete)
          Padding(
            padding: const .symmetric(horizontal: 16, vertical: 8),
            child: Text(t.storage.incomplete),
          ),
      ],
    );
  }

  Widget _buildCleanUp(StorageReport report) {
    final texts = t.storage.cleanUp;
    final kinds = [
      for (final kind in CleanupKind.values)
        if (report.cleanupOf(kind).isNotEmpty) kind,
    ];
    final selected = report.cleanup.where(
      (item) => _selected.contains(item.kind),
    );
    // During a scan, the shown report may be outdated
    final enabled = !_busy && _scanner == null;
    return _buildCard(
      title: texts.title,
      children: [
        if (kinds.isEmpty)
          Padding(
            padding: const .symmetric(horizontal: 16, vertical: 8),
            child: Text(texts.nothing),
          ),
        for (final kind in kinds)
          CheckboxListTile(
            value: _selected.contains(kind),
            onChanged: !enabled
                ? null
                : (value) => setState(() {
                    value! ? _selected.add(kind) : _selected.remove(kind);
                  }),
            controlAffinity: .leading,
            title: Text(switch (kind) {
              .covers => texts.covers(n: report.cleanupOf(kind).length),
              .temporary => texts.temporary(n: report.cleanupOf(kind).length),
              .parts => texts.parts(n: report.cleanupOf(kind).length),
            }),
            subtitle: kind == .parts
                ? Text(texts.partsHint(days: TrashManager.retention.inDays))
                : null,
            secondary: Text(
              readableBytes(
                report
                    .cleanupOf(kind)
                    .fold<int>(0, (sum, item) => sum + item.size),
              ),
            ),
          ),
        if (kinds.isNotEmpty)
          Padding(
            padding: const .symmetric(horizontal: 16, vertical: 8),
            child: Text(
              texts.canBeFreed(size: readableBytes(_freeable(selected))),
            ),
          ),
        Padding(
          padding: const .symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (kinds.isNotEmpty)
                FilledButton(
                  onPressed: enabled && selected.isNotEmpty
                      ? () => _cleanUp(report)
                      : null,
                  child: Text(texts.button),
                ),
              if (report.sizeOf(.trash) > 0)
                OutlinedButton(
                  onPressed: enabled ? _emptyTrash : null,
                  child: Text(
                    '${t.home.trash.emptyTrash} '
                    '(${readableBytes(report.sizeOf(.trash))})',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNote(StoredNote note) {
    final date = MaterialLocalizations.of(context)
        .formatShortDate(note.modified);
    final folder = note.folder.isEmpty ? t.home.trash.rootFolder : note.folder;
    return ListTile(
      contentPadding: const .symmetric(horizontal: 32),
      title: Text(note.name, maxLines: 2, overflow: .ellipsis),
      subtitle: Text('$folder\n$date', maxLines: 3, overflow: .ellipsis),
      isThreeLine: true,
      onTap: _busy ? null : () => _openNote(note),
      trailing: Row(
        mainAxisSize: .min,
        children: [
          Text(readableBytes(note.size)),
          IconButton(
            tooltip: t.storage.moveToTrash,
            icon: const Icon(Icons.delete),
            onPressed: _busy
                ? null
                : () => showDeleteNoteDialog(
                    context,
                    filesToDelete: [note.path],
                    unselectNotes: () {},
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress() {
    final scanner = _scanner;
    if (scanner == null) return const SizedBox(height: 4);
    return Semantics(
      label: t.storage.title,
      child: const LinearProgressIndicator(minHeight: 4),
    );
  }

  Widget _buildContent(StorageReport report) => ListView.builder(
    padding: const .symmetric(vertical: 8),
    itemCount: 3 + report.notes.length.clamp(1, _maxNotes),
    itemBuilder: (context, index) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: switch (index) {
          0 => _buildBreakdown(report),
          1 => _buildCleanUp(report),
          2 => Padding(
            padding: const .fromLTRB(32, 16, 32, 8),
            child: Align(
              alignment: .centerLeft,
              child: Text(
                t.storage.largestNotes,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          _ when report.notes.isEmpty => Padding(
            padding: const .symmetric(horizontal: 32),
            child: Align(
              alignment: .centerLeft,
              child: Text(t.storage.noNotes),
            ),
          ),
          _ => _buildNote(report.notes[index - 3]),
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final scanner = _scanner;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.storage.title),
        actions: [
          IconButton(
            tooltip: t.storage.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: _busy || scanner != null ? null : _scan,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const .fromHeight(4),
          child: _buildProgress(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_scanFailed)
              Padding(
                padding: const .all(16),
                child: Text(t.storage.scanFailed),
              ),
            Expanded(
              child: report != null
                  ? _buildContent(report)
                  : Center(
                      child: scanner == null
                          ? null
                          : ValueListenableBuilder(
                              valueListenable: scanner.progress,
                              builder: (context, files, _) =>
                                  Text(t.storage.scanning(n: files)),
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
