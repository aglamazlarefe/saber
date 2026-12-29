import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:bson/bson.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_svg/flutter_svg.dart' show vg;
import 'package:image/image.dart' as im;
import 'package:logging/logging.dart';
import 'package:mutex/mutex.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/editor_exporter.dart';
import 'package:saber/data/editor/page.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';
import 'package:saber/pages/editor/editor.dart';

typedef McpPageImage = ({
  Uint8List bytes,
  String mimeType,
  int pageCount,

  /// Whether something on the page is hidden by a tape.
  bool hasTape,

  /// Whether an image or PDF of the page is missing from the picture.
  bool incomplete,
});

/// A note of which only [page] is used, and the number of pages in its file.
typedef _LoadedPage = ({EditorCoreInfo note, EditorPage page, int pageCount});

/// Draws pages of saved notes for the AI connection, one at a time.
///
/// This doesn't wait for frames of the app, so it doesn't need the app to be
/// in front. If Android stops the drawing anyway, it ends after [timeout].
class McpPageRenderer {
  new({this.timeout = const Duration(seconds: 25)});

  static final log = Logger('McpPageRenderer');

  /// The longest side of the picture. Claude makes larger ones smaller.
  static const longSide = 1568;

  /// Includes waiting for other pages.
  final Duration timeout;

  final _lock = Mutex();

  /// Draws the page at [pageNumber], which starts at 1, of the note at
  /// [notePath] (without extension).
  ///
  /// Throws [McpToolError] if there is no such page or it can't be drawn.
  Future<McpPageImage> render(String notePath, int pageNumber) async {
    var abandoned = false;
    try {
      return await _lock
          .protect(() async {
            // Nobody waits for it anymore
            if (abandoned) throw TimeoutException(null);
            return _render(notePath, pageNumber);
          })
          .timeout(timeout);
    } on TimeoutException {
      abandoned = true;
      throw const McpToolError(
        'Drawing the page took too long. If the notes app is in the '
        'background, ask the user to open it (split screen works too), and '
        'then try again.',
      );
    } on McpToolError {
      rethrow;
    } catch (e) {
      log.warning('Failed to draw a page: ${e.runtimeType}');
      throw const McpToolError('This page could not be drawn.');
    }
  }

  static Future<McpPageImage> _render(String notePath, int pageNumber) async {
    final (:note, :page, :pageCount) = await _load(notePath, pageNumber);
    final cleanUp = <VoidCallback>[];
    try {
      final scale = longSide / page.size.longestSide;
      final incomplete = !await _prepareImages(page, scale, cleanUp);
      final image = await EditorExporter.screenshotPage(
        // Has the right number of pages, for the page number on the page
        coreInfo: note.copyWith(pages: List.filled(pageCount, page)),
        pageIndex: pageNumber - 1,
        rasterizeAllStrokes: true,
        targetSize: Size(
          max(1, (page.size.width * scale).roundToDouble()),
          max(1, (page.size.height * scale).roundToDouble()),
        ),
        pixelRatio: 1,
        unmountWidgets: true,
      );
      final (bytes, mimeType) = await encode(image);
      return (
        bytes: bytes,
        mimeType: mimeType,
        pageCount: pageCount,
        hasTape: page.tapes.isNotEmpty,
        incomplete: incomplete,
      );
    } finally {
      for (final action in cleanUp) action();
      note.dispose();
    }
  }

  static Future<_LoadedPage> _load(String notePath, int pageNumber) async {
    void checkNumber(int pageCount) {
      if (pageNumber <= pageCount) return;
      throw McpToolError(
        'There is no page $pageNumber. The last page is $pageCount.',
      );
    }

    final extension = await McpNoteText.existingExtension(notePath);
    if (extension == null) throw const McpToolError('Note not found.');

    if (extension == Editor.extension) {
      final path = FileManager.getFile(notePath + extension).path;
      final Map<String, dynamic>? json;
      final int pageCount;
      try {
        (json, pageCount) = await Isolate.run(
          () => _readPage(path, pageNumber - 1),
        );
      } catch (e) {
        log.warning('Failed to decode a note: ${e.runtimeType}');
        throw const McpToolError('This note could not be read.');
      }
      checkNumber(pageCount);
      if (json != null) {
        final note = EditorCoreInfo.fromJson(
          json,
          filePath: notePath,
          onlyFirstPage: true,
        );
        return (note: note, page: note.pages.first, pageCount: pageCount);
      }
    }

    // An old format, where the strokes aren't sorted by page
    final note = await EditorCoreInfo.loadFromFilePath(notePath);
    try {
      checkNumber(note.pages.length);
    } catch (_) {
      note.dispose();
      rethrow;
    }
    return (
      note: note,
      page: note.pages[pageNumber - 1],
      pageCount: note.pages.length,
    );
  }

