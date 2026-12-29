import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bson/bson.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:pdf/pdf.dart' show PdfColors, PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/components/canvas/canvas_image.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_compression.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_http_server.dart';
import 'package:saber/data/mcp/mcp_note_creator.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/mcp/mcp_page_image.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';
import 'package:saber/data/mcp/mcp_tools.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

const _root = '/mcp_view_tests';
const _allowed = '$_root/allowed';

/// A page that is exactly as large as its picture.
const _width = 1120.0;
const _height = 1568.0;

class _CountingNotifier extends ChangeNotifier {
  var listeners = 0;

  @override
  void addListener(VoidCallback listener) {
    listeners++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listeners--;
    super.removeListener(listener);
  }
}

class _HangingRenderer extends McpPageRenderer {
  new({required this.onRender});

  final Future<McpPageImage> Function() onRender;

  @override
  Future<McpPageImage> render(String notePath, int pageNumber) => onRender();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  late Directory tempDir;
  var access = const McpAccess(folders: [_allowed]);
  var canView = true;
  McpPageRenderer renderer = McpPageRenderer();

  File file(String path) => File('${FileManager.documentsDirectory}$path');

  setUpAll(() async {
    await FileManager.init(shouldWatchRootDirectory: false);
    tempDir = await Directory.systemTemp.createTemp('mcp_view_test');
    EditorImage.shouldLoadOutImmediately = true;
  });
  tearDownAll(() => tempDir.delete(recursive: true));

  setUp(() {
    final root = Directory(file(_root).path);
    if (root.existsSync()) root.deleteSync(recursive: true);
    access = const McpAccess(folders: [_allowed]);
    canView = true;
    renderer = McpPageRenderer();
  });

  McpEndpoint endpoint([int port = 8766]) => McpEndpoint(
    port: port,
    tokenProvider: () => 'token',
    tools: buildMcpTools(
      McpToolContext(
        access: () => access,
        listNotes: NoteIndex.scan,
        listFolders: () async => [_allowed],
        text: McpNoteText(cacheDirectory: '${tempDir.path}/cache'),
        proposals: McpProposalStore(File('${tempDir.path}/proposals.json')),
        canCreateNotes: () => false,
        creator: McpNoteCreator(),
        canViewPages: () => canView,
        pageRenderer: renderer,
      ),
    ),
  );

