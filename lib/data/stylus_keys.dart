import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A raw key event reported while the pen test screen is open.
typedef StylusKeyEvent = ({int keyCode, int action, int source, DateTime time});

/// Stylus key events (e.g. the M-Pencil double tap) from `MainActivity.kt`.
///
/// Only Android sends them; on other platforms nothing happens.
abstract class StylusKeys {
  static const channel = MethodChannel('com.adilhanney.saber/stylus_keys');

  static bool get isSupported => defaultTargetPlatform == .android;

  static final _doubleTaps = StreamController<void>.broadcast();
  static final _keyEvents = StreamController<StylusKeyEvent>.broadcast();

  static Stream<void> get doubleTaps {
    _listen();
    return _doubleTaps.stream;
  }

  static Stream<StylusKeyEvent> get keyEvents {
    _listen();
    return _keyEvents.stream;
  }

  static void _listen() {
    if (!isSupported) return;
    channel.setMethodCallHandler(_handleMethodCall);
  }

  static Future<void> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'doubleTap':
        _doubleTaps.add(null);
      case 'keyEvent':
        final args = call.arguments as Map;
        _keyEvents.add((
          keyCode: args['keyCode'] as int,
          action: args['action'] as int,
          source: args['source'] as int,
          time: DateTime.now(),
        ));
    }
  }

  /// While [enabled], every key event is reported to [keyEvents].
  static Future<void> setTestMode(bool enabled) async {
    if (!isSupported) return;
    try {
      await channel.invokeMethod<void>('setTestMode', enabled);
    } on MissingPluginException {
      // No native side, e.g. in tests
    }
  }
}
