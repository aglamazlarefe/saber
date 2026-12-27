import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/editor/convert_word_to_pdf.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

/// Opens a new, empty note in [folder] (null for the root folder).
Future<void> createNewNote(BuildContext context, String? folder) async {
  if (folder == null) {
    context.push(RoutePaths.edit);
  } else {
    final newFilePath = await FileManager.newFilePath('$folder/');
    if (!context.mounted) return;
    context.push(RoutePaths.editFilePath(newFilePath));
  }
}

/// Lets the user pick a Saber, PDF or Word file and imports it into [folder].
Future<void> importNote(
  BuildContext context,
  String? folder, {
  FileType type = FileType.any,
  List<String>? allowedExtensions,
}) async {
  final file = await FilePicker.pickFile(
    type: type,
    allowedExtensions: allowedExtensions,
  );
  if (file == null) return;

  final filePath = file.path;
  final fileName = file.name;
  if (filePath == null) return;

  if (filePath.toLowerCase().endsWith('.sbn') ||
      filePath.toLowerCase().endsWith('.sbn2') ||
      filePath.toLowerCase().endsWith('.sba')) {
    final path = await FileManager.importFile(filePath, '${folder ?? ''}/');
    if (path == null) return;
    if (!context.mounted) return;

    context.push(RoutePaths.editFilePath(path));
  } else if (filePath.toLowerCase().endsWith('.pdf')) {
    if (!Editor.canRasterPdf) return;
    if (!context.mounted) return;

    final fileNameWithoutExtension = fileName.substring(
      0,
      fileName.length - '.pdf'.length,
    );
    final sbnFilePath = await FileManager.suffixFilePathToMakeItUnique(
      '${folder ?? ''}/$fileNameWithoutExtension',
    );
    if (!context.mounted) return;

    context.push(RoutePaths.editImportPdf(sbnFilePath, filePath));
  } else if (WordConverter.instance.isSupported &&
      WordConverter.isWordFile(filePath)) {
    if (!Editor.canRasterPdf) return;
    if (!context.mounted) return;

    final route = await newNoteRouteFromWord(
      context,
      filePath,
      fileName: fileName,
      parentDir: folder,
    );
    if (route == null || !context.mounted) return;

    context.push(route);
  } else {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.home.invalidFormat)));
    }
    throw 'Invalid file type';
  }
}
