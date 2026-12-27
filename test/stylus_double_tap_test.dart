import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:golden_screenshot/golden_screenshot.dart';
import 'package:material_ui/material_ui.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/stylus_keys.dart';
import 'package:saber/data/tools/eraser.dart';
import 'package:saber/data/tools/highlighter.dart';
import 'package:saber/i18n/strings.g.dart';
import 'package:saber/pages/editor/editor.dart';

import 'utils/test_mock_channel_handlers.dart';

Future<void> _sendFromPlatform(String method, [Object? arguments]) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          StylusKeys.channel.name,
          StylusKeys.channel.codec.encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('StylusKeys forwards platform calls', () async {
    final doubleTaps = StylusKeys.doubleTaps.first;
    final keyEvent = StylusKeys.keyEvents.first;

    await _sendFromPlatform('doubleTap');
    await _sendFromPlatform('keyEvent', {
      'keyCode': 718,
      'action': 0,
      'source': 0x101,
    });

    await doubleTaps;
    final event = await keyEvent;
    expect((event.keyCode, event.action, event.source), (718, 0, 0x101));
  });

  testGoldens('Editor: stylus double tap toggles the eraser', (tester) async {
    setupMockPathProvider();
    setupMockPrinting();
    FlavorConfig.setup();
    await tester.runAsync(FileManager.init);

    final lastTool = stows.lastTool.value;
    addTearDown(() => stows.lastTool.value = lastTool);
    stows.lastTool.value = .highlighter;

    await tester.pumpWidget(
      TranslationProvider(
        child: ScreenshotApp(
          device: GoldenScreenshotDevices.androidPhone.device,
          home: Editor(),
        ),
      ),
    );
    final state = tester.state<EditorState>(find.byType(Editor));
    addTearDown(state.cancelAutosaveAndMarkSaved);

    Future<void> doubleTap() async {
      await _sendFromPlatform('doubleTap');
      await tester.pump();
    }

    await doubleTap();
    expect(state.currentTool, isA<Eraser>());
    await doubleTap();
    expect(state.currentTool, Highlighter.currentHighlighter);

    // ignored while another route is on top
    showDialog<void>(context: state.context, builder: (_) => const SizedBox());
    await tester.pumpAndSettle();
    await doubleTap();
    expect(state.currentTool, Highlighter.currentHighlighter);
    Navigator.of(state.context).pop();
    await tester.pumpAndSettle();

    // ignored when read only
    state.coreInfo.readOnlyReason = .watchingServer;
    await doubleTap();
    expect(state.currentTool, Highlighter.currentHighlighter);
  });
}
