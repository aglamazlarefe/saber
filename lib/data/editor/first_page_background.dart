import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:saber/data/file_manager/note_compression.dart';

/// Whether the first page of the note in [sbn2File] has a background image.
///
/// This only reads BSON element headers and seeks past their values,
/// so it's cheap even for large notes.
/// Returns false if the file is missing or can't be read.
bool firstPageHasBackgroundImage(File sbn2File) {
  NoteFileReader? file;
  try {
    file = NoteFileReader.open(sbn2File);
    // document -> 'z' (pages array) -> '0' (first page) -> 'b'
    return _seekToElement(file, 'z', 0x04) &&
        _seekToElement(file, '0', 0x03) &&
        _seekToElement(file, 'b', 0x03);
  } on FileSystemException {
    return false;
  } on FormatException {
    return false;
  } finally {
    file?.closeSync();
  }
}

/// With [file] positioned at the start of a BSON document,
/// moves to the value of its element called [name] with the given [type].
/// Returns false if there's no such element.
bool _seekToElement(NoteFileReader file, String name, int type) {
  _readInt32(file); // document size
  while (true) {
    final elementType = file.readByteSync();
    if (elementType <= 0) return false; // end of document or file

    final nameBytes = <int>[];
    for (
      var byte = file.readByteSync();
      byte != 0;
      byte = file.readByteSync()
    ) {
      if (byte < 0) return false;
      nameBytes.add(byte);
    }
    if (elementType == type && utf8.decode(nameBytes) == name) return true;

    final valueSize = _valueSize(file, elementType);
    if (valueSize == null) return false;
    file.setPositionSync(file.positionSync() + valueSize);
  }
}

int _readInt32(NoteFileReader file) {
  final bytes = file.readSync(4);
  if (bytes.length < 4) throw const FormatException('Unexpected end of file');
  return ByteData.sublistView(bytes).getInt32(0, Endian.little);
}

/// The placed images on the first page of a note, and the page width.
class const FirstPageImages(
  final double pageWidth,
  final List<({Rect rect, bool invertible})> images,
);

/// Reads where the images on the first page of [sbn2File] are,
/// without reading the images themselves.
/// Returns null if the file is missing or can't be read.
FirstPageImages? readFirstPageImages(File sbn2File) {
  NoteFileReader? file;
  try {
    file = NoteFileReader.open(sbn2File);
    if (!_seekToElement(file, 'z', 0x04) || !_seekToElement(file, '0', 0x03)) {
      return null;
    }
    var pageWidth = 1000.0; // EditorPage.defaultWidth
    final images = <({Rect rect, bool invertible})>[];
    _forEachElement(file, (name, type) {
      if (name == 'w') {
        pageWidth = _readNumber(file!, type) ?? pageWidth;
      } else if (name == 'i' && type == 0x04) {
        _forEachElement(file!, (_, type) {
          if (type != 0x03) return;
          final values = <String, double>{};
          var invertible = true;
          _forEachElement(file!, (name, type) {
            if (name == 'v' && type == 0x08) {
              invertible = file!.readByteSync() != 0;
            } else if (const ['x', 'y', 'w', 'h'].contains(name)) {
              final value = _readNumber(file!, type);
              if (value != null) values[name] = value;
            }
          });
          if (values.length < 4) return;
          images.add((
            rect: Rect.fromLTWH(
              values['x']!,
              values['y']!,
              values['w']!,
              values['h']!,
            ),
            invertible: invertible,
          ));
        });
      }
    });
    return FirstPageImages(pageWidth, images);
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  } finally {
    file?.closeSync();
  }
}

/// Calls [visit] for each element of the BSON document at the current position,
/// with [file] at the start of the element's value.
/// Afterwards [file] is positioned at the end of the document.
void _forEachElement(
  NoteFileReader file,
  void Function(String name, int type) visit,
) {
  final start = file.positionSync();
  final end = start + _readInt32(file);
  if (end <= start) throw const FormatException('Invalid document size');
  while (file.positionSync() < end) {
    final type = file.readByteSync();
    if (type <= 0) break;
    final nameBytes = <int>[];
    for (var byte = file.readByteSync(); byte > 0; byte = file.readByteSync()) {
      nameBytes.add(byte);
    }
    final valueStart = file.positionSync();
    final size = _valueSize(file, type);
    if (size == null) throw const FormatException('Unknown element type');
    final next = file.positionSync() + size;
    file.setPositionSync(valueStart);
    visit(utf8.decode(nameBytes), type);
    file.setPositionSync(next);
  }
  file.setPositionSync(end);
}

double? _readNumber(NoteFileReader file, int type) {
  final length = switch (type) {
    0x10 => 4,
    0x01 || 0x12 => 8,
    _ => 0,
  };
  if (length == 0) return null;
  final bytes = file.readSync(length);
  if (bytes.length < length) return null;
  final data = ByteData.sublistView(bytes);
  return switch (type) {
    0x01 => data.getFloat64(0, Endian.little),
    0x10 => data.getInt32(0, Endian.little).toDouble(),
    _ => data.getInt64(0, Endian.little).toDouble(),
  };
}

/// The number of bytes left to skip for a value of [type],
/// after reading its length prefix if it has one.
/// Returns null for unknown types.
int? _valueSize(NoteFileReader file, int type) {
  final size = switch (type) {
    0x01 || 0x09 || 0x11 || 0x12 => 8, // double, date, timestamp, int64
    0x02 => _readInt32(file), // string
    0x03 || 0x04 => _readInt32(file) - 4, // size includes itself
    0x05 => _readInt32(file) + 1, // binary, plus subtype byte
    0x07 => 12, // object id
    0x08 => 1, // bool
    0x0A => 0, // null
    0x10 => 4, // int32
    0x13 => 16, // decimal128
    _ => -1,
  };
  return size < 0 ? null : size;
}
