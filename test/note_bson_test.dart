import 'dart:io';
import 'dart:typed_data';

import 'package:bson/bson.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/editor/note_bson.dart';
import 'package:saber/data/file_manager/note_compression.dart';

/// Compares the types as well, since the notes are parsed by them.
void expectSame(dynamic actual, dynamic expected, [String path = '']) {
  if (actual.runtimeType != expected.runtimeType) {
    fail('$path: ${actual.runtimeType} instead of ${expected.runtimeType}');
  }
  switch (expected) {
    case Map():
      if (actual.keys.join('\n') != expected.keys.join('\n')) {
        fail('$path: other names or order');
      }
      for (final key in expected.keys) {
        expectSame(actual[key], expected[key], '$path/$key');
      }
    case List():
      if (actual.length != expected.length) fail('$path: other length');
      for (var i = 0; i < expected.length; i++) {
        expectSame(actual[i], expected[i], '$path/$i');
      }
    case BsonBinary():
      final a = (actual as BsonBinary).byteList, b = expected.byteList;
      // Points are read from the start of the buffer
      if (a.offsetInBytes != 0 || a.buffer.lengthInBytes != a.length) {
        fail('$path: shares its buffer');
      }
      if (a.length != b.length) fail('$path: other length');
      for (var i = 0; i < b.length; i++) {
        if (a[i] != b[i]) fail('$path: other bytes');
      }
    case double():
      if (!identical(actual, expected)) fail('$path: $actual, not $expected');
    default:
      if (actual != expected) fail('$path: $actual, not $expected');
  }
}

Uint8List encode(Map<String, dynamic> map) => BsonCodec.serialize(map).byteList;

void main() {
  final notes = [
    for (final folder in ['test/demo_notes', 'test/sbn_examples'])
      for (final file in Directory(folder).listSync(recursive: true))
        if (file is File && file.path.endsWith('.sbn2')) file,
  ];

  test('there are notes to compare', () {
    expect(notes.length, greaterThan(20));
  });

  for (final note in notes) {
    test('${note.uri.pathSegments.last} is read like before', () {
      final bytes = NoteCompression.decode(note.readAsBytesSync());
      final decoded = NoteBson.tryDecode(bytes);
      expect(decoded, isNotNull);
      expectSame(decoded, BsonCodec.deserialize(BsonBinary.from(bytes)));
    });
  }

  final values = <String, dynamic>{
    '': 'empty name',
    'null': null,
    'yes': true,
    'no': false,
    'int': -5,
    'maxInt32': 0x7FFFFFFF,
    'int64': 0xFFFFFFFFFF,
    'double': -1.25,
    'minusZero': -0.0,
    'infinity': double.infinity,
    'text': 'İğne, ş ü ö 😀 \u0000 sonu',
    'ışık': 'a name that is not ASCII',
    'binary': BsonBinary.from([0, 255, 128]),
    'emptyBinary': BsonBinary.from([]),
    'list': [for (var i = 0; i < 120; i++) i, [], {}, null],
    'map': {
      'a': {'b': <dynamic>[]},
    },
  };

  test('every type is read like before', () {
    final bytes = encode(values);
    final decoded = NoteBson.tryDecode(bytes);
    expect(decoded, isNotNull);
    expectSame(decoded, BsonCodec.deserialize(BsonBinary.from(bytes)));
  });

  test('a view into other bytes is read', () {
    final bytes = encode(values);
    final all = Uint8List(bytes.length + 7)..setAll(3, bytes);
    final view = Uint8List.sublistView(all, 3, 3 + bytes.length);
    expectSame(NoteBson.tryDecode(view), NoteBson.tryDecode(bytes));
  });

  test('a note that was cut off is not read', () {
    final bytes = encode(values);
    for (var length = 0; length < bytes.length; length++) {
      expect(NoteBson.tryDecode(.sublistView(bytes, 0, length)), isNull);
    }
  });

  test('damaged bytes never crash or hang', () {
    final bytes = encode(values);
    for (var i = 0; i < bytes.length; i++) {
      for (final byte in const [0, 1, 0x7F, 0x80, 0xFF]) {
        NoteBson.tryDecode(Uint8List.fromList(bytes)..[i] = byte);
      }
    }
  });

  test('other types are left to the package', () {
    final bytes = encode({'date': DateTime.utc(2026)});
    expect(NoteBson.tryDecode(bytes), isNull);
    expect(NoteBson.decode(bytes)['date'], DateTime.utc(2026));
  });
}
