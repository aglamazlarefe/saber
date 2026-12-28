import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:saber/components/canvas/_circle_stroke.dart';
import 'package:saber/components/canvas/_rectangle_stroke.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_exporter.dart';
import 'package:saber/data/editor/tape_stroke.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/prefs.dart';

/// The picture of a note's first page that is shown on the home screen.
/// It is kept in a file next to the note, e.g. `mynote.sbn2.p`.
abstract class NoteCover {
  /// The width of a cover in pixels.
  static const width = 720;

  @visibleForTesting
  static var renderCount = 0;

  /// The cover of the note file at [notePath], which ends with `.sbn2`.
  static File fileOf(String notePath) => FileManager.getFile('$notePath.p');

  /// Whether the cover of the note file at [notePath] is missing, or older
  /// than the note, e.g. because the app was closed before it was written.
  static bool isOutdated(String notePath) {
    final cover = fileOf(notePath).statSync();
    if (cover.type == .notFound || cover.size == 0) return true;
    final note = FileManager.getFile(notePath).statSync();
    return cover.modified.isBefore(note.modified);
  }

  /// Changes whenever the cover of the note would look different.
  ///
  /// This depends on what is on the first page, and not on how it got there
  /// (drawing, undo, reordering pages...). Strokes are only replaced, moved or
  /// recolored, so their points aren't read. It isn't stable between loads.
  static int signature(EditorCoreInfo coreInfo) {
    // This runs before each save, which must not fail because of the cover
    final page = coreInfo.pages.firstOrNull;
    if (page == null) return 0;
    final quill = page.quill.controller.document;
    return Object.hash(
      page.size,
      coreInfo.backgroundColor,
      coreInfo.backgroundPattern,
      coreInfo.lineHeight,
      coreInfo.lineThickness,
      stows.printPageIndicators.value ? coreInfo.pages.length : null,
      quill.isEmpty() ? null : quill.toDelta(),
      Object.hashAll([
        for (final stroke in page.strokes)
          Object.hash(
            identityHashCode(stroke),
            stroke.color,
            stroke.options.size,
            switch (stroke) {
              CircleStroke() => stroke.center,
              RectangleStroke() => stroke.rect,
              TapeStroke() => stroke.start,
              _ => stroke.firstPoint,
            },
          ),
      ]),
      Object.hashAll([
        page.backgroundImage?.backgroundFit,
        for (final image in [page.backgroundImage, ...page.images])
          Object.hash(
            identityHashCode(image),
            image?.srcRect,
            image?.dstRect,
            image?.invertible,
          ),
      ]),
      // text boxes are immutable
      Object.hashAll(page.textBoxes.map(identityHashCode)),
    );
  }

  /// Renders the cover as a PNG.
  static Future<Uint8List> render(EditorCoreInfo coreInfo) async {
    renderCount++;
    final page = coreInfo.pages.first;
    final previewHeight = page.previewHeight(lineHeight: coreInfo.lineHeight);
    final image = await EditorExporter.screenshotPage(
      coreInfo: coreInfo,
      pageIndex: 0,
      rasterizeAllStrokes: true,
      targetSize: Size(
        width.toDouble(),
        width * previewHeight / page.size.width,
      ),
      cropHeight: previewHeight,
      pixelRatio: 1,
    );
    try {
      final png = await image.toByteData(format: .png);
      return png!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}
