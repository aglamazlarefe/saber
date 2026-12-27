import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Whether the first page of the note in [sbn2File] has a background image.
///
/// This only reads BSON element headers and seeks past their values,
/// so it's cheap even for large notes.
/// Returns false if the file is missing or can't be read.
bool firstPageHasBackgroundImage(File sbn2File) {
  RandomAccessFile? file;
  try {
    file = sbn2File.openSync();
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
bool _seekToElement(RandomAccessFile file, String name, int type) {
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

    final int valueSize;
    switch (elementType) {
      case 0x01 || 0x09 || 0x11 || 0x12: // double, date, timestamp, int64
        valueSize = 8;
      case 0x02: // string
        valueSize = _readInt32(file);
      case 0x03 || 0x04: // document, array (size includes itself)
        valueSize = _readInt32(file) - 4;
      case 0x05: // binary, plus subtype byte
        valueSize = _readInt32(file) + 1;
      case 0x07: // object id
        valueSize = 12;
      case 0x08: // bool
        valueSize = 1;
      case 0x0A: // null
        valueSize = 0;
      case 0x10: // int32
        valueSize = 4;
      case 0x13: // decimal128
        valueSize = 16;
      default:
        return false;
    }
    if (valueSize < 0) return false;
    file.setPositionSync(file.positionSync() + valueSize);
  }
}

int _readInt32(RandomAccessFile file) {
  final bytes = file.readSync(4);
  if (bytes.length < 4) throw const FormatException('Unexpected end of file');
  return ByteData.sublistView(bytes).getInt32(0, Endian.little);
}
