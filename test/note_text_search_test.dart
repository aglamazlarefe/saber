import 'dart:async';
import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/search/note_text.dart';
import 'package:saber/data/search/note_text_search.dart';

import 'utils/test_mock_channel_handlers.dart';

Map<String, dynamic> _typed(String text) => {
  'q': [
    {'insert': '$text\n'},
  ],
};

Map<String, dynamic> _pdfPage(int index, {int asset = 0}) => {
  'b': {'id': index, 'e': '.pdf', 'a': asset, 'pdfi': index},
};

class _FakePdfTexts implements PdfTextSource {
  List<String> pages = const [];
  final pagesRead = <int>[];
  void Function(int page)? onRead;

  @override
  Stream<(int, String)> read(File file, Iterable<int> pageIndices) async* {
    for (final page in pageIndices.toList()) {
      pagesRead.add(page);
      onRead?.call(page);
      yield (page, pages[page]);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late Directory dir;
  late Directory index;
  late _FakePdfTexts pdfTexts;
  late NoteTextSearch noteSearch;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('note_text_search_test');
    index = Directory('${dir.path}/index');
    await FileManager.init(
      documentsDirectory: '${dir.path}/notes',
      shouldWatchRootDirectory: false,
    );
    pdfTexts = _FakePdfTexts();
    noteSearch = NoteTextSearch(
      directory: () async => index.path,
      pdfTexts: pdfTexts,
      batchSize: 2,
    );
  });
  tearDown(() => dir.delete(recursive: true));

  File write(String path, List<Map<String, dynamic>> pages, {int minute = 0}) =>
      FileManager.getFile('$path.sbn2')
        ..createSync(recursive: true)
        ..writeAsBytesSync(BsonCodec.serialize({'v': 19, 'z': pages}).byteList)
        ..setLastModifiedSync(DateTime(2026, 1, 1, 0, minute));

  Future<List<NoteSearchProgress>> searchAll(
    String query, {
    bool Function()? isCancelled,
  }) async {
    final events = <NoteSearchProgress>[];
    await noteSearch.search(
      query,
      notes: await NoteIndex.scan(),
      isCancelled: isCancelled ?? () => false,
      onProgress: events.add,
    );
    return events;
  }

  Future<List<NoteTextResult>> search(String query) async =>
      (await searchAll(query)).lastOrNull?.results ?? const [];

  List<String> pathsOf(List<NoteTextResult> results) => [
    for (final result in results) result.notePath,
  ];

  String matched(NoteTextMatch match) =>
      match.snippet.substring(match.start, match.end);

  group('Matching', () {
    test('ignores case and the Turkish forms of i', () async {
      write('/a', [_typed('IŞIK ve İSTANBUL'), _typed('ılık dağ')]);
      for (final (query, text, page) in [
        ('ışık', 'IŞIK', 0),
        ('işik', 'IŞIK', 0),
        ('istanbul', 'İSTANBUL', 0),
        ('ISTANBUL', 'İSTANBUL', 0),
        ('ilik', 'ılık', 1),
        ('DAĞ', 'dağ', 1),
      ]) {
        final match = (await search(query)).single.matches.single;
        expect(matched(match), text, reason: query);
        expect(match.pageIndex, page, reason: query);
      }
      expect(await search('dag'), isEmpty);
    });

    test('finds text boxes, and phrases over several lines', () async {
      write('/a', [
        {
          'tb': [
            {'t': 'kuantum\n  mekaniği', 'y': 1.0},
          ],
        },
      ]);
      final match = (await search(' Kuantum  mekaniği ')).single.matches.single;
      expect(matched(match), 'kuantum mekaniği');
    });

    test('cleans the text of PDFs', () {
      expect(cleanNoteText('kuan\u0002\r\ntum'), 'kuantum');
      expect(cleanNoteText('s\u0327eker dag\u0306'), 'şeker dağ');
      expect(cleanNoteText('I\u0307zmir ﬁzik'), 'İzmir fizik');
      expect(cleanNoteText(' a\n\n b\t'), 'a b');
    });

    test('needs at least two characters', () async {
      write('/a', [_typed('aaa')]);
      expect(await searchAll('a '), isEmpty);
      expect(NoteTextSearch.isSearchable('a '), isFalse);
      expect(NoteTextSearch.isSearchable('aa'), isTrue);
    });
  });

  test('snippets are cut at words and mark the match', () {
    final text = '${'önce ' * 40}aranan ${'sonra ' * 60}';
    final match = findInPages('/a', ['', text], 'aranan')!.matches.single;
    expect(match.pageIndex, 1);
    expect(matched(match), 'aranan');
    expect(match.snippet, startsWith('…önce '));
    expect(match.snippet, endsWith('…'));
    expect(match.snippet.length, lessThan(220));

    // at the edges, and next to characters made of two code units
    final emoji = '😀' * 100;
    for (final text in ['aranan', 'x${emoji}aranan$emoji', 'aranan$emoji']) {
      final match = findInPages('/a', [text], 'aranan')!.matches.single;
      expect(matched(match), 'aranan');
      expect(match.snippet.runes.any((r) => r >= 0xD800 && r < 0xE000), false);
    }
  });

