import 'package:flutter/foundation.dart';
import 'package:saber/data/prefs.dart';
import 'package:stow/stow.dart';

/// Keeps the periodic background sync task registered only while it is useful:
/// the setting is on and the user is logged in.
class BackgroundSync {
  new({required this.register, required this.cancel});

  final VoidCallback register;
  final VoidCallback cancel;

  /// Null until the task was first registered or cancelled.
  bool? _isRegistered;

  static bool get isUseful => stows.syncInBackground.value && stows.loggedIn;

  late final _prefs = <Stow>[
    stows.syncInBackground,
    stows.username,
    stows.ncPassword,
    stows.encPassword,
  ];

  Future<void> start() async {
    await Future.wait([for (final pref in _prefs) pref.waitUntilRead()]);
    for (final pref in _prefs) pref.addListener(_update);
    _update();
  }

  void _update() {
    if (_isRegistered == isUseful) return;
    _isRegistered = isUseful;
    // Also cancels on the first run, since the task outlives the app and may
    // have been registered by an earlier version
    isUseful ? register() : cancel();
  }

  void dispose() {
    for (final pref in _prefs) pref.removeListener(_update);
  }
}
