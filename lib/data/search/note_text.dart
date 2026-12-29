import 'dart:io';
import 'dart:typed_data';

import 'package:bson/bson.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/file_manager/note_index.dart';

/// The text of a page, and the (asset, PDF page) indices of the PDFs on it.
typedef RawNotePage = ({String text, bool drawing, List<(int, int)> pdfs});

/// Reads the pages of an `.sbn2` note without changing anything.
/// Runs in an isolate, so it must not use Flutter objects.
List<RawNotePage> parseNotePages(Uint8List bytes) {
  final json = BsonCodec.deserialize(
    BsonBinary.from(NoteCompression.decode(bytes)),
  );

  final pages = <RawNotePage>[];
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
  return pages;
}

num _num(Object? value) => value is num ? value : 0;

/// Reads the text layers of PDF files. Faked in tests, which have no pdfium.
abstract interface class PdfTextSource {
  /// Gives (page index, text) for each of [pageIndices] that exists.
  /// Stops reading when the subscription is cancelled.
  Stream<(int, String)> read(File file, Iterable<int> pageIndices);
}

/// Has to be used from the UI isolate,
/// but pdfrx does the actual work in its own isolate.
class PdfrxTextSource implements PdfTextSource {
  const new();

  @override
  Stream<(int, String)> read(File file, Iterable<int> pageIndices) async* {
    final document = await PdfDocument.openFile(file.path);
    try {
      for (final pageIndex in pageIndices) {
        if (pageIndex < 0 || pageIndex >= document.pages.length) continue;
        final text = await document.pages[pageIndex].loadText();
        yield (pageIndex, (text?.fullText ?? '').trim());
      }
    } finally {
      await document.dispose();
    }
  }
}

/// Makes [text] a single line that can be searched and shown.
String cleanNoteText(String text) => text
    // The marks for a word that is split over two lines
    .replaceAll(_hyphens, '')
    .replaceAll(_controls, '')
    .replaceAll(_spaces, ' ')
    // PDFs often store letters like "ş" in two parts, and "fi" in one
    .replaceAllMapped(_split, (match) => _joined[match[0]] ?? match[0]!)
    .replaceAllMapped(_ligatures, (match) => _ligatureLetters[match[0]]!)
    .trim();

final _hyphens = RegExp('[\u0002\u00AD\uFFFE]\\s*');
final _controls = RegExp('[\u0000-\u0008\u000E-\u001F\u007F\u200B]');
final _spaces = RegExp(r'\s+');
final _split = RegExp('[cCsSgGoOuUiIaA][\u0302\u0306\u0307\u0308\u0327]');
final _ligatures = RegExp('[\uFB00-\uFB04]');

const _joined = {
  'c\u0327': 'ç',
  'C\u0327': 'Ç',
  's\u0327': 'ş',
  'S\u0327': 'Ş',
  'g\u0306': 'ğ',
  'G\u0306': 'Ğ',
  'o\u0308': 'ö',
  'O\u0308': 'Ö',
  'u\u0308': 'ü',
  'U\u0308': 'Ü',
  'i\u0307': 'i',
  'I\u0307': 'İ',
  'a\u0302': 'â',
  'A\u0302': 'Â',
  'i\u0302': 'î',
  'I\u0302': 'Î',
  'u\u0302': 'û',
  'U\u0302': 'Û',
};

const _ligatureLetters = {
  '\uFB00': 'ff',
  '\uFB01': 'fi',
  '\uFB02': 'fl',
  '\uFB03': 'ffi',
  '\uFB04': 'ffl',
};

/// What [query] looks like in cleaned text after [NoteIndex.fold].
String noteTextNeedle(String query) => NoteIndex.fold(cleanNoteText(query));
