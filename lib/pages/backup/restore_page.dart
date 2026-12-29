import 'dart:io';

import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/backup/backup_archive.dart';
import 'package:saber/data/backup/backup_manager.dart';
import 'package:saber/data/backup/backup_restorer.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/backup/backup_messages.dart';

/// Shows what's in a backup, and restores all or some of its notes.
class RestorePage extends StatefulWidget {
  const new({
    super.key,
    required this.manager,
    required this.zip,
    required this.contents,
  });

  final BackupManager manager;
  final File zip;
  final BackupContents contents;

  @override
  State<RestorePage> createState() => _RestorePageState();
}

class _RestorePageState extends State<RestorePage> {
  static final log = Logger('RestorePage');

  late final notes = widget.contents.notes;
  late final selected = {...notes};
  late var restoreDecks = widget.contents.decks.isNotEmpty;
  var isRestoring = false;

  Future<void> restore() async {
    setState(() => isRestoring = true);
    String message;
    var isDone = false;
    try {
      final report = await BackupRestorer(widget.manager).restore(
        widget.zip,
        notes.where(selected.contains).toList(),
        decks: restoreDecks ? widget.contents.decks : const [],
      );
      if (report == null) {
        message = t.backup.errors.busy;
      } else {
        message = describe(report);
        isDone = true;
      }
    } catch (e, st) {
      log.severe('Failed to restore: $e', e, st);
      message = errorMessageOf(e);
    }
    if (!mounted) return;
    setState(() => isRestoring = false);
    await showBackupMessage(context, message);
    if (isDone && mounted) Navigator.of(context).pop();
  }

  static String describe(RestoreReport report) => [
    t.backup.restore.done,
    if (report.restored.isNotEmpty)
      t.backup.restore.restored(n: report.restored.length),
    if (report.renamed.isNotEmpty) ...[
      t.backup.restore.renamed(n: report.renamed.length),
      summariseNames([
        for (final MapEntry(:key, :value) in report.renamed.entries)
          '$key → $value',
      ]),
    ],
    if (report.identical.isNotEmpty)
      t.backup.restore.identical(n: report.identical.length),
    if (report.failed.isNotEmpty) ...[
      t.backup.restore.failed(n: report.failed.length),
      summariseNames([
        for (final MapEntry(:key, :value) in report.failed.entries)
          '$key: ${backupErrorMessage(value)}',
      ]),
    ],
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final manifest = widget.contents.manifest;
    final isAllSelected = selected.length == notes.length;
    return PopScope(
      canPop: !isRestoring,
      child: Scaffold(
        appBar: AppBar(title: Text(t.backup.restore.title)),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView.builder(
              itemCount: notes.length + 1,
              itemBuilder: (context, index) => index == 0
                  ? buildHeader(context, manifest.failedNotes)
                  : buildNote(notes[index - 1]),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Column(
            mainAxisSize: .min,
            children: [
              if (isRestoring) BackupProgressView(manager: widget.manager),
              Padding(
                padding: const .all(16),
                child: FilledButton.icon(
                  onPressed: isRestoring || (selected.isEmpty && !restoreDecks)
                      ? null
                      : restore,
                  icon: const Icon(Icons.restore),
                  label: Text(
                    isAllSelected
                        ? t.backup.restore.restoreAll(n: notes.length)
                        : t.backup.restore.restoreSelected(n: selected.length),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildHeader(BuildContext context, List<String> failedNotes) {
    final manifest = widget.contents.manifest;
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.inventory_2),
          title: Text(
            t.backup.restore.madeOn(
              date: formatBackupDate(context, manifest.createdAt),
            ),
          ),
          subtitle: Text(
            '${t.backup.list.notes(n: notes.length)} · '
            '${formatBackupSize(widget.contents.fileSize)}',
          ),
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(t.backup.restore.explanation),
        ),
        if (failedNotes.isNotEmpty)
          ListTile(
            leading: Icon(
              Icons.warning_amber,
              color: ColorScheme.of(context).error,
            ),
            title: Text(t.backup.restore.incompleteBackup),
            subtitle: Text(summariseNames(failedNotes)),
          ),
        const Divider(),
        if (widget.contents.decks case final decks when decks.isNotEmpty)
          CheckboxListTile(
            title: Text(t.flashcards.title),
            subtitle: Text(t.flashcards.restoreDecks(n: decks.length)),
            value: restoreDecks,
            onChanged: isRestoring
                ? null
                : (value) => setState(() => restoreDecks = value ?? false),
          ),
        if (notes.isEmpty)
          ListTile(title: Text(t.backup.restore.empty))
        else
          CheckboxListTile(
            title: Text(t.backup.restore.selectAll),
            tristate: true,
            value: selected.isEmpty
                ? false
                : selected.length == notes.length
                ? true
                : null,
            onChanged: isRestoring
                ? null
                : (_) => setState(() {
                    if (selected.length == notes.length) {
                      selected.clear();
                    } else {
                      selected.addAll(notes);
                    }
                  }),
          ),
      ],
    );
  }

  Widget buildNote(BackupNote note) {
    final slash = note.path.lastIndexOf('/');
    return CheckboxListTile(
      title: Text(note.path.substring(slash + 1)),
      subtitle: slash == -1 ? null : Text(note.path.substring(0, slash)),
      value: selected.contains(note),
      onChanged: isRestoring
          ? null
          : (value) => setState(() {
              if (value ?? false) {
                selected.add(note);
              } else {
                selected.remove(note);
              }
            }),
    );
  }
}
