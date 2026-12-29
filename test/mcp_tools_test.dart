import 'dart:io';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/file_manager/note_index.dart';
import 'package:saber/data/file_manager/trash_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_access.dart';
import 'package:saber/data/mcp/mcp_note_creator.dart';
import 'package:saber/data/mcp/mcp_note_text.dart';
import 'package:saber/data/mcp/mcp_page_image.dart';
import 'package:saber/data/mcp/mcp_proposals.dart';
import 'package:saber/data/mcp/mcp_protocol.dart';
import 'package:saber/data/mcp/mcp_tools.dart';

import 'utils/test_mock_channel_handlers.dart';

const _root = '/mcp_tests';
const _allowed = '$_root/allowed';
const _allowedAccess = McpAccess(folders: [_allowed]);

Map<String, dynamic> _typedPage(String text) => {
  'q': [
    {'insert': '$text\n'},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late Directory tempDir;
  late McpProposalStore store;
  var storeCount = 0;

  String abs(String path) => '${FileManager.documentsDirectory}$path';

  void clearDirectory(String path) {
    final directory = Directory(abs(path));
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  }

  setUpAll(() async {
    pdfrxFlutterInitialize();
    await FileManager.init();
    tempDir = await Directory.systemTemp.createTemp('mcp_tools_test');
  });

  tearDownAll(() async {
    clearDirectory(_root);
    clearDirectory(TrashManager.rootPath);
    await tempDir.delete(recursive: true);
  });

  setUp(() {
    clearDirectory(_root);
    clearDirectory(TrashManager.rootPath);
    store = McpProposalStore(
      File('${tempDir.path}/proposals_${storeCount++}.json'),
    );
  });

  McpToolContext context(McpAccess access) => McpToolContext(
    access: () => access,
    listNotes: NoteIndex.scan,
    listFolders: () async => [_allowed, '$_root/hidden', '$_allowed/Sub'],
    text: McpNoteText(cacheDirectory: '${tempDir.path}/cache'),
    proposals: store,
    canCreateNotes: () => false,
    creator: McpNoteCreator(),
    canViewPages: () => false,
    pageRenderer: McpPageRenderer(),
  );

  Future<Map<String, Object?>> call(
    String name,
    Map<String, Object?> args, {
    McpAccess access = _allowedAccess,
  }) async {
    final tool = buildMcpTools(context(access))
        .firstWhere((t) => t.name == name);
    return await tool.handler(args) as Map<String, Object?>;
  }

  Future<void> writeNote(String path, List<Map<String, dynamic>> pages) async {
    final file = File(abs('$path.sbn2'));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(BsonCodec.serialize({'v': 19, 'z': pages}).byteList);
  }

  List<String> pathsOf(Object? list) => [
    for (final note in list as List) (note as Map)['path'] as String,
  ];

  group('listing', () {
    test('pages through allowed notes and hides the rest', () async {
      await writeNote('$_allowed/a', [_typedPage('A')]);
      await writeNote('$_allowed/b', [_typedPage('B')]);
      await writeNote('$_allowed/sub/c', [_typedPage('C')]);
      await writeNote('$_root/hidden/d', [_typedPage('D')]);

      final first = await call('list_notes', {'limit': 2});
      expect(pathsOf(first['notes']), ['$_allowed/a', '$_allowed/b']);
      expect(first['nextCursor'], '$_allowed/b');

      final second = await call('list_notes', {'cursor': first['nextCursor']});
      expect(pathsOf(second['notes']), ['$_allowed/sub/c']);
      expect(second.containsKey('nextCursor'), isFalse);

      final hidden = await call('list_notes', {'folder': '$_root/hidden'});
      expect(hidden['notes'], isEmpty);
      final escaping = await call('list_notes', {
        'folder': '$_allowed/../hidden',
      });
      expect(escaping['notes'], isEmpty);
    });

    test('the trash is never listed or read', () async {
      await writeNote('${TrashManager.rootPath}/old', [_typedPage('Old')]);
      const allowAll = McpAccess(allowAll: true);

      final listed = await call('list_notes', {}, access: allowAll);
      expect(
        pathsOf(listed['notes'])
            .where((path) => path.startsWith(TrashManager.rootPath)),
        isEmpty,
      );

      await expectLater(
        call('read_note', {
          'path': '${TrashManager.rootPath}/old',
        }, access: allowAll),
        throwsA(isA<McpToolError>()),
      );
    });

    test('list_folders shows only allowed folders', () async {
      final result = await call('list_folders', {});
      expect(result['folders'], [
        {'path': _allowed, 'name': 'allowed'},
        {'path': '$_allowed/Sub', 'name': 'Sub'},
      ]);
    });
  });

  group('reading', () {
    test(
      'read_note gives text from typed text, text boxes and handwriting',
      () async {
        await writeNote('$_allowed/notes', [
          _typedPage('Typed line'),
          {
            'tb': [
              {
                'id': 0,
                'x': 0.0,
                'y': 0.0,
                'w': 100.0,
                't': 'Box text',
                's': 12.0,
                'c': 0xff000000,
              },
            ],
          },
          {
            's': [
              {'p': 1},
            ],
          },
        ]);

        final result = await call('read_note', {'path': '$_allowed/notes'});
        expect(result['pageCount'], 3);
        final pages = result['pages'] as List;
        expect((pages[0] as Map)['kind'], 'text');
        expect((pages[0] as Map)['text'], contains('Typed line'));
        expect((pages[1] as Map)['text'], 'Box text');
        expect((pages[2] as Map)['kind'], 'handwriting_only');
        expect(result['pagesWithOnlyHandwriting'], 1);
        expect(result['pagesWithoutText'], 0);
      },
    );

    test('text of an imported PDF is read from the page background', () async {
      final pdf = pw.Document()
        ..addPage(pw.Page(build: (_) => pw.Text('First sheet')))
        ..addPage(pw.Page(build: (_) => pw.Text('Second sheet')));
      Map<String, dynamic> pdfPage(int index) => {
        'b': {'id': index, 'e': '.pdf', 'a': 0, 'pdfi': index},
        's': [
          {'p': 1},
        ],
      };
      await writeNote('$_allowed/slides', [pdfPage(0), pdfPage(1)]);
      File(abs('$_allowed/slides.sbn2.0')).writeAsBytesSync(await pdf.save());

      final result = await call('read_note', {'path': '$_allowed/slides'});
      final pages = result['pages'] as List;
      expect((pages[0] as Map)['text'], contains('First sheet'));
      expect((pages[1] as Map)['text'], contains('Second sheet'));
      expect(result['pagesWithOnlyHandwriting'], 0);
    });

    test('a page range is honoured and bad ranges are refused', () async {
      await writeNote('$_allowed/notes', [
        _typedPage('One'),
        _typedPage('Two'),
        _typedPage('Three'),
      ]);

      final result = await call('read_note', {
        'path': '$_allowed/notes.sbn2',
        'pages': '2',
      });
      final pages = result['pages'] as List;
      expect(pages, hasLength(1));
      expect((pages.first as Map)['page'], 2);

      await expectLater(
        call('read_note', {'path': '$_allowed/notes', 'pages': 'two'}),
        throwsA(isA<McpToolError>()),
      );
    });

    test('reading and searching leave the note file unchanged', () async {
      await writeNote('$_allowed/keep', [_typedPage('Keep this text')]);
      final file = File(abs('$_allowed/keep.sbn2'));
      final before = file.readAsBytesSync();
      final modified = file.statSync().modified;

      await call('read_note', {'path': '$_allowed/keep'});
      await call('search_notes', {'query': 'keep'});
      await call('list_notes', {});

      expect(file.readAsBytesSync(), before);
      expect(file.statSync().modified, modified);
    });

    test('hidden, missing and escaping paths all look the same', () async {
      await writeNote('$_root/hidden/secret', [_typedPage('Secret')]);

      Future<String> errorFor(String path) async {
        try {
          await call('read_note', {'path': path});
          return 'no error';
        } on McpToolError catch (e) {
          return e.message;
        }
      }

      final hidden = await errorFor('$_root/hidden/secret');
      final missing = await errorFor('$_allowed/not-there');
      final escaping = await errorFor('$_allowed/../hidden/secret');
      expect(hidden, 'Note not found.');
      expect(missing, hidden);
      expect(escaping, hidden);

      final search = await call('search_notes', {'query': 'secret'});
      expect(search['results'], isEmpty);
    });
  });

  group('search', () {
    test('matches names and text, ignoring Turkish case rules', () async {
      await writeNote('$_allowed/Işık notu', [_typedPage('Bugün İÇERİK var')]);
      await writeNote('$_allowed/diğer', [_typedPage('nothing here')]);

      final byName = await call('search_notes', {'query': 'ışık'});
      final nameResults = byName['results'] as List;
      expect(nameResults, hasLength(1));
      expect((nameResults.first as Map)['matchIn'], 'name');

      final byText = await call('search_notes', {'query': 'içerik'});
      final textResults = byText['results'] as List;
      expect(textResults, hasLength(1));
      final match = textResults.first as Map;
      expect(match['matchIn'], 'text');
      expect(match['page'], 1);
      expect(match['snippet'], contains('İÇERİK'));
    });
  });

  group('proposals', () {
    test('nothing moves until applied, and undo puts it back', () async {
      await writeNote('$_allowed/x', [_typedPage('moving')]);
      await writeNote('$_allowed/Target/x', [_typedPage('existing')]);
      final existing = File(abs('$_allowed/Target/x.sbn2'));
      final existingBytes = existing.readAsBytesSync();

      final result = await call('propose_organization', {
        'proposals': [
          {
            'note': '$_allowed/x',
            'folder': '$_allowed/Target',
            'reason': 'Belongs with the Target notes',
          },
        ],
      });
      final accepted = result['accepted'] as List;
      expect(accepted, hasLength(1));
      final id = (accepted.first as Map)['id'] as String;
      expect(File(abs('$_allowed/x.sbn2')).existsSync(), isTrue);

      final pending = await call('list_proposals', {'status': 'pending'});
      expect(pending['proposals'], hasLength(1));

      final applied = await McpProposalActions.apply(store, [
        id,
      ], _allowedAccess);
      expect(applied.single.status, McpProposalStatus.applied);
      final movedPath = applied.single.path!;
      expect(movedPath, startsWith('$_allowed/Target/x'));
      expect(movedPath, isNot('$_allowed/Target/x'));
      expect(File(abs('$_allowed/x.sbn2')).existsSync(), isFalse);
      expect(File(abs('$movedPath.sbn2')).existsSync(), isTrue);
      // The name clash never overwrites the existing note.
      expect(existing.readAsBytesSync(), existingBytes);

      final undone = await McpProposalActions.undo(store, [id]);
      expect(undone.single.status, McpProposalStatus.undone);
      expect(File(abs('$_allowed/x.sbn2')).existsSync(), isTrue);
      expect(File(abs('$movedPath.sbn2')).existsSync(), isFalse);
    });

    test('a note that is gone by apply time is reported as missing', () async {
      await writeNote('$_allowed/gone', [_typedPage('bye')]);
      final result = await call('propose_organization', {
        'proposals': [
          {
            'note': '$_allowed/gone',
            'folder': '$_allowed/Target',
            'reason': 'r',
          },
        ],
      });
      final id = ((result['accepted'] as List).first as Map)['id'] as String;
      File(abs('$_allowed/gone.sbn2')).deleteSync();

      final outcomes = await McpProposalActions.apply(store, [
        id,
      ], _allowedAccess);
      expect(outcomes.single.status, McpProposalStatus.missing);
    });

    test('invalid and disallowed targets are rejected, one by one', () async {
      await writeNote('$_allowed/x', [_typedPage('x')]);
      await writeNote('$_root/hidden/y', [_typedPage('y')]);

      final result = await call('propose_organization', {
        'proposals': [
          {'note': '$_allowed/x', 'folder': '$_allowed/CON', 'reason': 'r'},
          {'note': '$_allowed/x', 'folder': '$_allowed/a:b', 'reason': 'r'},
          {
            'note': '$_allowed/x',
            'folder': '$_allowed/../hidden',
            'reason': 'r',
          },
          {'note': '$_allowed/x', 'folder': '$_root/hidden', 'reason': 'r'},
          {'note': '$_root/hidden/y', 'folder': '$_allowed/Ok', 'reason': 'r'},
          {'note': '$_allowed/x', 'folder': '$_allowed/Good', 'reason': '  '},
          {'note': '$_allowed/x', 'folder': '$_allowed/Good', 'reason': 'Ok'},
        ],
      });
      final rejected = [
        for (final item in result['rejected'] as List) (item as Map)['reason'],
      ];
      expect(rejected, [
        'Folder names can\'t be empty, reserved, or contain forbidden characters.',
        'Folder names can\'t be empty, reserved, or contain forbidden characters.',
        'Invalid folder path.',
        'Folder is not allowed.',
        'Note not found.',
        'A reason is required.',
      ]);
      expect(result['accepted'], hasLength(1));
    });

    test('a second pending proposal for the same note is refused', () async {
      await writeNote('$_allowed/x', [_typedPage('x')]);
      final result = await call('propose_organization', {
        'proposals': [
          {'note': '$_allowed/x', 'folder': '$_allowed/A', 'reason': 'one'},
          {'note': '$_allowed/x', 'folder': '$_allowed/B', 'reason': 'two'},
        ],
      });
      expect(result['accepted'], hasLength(1));
      expect(result['rejected'], hasLength(1));
    });
  });
}
