import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/data/flavor_config.dart';
import 'package:saber/data/mcp/mcp_service.dart';
import 'package:saber/data/prefs.dart';

import 'utils/test_mock_channel_handlers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupMockPathProvider();
  setupMockFlutterSecureStorage();
  FlavorConfig.setup();

  setUpAll(() async {
    HttpOverrides.global = null;
    await FileManager.init();
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    stows.mcpPort.value = socket.port;
    await socket.close();
  });

  tearDown(() async {
    await McpService.stop();
    McpService.idleLimit = McpService.defaultIdleLimit;
  });

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  Future<int> ping({String? token}) async {
    final client = HttpClient();
    try {
      final request = await client.post(
        '127.0.0.1',
        stows.mcpPort.value,
        '/mcp',
      );
      request.headers
        ..contentType = ContentType.json
        ..set('accept', 'application/json, text/event-stream')
        ..set('authorization', 'Bearer ${token ?? stows.mcpToken.value}');
      request.write(jsonEncode({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}));
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode;
    } finally {
      client.close(force: true);
    }
  }

  test('turns off after 15 minutes by default', () {
    expect(McpService.idleLimit, const Duration(minutes: 15));
  });

  test('turns itself off when idle, but not while it is used', () async {
    McpService.idleLimit = const Duration(milliseconds: 1500);
    await McpService.start();
    expect(McpService.isRunning.value, isTrue);

    await wait(1000);
    expect(await ping(), 200);
    await wait(1000);
    expect(McpService.isRunning.value, isTrue, reason: 'It was just used');

    await wait(1500);
    expect(McpService.isRunning.value, isFalse);
    expect(McpService.stoppedWhenIdle.value, isTrue);
    expect(stows.mcpEnabled.value, isFalse);
    await expectLater(ping(), throwsA(isA<SocketException>()));

    await McpService.start();
    expect(McpService.isRunning.value, isTrue);
    expect(McpService.stoppedWhenIdle.value, isFalse);
  });

  test('requests without the token do not keep it on', () async {
    McpService.idleLimit = const Duration(milliseconds: 1500);
    await McpService.start();
    await wait(1000);
    expect(await ping(token: 'wrong'), 401);
    await wait(1000);
    expect(McpService.isRunning.value, isFalse);
  });

  test('turning it off by hand is not reported as idle', () async {
    await McpService.start();
    await McpService.stop();
    expect(McpService.stoppedWhenIdle.value, isFalse);
  });
}
