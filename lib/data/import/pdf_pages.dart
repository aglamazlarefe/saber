import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';

/// Adds a page to [coreInfo] for each page of [pdfDocument],
/// before the empty page at the end of the note.
///
/// [path] is the file of [pdfDocument], and is read when the note is saved.
/// Returns the new pages.
List<EditorPage> insertPdfPages(
  EditorCoreInfo coreInfo,
  PdfDocument pdfDocument,
  String path, {
  void Function(EditorImage, ui.Rect)? onMoveImage,
  void Function(EditorImage)? onDeleteImage,
  void Function()? onMiscChange,
  void Function()? onLoad,
}) {
  final newPages = <EditorPage>[];
  for (final pdfPage in pdfDocument.pages) {
    assert(pdfPage.pageNumber >= 1, 'pdfrx page numbers start at 1');

    // Resize to a similar size to other pages
    final pageSize = EditorPage.normalizePageSize(
      pdfPage.width,
      pdfPage.height,
    );

    final pageIndex = coreInfo.pages.length - 1;
    final page = EditorPage(
      size: pageSize,
      backgroundImage: PdfEditorImage(
        id: coreInfo.nextImageId++,
        pdfBytes: null,
        pdfFile: File(path),
        pdfPage: pdfPage.pageNumber - 1,
        pageIndex: pageIndex,
        pageSize: pageSize,
        naturalSize: pdfPage.size,
        onMoveImage: onMoveImage,
        onDeleteImage: onDeleteImage,
        onMiscChange: onMiscChange,
        onLoad: onLoad,
        assetCache: coreInfo.assetCache,
      ),
    );
    coreInfo.pages.insert(pageIndex, page);
    newPages.add(page);
  }
  return newPages;
}

/// Renders the first page of [pdfDocument] like the preview of a saved note.
Future<Uint8List?> renderPdfPreview(PdfDocument pdfDocument) async {
  final pdfPage = pdfDocument.pages.first;
  final pageSize = EditorPage.normalizePageSize(pdfPage.width, pdfPage.height);
  const width = 720.0;
  final image = await pdfPage.renderForDisplay(
    fullWidth: width,
    fullHeight: (width * pageSize.height / pageSize.width).clamp(1, 4 * width),
  );
  if (image == null) return null;
  try {
    final png = await image.toByteData(format: .png);
    return png?.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
