import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:saber/components/theming/adaptive_alert_dialog.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/i18n/strings.g.dart';

final _log = Logger('convertWordToPdf');

var _isConverting = false;

/// Converts the Word file at [wordPath] to a temporary PDF,
/// showing a progress dialog with a cancel button.
///
/// Returns the path of the PDF, or null if it was cancelled or failed.
/// Errors are shown to the user here.
///
/// The caller may be disposed during the conversion,
/// so check `mounted` before using its [context] again.
Future<String?> convertWordToPdf(
  BuildContext context,
  String wordPath, {
  required String fileName,
}) async {
  // Kept since [context] may not be usable after the conversion
  final navigator = Navigator.of(context, rootNavigator: true);
  if (_isConverting) {
    _showError(navigator, .busy);
    return null;
  }
  _isConverting = true;

  final converter = WordConverter.instance;
  DialogRoute<void>? progressDialog;
  Directory? outputDir;
  String? pdfPath;
  WordConversionError? error;
  var cancelled = false;

  try {
    final root = await _wordImportDirectory();
    await root.create(recursive: true);
    // The process id is used by [deleteOldWordImports]
    outputDir = await root.createTemp('$pid-');
    final output = p.join(outputDir.path, 'document.pdf');

    if (!navigator.mounted) return null;
    progressDialog = DialogRoute<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AdaptiveAlertDialog(
          title: Text(t.wordImport.converting),
          content: Column(
            mainAxisSize: .min,
            children: [
              Text(fileName),
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
            ],
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () {
                if (cancelled) return;
                cancelled = true;
                converter.cancel().catchError((Object e, StackTrace st) {
                  _log.warning('Failed to cancel: $e', e, st);
                });
              },
              child: Text(t.common.cancel),
            ),
          ],
        ),
      ),
    );
    unawaited(navigator.push(progressDialog));

    await converter.convertToPdf(wordPath, output);
    if (!cancelled) pdfPath = output;
  } on WordConversionException catch (e, st) {
    _log.warning('Failed to convert $wordPath: $e', e, st);
    if (!cancelled && e.error != .cancelled) error = e.error;
  } catch (e, st) {
    _log.severe('Failed to convert $wordPath: $e', e, st);
    if (!cancelled) error = .failed;
  } finally {
    _isConverting = false;
    // Remove this exact route, since others may have been pushed above it
    if (progressDialog != null && progressDialog.isActive) {
      navigator.removeRoute(progressDialog);
    }
    // Nothing reads the output of an unsuccessful conversion
    if (pdfPath == null) await _delete(outputDir);
  }

  if (error != null) _showError(navigator, error);
  return pdfPath;
}

/// Converts the Word file at [wordPath] and returns the route which imports it
/// into a new note named after [fileName] in [parentDir].
///
/// Returns null if it was cancelled or failed.
Future<String?> newNoteRouteFromWord(
  BuildContext context,
  String wordPath, {
  required String fileName,
  String? parentDir,
}) async {
  final pdfPath = await convertWordToPdf(context, wordPath, fileName: fileName);
  if (pdfPath == null) return null;

  final sbnFilePath = await FileManager.suffixFilePathToMakeItUnique(
    '${parentDir ?? ''}/${p.basenameWithoutExtension(fileName)}',
  );
  return RoutePaths.editImportPdf(sbnFilePath, pdfPath);
}

/// Deletes the PDFs converted by previous runs of the app.
///
/// An imported PDF is read from its temporary path for as long as its editor is
/// open (on every save), so files made by this process are always kept.
Future<void> deleteOldWordImports() async {
  try {
    final root = await _wordImportDirectory();
    if (!root.existsSync()) return;
    await for (final entity in root.list()) {
      if (p.basename(entity.path).startsWith('$pid-')) continue;
      await _delete(entity);
    }
  } catch (e, st) {
    _log.warning('Failed to delete old Word imports: $e', e, st);
  }
}

Future<Directory> _wordImportDirectory() async =>
    Directory(p.join((await getTemporaryDirectory()).path, 'word_import'));

Future<void> _delete(FileSystemEntity? entity) async {
  try {
    await entity?.delete(recursive: true);
  } on FileSystemException catch (e, st) {
    _log.warning('Failed to delete ${entity?.path}: $e', e, st);
  }
}

String wordConversionErrorText(WordConversionError error) => switch (error) {
  .unsupported => t.wordImport.unsupported,
  .busy => t.wordImport.busy,
  .timeout => t.wordImport.timeout,
  .crashed => t.wordImport.crashed,
  .encrypted => t.wordImport.encrypted,
  .corrupt => t.wordImport.corrupt,
  .noSpace => t.wordImport.noSpace,
  .cancelled || .failed => t.wordImport.failed,
};

void _showError(NavigatorState navigator, WordConversionError error) {
  if (!navigator.mounted) return;
  final message = wordConversionErrorText(error);
  unawaited(
    showDialog<void>(
      context: navigator.context,
      builder: (context) => AdaptiveAlertDialog(
        title: Text(t.wordImport.errorTitle),
        content: Text(message),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).okButtonLabel),
          ),
        ],
      ),
    ),
  );
}
