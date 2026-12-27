import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/components/editor/convert_word_to_pdf.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/word_converter.dart';
import 'package:saber/i18n/strings.g.dart';

import 'utils/test_mock_channel_handlers.dart';

/// The completers are created lazily so that they belong to the zone of
/// [WidgetTester.runAsync], in which the conversion runs.
class _FakeWordConverter implements WordConverter {
  late final started = Completer<void>();
  late final finish = Completer<void>();
  String? output;
  var cancelled = false;

  @override
  bool get isSupported => true;

  @override
  Future<void> convertToPdf(String input, String output) async {
    this.output = output;
    started.complete();
    await finish.future;
    File(output).writeAsStringSync('%PDF');
  }

  @override
  Future<void> cancel() async {
    cancelled = true;
    finish.completeError(const WordConversionException(.cancelled));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  FlavorConfig.setup();

  late _FakeWordConverter converter;
  setUp(() {
    converter = _FakeWordConverter();
    WordConverter.instance = converter;
  });
  tearDown(() => WordConverter.instance = const WordConverter());

  const fileName = 'Çalışma kağıdı v1.2.DOCX';

  /// Starts a new note import and waits until it's converting.
  Future<(Future<String?>,)> startImport(WidgetTester tester) async {
    await tester.runAsync(
      () => FileManager.init(shouldWatchRootDirectory: false),
    );
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));

    late Future<String?> route;
    await tester.runAsync(() async {
      route = newNoteRouteFromWord(context, fileName, fileName: fileName);
      await converter.started.future;
    });
    await tester.pump();
    expect(find.text(fileName), findsOneWidget);
    // in a record, so that this function doesn't wait for it
    return (route,);
  }

  testWidgets('a new note is named after the Word file', (tester) async {
    final (route,) = await startImport(tester);

    final result = await tester.runAsync(() {
      converter.finish.complete();
      return route;
    });
    await tester.pumpAndSettle();

    final uri = Uri.parse(result!);
    expect(uri.queryParameters['path'], '/Çalışma kağıdı v1.2');
    expect(uri.queryParameters['pdfPath'], converter.output);
    expect(find.text(fileName), findsNothing);
  });

  testWidgets('cancelling returns no route and no error', (tester) async {
    final (route,) = await startImport(tester);

    final cancelButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, t.common.cancel),
    );
    final result = await tester.runAsync(() {
      // pressed inside runAsync so that the completer fires in the right zone
      cancelButton.onPressed!();
      return route;
    });
    await tester.pumpAndSettle();

    expect(converter.cancelled, isTrue);
    expect(result, isNull);
    expect(find.text(t.wordImport.errorTitle), findsNothing);
    expect(File(converter.output!).parent.existsSync(), isFalse);
  });

  testWidgets('a failure is shown to the user', (tester) async {
    final (route,) = await startImport(tester);

    final result = await tester.runAsync(() {
      converter.finish.completeError(const WordConversionException(.crashed));
      return route;
    });
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(find.text(t.wordImport.crashed), findsOneWidget);
  });

  testWidgets('each failure reason has its own message', (tester) async {
    for (final (error, message) in [
      (WordConversionError.encrypted, t.wordImport.encrypted),
      (WordConversionError.corrupt, t.wordImport.corrupt),
      (WordConversionError.noSpace, t.wordImport.noSpace),
    ]) {
      converter = _FakeWordConverter();
      WordConverter.instance = converter;
      final (route,) = await startImport(tester);

      await tester.runAsync(() {
        converter.finish.completeError(WordConversionException(error));
        return route;
      });
      await tester.pumpAndSettle();

      expect(find.text(message), findsOneWidget, reason: error.name);
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
    }
  });
}
