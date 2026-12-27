import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/editor/open_notes.dart';
import 'package:vector_math/vector_math_64.dart' show Matrix4;

void main() {
  group('OpenNotes', () {
    late OpenNotes notes;
    setUp(() => notes = OpenNotes.instance..clearForTest());
    tearDown(() => notes.clearForTest());

    test('a note is never open in two tabs', () {
      notes.open('/A');
      notes.open('/B');
      notes.open('/A');
      expect(notes.notes.map((note) => note.path), ['/A', '/B']);
    });

    test('opening a note makes it the tab to show after activation', () {
      notes.open('/A');
      notes.open('/B');
      notes.activate('/B');
      expect(notes.activePath, '/B');
      expect(notes.active?.title, 'B');
    });

    test('activating a note that is not open does nothing', () {
      notes.open('/A');
      notes.activate('/missing');
      expect(notes.activePath, isNull);
    });

    test('closing the active tab selects the next one', () {
      notes.open('/A');
      notes.open('/B');
      notes.open('/C');
      notes.activate('/B');
      notes.close('/B');
      expect(notes.notes.map((note) => note.path), ['/A', '/C']);
      expect(notes.activePath, '/C');
    });

    test('closing the last tab selects the previous one', () {
      notes.open('/A');
      notes.open('/B');
      notes.activate('/B');
      notes.close('/B');
      expect(notes.activePath, '/A');
    });

    test('closing the last note leaves no active note', () {
      notes.open('/A');
      notes.activate('/A');
      notes.close('/A');
      expect(notes.isEmpty, isTrue);
      expect(notes.activePath, isNull);
    });

    test('closing an inactive tab keeps the active tab', () {
      notes.open('/A');
      notes.open('/B');
      notes.activate('/B');
      notes.close('/A');
      expect(notes.activePath, '/B');
    });

    test('renaming follows the tab and keeps it active', () {
      notes.open('/A');
      notes.activate('/A');
      notes.rename('/A', '/Renamed');
      expect(notes.activePath, '/Renamed');
      expect(notes.notes.single.path, '/Renamed');
      expect(notes.notes.single.title, 'Renamed');
    });

    test('renaming onto a leftover tab keeps only the renamed note', () {
      final renamed = notes.open('/A');
      notes.open('/B');
      notes.rename('/A', '/B');
      expect(notes.notes.single, renamed);
      expect(renamed.path, '/B');
    });

    test('the scroll position of a note is kept until the tab is closed', () {
      final viewport = Matrix4.translationValues(0, -300, 0);
      notes.open('/A');
      notes.open('/A').viewport = viewport;
      expect(notes.open('/A').viewport, viewport);
      notes.close('/A');
      expect(notes.isEmpty, isTrue);
    });

    test('listeners are told about every change', () {
      var calls = 0;
      notes.addListener(() => calls++);
      notes.open('/A');
      notes.activate('/A');
      notes.rename('/A', '/B');
      notes.close('/B');
      expect(calls, 4);
    });
  });
}