  String requestBody(String method, [Map<String, Object?>? params]) =>
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': method,
        'params': ?params,
      });

  Future<Map> request(String method, [Map<String, Object?>? params]) async {
    final response = await endpoint().handle(
      McpRequest(
        method: 'POST',
        path: '/mcp',
        headers: const {
          'host': '127.0.0.1:8766',
          'content-type': 'application/json',
          'authorization': 'Bearer token',
        },
        body: requestBody(method, params),
      ),
    );
    return (jsonDecode(response.body!) as Map)['result'] as Map;
  }

  /// The picture and its text.
  Future<(im.Image, String)> view(String path, int page) async {
    final result = await request('tools/call', {
      'name': 'view_page',
      'arguments': {'path': path, 'page': page},
    });
    expect(result['isError'], isFalse, reason: '${result['content']}');
    final [image as Map, text as Map] = result['content'] as List;
    expect(image['type'], 'image');
    final bytes = base64Decode(image['data'] as String);
    expect(bytes.length, lessThanOrEqualTo(McpLimits.maxImageBytes));
    final decoded = switch (image['mimeType']) {
      'image/png' => im.decodePng(bytes),
      'image/jpeg' => im.decodeJpg(bytes),
      final other => fail('Unexpected type $other'),
    };
    return (decoded!, text['text'] as String);
  }

  Future<String> errorOf(Object? path, Object? page) async {
    final result = await request('tools/call', {
      'name': 'view_page',
      'arguments': {'path': ?path, 'page': ?page},
    });
    expect(result['isError'], isTrue);
    final content = (result['content'] as List).single as Map;
    expect(content['type'], 'text');
    return content['text'] as String;
  }

  void writeNote(
    String path,
    List<Map<String, dynamic>> pages, {
    List<List<int>> assets = const [],
  }) {
    final note = file('$path.sbn2');
    note.parent.createSync(recursive: true);
    note.writeAsBytesSync(
      BsonCodec.serialize({'v': 19, 'l': 40, 'lt': 3, 'z': pages}).byteList,
    );
    for (final (i, bytes) in assets.indexed) {
      file('$path.sbn2.$i').writeAsBytesSync(bytes);
    }
  }

  void copyDemo(String name) {
    final target = file('$_allowed/$name.sbn2');
    target.parent.createSync(recursive: true);
    for (final suffix in ['', '.0']) {
      final source = File('test/demo_notes/$name.sbn2$suffix');
      if (source.existsSync()) source.copySync('${target.path}$suffix');
    }
  }

  Map<String, dynamic> rectangle(double top, int color) => {
    'shape': 'rect',
    'i': 0,
    'ty': 'ShapePen',
    'c': color,
    's': 20.0,
    'rl': 100.0,
    'rt': top,
    'rw': 400.0,
    'rh': 200.0,
  };

  Map<String, dynamic> page([Map<String, dynamic> content = const {}]) => {
    'w': _width,
    'h': _height,
    ...content,
  };

  List<int> rgb(im.Image image, int x, int y) {
    final pixel = image.getPixel(x, y);
    return [pixel.r.toInt(), pixel.g.toInt(), pixel.b.toInt()];
  }

  Matcher near(List<int> color) => predicate<List<int>>(
    (actual) =>
        [for (var i = 0; i < 3; i++) (actual[i] - color[i]).abs()]
            .every((difference) => difference <= 12),
    'is close to $color',
  );

  /// A picture that doesn't compress well, like a photo.
  Uint8List noisePng(int width, int height) {
    final random = Random(1);
    final image = im.Image(width: width, height: height);
    for (final pixel in image) {
      pixel.setRgb(random.nextInt(256), random.nextInt(256), 0);
    }
    return im.encodePng(image, level: 1);
  }

  test('is off by default', () {
    expect(stows.mcpViewPages.value, isFalse);
  });

  test('refuses and explains while it is off, and works right after', () async {
    writeNote('$_allowed/a', [page()]);
    canView = false;
    final tools = (await request('tools/list'))['tools'] as List;
    expect(tools.map((tool) => (tool as Map)['name']), contains('view_page'));
    expect(await errorOf('$_allowed/a', 1), contains('settings'));
    // Doesn't tell whether there is such a note
    expect(await errorOf('$_allowed/b', 1), await errorOf('$_allowed/a', 1));

    canView = true;
    await view('$_allowed/a', 1);
  });

  test('follows the same rules as read_note', () async {
    writeNote('$_allowed/a', [page()]);
    writeNote('$_root/hidden/a', [page()]);
    writeNote('${TrashManager.rootPath}/view', [page()]);
    addTearDown(() => file('${TrashManager.rootPath}/view.sbn2').deleteSync());

    for (final path in [
      '$_root/hidden/a',
      '$_allowed/missing',
      '$_allowed/../hidden/a',
      '${TrashManager.rootPath}/view',
    ]) {
      expect(await errorOf(path, 1), 'Note not found.', reason: path);
    }
    access = const McpAccess(allowAll: true);
    expect(
      await errorOf('${TrashManager.rootPath}/view', 1),
      'Note not found.',
    );
    await view('$_root/hidden/a', 1);
  });

  test('checks the settings again after drawing', () async {
    writeNote('$_allowed/a', [page()]);
    final McpPageImage image = (
      bytes: Uint8List(1),
      mimeType: 'image/png',
      pageCount: 1,
      hasTape: false,
      incomplete: false,
    );
    renderer = _HangingRenderer(
      onRender: () async {
        canView = false;
        return image;
      },
    );
    expect(await errorOf('$_allowed/a', 1), contains('settings'));

    canView = true;
    renderer = _HangingRenderer(
      onRender: () async {
        access = const McpAccess();
        return image;
      },
    );
    expect(await errorOf('$_allowed/a', 1), 'Note not found.');
  });

  test('refuses wrong page numbers', () async {
    writeNote('$_allowed/a', [page(), page()]);
    expect(await errorOf('$_allowed/a', 3), contains('The last page is 2'));
    for (final number in [0, -1, 1.5, '1', null]) {
      expect(await errorOf('$_allowed/a', number), contains('"page"'));
    }
    expect(await errorOf(null, 1), contains('"path"'));
  });

  test('a note that can\'t be decoded gives an error', () async {
    final note = file('$_allowed/broken.sbn2');
    note.parent.createSync(recursive: true);
    note.writeAsBytesSync([1, 2, 3]);
    expect(await errorOf('$_allowed/broken', 1), contains('could not be read'));
  });

  test('draws the page that was asked for', () async {
    writeNote('$_allowed/a', [
      page({
        's': [rectangle(100, 0xFFFF0000)],
      }),
      page({
        's': [rectangle(600, 0xFF0000FF)],
      }),
      page(),
    ]);
    final (first, firstText) = await view('$_allowed/a', 1);
    expect(firstText, contains('Page 1 of 3'));
    expect(rgb(first, 300, 100), near([255, 0, 0]));
    expect(rgb(first, 300, 600), near([252, 252, 252]));

    final (second, secondText) = await view('$_allowed/a.sbn2', 2);
    expect(secondText, contains('Page 2 of 3'));
    expect(rgb(second, 300, 600), near([0, 0, 255]));
    expect(rgb(second, 300, 100), near([252, 252, 252]));
  });

  test('a real note is dark ink on white paper', () async {
    copyDemo('Metric Spaces Week 1');
    final before = file('$_allowed/Metric Spaces Week 1.sbn2').statSync();
    final (image, text) = await view('$_allowed/Metric Spaces Week 1', 1);
    printOnFailure(text);
    expect(max(image.width, image.height), McpPageRenderer.longSide);

    var light = 0, dark = 0;
    for (final pixel in image) {
      if (pixel.luminanceNormalized > 0.9) light++;
      if (pixel.luminanceNormalized < 0.4) dark++;
    }
    final total = image.width * image.height;
    expect(light / total, greaterThan(0.7));
    expect(dark / total, inInclusiveRange(0.002, 0.3));

    final after = file('$_allowed/Metric Spaces Week 1.sbn2').statSync();
    expect(after.modified, before.modified);
    expect(after.size, before.size);
  });

  test('a compressed note looks the same', () async {
    final bytes = File('test/demo_notes/Topology week 1.sbn2')
        .readAsBytesSync();
    final note = file('$_allowed/Compressed.sbn2')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    final (plain, _) = await view('$_allowed/Compressed', 1);
    note.writeAsBytesSync(NoteCompression.encode(bytes));
    expect(note.lengthSync(), lessThan(bytes.length));
    final (compressed, _) = await view('$_allowed/Compressed', 1);
    expect(compressed.toUint8List(), plain.toUint8List());
  });

  test('notes in older formats are drawn too', () async {
    file(_allowed).parent.createSync(recursive: true);
    Directory(file(_allowed).path).createSync();
    for (final name in ['v11_image_svg.sbn', 'v17_squiggles.sbn2']) {
      File('test/sbn_examples/$name').copySync(file('$_allowed/$name').path);
      final (image, text) = await view('$_allowed/$name', 1);
      expect(text, isNot(contains('missing')), reason: name);
      expect(
        image.any((pixel) => pixel.luminanceNormalized < 0.7),
        isTrue,
        reason: '$name is empty',
      );
    }
    expect(
      await errorOf('$_allowed/v11_image_svg', 99),
      contains('The last page is'),
    );
  });

  test('tape covers what is below it, and Claude is told', () async {
    writeNote('$_allowed/a', [
      page({
        's': [rectangle(100, 0xFF000000), rectangle(600, 0xFF000000)],
        'tp': [
          {
            'x1': 50.0,
            'y1': 100.0,
            'x2': 600.0,
            'y2': 100.0,
            'w': 100.0,
            'c': 0xFF00FF00,
          },
        ],
      }),
      page(),
    ]);
    final (image, text) = await view('$_allowed/a', 1);
    expect(rgb(image, 300, 100), near([0, 255, 0]));
    expect(rgb(image, 300, 600), near([0, 0, 0]));
    expect(text, contains('tape'));
    final (_, withoutTape) = await view('$_allowed/a', 2);
    expect(withoutTape, isNot(contains('tape')));
  });

  test('large images are drawn, sent as JPEG and freed', () async {
    final listener = _CountingNotifier();
    final previous = CanvasImage.activeListener;
    CanvasImage.activeListener = listener;
    addTearDown(() => CanvasImage.activeListener = previous);
    final cache = PaintingBinding.instance.imageCache..clear();

    writeNote(
      '$_allowed/photo',
      [
        page({
          'i': [
            {
              'id': 0,
              'e': '.png',
              'i': 0,
              'a': 0,
              'x': 0.0,
              'y': 0.0,
              'w': _width,
              'h': 1200.0,
              'sw': _width,
              'sh': 1200.0,
              'nw': _width,
              'nh': 1200.0,
            },
          ],
        }),
      ],
      assets: [noisePng(_width.toInt(), 1200)],
    );
    final result = await request('tools/call', {
      'name': 'view_page',
      'arguments': {'path': '$_allowed/photo', 'page': 1},
    });
    final content = (result['content'] as List).first as Map;
    expect(content['mimeType'], 'image/jpeg');

    final (image, text) = await view('$_allowed/photo', 1);
    expect(rgb(image, 500, 1500), near([252, 252, 252]));
    expect(rgb(image, 500, 600)[2], lessThan(130));
    expect(text, isNot(contains('missing')));

    expect(listener.listeners, 0, reason: 'the widgets are unmounted');
    expect(cache.currentSize, 0);
    expect(cache.liveImageCount, 0);
  });

  test('a missing image is left out and mentioned', () async {
    writeNote('$_allowed/a', [
      page({
        's': [rectangle(100, 0xFF000000)],
        'i': [
          {
            'id': 0,
            'e': '.png',
            'i': 0,
            'a': 0,
            'x': 0.0,
            'y': 800.0,
            'w': 100.0,
            'h': 100.0,
            'sw': 100.0,
            'sh': 100.0,
          },
        ],
      }),
    ]);
    final (image, text) = await view('$_allowed/a', 1);
    expect(text, contains('missing'));
    expect(rgb(image, 300, 100), near([0, 0, 0]));
  });

  test('pages asked for together are drawn one after another', () async {
    writeNote('$_allowed/a', [
      for (var i = 0; i < 3; i++)
        page({
          's': [rectangle(100.0 + 300 * i, 0xFF000000)],
        }),
    ]);
    final results = await Future.wait([
      for (var i = 1; i <= 3; i++) view('$_allowed/a', i),
    ]);
    for (final (i, (image, _)) in results.indexed) {
      expect(rgb(image, 300, 100 + 300 * i), near([0, 0, 0]));
    }
  });

  test('gives up with a message when drawing takes too long', () async {
    writeNote('$_allowed/a', [page()]);
    renderer = McpPageRenderer(timeout: const Duration(milliseconds: 1));
    expect(await errorOf('$_allowed/a', 1), contains('background'));
    // It isn't blocked afterwards
    await Future<void>.delayed(const Duration(seconds: 1));
    renderer = McpPageRenderer();
    await view('$_allowed/a', 1);
  });

  test('read_note points to view_page only if it is allowed', () async {
    writeNote('$_allowed/a', [
      page({
        's': [rectangle(100, 0xFF000000)],
      }),
      page({
        'q': [
          {'insert': '${'Enough text. ' * 20}\n'},
        ],
      }),
    ]);
    Future<Map> read() async {
      final result = await request('tools/call', {
        'name': 'read_note',
        'arguments': {'path': '$_allowed/a'},
      });
      final text = ((result['content'] as List).single as Map)['text'];
      return jsonDecode(text as String) as Map;
    }

    expect((await read())['viewPageHint'], contains('page 1.'));
    canView = false;
    expect((await read()).containsKey('viewPageHint'), isFalse);
  });

  test('an image arrives intact over HTTP', () async {
    final previous = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = previous);
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();

    // As large as is allowed
    final bytes = Uint8List.fromList([
      for (var i = 0; i < McpLimits.maxImageBytes; i++) i % 251,
    ]);
    writeNote('$_allowed/a', [page()]);
    renderer = _HangingRenderer(
      onRender: () async => (
        bytes: bytes,
        mimeType: 'image/jpeg',
        pageCount: 1,
        hasTape: false,
        incomplete: false,
      ),
    );
    final server = McpHttpServer();
    await server.start(port, endpoint(port));
    addTearDown(server.close);
    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    final httpRequest = await client.post('127.0.0.1', port, '/mcp');
    httpRequest.headers
      ..contentType = ContentType.json
      ..set('authorization', 'Bearer token');
    httpRequest.write(
      requestBody('tools/call', {
        'name': 'view_page',
        'arguments': {'path': '$_allowed/a', 'page': 1},
      }),
    );
    final response = await httpRequest.close();
    expect(response.statusCode, 200);
    final body = jsonDecode(await response.transform(utf8.decoder).join());
    final result = (body as Map)['result'] as Map;
    expect(result['isError'], isFalse);
    final [image as Map, text as Map] = result['content'] as List;
    expect(image.keys, unorderedEquals(['type', 'data', 'mimeType']));
    expect(base64Decode(image['data'] as String), bytes);
    expect(text['type'], 'text');
  });

  test('an image that is too large is refused', () async {
    writeNote('$_allowed/a', [page()]);
    renderer = _HangingRenderer(
      onRender: () async => (
        bytes: Uint8List(McpLimits.maxImageBytes + 1),
        mimeType: 'image/jpeg',
        pageCount: 1,
        hasTape: false,
        incomplete: false,
      ),
    );
    expect(await errorOf('$_allowed/a', 1), contains('too large'));
  });

  test('even noise is made small enough', () async {
    final random = Random(1);
    final pixels = Uint8List.fromList([
      for (var i = 0; i < 1120 * 1568; i++) ...[
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
        255,
      ],
    ]);
    final decoded = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      1120,
      1568,
      ui.PixelFormat.rgba8888,
      decoded.complete,
    );
    try {
      final (bytes, _) = await McpPageRenderer.encode(await decoded.future);
      expect(bytes.length, lessThanOrEqualTo(McpLimits.maxImageBytes));
    } on McpToolError catch (e) {
      expect(e.message, contains('too large'));
    }
  });

  // Needs pdfium, so this only passes where it can be built, like in CI
  test('PDF pages are drawn below the ink', () async {
    pdfrxFlutterInitialize();
    final pdf = pw.Document();
    for (final color in [PdfColors.red, PdfColors.blue]) {
      pdf.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(_width / 2, _height / 2),
          build: (_) => pw.Container(color: color),
        ),
      );
    }
    writeNote(
      '$_allowed/pdf',
      [
        for (var i = 0; i < 2; i++)
          page({
            'b': {
              'id': i,
              'e': '.pdf',
              'a': 0,
              'pdfi': i,
              'nw': _width / 2,
              'nh': _height / 2,
            },
            's': [rectangle(600, 0xFF000000)],
          }),
      ],
      assets: [await pdf.save()],
    );
    final (image, text) = await view('$_allowed/pdf', 2);
    expect(text, isNot(contains('missing')));
    expect(rgb(image, 300, 300)[2], greaterThan(200));
    expect(rgb(image, 300, 300)[0], lessThan(80));
    expect(rgb(image, 300, 600), near([0, 0, 0]));
  });
}
