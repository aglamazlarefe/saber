import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:saber/data/word_converter.dart';

/// Why a file couldn't be added, or a note couldn't be merged.
enum ImportError {
  /// The file is missing, or can't be read or written.
  unreadable,
  corrupt,
  encrypted,

  /// The PDF has no pages.
  empty,

  /// The images or PDFs of the note are missing.
  missingAssets,

  /// The note was made by a newer version of the app.
  tooNew,
  noSpace,

  /// See [ImportException.wordError].
  word,
  failed,
}

class const ImportException(
  final ImportError error, {

  /// Set if [error] is [ImportError.word].
  final WordConversionError? wordError,
}) implements Exception {
  factory from(Object e) => switch (e) {
    ImportException() => e,
    WordConversionException(:final error) => ImportException(
      .word,
      wordError: error,
    ),
    PdfPasswordException() => const ImportException(.encrypted),
    PdfException() || FormatException() => const ImportException(.corrupt),
    // The code for a full disk on Unix and Windows
    FileSystemException(osError: OSError(errorCode: 28 || 112)) =>
      const ImportException(.noSpace),
    FileSystemException() => const ImportException(.unreadable),
    PlatformException(code: 'noSpace') => const ImportException(.noSpace),
    PlatformException() => const ImportException(.unreadable),
    _ => const ImportException(.failed),
  };

  @override
  String toString() => 'ImportException(${error.name}, ${wordError?.name})';
}
