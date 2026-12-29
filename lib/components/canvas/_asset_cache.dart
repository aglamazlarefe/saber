import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:logging/logging.dart';
import 'package:saber/components/canvas/image/editor_image.dart';
import 'package:saber/components/canvas/image/pdf_document_cache.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/list_eq.dart';

/// A cache for assets that are loaded from disk.
///
/// This is the analogue to Flutter's image cache,
/// but for non-image assets.
///
/// There should be one instance of this class per
/// [EditorCoreInfo] instance.
class AssetCache {
  final log = Logger('AssetCache');

  final pdfDocumentCache = PdfDocumentCache();

  /// Maps a file path to its value.
  final Map<String, Object> _cache = {};

  /// Maps a file path to the visible images that use it.
  final Map<String, Set<EditorImage>> _images = {};

  /// Whether items from the cache can be removed:
  /// set to false during file save.
  var allowRemovingAssets = true;

  /// Marks [image] as currently visible.
  ///
  /// It's safe to call this method multiple times.
  ///
  /// [file] is allowed to be null for convenience,
  /// in which case this function does nothing.
  void addImage<T extends Object>(EditorImage image, File? file, T value) {
    if (file == null) return;
    _images.putIfAbsent(file.path, () => {}).add(image);
    _cache[file.path] = value;
  }

  /// Returns null if [file] is not found.
  T? get<T extends Object>(File file) {
    return _cache[file.path] as T?;
  }

  /// Marks [image] as no longer visible.
  ///
  /// It's safe to call this method multiple times.
  ///
  /// If [image] is the last image using its file,
  /// the file is also removed from the cache.
  ///
  /// Returns whether the image was present in the cache.
  bool removeImage(EditorImage image) {
    if (!allowRemovingAssets) return false;

    for (final filePath in _images.keys) {
      final imagesUsingFile = _images[filePath]!;
      imagesUsingFile.remove(image);

      if (imagesUsingFile.isEmpty) {
        _images.remove(filePath);
        _cache.remove(filePath);
        return true;
      }
    }

    return false;
  }

  /// What the asset files of this note contain, by path. Files that aren't
  /// here have not been changed since the note was opened.
  final Map<String, _WrittenAsset> _written = {};

  /// The asset in each asset file of this note, where the index is the number
  /// at the end of the file name. Null for files that nothing uses.
  ///
  /// An asset keeps its index as long as the note is open, even when it's
  /// deleted: undo may bring it back, and images are read from their file
  /// again when they were removed from memory.
  List<Object?>? _assetFiles;

  /// Looks up the asset files of the note at [notePath] (ending with `.sbn2`)
  /// when it's opened. Those that aren't in [used] can be replaced.
  void findAssetFiles(String notePath, OrderedAssetCache used) {
    final usedPaths = {
      for (final asset in used._cache)
        if (asset is File) asset.path,
    };
    _assetFiles = [
      for (final file in _existingFiles(notePath))
        if (usedPaths.contains(file.path)) file else null,
    ];
  }

  static Iterable<File> _existingFiles(String notePath) sync* {
    for (var i = 0; ; i++) {
      final file = FileManager.getFile('$notePath.$i');
      if (!file.existsSync()) return;
      yield file;
    }
  }

  /// Runs [toJson] with a cache in which the assets of the note at [notePath]
  /// have the same indices as in its files.
  (Map<String, dynamic>, OrderedAssetCache) assignIndices(
    String notePath,
    (Map<String, dynamic>, OrderedAssetCache) Function(OrderedAssetCache)
    toJson,
  ) {
    // Without [findAssetFiles], any of the files could be needed
    final files = _assetFiles ?? _existingFiles(notePath).toList();
    final (json, assets) = toJson(OrderedAssetCache.withAssets(files));
    while (assets.isNotEmpty && assets._cache.last == null) {
      assets._cache.removeLast();
    }
    _assetFiles = List.of(assets._cache);
    return (json, assets);
  }

  /// Reads an asset, even if its file was moved along with the note.
  Future<List<int>> readAsset(OrderedAssetCache assets, int index) {
    final asset = assets._cache[index];
    if (asset != null) {
      for (final MapEntry(key: path, value: written) in _written.entries) {
        final file = File(path);
        if (written.matches(asset, file)) return file.readAsBytes();
      }
    }
    return assets.getBytes(index);
  }

  /// Writes the [assets] of the note at [notePath] (ending with `.sbn2`),
  /// except for files that already have the right content.
  ///
  /// Otherwise every save would read and write the whole PDF of a note again.
  Future<void> writeAssets(OrderedAssetCache assets, String notePath) async {
    final changed = await Future.wait([
      for (var i = 0; i < assets.length; i++)
        _readIfChanged(assets, i, FileManager.getFile('$notePath.$i')),
    ]);
    await Future.wait([
      for (final (i, bytes) in changed.indexed)
        if (bytes != null)
          _writeAsset(assets._cache[i]!, bytes, '$notePath.$i'),
    ]);
  }

