import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/home/new_folder_dialog.dart';
import 'package:saber/components/home/new_note_button.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/import/bulk_import_page.dart';

enum _NewItem { note, folder, pdf, word, saber, files, folderFiles }

/// The "+" card: a tap opens a menu of things to create in [folder],
/// and a double tap creates a note straight away.
class const NewItemTarget({
  super.key,

  /// Null for the root folder.
  required final String? folder,
  required final VoidCallback onFolderCreated,
  required final Widget child,
}) extends StatelessWidget {
  void _openMenu(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(
      box.size.center(Offset.zero),
      ancestor: overlay,
    );

    PopupMenuItem<_NewItem> item(_NewItem value, IconData icon, String text) =>
        PopupMenuItem(
          value: value,
          child: ListTile(leading: Icon(icon), title: Text(text)),
        );

    final selection = await showMenu<_NewItem>(
      context: context,
      position: RelativeRect.fromRect(
        origin & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        item(.note, Icons.note_add_outlined, t.home.create.newNote),
        item(
          .folder,
          Icons.create_new_folder_outlined,
          t.home.newFolder.newFolder,
        ),
        if (Editor.canRasterPdf)
          item(.pdf, Icons.picture_as_pdf_outlined, t.home.library.importPdf),
        if (Editor.canRasterPdf && WordConverter.instance.isSupported)
          item(.word, Icons.article_outlined, t.home.library.importWord),
        item(.saber, Icons.file_open_outlined, t.home.library.importSaber),
        item(.files, Icons.file_copy_outlined, t.home.library.importFiles),
        if (ImportPicker.canPickFolder)
          item(
            .folderFiles,
            Icons.drive_folder_upload,
            t.home.library.importFolder,
          ),
        PopupMenuItem(
          enabled: false,
          child: Text(
            t.home.library.doubleTapHint,
            style: TextTheme.of(context).bodySmall,
          ),
        ),
      ],
    );
    if (selection == null || !context.mounted) return;

    switch (selection) {
      case .note:
        await createNewNote(context, folder);
      case .folder:
        await showDialog<void>(
          context: context,
          builder: (context) => NewFolderDialog(
            doesFolderExist: (name) =>
                FileManager.isDirectory('${folder ?? ''}/$name'),
            createFolder: (name) async {
              await FileManager.createFolder('${folder ?? ''}/$name');
              onFolderCreated();
            },
          ),
        );
      case .pdf:
        await importNote(
          context,
          folder,
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
        );
      // Android can't filter reliably by these extensions
      case .word || .saber:
        await importNote(context, folder);
      case .files || .folderFiles:
        await showBulkImport(
          context,
          targetFolder: folder,
          pickFolder: selection == .folderFiles,
        );
        // Subfolders may have been added
        onFolderCreated();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: t.home.tooltips.newNote,
      child: GestureDetector(
        behavior: .opaque,
        onTap: () => _openMenu(context),
        onDoubleTap: () => createNewNote(context, folder),
        child: child,
      ),
    );
  }
}
