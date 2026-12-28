import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/page.dart';

/// The table of contents of one PDF in a note.
///
/// [pdf] identifies the PDF, see [PdfOutlines.pdfOf].
/// [nodes] is empty if the PDF has none, and null if it couldn't be read.
typedef PdfOutline = ({Object pdf, List<PdfOutlineNode>? nodes});

/// Loads and caches the tables of contents of the PDFs in a note.
class PdfOutlines {
  new(this.coreInfo, {@visibleForTesting this._load = _loadNodes});

  static final log = Logger('PdfOutlines');

  final EditorCoreInfo coreInfo;
  final Future<List<PdfOutlineNode>> Function(PdfEditorImage image) _load;
  final _cache = <Object, Future<List<PdfOutlineNode>>>{};

  /// Identifies the PDF of [image]: equal for all pages of the same PDF.
  static Object pdfOf(PdfEditorImage image) =>
      image.pdfFile?.path ?? image.pdfBytes ?? image.id;

  static Iterable<PdfEditorImage> _imagesOf(EditorPage page) => [
    ?page.backgroundImage,
    // the background of a page can be turned into a normal image
    ...page.images,
  ].whereType<PdfEditorImage>();

  /// Loads the outlines of all PDFs, in the order they appear in the note.
  Future<List<PdfOutline>> load() async {
    final images = <Object, PdfEditorImage>{};
    for (final page in coreInfo.pages) {
      for (final image in _imagesOf(page)) {
        images.putIfAbsent(pdfOf(image), () => image);
      }
    }
    return Future.wait([
      for (final MapEntry(key: pdf, value: image) in images.entries)
        _loadCached(pdf, image),
    ]);
  }

  Future<PdfOutline> _loadCached(Object pdf, PdfEditorImage image) async {
    try {
      return (pdf: pdf, nodes: await (_cache[pdf] ??= _load(image)));
    } catch (e, st) {
      log.warning('Failed to load the outline of a PDF: $e', e, st);
      unawaited(_cache.remove(pdf)?.catchError((_) => <PdfOutlineNode>[]));
      return (pdf: pdf, nodes: null);
    }
  }

  static Future<List<PdfOutlineNode>> _loadNodes(PdfEditorImage image) async {
    final document = await image.assetCache.pdfDocumentCache.load(
      image.pdfFile?.path ?? 'inline_pdf_${image.id}.pdf',
      pdfBytes: image.pdfBytes,
    );
    return document.loadOutline();
  }

  /// Where each PDF page is in [pages] now.
  /// If a page was duplicated, this is the first one.
  static Map<(Object pdf, int pdfPage), int> pageIndices(
    List<EditorPage> pages,
  ) {
    final indices = <(Object, int), int>{};
    for (final (index, page) in pages.indexed) {
      for (final image in _imagesOf(page)) {
        indices.putIfAbsent((pdfOf(image), image.pdfPage), () => index);
      }
    }
    return indices;
  }
}
