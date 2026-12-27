import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

/// Why a Word file couldn't be converted.
///
/// The names match the error codes sent by the platform.
enum WordConversionError {
  unsupported,
  busy,
  cancelled,
  timeout,
  crashed,
  encrypted,
  corrupt,
  noSpace,
  failed,
}

class const WordConversionException(
  final WordConversionError error, [
  final String? message,
]) implements Exception {
  @override
  String toString() => 'WordConversionException(${error.name}, $message)';
}

/// Converts Word (DOC/DOCX) files to PDF on the device.
/// Only supported on Android.
class WordConverter {
  const new({this._isSupported});

  /// The converter used by the app. Tests can replace it with a fake.
  static var instance = const WordConverter();

  @visibleForTesting
  static const channel = MethodChannel('com.adilhanney.saber/word_converter');

  final bool? _isSupported;
  bool get isSupported => _isSupported ?? Platform.isAndroid;

  static bool isWordFile(String path) =>
      const ['.doc', '.docx'].contains(p.extension(path).toLowerCase());

  /// Converts the Word file at [input] into a PDF at [output].
  ///
  /// Throws a [WordConversionException] on failure.
  Future<void> convertToPdf(String input, String output) async {
    if (!isSupported) {
      throw const WordConversionException(.unsupported);
    }

    try {
      await channel.invokeMethod<void>('convertToPdf', {
        'input': input,
        'output': output,
      });
    } on MissingPluginException catch (e) {
      throw WordConversionException(.unsupported, e.message);
    } on PlatformException catch (e) {
      throw WordConversionException(
        WordConversionError.values.asNameMap()[e.code] ?? .failed,
        e.message,
      );
    }
  }

  /// Cancels the running conversion, if any.
  /// Its [convertToPdf] then throws [WordConversionError.cancelled].
  Future<void> cancel() async {
    if (!isSupported) return;
    await channel.invokeMethod<void>('cancel');
  }
}
