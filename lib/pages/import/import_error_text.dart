import 'package:saber/components/editor/convert_word_to_pdf.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/i18n/strings.g.dart';

String importErrorText(ImportError error) => switch (error) {
  .unreadable => t.bulkImport.errors.unreadable,
  .corrupt => t.bulkImport.errors.corrupt,
  .encrypted => t.bulkImport.errors.encrypted,
  .empty => t.bulkImport.errors.empty,
  .missingAssets => t.bulkImport.errors.missingAssets,
  .tooNew => t.bulkImport.errors.tooNew,
  .noSpace => t.bulkImport.errors.noSpace,
  .word || .failed => t.bulkImport.errors.failed,
};

String importExceptionText(ImportException e) => e.wordError == null
    ? importErrorText(e.error)
    : wordConversionErrorText(e.wordError!);
