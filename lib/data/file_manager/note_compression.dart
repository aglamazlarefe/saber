import 'dart:io';
import 'dart:typed_data';

/// The compressed form of `.sbn2` notes: the same bytes wrapped in gzip.
///
/// Free of Flutter and app state, as it's used in isolates.
///
/// Notes on disk can have either form, so everything that reads the contents
/// of an `.sbn2` file must go through [decode] or [NoteFileReader].
/// `FileManager.readFile` doesn't decode, because it's also used for covers
/// and because decoding belongs in the isolate that parses the note.
abstract final class NoteCompression {
  static const _headerLength = 10, _trailerLength = 8;

  /// Whether [bytes] (at least the first 8 of a file) start a compressed note.
  ///
  /// A plain note is BSON: 4 bytes of length, then the type of its first
  /// element. The length alone can look like gzip (a note of 559,903 bytes
  /// starts with `1f 8b 08 00`), but the type is only 0 in an empty document,
  /// whose length is 5. In gzip, that byte is part of the timestamp, which is
  /// always 0 in files written by [encode]. So no file can be both.
  static bool isCompressed(List<int> bytes) =>
      bytes.length >= 8 &&
      bytes[0] == 0x1f &&
      bytes[1] == 0x8b &&
      bytes[2] == 8 &&
      bytes[3] == 0 &&
      bytes[4] == 0 &&
      bytes[5] == 0 &&
      bytes[6] == 0 &&
      bytes[7] == 0;

  /// Whether [bytes] are a complete BSON document, going by its frame.
  static bool isPlainNote(Uint8List bytes) =>
      bytes.length > 5 &&
      ByteData.sublistView(bytes).getInt32(0, Endian.little) == bytes.length &&
      bytes[4] != 0 &&
      bytes.last == 0;

  static Uint8List encode(Uint8List plain) =>
      _toUint8List(ZLibEncoder(gzip: true).convert(plain));

  /// The plain form of a note in either form.
  ///
  /// Throws a [FormatException] if a compressed note is damaged or cut off.
  static Uint8List decode(Uint8List bytes) {
    if (!isCompressed(bytes)) return bytes;
    if (bytes.length < _headerLength + _trailerLength) {
      throw const FormatException('Compressed note is cut off');
    }
    final expected = plainLength(bytes);
    final plain = BytesBuilder(copy: false);
    final filter = RawZLibFilter.inflateFilter();
    void drain({bool end = false}) {
      for (final data in _drain(filter, end: end)) {
        plain.add(data);
        // Also limits the memory that a damaged file can use
        if (plain.length > expected) {
          throw const FormatException('Compressed note has a wrong length');
        }
      }
    }

    const chunkSize = 64 * 1024;
    for (var i = 0; i < bytes.length; i += chunkSize) {
      final end = i + chunkSize;
      filter.process(bytes, i, end < bytes.length ? end : bytes.length);
      drain();
    }
    drain(end: true);
    // zlib checks the CRC, but doesn't complain if the end is missing
    if (plain.length != expected) {
      throw const FormatException('Compressed note is cut off');
    }
    return plain.takeBytes();
  }

  /// Like [decode], but returns a damaged note as it is, e.g. to import it
  /// without losing anything.
  static Uint8List decodeIfIntact(Uint8List bytes) {
    try {
      return decode(bytes);
    } on FormatException {
      return bytes;
    }
  }

  /// The length of the plain form, without decoding.
  static int plainLength(Uint8List bytes) =>
      isCompressed(bytes) && bytes.length >= _headerLength + _trailerLength
      ? ByteData.sublistView(bytes).getUint32(bytes.length - 4, Endian.little)
      : bytes.length;

  /// The size that the note at [path] has in its plain form, where [size] is
  /// its size on disk.
  ///
  /// Together with the modified time, this tells whether a note was changed,
  /// no matter if it was compressed in the meantime.
  static int plainSizeSync(String path, int size) {
    if (size < _headerLength + _trailerLength) return size;
    try {
      final file = File(path).openSync();
      try {
        if (!isCompressed(file.readSync(8))) return size;
        file.setPositionSync(size - 4);
        final trailer = file.readSync(4);
        if (trailer.length < 4) return size;
        return ByteData.sublistView(trailer).getUint32(0, Endian.little);
      } finally {
        file.closeSync();
      }
    } on FileSystemException {
      return size;
    }
  }
}

Uint8List _toUint8List(List<int> bytes) =>
    bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

Iterable<List<int>> _drain(RawZLibFilter filter, {required bool end}) sync* {
  while (true) {
    final data = filter.processed(end: end);
    if (data == null) return;
    yield data;
  }
}

/// Reads the plain form of a note file from its start, unpacking only as much
/// as is needed. Has the same methods as a [RandomAccessFile].
class NoteFileReader {
  new _(this._file, this._filter);

  factory open(File file) {
    final opened = file.openSync();
    try {
      final compressed = NoteCompression.isCompressed(opened.readSync(8));
      opened.setPositionSync(0);
      return NoteFileReader._(
        opened,
        compressed ? RawZLibFilter.inflateFilter() : null,
      );
    } catch (_) {
      opened.closeSync();
      rethrow;
    }
  }

  final RandomAccessFile _file;

  /// Null if the file isn't compressed.
  final RawZLibFilter? _filter;

  /// What was unpacked so far, in the first [_length] bytes.
  var _data = Uint8List(0);
  var _length = 0;
  var _position = 0;
  var _atEnd = false;

  /// Unpacks up to [end], if there's that much.
  void _fill(RawZLibFilter filter, int end) {
    while (_length < end && !_atEnd) {
      final chunk = _file.readSync(32 * 1024);
      _atEnd = chunk.isEmpty;
      if (!_atEnd) filter.process(chunk, 0, chunk.length);
      for (final data in _drain(filter, end: _atEnd)) {
        if (_length + data.length > _data.length) {
          _data = Uint8List((_length + data.length) * 2)
            ..setRange(0, _length, _data);
        }
        _data.setRange(_length, _length + data.length, data);
        _length += data.length;
      }
    }
  }

  /// Returns -1 at the end of the file.
  int readByteSync() {
    final filter = _filter;
    if (filter == null) return _file.readByteSync();
    _fill(filter, _position + 1);
    return _position < _length ? _data[_position++] : -1;
  }

  /// Returns fewer bytes at the end of the file.
  Uint8List readSync(int count) {
    final filter = _filter;
    if (filter == null) return _file.readSync(count);
    _fill(filter, _position + count);
    if (_position >= _length) return Uint8List(0);
    final end = _position + count < _length ? _position + count : _length;
    final bytes = _data.sublist(_position, end);
    _position = end;
    return bytes;
  }

  int positionSync() => _filter == null ? _file.positionSync() : _position;

  void setPositionSync(int position) {
    if (_filter == null) {
      _file.setPositionSync(position);
    } else {
      _position = position;
    }
  }

  void closeSync() => _file.closeSync();
}
