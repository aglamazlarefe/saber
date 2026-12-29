import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/search/note_text_search.dart';

import 'utils/test_mock_channel_handlers.dart';

/// Needs pdfium, unlike note_text_search_test.dart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();
  pdfrxFlutterInitialize();

  test('finds the text of a real PDF on the right page', () async {
    final dir = await Directory.systemTemp.createTemp('note_search_pdf_test');
    addTearDown(() => dir.delete(recursive: true));
    await FileManager.init(
      documentsDirectory: '${dir.path}/notes',
      shouldWatchRootDirectory: false,
    );
    final pdf = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('First sheet')))
      ..addPage(pw.Page(build: (_) => pw.Text('Second sheet')));
    FileManager.getFile('/slides.sbn2')
      ..createSync(recursive: true)
      ..writeAsBytesSync(
        BsonCodec.serialize({
          'v': 19,
          'z': [
            for (var i = 0; i < 2; i++)
              {
                'b': {'id': i, 'e': '.pdf', 'a': 0, 'pdfi': i},
              },
          ],
        }).byteList,
      );
    FileManager.getFile('/slides.sbn2.0').writeAsBytesSync(await pdf.save());

    NoteSearchProgress? last;
    await NoteTextSearch(directory: () async => '${dir.path}/index').search(
      'second SHEET',
      notes: await NoteIndex.scan(),
      isCancelled: () => false,
      onProgress: (progress) => last = progress,
    );
    expect(last!.results.single.matches.single.pageIndex, 1);
  });
}