  /// Returns null if [target] already contains the asset at [index].
  Future<List<int>?> _readIfChanged(
    OrderedAssetCache assets,
    int index,
    File target,
  ) async {
    final asset = assets._cache[index];
    if (asset == null) return null;
    final written = _written[target.path];
    if (written != null) {
      if (written.matches(asset, target)) return null;
    } else if (asset is File &&
        asset.path == target.path &&
        target.existsSync()) {
      return null;
    }

    try {
      return await readAsset(assets, index);
    } on PathNotFoundException catch (e) {
      // Nothing can bring it back, but the rest of the note must be saved
      log.severe('An asset is missing: $e');
      return null;
    }
  }

  Future<void> _writeAsset(Object asset, List<int> bytes, String path) async {
    await FileManager.writeFile(path, bytes, awaitWrite: true);
    final file = FileManager.getFile(path);
    _written[file.path] = _WrittenAsset(asset, file.statSync());
    // An earlier image may have used this file
    await FileImage(file).evict();
  }

  /// Call this after the note and its asset files were moved.
  void onNoteMoved(String fromPath, String toPath) {
    for (var i = 0; ; i++) {
      final file = FileManager.getFile('$toPath.$i');
      if (!file.existsSync()) return;
      final oldFile = FileManager.getFile('$fromPath.$i');
      final asset = _written.remove(oldFile.path)?.asset ?? oldFile;
      _written[file.path] = _WrittenAsset(asset, file.statSync());
    }
  }

  void dispose() {
    _images.clear();
    _written.clear();
    _cache.clear();
    pdfDocumentCache.dispose();
  }
}

class _WrittenAsset {
  new(this.asset, FileStat stat) : size = stat.size, modified = stat.modified;

  /// An item of [OrderedAssetCache].
  final Object asset;

  /// The size and time of the file right after it was written,
  /// to notice if something else changes it.
  final int size;
  final DateTime modified;

  /// Whether [file] still contains [other].
  bool matches(Object other, File file) {
    final asset = this.asset;
    final isSameAsset =
        identical(asset, other) ||
        (asset is File && other is File && asset.path == other.path);
    if (!isSameAsset) return false;
    final stat = file.statSync();
    return stat.size == size && stat.modified == modified;
  }
}

class OrderedAssetCache {
  new() : _cache = [];

  /// Starts with [assets], where null is an index that can be used.
  new withAssets(List<Object?> assets) : _cache = List.of(assets);

  final log = Logger('OrderedAssetCache');

  final List<Object?> _cache;

  int _add(Object asset) {
    final unused = _cache.indexOf(null);
    if (unused == -1) {
      _cache.add(asset);
      return _cache.length - 1;
    }
    _cache[unused] = asset;
    return unused;
  }

  /// Adds [file] to the cache if not already present
  /// and returns the index of the added item.
  int addFile(File file) {
    final index = _cache.indexWhere(
      (other) => other is File && other.path == file.path,
    );
    log.fine('OrderedAssetCache.addFile($file): index = $index');

    if (index == -1) {
      return _add(file);
    } else {
      return index;
    }
  }

  /// Adds [bytes] to the cache if not already present
  /// and returns the index of the added item.
  int addBytes(List<int> bytes) {
    var index = _cache.indexOf(bytes);
    if (index == -1) {
      index = _cache.indexWhere(
        (other) => other is List<int> && listEq(bytes, other),
      );
    }
    log.fine('OrderedAssetCache.addBytes(...): index = $index');

    if (index == -1) {
      return _add(bytes);
    } else {
      return index;
    }
  }

  /// Adds [string] to the cache if not already present
  /// and returns the index of the added item.
  int addString(String string) {
    final index = _cache.indexOf(string);
    log.fine('OrderedAssetCache.addString(...): index = $index');

    if (index == -1) {
      return _add(string);
    } else {
      return index;
    }
  }

  /// Adds [image] to the cache if not already present
  /// and returns the index of the added item.
  int addImage(ImageProvider image) {
    if (image is MemoryImage) {
      return addBytes(image.bytes);
    } else if (image is FileImage) {
      return addFile(image.file);
    } else {
      throw ArgumentError.value(
        image,
        'image',
        'Unsupported ImageProvider type',
      );
    }
  }

  /// The number of (distinct) items in the cache.
  int get length => _cache.length;
  bool get isEmpty => _cache.isEmpty;
  bool get isNotEmpty => _cache.isNotEmpty;

  /// Converts the item at position [index]
  /// to bytes and returns them.
  Future<List<int>> getBytes(int index) async {
    final item = _cache[index];
    if (item is List<int>) {
      return item;
    } else if (item is File) {
      return item.readAsBytes();
    } else if (item is String) {
      return utf8.encode(item);
    } else {
      throw Exception(
        'OrderedAssetCache.getBytes: unknown type ${item.runtimeType}',
      );
    }
  }
}