  /// The note with only the page at [index], and its number of pages.
  /// The note is null if there is no such page or if the format is too old.
  ///
  /// BSON stores the size of each value, so the other pages are skipped.
  /// Decoding all of them can take a minute in big notes.
  /// Runs in an isolate.
  static (Map<String, dynamic>?, int) _readPage(String path, int index) {
    final bytes = NoteCompression.decode(File(path).readAsBytesSync());
    final data = ByteData.sublistView(bytes);

    /// The type, name and value (from, to) of each value in the document or
    /// list at [offset].
    Iterable<(int, String, int, int)> valuesAt(int offset) sync* {
      for (var at = offset + 4; bytes[at] != 0;) {
        final type = bytes[at];
        final nameEnd = bytes.indexOf(0, at + 1);
        final name = String.fromCharCodes(bytes, at + 1, nameEnd);
        final from = nameEnd + 1;
        int length() => data.getInt32(from, Endian.little);
        at =
            from +
            switch (type) {
              0x0A => 0, // null
              0x08 => 1, // bool
              0x10 => 4, // int32
              0x01 || 0x09 || 0x11 || 0x12 => 8, // double, date, int64
              0x02 => 4 + length(), // string
              0x03 || 0x04 => length(), // document, list
              0x05 => 5 + length(), // binary
              _ => throw FormatException('Unknown BSON type $type'),
            };
        yield (type, name, from, at);
      }
    }

    Map<String, dynamic> decode(Uint8List document) =>
        BsonCodec.deserialize(BsonBinary.from(document));

    var pageCount = 0;
    Map<String, dynamic>? page;
    final others = BytesBuilder(copy: false)..add(Uint8List(4));
    for (final (type, name, from, to) in valuesAt(0)) {
      if (name == 'z' && type == 0x04) {
        for (final (type, _, from, to) in valuesAt(from)) {
          if (pageCount++ == index && type == 0x03) {
            page = decode(bytes.sublist(from, to));
          }
        }
      } else {
        // with the type and the name
        others.add(Uint8List.sublistView(bytes, from - name.length - 2, to));
      }
    }
    if (page == null) return (null, pageCount);

    final document = (others..addByte(0)).takeBytes();
    ByteData.sublistView(document).setInt32(0, document.length, Endian.little);
    final json = decode(document);
    if (json['s'] != null || json['i'] != null) return (null, pageCount);
    return (json..['z'] = [page], pageCount);
  }

  /// Loads the images and PDFs of [page], which is changed for this.
  ///
  /// Their widgets load them while they are already shown, and a screenshot
  /// only waits for that for a moment. So a large scan could be missing.
  ///
  /// Returns false if some had to be left out, e.g. because of a missing file.
  static Future<bool> _prepareImages(
    EditorPage page,
    double scale,
    List<VoidCallback> cleanUp,
  ) async {
    var complete = true;
    Future<EditorImage?> prepare(EditorImage image, Rect? pageRect) async {
      try {
        return await _prepareImage(image, pageRect, scale, cleanUp);
      } catch (e) {
        log.warning('Failed to load an image: ${e.runtimeType}');
        complete = false;
        return null;
      }
    }

    // The note disposes only the images that are still on the page
    final originals = [?page.backgroundImage, ...page.images];
    cleanUp.add(() {
      for (final image in originals) {
        if (image == page.backgroundImage || page.images.contains(image)) {
          continue;
        }
        image.dispose();
      }
    });

    if (page.backgroundImage case final background?) {
      page.backgroundImage = await prepare(background, Offset.zero & page.size);
    }
    final images = [
      for (final image in page.images) ?await prepare(image, null),
    ];
    page.images
      ..clear()
      ..addAll(images);
    return complete;
  }

