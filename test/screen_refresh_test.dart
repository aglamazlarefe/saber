import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/screen_refresh.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final sent = <Object?>[];

  setUp(() {
    sent.clear();
    stows.slowScreenWhenIdle.value = true;
    messenger.setMockMethodCallHandler(ScreenRefresh.channel, (call) async {
      expect(call.method, 'setSlowWhenIdle');
      sent.add(call.arguments);
      return null;
    });
  });

  tearDown(() {
    ScreenRefresh.dispose();
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(ScreenRefresh.channel, null);
  });

  test('The setting is sent at the start and when it changes', () async {
    debugDefaultTargetPlatformOverride = .android;
    await ScreenRefresh.init();
    expect(sent, [true]);

    stows.slowScreenWhenIdle.value = false;
    await pumpEventQueue();
    expect(sent, [true, false]);
  });

  test('Nothing is sent on other platforms', () async {
    debugDefaultTargetPlatformOverride = .linux;
    await ScreenRefresh.init();
    stows.slowScreenWhenIdle.value = false;
    await pumpEventQueue();
    expect(sent, isEmpty);
  });

  test('A missing native side is ignored', () async {
    debugDefaultTargetPlatformOverride = .android;
    messenger.setMockMethodCallHandler(ScreenRefresh.channel, null);
    await ScreenRefresh.init();
  });
}
