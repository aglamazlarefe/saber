import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:bson/bson.dart';
import 'package:crypto/crypto.dart';
import 'package:logging/logging.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/pages/editor/editor.dart';

enum McpPageKind { text, handwriting, noText }

class McpPage {
  const new(this.kind, this.text);

  final McpPageKind kind;
  final String text;
}

/// The note could not be decoded.
class McpNoteUnreadable implements Exception {
  const new();
}

/// Reads the text of notes for the AI connection, without changing them.
///
/// Text typed on the page, text boxes and the text layer of imported PDFs are
/// read. Handwriting is not recognised; such pages are reported as handwriting.
/// Results are cached in [cacheDirectory] by path, modified time and size.
class McpNoteText {
  new({required this.cacheDirectory});

  static final log = Logger('McpNoteText');

  final String cacheDirectory;

  /// The pages of the note at [notePath] (without extension), or null if
  /// there is no such note.
  ///
  /// Old `.sbn` (JSON) notes give no pages yet.
  /// Throws [McpNoteUnreadable] if the file can't be decoded.
  Future<List<McpPage>?> read(String notePath) async {
    final extension = await existingExtension(notePath);
    if (extension == null) return null;
    final file = FileManager.getFile(notePath + extension);
    final stat = file.statSync();
    final key = sha256
        .convert(
          utf8.encode(
            '$notePath\n${stat.modified.millisecondsSinceEpoch}\n${stat.size}',
          ),
        )
        .toString();
    final cached = await _readCache(key);
    if (cached != null) return cached;

    final bytes = await file.readAsBytes();
    final legacy = extension == Editor.extensionOldJson;
    final pages = await _resolve(notePath, await _decode(bytes, legacy));
    await _writeCache(key, pages);
    return pages;
  }

  /// Deletes all cached text.
  Future<void> clear() async {
    final directory = Directory(cacheDirectory);
    if (directory.existsSync()) await directory.delete(recursive: true);
  }

  static Future<String?> existingExtension(String notePath) async {
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      if (File(FileManager.getFile(notePath + extension).path).existsSync()) {
        return extension;
      }
    }
    return null;
  }

  Future<List<McpPage>?> _readCache(String key) async {
    final file = File('$cacheDirectory/$key.json');
    if (!file.existsSync()) return null;
    try {
      final json = jsonDecode(await file.readAsString()) as List;
      return [
        for (final item in json)
          McpPage(
            McpPageKind.values.byName((item as Map)['k'] as String),
            item['t'] as String,
          ),
      ];
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(String key, List<McpPage> pages) async {
    try {
      await Directory(cacheDirectory).create(recursive: true);
      await File('$cacheDirectory/$key.json').writeAsString(
        jsonEncode([
          for (final page in pages) {'k': page.kind.name, 't': page.text},
        ]),
      );
    } catch (e) {
      log.warning('Failed to cache note text: ${e.runtimeType}');
    }
  }

  static Future<_RawNote> _decode(Uint8List bytes, bool legacy) async {
    try {
      // Decoding can be slow for big notes, so keep it off the UI isolate.
      return await Isolate.run(() => _parseNote(bytes, legacy: legacy));
    } catch (e) {
      log.warning('Failed to decode a note: ${e.runtimeType}');
      throw const McpNoteUnreadable();
    }
  }

  /// Adds the text layers of PDFs (read on the UI isolate, as pdfrx needs it).
  Future<List<McpPage>> _resolve(String notePath, _RawNote raw) async {
    if (raw.legacy) return const [];
    final pdfTexts = await _readPdfTexts(notePath, {
      for (final page in raw.pages) ...page.pdfs,
    });
    final pages = <McpPage>[];
    for (final page in raw.pages) {
      final text = [
        page.text,
        for (final ref in page.pdfs) pdfTexts[ref] ?? '',
      ].where((part) => part.isNotEmpty).join('\n');
      final kind = text.isNotEmpty
          ? McpPageKind.text
          : page.drawing
          ? McpPageKind.handwriting
          : McpPageKind.noText;
      pages.add(McpPage(kind, text));
    }
    return pages;
  }

  /// Text layers keyed by (asset index, PDF page index).
  static Future<Map<(int, int), String>> _readPdfTexts(
    String notePath,
    Set<(int, int)> refs,
  ) async {
    final texts = <(int, int), String>{};
    final pagesByAsset = <int, List<int>>{};
    for (final (asset, page) in refs) {
      (pagesByAsset[asset] ??= []).add(page);
    }
    for (final entry in pagesByAsset.entries) {
      final file = FileManager.getFile(
        '$notePath${Editor.extension}.${entry.key}',
      );
      if (!file.existsSync()) continue;
      PdfDocument? document;
      try {
        final bytes = await file.readAsBytes();
        document = await PdfDocument.openData(bytes, sourceName: file.path);
        for (final pageIndex in entry.value) {
          if (pageIndex < 0 || pageIndex >= document.pages.length) continue;
          final text = await document.pages[pageIndex].loadText();
          texts[(entry.key, pageIndex)] = (text?.fullText ?? '').trim();
        }
      } catch (e) {
        log.warning('Failed to read a PDF text layer: ${e.runtimeType}');
      } finally {
        document?.dispose();
      }
    }
    return texts;
  }
}

typedef _RawPage = ({String text, bool drawing, List<(int, int)> pdfs});
typedef _RawNote = ({List<_RawPage> pages, bool legacy});

/// Decodes the structure of a note without changing anything.
/// Runs in an isolate, so it must not use Flutter objects.
_RawNote _parseNote(Uint8List bytes, {required bool legacy}) {
  if (legacy) return (pages: const [], legacy: true);
  final json = BsonCodec.deserialize(BsonBinary.from(bytes));

  final pages = <_RawPage>[];
  for (final page in (json['z'] as List?) ?? const []) {
    if (page is! Map) {
      pages.add((text: '', drawing: false, pdfs: const []));
      continue;
    }

    final typed = StringBuffer();
    for (final op in (page['q'] as List?) ?? const []) {
      if (op is Map && op['insert'] is String) {
        typed.write(op['insert'] as String);
      }
    }

    final boxes = [
      for (final box in (page['tb'] as List?) ?? const [])
        if (box is Map) box,
    ]..sort((a, b) => _num(a['y']).compareTo(_num(b['y'])));
    final boxTexts = [
      for (final box in boxes)
        if (box['t'] is String) (box['t'] as String).trim(),
    ];

    var drawing = ((page['s'] as List?)?.isNotEmpty ?? false);
    final pdfs = <(int, int)>[];
    // an imported PDF page is the background of the page
    for (final image in [page['b'], ...?(page['i'] as List?)]) {
      if (image is! Map) continue;
      if (image['e'] == '.pdf') {
        if (image['a'] is num) {
          pdfs.add((_num(image['a']).toInt(), _num(image['pdfi']).toInt()));
        }
      } else {
        drawing = true;
      }
    }

    final text = [
      typed.toString().trim(),
      ...boxTexts,
    ].where((part) => part.isNotEmpty).join('\n');
    pages.add((text: text, drawing: drawing, pdfs: pdfs));
  }
  return (pages: pages, legacy: false);
}

num _num(Object? value) => value is num ? value : 0;
