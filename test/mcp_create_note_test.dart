import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/editor/editor_core_info.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_created_notes.dart';
import 'package:saber/data/mcp/mcp_note_creator.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/mcp/mcp_page_image.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_security.dart';
import 'package:saber/data/mcp/mcp_tools.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

const _root = '/mcp_create_tests';
const _allowed = '$_root/allowed';
const _other = '$_root/other';
const _hidden = '$_root/hidden';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  late Directory tempDir;
  late McpNoteCreator creator;
  late List<String> created;
  var access = const McpAccess(folders: [_allowed, _other]);
  var canCreate = true;

  File file(String path) => File('${FileManager.documentsDirectory}$path');

  setUpAll(() async {
    await FileManager.init();
    tempDir = await Directory.systemTemp.createTemp('mcp_create_test');
  });
  tearDownAll(() => tempDir.delete(recursive: true));

  setUp(() {
    final root = Directory('${FileManager.documentsDirectory}$_root');
    if (root.existsSync()) root.deleteSync(recursive: true);
    access = const McpAccess(folders: [_allowed, _other]);
    canCreate = true;
    created = [];
    creator = McpNoteCreator(onCreated: created.add);
  });

  McpEndpoint endpoint() => McpEndpoint(
    port: 8766,
    tokenProvider: () => 'token',
    tools: buildMcpTools(
      McpToolContext(
        access: () => access,
        listNotes: NoteIndex.scan,
        listFolders: () async => [_allowed, _other, _hidden],
        text: McpNoteText(cacheDirectory: '${tempDir.path}/cache'),
        proposals: McpProposalStore(File('${tempDir.path}/proposals.json')),
        canCreateNotes: () => canCreate,
        creator: creator,
        canViewPages: () => false,
        pageRenderer: McpPageRenderer(),
      ),
    ),
  );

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
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': method,
          'params': ?params,
        }),
      ),
    );
    return jsonDecode(response.body!) as Map;
  }

  /// The JSON result of a tool, or the message if it was refused.
  Future<Object> call(String name, Map<String, Object?> args) async {
    final reply = await request('tools/call', {
      'name': name,
      'arguments': args,
    });
    if (reply['error'] case final Map error) return error['message'] as String;
    final result = reply['result'] as Map;
    final text = ((result['content'] as List).single as Map)['text'] as String;
    return result['isError'] == true ? text : jsonDecode(text) as Map;
  }

  Future<Map> create(Map<String, Object?> args) async {
    final result = await call('create_note', {
      'title': 'Özet',
      'content': 'Metin',
      ...args,
    });
    expect(result, isA<Map>(), reason: '$result');
    return result as Map;
  }

  Future<String> refused(Map<String, Object?> args) async {
    final before = await NoteIndex.scan();
    final result = await call('create_note', {
      'title': 'Refused',
      'content': 'Metin',
      ...args,
    });
    expect(result, isA<String>(), reason: 'Should be refused: $args');
    expect((await NoteIndex.scan()).keys, unorderedEquals(before.keys));
    return result as String;
  }

  test('a note can be read back and opened', () async {
    final result = await create({
      'title': '  Işık ve   gölge ',
      'folder': _allowed,
      'content':
          '# Işık\n**Kalın** ve *eğik* ğüşıöç İ\n- bir\n  - iki\n- [x] üç\n'
          '1. soru\n---\nİkinci sayfa',
    });
    expect(result, {
      'path': '$_allowed/Işık ve gölge',
      'name': 'Işık ve gölge',
      'folder': _allowed,
      'pageCount': 2,
    });
    expect(created, ['$_allowed/Işık ve gölge']);

    final read =
        await call('read_note', {'path': '$_allowed/Işık ve gölge'}) as Map;
    expect(read['pageCount'], 2);
    expect(
      [for (final page in read['pages'] as List) (page as Map)['text']],
      ['Işık\nKalın ve eğik ğüşıöç İ\nbir\niki\nüç\n1. soru', 'İkinci sayfa'],
    );

    final coreInfo = await EditorCoreInfo.loadFromFilePath(
      '$_allowed/Işık ve gölge',
    );
    addTearDown(coreInfo.dispose);
    expect(coreInfo.readOnly, isFalse);
    expect(coreInfo.lineHeight, stows.lastLineHeight.value);
    expect(coreInfo.backgroundPattern, stows.lastBackgroundPattern.value);
    // with the empty page that the editor adds at the end
    expect(coreInfo.pages, hasLength(3));
    expect(coreInfo.pages.last.isEmpty, isTrue);
    expect(coreInfo.pages[0].quill.controller.document.toDelta().toJson(), [
      {'insert': 'Işık'},
      {
        'insert': '\n',
        'attributes': {'header': 1},
      },
      {
        'insert': 'Kalın',
        'attributes': {'bold': true},
      },
      {'insert': ' ve '},
      {
        'insert': 'eğik',
        'attributes': {'italic': true},
      },
      {'insert': ' ğüşıöç İ\nbir'},
      {
        'insert': '\n',
        'attributes': {'list': 'bullet'},
      },
      {'insert': 'iki'},
      {
        'insert': '\n',
        'attributes': {'list': 'bullet', 'indent': 1},
      },
      {'insert': 'üç'},
      {
        'insert': '\n',
        'attributes': {'list': 'checked'},
      },
      {'insert': '1. soru\n'},
    ]);
  });

  test('a name clash keeps the old note as it was', () async {
    await create({'folder': _allowed, 'content': 'eski'});
    final old = file('$_allowed/Özet.sbn2');
    final bytes = old.readAsBytesSync();
    final modified = old.statSync().modified;
    final legacy = file('$_allowed/Eski.sbn')..writeAsStringSync('[]');

    expect(
      (await create({'folder': _allowed, 'content': 'yeni'}))['path'],
      '$_allowed/Özet (2)',
    );
    expect(old.readAsBytesSync(), bytes);
    expect(old.statSync().modified, modified);

    expect(
      (await create({'folder': _allowed, 'title': 'Eski'}))['path'],
      '$_allowed/Eski (2)',
    );
    expect(legacy.readAsStringSync(), '[]');

    // a new note in a tab, which hasn't been saved yet
    OpenNotes.instance.open('$_allowed/Sekme');
    addTearDown(() => OpenNotes.instance.close('$_allowed/Sekme'));
    expect(
      (await create({'folder': _allowed, 'title': 'Sekme'}))['path'],
      '$_allowed/Sekme (2)',
    );
  });

  test('parallel calls make separate notes', () async {
    final results = await Future.wait([
      for (var i = 0; i < 4; i++) create({'folder': _allowed}),
    ]);
    expect({for (final result in results) result['path']}, hasLength(4));
  });

  test('the folder defaults to that of the source, then the first', () async {
    expect((await create({}))['folder'], _allowed);

    await create({'folder': '$_other/Sub', 'title': 'Kaynak not'});
    final result = await create({'source_note': '$_other/Sub/Kaynak not'});
    expect(result['folder'], '$_other/Sub');
    final read = await call('read_note', {'path': result['path']}) as Map;
    expect(
      ((read['pages'] as List).single as Map)['text'],
      endsWith('\n\nSource: $_other/Sub/Kaynak not'),
    );

    access = const McpAccess(allowAll: true);
    final atRoot = await create({'title': 'mcp create root'});
    addTearDown(() => file('/mcp create root.sbn2').deleteSync());
    expect(atRoot['path'], '/mcp create root');
  });

  test('folders that are not allowed are refused', () async {
    for (final folder in [
      _hidden,
      _root,
      '/',
      '$_allowed/../hidden',
      '$_allowed/./x',
      r'..\hidden',
      '${_allowed}2',
      TrashManager.rootPath,
      '$_allowed/.gizli',
      '$_allowed/a:b',
      '$_allowed/CON',
      '$_allowed/${'x' * 300}',
    ]) {
      await refused({'folder': folder});
    }
    access = const McpAccess(allowAll: true);
    for (final folder in [
      TrashManager.rootPath,
      TrashManager.rootPath.toUpperCase(),
      '${TrashManager.rootPath}/x',
      '/.config',
    ]) {
      await refused({'folder': folder});
    }
    access = const McpAccess();
    expect(await refused({}), contains('not allowed any folder'));
    expect(created, isEmpty);
  });

  test('bad titles, sources and content are refused', () async {
    for (final title in [
      '',
      '  ',
      'a/b',
      r'a\b',
      '../x',
      '..',
      '.gizli',
      'x.',
      'a:b',
      'CON',
      '.sbn2',
      'a.sbn2.0',
      'x' * 101,
      '😀' * 51,
      TrashManager.directoryName,
    ]) {
      await refused({'title': title});
    }
    for (final source in ['$_hidden/x', '$_allowed/missing', '../x']) {
      expect(await refused({'source_note': source}), 'Source note not found.');
    }
    await refused({'content': ''});
    await refused({'content': ' \n---\n '});
    await refused({'content': 7});
    await refused({'title': null});
    expect(await refused({'content': 'ğ' * (101 * 1024)}), contains('200 KB'));
    expect(await refused({'content': 'a\n---\n' * 61}), contains('60 pages'));
  });

  test('at most 20 notes per hour', () async {
    for (var i = 0; i < McpLimits.maxNotesPerHour; i++) {
      await create({});
    }
    expect(await refused({}), contains('per hour'));
  });

  test('the switch hides and refuses the tool', () async {
    Future<Map?> listed() async {
      final result = (await request('tools/list'))['result'] as Map;
      return (result['tools'] as List)
              .where((tool) => (tool as Map)['name'] == 'create_note')
              .firstOrNull
          as Map?;
    }

    expect((await listed())!['annotations'], {
      'readOnlyHint': false,
      'destructiveHint': false,
      'idempotentHint': false,
      'openWorldHint': false,
    });
    canCreate = false;
    expect(await listed(), isNull);
    expect(await refused({}), 'Unknown tool');
  });

  test('a cover and the message wait until the app is visible', () async {
    final messages = <List<String>>[];
    final notes = McpCreatedNotes()..showMessage = messages.add;
    creator = McpNoteCreator(
      renderCover: notes.renderCover,
      onCreated: notes.add,
    );

    await create({'title': 'Önde'});
    expect(messages, [
      ['$_allowed/Önde'],
    ]);
    expect(file('$_allowed/Önde.sbn2.p').readAsBytesSync().take(4), [
      0x89, 0x50, 0x4E, 0x47, //
    ]);

    messages.clear();
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await create({'title': 'Arkada'});
    await create({'title': 'Silinen'});
    final cover = file('$_allowed/Arkada.sbn2.p');
    expect(cover.existsSync(), isFalse);
    expect(messages, isEmpty);
    file('$_allowed/Silinen.sbn2').deleteSync();
    final note = file('$_allowed/Arkada.sbn2').readAsBytesSync();

    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (var i = 0; i < 100 && !cover.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(cover.existsSync(), isTrue);
    expect(messages, [
      ['$_allowed/Arkada'],
    ]);
    expect(file('$_allowed/Silinen.sbn2.p').existsSync(), isFalse);
    expect(file('$_allowed/Arkada.sbn2').readAsBytesSync(), note);
  });
}
