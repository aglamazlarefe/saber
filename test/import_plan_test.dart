import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/import/import_error.dart';
import 'package:saber/data/import/import_files.dart';
import 'package:saber/data/import/import_plan.dart';

import 'utils/test_mock_channel_handlers.dart';

ImportFile file(String name, [List<String> folder = const []]) =>
    ImportFile(name: name, location: '/picked/$name', folder: folder);

ImportPlan planOf(List<ImportFile> files, {String? folderName}) =>
    ImportPlan(PickedFiles(files: files, folderName: folderName));

/// The jobs as target path to file names.
Map<String, List<String>> jobsOf(ImportPlan plan) => {
  for (final job in plan.buildJobs())
    [...job.folder, job.name].join('/'): [
      for (final file in job.files) file.name,
    ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  group('Names', () {
    test('that could leave the folder are unsafe', () {
      for (final name in ['', '.', '..', '../a.pdf', r'..\a.pdf', 'a/b.pdf'])
        expect(ImportFile.isSafeName(name), isFalse, reason: name);
      expect(ImportFile.isSafeName('a\x00.pdf'), isFalse);
      expect(ImportFile.isSafeName('Ödev: v1..2.pdf'), isTrue);
      expect(file('a.pdf', ['..']).isSafe, isFalse);
    });

    test('are cleaned for all platforms', () {
      expect(cleanNoteName('Ödev: "Unit 1?"'), 'Ödev Unit 1');
      expect(cleanNoteName('../../a'), '.. .. a');
      expect(cleanNoteName('a...'), 'a');
      expect(cleanNoteName('..'), 'Note');
      expect(cleanNoteName('con'), 'Note con');
      expect(cleanNoteName('Conversation 1'), 'Conversation 1');
      expect(cleanNoteName('ş' * 300).length, 100);
    });
  });

  test('Assets are attached to their note', () {
    final picked = PickedFiles.withAssets([
      file('a.sbn2'),
      file('a.sbn2.0'),
      file('a.sbn2.p'),
      file('a.sbn2.1', ['other']),
    ]);
    expect(picked.files.single.name, 'a.sbn2');
    expect(picked.files.single.assets.keys, ['0', 'p']);
  });

  group('Folder', () {
    test('of Android is listed through the channel', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      late MethodCall call;
      messenger.setMockMethodCallHandler(ImportPicker.channel, (c) async {
        call = c;
        return {
          'name': 'Homework',
          'truncated': false,
          'files': [
            {
              'name': 'a.pdf',
              'uri': 'content://x/a',
              'folder': ['Unit 1'],
            },
            {
              'name': '../evil.pdf',
              'uri': 'content://x/b',
              'folder': <String>[],
            },
          ],
        };
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(ImportPicker.channel, null),
      );

      final picked = await ImportPicker.listFolder(
        Uri.parse('content://x/tree/1'),
      );
      expect(call.method, 'list');
      expect(call.arguments['uri'], 'content://x/tree/1');
      expect(picked.folderName, 'Homework');

      final plan = ImportPlan(picked);
      expect(jobsOf(plan), {
        'Unit 1/a': ['a.pdf'],
      });
      expect(plan.skipped.single.name, '../evil.pdf');
    });

    test('of other platforms is listed with its subfolders', () async {
      final dir = await Directory.systemTemp.createTemp('saber_import_plan');
      addTearDown(() => dir.delete(recursive: true));
      await File(p.join(dir.path, 'a.pdf')).create();
      await File(p.join(dir.path, 'x', 'y', 'b.pdf')).create(recursive: true);
      await File(p.join(dir.path, '.hidden', 'c.pdf')).create(recursive: true);

      final picked = await ImportPicker.listFolder(dir.uri);
      expect(
        {for (final file in picked.files) file.name: file.folder},
        {
          'a.pdf': isEmpty,
          'b.pdf': ['x', 'y'],
        },
      );
    });
  });

  group('Plan', () {
    test('suggests groups, and keeps the rest separate', () {
      final plan = planOf([
        file('Listening Unit 10 Set 2.pdf'),
        file('Essay.pdf'),
        file('My note.sbn2'),
        file('Reading Unit 10 Set 2.pdf'),
        file('song.mp3'),
      ]);
      expect(plan.mode, ImportMode.groups);
      expect(jobsOf(plan), {
        'Unit 10 Set 2': [
          'Reading Unit 10 Set 2.pdf',
          'Listening Unit 10 Set 2.pdf',
        ],
        'Essay': ['Essay.pdf'],
        'My note': ['My note.sbn2'],
      });
      expect(plan.skipped.single.name, 'song.mp3');

      plan.mode = .separate;
      expect(jobsOf(plan), hasLength(4));

      plan.mode = .single;
      expect(jobsOf(plan).values.map((files) => files.length), [3, 1]);
    });

    test('groups only within a folder, and can flatten folders', () {
      final plan = planOf([
        file('Reading Unit 1.pdf', ['a', 'b']),
        file('Listening Unit 1.pdf', ['a', 'b']),
        file('Writing Unit 1.pdf', ['c']),
      ]);
      expect(jobsOf(plan).keys, ['a/b/Unit 1', 'c/Writing Unit 1']);

      plan.keepSubfolders = false;
      expect(jobsOf(plan).keys, ['Unit 1', 'Writing Unit 1']);
    });

    test('groups can be changed', () {
      final plan = planOf([
        file('Reading Unit 1.pdf'),
        file('Listening Unit 1.pdf'),
        file('Essay.pdf'),
      ]);
      final group = plan.groups.single;
      final essay = plan.separateDocuments.single;

      plan.moveTo(essay, group);
      group.name = '  English: homework ';
      expect(jobsOf(plan), {
        'English homework': [
          'Reading Unit 1.pdf',
          'Listening Unit 1.pdf',
          'Essay.pdf',
        ],
      });

      group.items.first.selected = false;
      plan.moveToNewGroup(essay);
      expect(jobsOf(plan).values, [
        ['Listening Unit 1.pdf'],
        ['Essay.pdf'],
      ]);
      expect(plan.unselected.single.name, 'Reading Unit 1.pdf');

      plan.moveTo(essay, null);
      expect(plan.groups, [group]);
      expect(plan.separateDocuments, [essay]);
    });

    test('names a single note after the folder', () {
      final plan = planOf([
        file('b 10.pdf', ['x']),
        file('b 2.pdf', ['x']),
      ], folderName: 'Homework')..mode = .single;
      expect(jobsOf(plan), {
        'Homework': ['b 2.pdf', 'b 10.pdf'],
      });
    });
  });

  test('Errors are recognised', () {
    for (final (exception, error) in <(Object, ImportError)>[
      (const PdfPasswordException(''), .encrypted),
      (const PdfException(''), .corrupt),
      (const FileSystemException('', '', OSError('', 28)), .noSpace),
      (const FileSystemException(), .unreadable),
      (PlatformException(code: 'noSpace'), .noSpace),
      (PlatformException(code: 'unreadable'), .unreadable),
      (StateError(''), .failed),
    ])
      expect(ImportException.from(exception).error, error);
  });
}
