import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/import/file_grouping.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/import/note_merger.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/import/import_error_text.dart';

class const MergeNotesButton({
  super.key,
  required final List<String> notePaths,
  required final VoidCallback unselectNotes,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => IconButton(
    padding: .zero,
    tooltip: t.mergeNotes.mergeIntoNew,
    icon: const Icon(Icons.merge),
    onPressed: () => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => MergeNotesDialog(
        notePaths: notePaths.toList(),
        unselectNotes: unselectNotes,
      ),
    ),
  );
}

/// Asks for the name of the new note and the order of [notePaths] in it.
class MergeNotesDialog extends StatefulWidget {
  const new({super.key, required this.notePaths, required this.unselectNotes});

  final List<String> notePaths;
  final VoidCallback unselectNotes;

  @override
  State<MergeNotesDialog> createState() => _MergeNotesDialogState();
}

class _MergeNotesDialogState extends State<MergeNotesDialog> {
  static final log = Logger('MergeNotesDialog');

  late final notePaths = widget.notePaths.toList();
  late final nameController = TextEditingController(text: _suggestName());
  var merging = false;

  /// Note paths and why they can't be merged.
  Map<String, ImportError>? refused;
  ImportException? error;

  String _suggestName() {
    final names = [for (final path in notePaths) NoteIndex.nameOf(path)];
    // The extension is only there to keep names like "Unit 1.2" whole
    final groups = suggestGroups([for (final name in names) '$name.sbn2']);
    final group = groups.firstOrNull;
    return group != null && group.files.length == names.length
        ? group.name
        : names.first;
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  Future<void> merge() async {
    setState(() {
      merging = true;
      refused = null;
      error = null;
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    final firstPath = notePaths.first;
    final folder = firstPath.substring(0, firstPath.lastIndexOf('/') + 1);
    final name = nameController.text.trim();
    try {
      final path = await mergeNotes(
        notePaths,
        folder +
            cleanNoteName(name.isEmpty ? NoteIndex.nameOf(firstPath) : name),
      );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(t.mergeNotes.merged(name: NoteIndex.nameOf(path))),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.unselectNotes();
    } on MergeException catch (e) {
      if (mounted) setState(() => refused = e.reasons);
    } catch (e, st) {
      log.severe('Failed to merge notes: $e', e, st);
      if (mounted) setState(() => error = ImportException.from(e));
    } finally {
      if (mounted) setState(() => merging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorStyle = TextStyle(color: ColorScheme.of(context).error);
    return PopScope(
      canPop: !merging,
      child: AdaptiveAlertDialog(
        title: Text(t.mergeNotes.mergeIntoNew),
        content: SizedBox(
          width: 400,
          height: 360,
          child: merging
              ? Center(
                  child: Column(
                    mainAxisSize: .min,
                    spacing: 16,
                    children: [
                      const CircularProgressIndicator(),
                      Text(t.mergeNotes.merging),
                    ],
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    SliverList.list(
                      children: [
                        if (refused != null) ...[
                          Text(t.mergeNotes.refused, style: errorStyle),
                          for (final MapEntry(:key, :value) in refused!.entries)
                            Text(
                              '${NoteIndex.nameOf(key)}: '
                              '${importErrorText(value)}',
                              style: errorStyle,
                            ),
                        ],
                        if (error != null)
                          Text(importExceptionText(error!), style: errorStyle),
                        const SizedBox(height: 8),
                        TextField(
                          controller: nameController,
                          decoration: InputDecoration(
                            labelText: t.bulkImport.noteName,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    SliverReorderableList(
                      itemCount: notePaths.length,
                      itemBuilder: (context, i) => Material(
                        key: ValueKey(notePaths[i]),
                        type: .transparency,
                        child: ListTile(
                          contentPadding: .zero,
                          title: Text(
                            NoteIndex.nameOf(notePaths[i]),
                            maxLines: 2,
                            overflow: .ellipsis,
                          ),
                          trailing: ReorderableDragStartListener(
                            index: i,
                            child: Tooltip(
                              message: t.bulkImport.reorder,
                              child: const Padding(
                                padding: .all(8),
                                child: Icon(Icons.drag_handle),
                              ),
                            ),
                          ),
                        ),
                      ),
                      onReorderItem: (from, to) => setState(
                        () => notePaths.insert(to, notePaths.removeAt(from)),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Text(
                        t.mergeNotes.hint,
                        style: TextTheme.of(context).bodySmall,
                      ),
                    ),
                  ],
                ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: merging ? null : () => Navigator.of(context).pop(),
            child: Text(t.common.cancel),
          ),
          CupertinoDialogAction(
            onPressed: merging ? null : merge,
            child: Text(t.mergeNotes.merge),
          ),
        ],
      ),
    );
  }
}
