import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/home/trash.dart';

Future<void> showDeleteNoteDialog(
  BuildContext context, {
  required List<String> filesToDelete,
  required void Function() unselectNotes,
}) => showDialog(
  context: context,
  builder: (context) => _DeleteNoteDialog(
    filesToDelete: filesToDelete,
    unselectNotes: unselectNotes,
  ),
);

class DeleteNoteButton extends StatelessWidget {
  const new({
    super.key,
    required this.filesToDelete,
    required this.unselectNotes,
  });

  final List<String> filesToDelete;
  final void Function() unselectNotes;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      padding: EdgeInsets.zero,
      tooltip: t.home.deleteNote,
      onPressed: () => showDeleteNoteDialog(
        context,
        filesToDelete: filesToDelete,
        unselectNotes: unselectNotes,
      ),
      icon: const Icon(Icons.delete),
    );
  }
}

class _DeleteNoteDialog extends StatefulWidget {
  const new({required this.filesToDelete, required this.unselectNotes});

  final List<String> filesToDelete;
  final void Function() unselectNotes;

  @override
  State<_DeleteNoteDialog> createState() => _DeleteNoteDialogState();
}

class _DeleteNoteDialogState extends State<_DeleteNoteDialog> {
  var deleteAllowed = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveAlertDialog(
      title: widget.filesToDelete.length < 5
          ? Text(
              t.home.deleteNoteDialog.deleteName(
                f: widget.filesToDelete.join(', '),
              ),
            )
          : Text(
              t.home.deleteNoteDialog.deleteNotes(
                n: widget.filesToDelete.length,
              ),
            ),
      content: CheckboxListTile.adaptive(
        value: deleteAllowed,
        onChanged: (value) => setState(() => deleteAllowed = value!),
        controlAffinity: .leading,
        title: Text(t.home.trash.confirmMove(n: widget.filesToDelete.length)),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.common.cancel),
        ),
        CupertinoDialogAction(
          onPressed: deleteAllowed
              ? () async {
                  setState(() => deleteAllowed = false);
                  try {
                    await TrashManager.trashNotes(widget.filesToDelete);
                  } catch (e, st) {
                    Logger('DeleteNoteButton').severe(e, e, st);
                    if (context.mounted) {
                      await showTrashError(context, t.home.trash.moveFailed);
                    }
                    return;
                  }
                  if (context.mounted) Navigator.of(context).pop();
                  widget.unselectNotes();
                }
              : null,
          isDestructiveAction: true,
          child: Text(t.home.deleteNoteDialog.delete),
        ),
      ],
    );
  }
}
