import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/nextcloud/background_sync.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  test('is only registered while logged in and turned on', () async {
    final calls = <String>[];
    final sync = BackgroundSync(
      register: () => calls.add('register'),
      cancel: () => calls.add('cancel'),
    );
    addTearDown(sync.dispose);

    // removes a task registered by an earlier version
    await sync.start();
    expect(calls, ['cancel']);
    calls.clear();

    stows.username.value = 'user';
    stows.ncPassword.value = 'password';
    expect(calls, isEmpty);
    stows.encPassword.value = 'password';
    expect(calls, ['register']);
    calls.clear();

    stows.syncInBackground.value = false;
    expect(calls, ['cancel']);
    stows.syncInBackground.value = true;
    expect(calls, ['cancel', 'register']);

    stows.username.value = '';
    expect(calls, ['cancel', 'register', 'cancel']);
  });
}
