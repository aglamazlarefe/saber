import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/word_converter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final calls = <MethodCall>[];
  PlatformException? platformError;

  setUp(() {
    calls.clear();
    platformError = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordConverter.channel, (call) async {
          calls.add(call);
          if (platformError != null) throw platformError!;
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordConverter.channel, null);
  });

  Matcher throwsConversionError(WordConversionError error) => throwsA(
    isA<WordConversionException>().having((e) => e.error, 'error', error),
  );

  const converter = WordConverter(isSupported: true);

  test('convertToPdf passes the paths to the platform', () async {
    await converter.convertToPdf('/a/Ders notu.docx', '/b/document.pdf');

    expect(calls.single.method, 'convertToPdf');
    expect(calls.single.arguments, {
      'input': '/a/Ders notu.docx',
      'output': '/b/document.pdf',
    });
  });

  test('cancel is passed to the platform', () async {
    await converter.cancel();
    expect(calls.single.method, 'cancel');
  });

  for (final error in WordConversionError.values) {
    test('the ${error.name} error code is typed', () async {
      platformError = PlatformException(code: error.name);
      await expectLater(
        converter.convertToPdf('in.doc', 'out.pdf'),
        throwsConversionError(error),
      );
    });
  }

  test('an unknown error code is a failure', () async {
    platformError = PlatformException(code: 'something else');
    await expectLater(
      converter.convertToPdf('in.doc', 'out.pdf'),
      throwsConversionError(.failed),
    );
  });

  test('a missing platform implementation is unsupported', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WordConverter.channel, null);
    await expectLater(
      converter.convertToPdf('in.doc', 'out.pdf'),
      throwsConversionError(.unsupported),
    );
  });

  test('an unsupported platform never calls the channel', () async {
    const unsupported = WordConverter(isSupported: false);
    await expectLater(
      unsupported.convertToPdf('in.doc', 'out.pdf'),
      throwsConversionError(.unsupported),
    );
    await unsupported.cancel();
    expect(calls, isEmpty);
  });

  test('isWordFile checks only the last extension, ignoring case', () {
    for (final path in [
      'a.doc',
      'a.docx',
      'ÇALIŞMA KAĞIDI.DOCX',
      '/cache/ders 1.hafta v2.Doc',
    ]) {
      expect(WordConverter.isWordFile(path), isTrue, reason: path);
    }
    for (final path in ['a.pdf', 'a.docx.pdf', 'docx', 'a.docm', '/x.doc/a']) {
      expect(WordConverter.isWordFile(path), isFalse, reason: path);
    }
  });
}
