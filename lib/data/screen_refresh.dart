import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:saber/data/prefs.dart';

/// Tells `RefreshRateController.kt` whether the screen may slow down
/// while it isn't touched. Only Android supports it.
abstract final class ScreenRefresh {
  static const channel = MethodChannel('com.adilhanney.saber/screen_refresh');

  static bool get isSupported => defaultTargetPlatform == .android;

  /// Applies the setting now and whenever it changes.
  static Future<void> init() async {
    if (!isSupported) return;
    await stows.slowScreenWhenIdle.waitUntilRead();
    stows.slowScreenWhenIdle.addListener(_apply);
    await _apply();
  }

  @visibleForTesting
  static void dispose() => stows.slowScreenWhenIdle.removeListener(_apply);

  static Future<void> _apply() async {
    try {
      await channel.invokeMethod<void>(
        'setSlowWhenIdle',
        stows.slowScreenWhenIdle.value,
      );
    } on MissingPluginException {
      // No native side, e.g. in tests
    }
  }
}
