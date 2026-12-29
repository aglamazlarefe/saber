import 'dart:convert';
import 'dart:typed_data';

import 'package:bson/bson.dart';
import 'package:fixnum/fixnum.dart';
import 'package:meta/meta.dart';

/// Reads the BSON of `.sbn2` notes.
///
/// [BsonCodec] copies the bytes again for every nested map and list, through a
/// hexadecimal string, which takes seconds for long notes. This returns the
/// same, but reads each byte only once.
abstract final class NoteBson {
  /// Anything unusual is left to [BsonCodec], including its errors.
  static Map<String, dynamic> decode(Uint8List bytes) =>
      tryDecode(bytes) ?? BsonCodec.deserialize(BsonBinary.from(bytes));

  /// Returns null if [bytes] are damaged or contain types that notes don't.
  @visibleForTesting
  static Map<String, dynamic>? tryDecode(Uint8List bytes) {
    try {
      return _Reader(bytes).document();
    } on FormatException {
      return null;
    } on RangeError {
      // It ended too early
      return null;
    }
  }
}

class _Reader {
  new(this.bytes) : data = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData data;
  var offset = 0;

  /// The names in a note are few, but repeated for each stroke.
  final _names = <int, String>{};

  Map<String, dynamic> document() {
    final map = _map();
    if (offset != bytes.length) throw const FormatException('Wrong length');
    return map;
  }

  /// Reads the length of a map or list, and returns where it has to end.
  int _end() => offset + _int32();

  int _int32() {
    final value = data.getInt32(offset, .little);
    offset += 4;
    return value;
  }

  Map<String, dynamic> _map() {
    final end = _end();
    final map = <String, dynamic>{};
    while (true) {
      final type = bytes[offset++];
      if (type == 0) break;
      final name = _name();
      map[name] = _value(type);
    }
    if (offset != end) throw const FormatException('Wrong length of a map');
    return map;
  }

  List<dynamic> _list() {
    final end = _end();
    final list = <dynamic>[];
    while (true) {
      final type = bytes[offset++];
      if (type == 0) break;
      // The names are the indices, which are in order
      while (bytes[offset++] != 0) {}
      list.add(_value(type));
    }
    if (offset != end) throw const FormatException('Wrong length of a list');
    return list;
  }

  String _name() {
    final start = offset;
    // Identifies names of up to 4 ASCII characters
    var key = 0;
    var isShort = true;
    while (true) {
      final byte = bytes[offset++];
      if (byte == 0) break;
      if (byte >= 0x80 || offset - start > 4) isShort = false;
      if (isShort) key = key << 8 | byte;
    }
    String read() =>
        utf8.decode(Uint8List.sublistView(bytes, start, offset - 1));
    return isShort ? _names[key] ??= read() : read();
  }

  dynamic _value(int type) {
    switch (type) {
      case 0x01:
        final value = data.getFloat64(offset, .little);
        offset += 8;
        return value;
      case 0x02:
        final length = _int32();
        if (length < 1) throw const FormatException('Wrong length of a string');
        final start = offset;
        offset += length;
        if (bytes[offset - 1] != 0) {
          throw const FormatException('Unfinished string');
        }
        return utf8.decode(Uint8List.sublistView(bytes, start, offset - 1));
      case 0x03:
        return _map();
      case 0x04:
        return _list();
      case 0x05:
        final length = _int32();
        if (length < 0) throw const FormatException('Wrong length of a binary');
        final subType = bytes[offset++];
        if (subType != BsonBinary.subtypeBinary) {
          throw FormatException('Unknown binary type $subType');
        }
        final start = offset;
        offset += length;
        // This makes a copy, whose buffer starts at the first byte
        return BsonBinary.from(Uint8List.sublistView(bytes, start, offset));
      case 0x08:
        return bytes[offset++] == 1;
      case 0x0A:
        return null;
      case 0x10:
        return _int32();
      case 0x12:
        final value = Int64(data.getInt64(offset, .little));
        offset += 8;
        return value;
      default:
        throw FormatException('Unknown type $type');
    }
  }
}