  test('gives the pages of PDFs, the newest note first', () async {
    pdfTexts.pages = ['giriş', 'türev', 'integral ve türev'];
    write('/old', [for (var i = 0; i < 3; i++) _pdfPage(i)], minute: 1);
    FileManager.getFile('/old.sbn2.0').writeAsBytesSync([1]);
    write('/new', [_typed('türev')], minute: 2);
    // The second time, the index is used
    await search('türev');
    pdfTexts.pagesRead.clear();

    final results = await search('türev');
    expect(pathsOf(results), ['/new', '/old']);
    expect(results.last.matches.map((m) => m.pageIndex), [1, 2]);
    expect(pdfTexts.pagesRead, isEmpty);
  });

  test('reports results while notes are still being read', () async {
    for (var i = 0; i < 5; i++) write('/$i', [_typed('konu $i')], minute: i);
    final events = await searchAll('konu');
    expect(events.where((e) => !e.isDone && e.results.isNotEmpty), isNotEmpty);
    expect(events.any((e) => e.isReading), isTrue);
    expect(events.last.isDone, isTrue);
    expect(events.last.results, hasLength(5));
    expect(events.last.checked, 5);

    final indexed = await searchAll('konu');
    expect(indexed.any((e) => e.isReading), isFalse);
    expect(indexed.map((e) => e.results.length), [2, 4, 5, 5]);
  });

  test('only reads notes again after they changed', () async {
    write('/a', [_typed('eski')], minute: 1);
    expect(await search('eski'), hasLength(1));
    final entry = index.listSync().single as File;
    final written = entry.lastModifiedSync();

    await search('eski');
    expect(entry.lastModifiedSync(), written);

    // same size, other time
    write('/a', [_typed('yeni')], minute: 2);
    expect(await search('eski'), isEmpty);
    expect(await search('yeni'), hasLength(1));
  });

  test('reads a PDF that arrives after its note', () async {
    pdfTexts.pages = ['geç gelen'];
    write('/a', [_pdfPage(0)]);
    expect(await search('gelen'), isEmpty);
    FileManager.getFile('/a.sbn2.0').writeAsBytesSync([1]);
    expect(await search('gelen'), hasLength(1));
  });

  test('forgets deleted, moved and trashed notes', () async {
    for (final path in ['/deleted', '/moved', '/trashed']) {
      write(path, [_typed('metin')]);
    }
    expect(await search('metin'), hasLength(3));
    expect(index.listSync(), hasLength(3));

    await FileManager.deleteFile('/deleted.sbn2');
    await FileManager.moveFile('/moved.sbn2', '/folder/moved.sbn2');
    await TrashManager.trashNotes(['/trashed']);
    expect(pathsOf(await search('metin')), ['/folder/moved']);
    expect(index.listSync(), hasLength(1));
  });

  test('skips notes it cannot read, and never changes notes', () async {
    final broken = FileManager.getFile('/broken.sbn2')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    final old = FileManager.getFile('/old.sbn')..writeAsStringSync('{}');
    final good = write('/good', [_typed('metin')]);
    final bytes = good.readAsBytesSync();

    expect(pathsOf(await search('metin')), ['/good']);
    expect(broken.readAsBytesSync(), [1, 2, 3]);
    expect(old.readAsStringSync(), '{}');
    expect(good.readAsBytesSync(), bytes);
    expect(good.lastModifiedSync(), DateTime(2026));
    // the broken note isn't parsed on every search
    expect((await searchAll('metin')).any((e) => e.isReading), isFalse);
  });

  test('stops at a number of notes', () async {
    for (var i = 0; i <= NoteTextSearch.maxNotes; i++) {
      write('/$i', [_typed('metin')]);
    }
    for (var i = 0; i < 2; i++) {
      final last = (await searchAll('metin')).last;
      expect(last.results, hasLength(NoteTextSearch.maxNotes));
      expect(last.isLimited, isTrue);
      expect(last.isDone, isTrue);
    }
  });

  test('a cancelled search stops, and the next one continues it', () async {
    pdfTexts.pages = [for (var i = 0; i < 10; i++) 'sayfa $i'];
    write('/a', [for (var i = 0; i < 10; i++) _pdfPage(i)]);
    FileManager.getFile('/a.sbn2.0').writeAsBytesSync([1]);

    var cancelled = false;
    final first = searchAll('sayfa 1', isCancelled: () => cancelled);
    // Started while the first one is running, so it has to wait
    pdfTexts.onRead = (page) => cancelled |= page == 4;
    final second = searchAll('sayfa 9');

    expect((await first).any((e) => e.isDone), isFalse);
    final results = (await second).last.results;
    expect(results.single.matches.single.pageIndex, 9);
    expect(pdfTexts.pagesRead, [for (var i = 0; i < 10; i++) i]);
  });
}