  /// [pageRect] is set for the background of a page.
  static Future<EditorImage> _prepareImage(
    EditorImage image,
    Rect? pageRect,
    double scale,
    List<VoidCallback> cleanUp,
  ) async {
    // Only the second call waits
    image.loadIn().ignore();
    final loaded = image.loadIn();
    if (image is PdfEditorImage) {
      // This waits until its page is loaded, which is only started below
      loaded.ignore();
    } else {
      await loaded;
    }

    switch (image) {
      case SvgEditorImage():
        // Stays in the cache of flutter_svg
        (await vg.loadPicture(image.svgLoader, null)).picture.dispose();
        return image;
      case PngEditorImage():
        await _keepLoaded(image.imageProvider, cleanUp);
        return image;
      case PdfEditorImage():
        final document = await image.assetCache.pdfDocumentCache.load(
          image.pdfFile?.path ?? 'inline_pdf_${image.id}.pdf',
          pdfBytes: image.pdfBytes,
        );
        // Only the first page is loaded by itself. Zero loads one at a time.
        await document.loadPagesProgressively<void>(
          startPageNumber: image.pdfPage + 1,
          loadUnitDuration: .zero,
          onPageLoadProgress: (_, _, _) =>
              !document.pages[image.pdfPage].isLoaded,
        );
        final pdfPage = document.pages[image.pdfPage];
        // Centred like in PdfPageView
        final area = pageRect ?? image.dstRect;
        final rect = Alignment.center.inscribe(
          applyBoxFit(.contain, pdfPage.size, area.size).destination,
          area,
        );
        final picture = await pdfPage.renderForDisplay(
          fullWidth: rect.width * scale,
          fullHeight: rect.height * scale,
        );
        if (picture == null) throw StateError('The PDF page was not drawn');
        final provider = _PictureProvider(picture);
        await _keepLoaded(provider, cleanUp);
        return PngEditorImage(
          id: image.id,
          assetCache: image.assetCache,
          extension: '.png',
          imageProvider: provider,
          pageIndex: image.pageIndex,
          pageSize: null,
          invertible: false,
          onMoveImage: null,
          onDeleteImage: null,
          onMiscChange: null,
          newImage: false,
          naturalSize: rect.size,
          srcRect: Offset.zero & rect.size,
          dstRect: rect,
        );
    }
  }

  /// Decodes the image and keeps it in memory until [cleanUp], so that its
  /// widget shows it at once.
  static Future<void> _keepLoaded(
    ImageProvider provider,
    List<VoidCallback> cleanUp,
  ) {
    final loaded = Completer<void>();
    final stream = provider.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener(
      (info, _) {
        info.dispose();
        if (!loaded.isCompleted) loaded.complete();
      },
      onError: (e, st) {
        if (!loaded.isCompleted) loaded.completeError(e, st);
      },
    );
    stream.addListener(listener);
    cleanUp.add(() {
      stream.removeListener(listener);
      // The editor may be showing it too, which must not be disturbed
      PaintingBinding.instance.imageCache.evict(provider, includeLive: false);
    });
    return loaded.future;
  }

  /// Encodes [image], and disposes it.
  ///
  /// Ink on paper is small and sharp as a PNG. Scans and photos aren't small,
  /// so they become a JPEG.
  @visibleForTesting
  static Future<(Uint8List, String)> encode(ui.Image image) async {
    final Uint8List png, pixels;
    final int width = image.width, height = image.height;
    try {
      png = Uint8List.sublistView(
        (await image.toByteData(format: ui.ImageByteFormat.png))!,
      );
      if (png.length <= McpLimits.maxPngBytes) return (png, 'image/png');
      pixels = Uint8List.sublistView((await image.toByteData())!);
    } finally {
      image.dispose();
    }

    final jpeg = await _encodeJpeg(
      TransferableTypedData.fromList([pixels]),
      width,
      height,
    );
    if (jpeg == null) throw const McpToolError('The page image is too large.');
    if (png.length <= jpeg.length) return (png, 'image/png');
    return (jpeg, 'image/jpeg');
  }

  static Future<Uint8List?> _encodeJpeg(
    TransferableTypedData pixels,
    int width,
    int height,
  ) => Isolate.run(() {
    final image = im.Image.fromBytes(
      width: width,
      height: height,
      bytes: pixels.materialize(),
      numChannels: 4,
    );
    for (final quality in const [85, 65, 40]) {
      final jpeg = im.encodeJpg(image, quality: quality);
      if (jpeg.length <= McpLimits.maxImageBytes) return jpeg;
    }
    return null;
  });
}

/// Shows a picture that is already decoded, and disposes it when it's no
/// longer used.
class _PictureProvider extends ImageProvider<_PictureProvider> {
  new(this.picture);

  final ui.Image picture;

  @override
  Future<_PictureProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    _PictureProvider key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(
    SynchronousFuture(ImageInfo(image: picture)),
  );
}
