import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:saber/data/backup/drive/drive_auth.dart';
import 'package:saber/data/backup/drive/drive_backup_store.dart';
import 'package:saber/data/backup/drive/drive_loopback.dart';
import 'package:saber/data/backup/remote_backup.dart';

import 'drive_fakes.dart';

Matcher throwsKind(RemoteBackupErrorKind kind) =>
    throwsA(isA<RemoteBackupException>().having((e) => e.kind, 'kind', kind));

void main() {
  group('Authorization URL', () {
    test('uses the S256 challenge from RFC 7636', () {
      expect(
        DriveAuth.codeChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('has every parameter', () {
      final url = DriveAuth.authorizationUrl(
        clientId: 'id',
        redirectUri: 'http://127.0.0.1:1234',
        state: 'the-state',
        verifier: 'the-verifier',
      );
      expect(url.origin, 'https://accounts.google.com');
      expect(url.path, '/o/oauth2/v2/auth');
      expect(url.queryParameters, {
        'client_id': 'id',
        'redirect_uri': 'http://127.0.0.1:1234',
        'response_type': 'code',
        'scope': 'https://www.googleapis.com/auth/drive.file',
        'state': 'the-state',
        'code_challenge': DriveAuth.codeChallenge('the-verifier'),
        'code_challenge_method': 'S256',
        'access_type': 'offline',
        'prompt': 'consent',
      });
    });

    test('random tokens are valid verifiers and differ', () {
      final token = DriveAuth.randomToken();
      expect(token, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(DriveAuth.randomToken(), isNot(token));
    });
  });

  group('Redirect handler', () {
    late DriveRedirectHandler handler;
    setUp(() => handler = .new(state: 's', turkish: true));

    Future<bool> isDone() => Future.any([
      handler.code.then((_) => true, onError: (_) => true),
      Future.delayed(Duration.zero, () => false),
    ]);

    test('ignores a wrong state and still accepts the right one', () async {
      expect(
        handler.handle('GET', Uri.parse('/?state=x&code=evil')).status,
        400,
      );
      expect(handler.handle('GET', Uri.parse('/?code=evil')).status, 400);
      expect(
        handler
            .handle('GET', Uri.parse('/?state=x&error=access_denied'))
            .status,
        400,
      );
      expect(await isDone(), isFalse);

      final response = handler.handle('GET', Uri.parse('/?state=s&code=good'));
      expect(response.status, 200);
      expect(response.body, contains('Saber uygulamasına dönün'));
      expect(await handler.code, 'good');
    });

    test(
      'a repeated redirect gets the same page and changes nothing',
      () async {
        final first = handler.handle('GET', Uri.parse('/?state=s&code=one'));
        final second = handler.handle('GET', Uri.parse('/?state=s&code=two'));
        final denied = handler.handle(
          'GET',
          Uri.parse('/?state=s&error=access_denied'),
        );
        expect(second, first);
        expect(denied, first);
        expect(await handler.code, 'one');
      },
    );

    test('ignores other paths, methods and broken queries', () async {
      expect(handler.handle('GET', Uri.parse('/favicon.ico')).status, 404);
      expect(handler.handle('POST', Uri.parse('/?state=s&code=c')).status, 405);
      expect(handler.handle('GET', Uri.parse('/?state=s')).status, 400);
      expect(handler.handle('GET', Uri.parse('/?state=%FF')).status, 400);
      expect(await isDone(), isFalse);
    });

    test('denied consent cancels', () async {
      handler.handle('GET', Uri.parse('/?state=s&error=access_denied'));
      await expectLater(handler.code, throwsKind(.cancelled));
    });

    test('is served on loopback', () async {
      final loopback = await HttpDriveLoopback.bind(handler);
      addTearDown(loopback.close);
      final socket = await Socket.connect('127.0.0.1', loopback.port);
      addTearDown(socket.destroy);
      socket.write('GET /?state=s&code=c HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n');
      final response = await utf8.decodeStream(socket);
      expect(response, startsWith('HTTP/1.1 200'));
      expect(response, contains('<html lang="tr">'));
      expect(await handler.code, 'c');
    });
  });

  group('Sign-in', () {
    late FakeGoogle google;
    late MemoryStorage storage;
    late FakeLoopback loopback;
    late DriveRedirectHandler handler;
    late Uri launched;

    setUp(() {
      google = .new();
      storage = .new();
      loopback = .new();
    });

    /// [redirect] gets the state and returns the query of the redirect.
    DriveBackupStore create({
      String Function(String state)? redirect,
      Duration signInTimeout = const Duration(minutes: 10),
      void Function()? onLaunch,
    }) => createStore(
      storage: storage,
      client: google.client,
      signInTimeout: signInTimeout,
      bindLoopback: (h) async {
        handler = h;
        return loopback;
      },
      launchBrowser: (url) async {
        launched = url;
        if (redirect != null) {
          final query = redirect(url.queryParameters['state']!);
          handler.handle('GET', Uri.parse('/?$query'));
        }
        onLaunch?.call();
        return true;
      },
    );

    test('exchanges the code and keeps the sign-in', () async {
      final store = create(redirect: (state) => 'state=$state&code=the-code');
      await store.signIn();

      expect(store.account.value, 'user@example.com');
      expect(storage.values, {
        DriveAuth.refreshTokenKey: 'refresh-new',
        DriveAuth.accountKey: 'user@example.com',
      });
      expect(loopback.isClosed, isTrue);

      final fields = google.to('POST', '/token').single.bodyFields;
      expect(fields['code'], 'the-code');
      expect(fields['redirect_uri'], 'http://127.0.0.1:54321');
      expect(fields['client_id'], 'client-id');
      expect(fields['client_secret'], 'client-secret');
      expect(
        DriveAuth.codeChallenge(fields['code_verifier']!),
        launched.queryParameters['code_challenge'],
      );
      expect(launched.queryParameters['redirect_uri'], fields['redirect_uri']);
    });

    test('denied consent stores nothing', () async {
      final store = create(
        redirect: (state) => 'state=$state&error=access_denied',
      );
      await expectLater(store.signIn(), throwsKind(.cancelled));
      expect(storage.values, isEmpty);
      expect(store.account.value, isNull);
      expect(google.requests, isEmpty);
      expect(loopback.isClosed, isTrue);
    });

    test('unticked Drive access counts as cancelled', () async {
      google.intercept = (request) async => request.url.path == '/token'
          ? FakeGoogle.json({
              'access_token': 'a',
              'refresh_token': 'r',
              'scope': 'openid',
            })
          : null;
      final store = create(redirect: (state) => 'state=$state&code=c');
      await expectLater(store.signIn(), throwsKind(.cancelled));
      expect(storage.values, isEmpty);
    });

    test('can be cancelled', () async {
      late final DriveBackupStore store;
      store = create(onLaunch: () => Timer.run(() => store.cancelSignIn()));
      await expectLater(store.signIn(), throwsKind(.cancelled));
      expect(loopback.isClosed, isTrue);

      // A late redirect must not sign in any more.
      handler.handle('GET', Uri.parse('/?state=${handler.state}&code=late'));
      await pumpEventQueue();
      expect(google.requests, isEmpty);
      expect(storage.values, isEmpty);
    });

    test('times out', () async {
      final store = create(signInTimeout: const Duration(milliseconds: 20));
      await expectLater(store.signIn(), throwsKind(.cancelled));
      expect(loopback.isClosed, isTrue);
    });

    test('a second attempt cancels the first', () async {
      final store = create();
      final first = expectLater(store.signIn(), throwsKind(.cancelled));
      await pumpEventQueue();
      final second = store.signIn();
      await first;
      await pumpEventQueue();
      handler.handle('GET', Uri.parse('/?state=${handler.state}&code=c'));
      await second;
      expect(store.account.value, 'user@example.com');
    });
  });

  group('Tokens', () {
    late FakeGoogle google;
    late MemoryStorage storage;

    setUp(() {
      google = .new();
      storage = .signedIn();
    });

    test('are reused, then refreshed before they expire', () async {
      var now = DateTime.utc(2026, 12, 28);
      final store = createStore(
        storage: storage,
        client: google.client,
        now: () => now,
      );
      await store.list();
      await store.list();
      expect(google.to('POST', '/token'), hasLength(1));
      expect(google.to('POST', '/token').single.bodyFields, {
        'grant_type': 'refresh_token',
        'refresh_token': 'refresh-1',
        'client_id': 'client-id',
        'client_secret': 'client-secret',
      });

      now = now.add(const Duration(minutes: 56));
      await store.list();
      expect(google.to('POST', '/token'), hasLength(2));
      expect(google.requests.last.headers['Authorization'], 'Bearer access-2');
    });

    test('are refreshed once for simultaneous calls', () async {
      final store = createStore(storage: storage, client: google.client);
      await Future.wait([store.list(), store.list(), store.list()]);
      expect(google.to('POST', '/token'), hasLength(1));
    });

    test('are refreshed after a 401', () async {
      google.intercept = (request) async =>
          request.headers['Authorization'] == 'Bearer access-1'
          ? FakeGoogle.error(401, 'authError')
          : null;
      final store = createStore(storage: storage, client: google.client);
      expect(await store.list(), isEmpty);
      expect(google.to('POST', '/token'), hasLength(2));
    });

    test('invalid_grant clears the sign-in', () async {
      google.intercept = (request) async => request.url.path == '/token'
          ? FakeGoogle.json({'error': 'invalid_grant'}, 400)
          : null;
      final store = createStore(storage: storage, client: google.client);
      await pumpEventQueue();
      expect(store.account.value, 'user@example.com');

      await expectLater(store.list(), throwsKind(.signInNeeded));
      expect(storage.values, isEmpty);
      expect(store.account.value, isNull);
    });

    test('a network error keeps the sign-in', () async {
      final sleeps = <Duration>[];
      google.intercept = (_) => throw http.ClientException('offline');
      final store = createStore(
        storage: storage,
        client: google.client,
        sleeps: sleeps,
      );
      await expectLater(store.list(), throwsKind(.network));
      expect(storage.values[DriveAuth.refreshTokenKey], 'refresh-1');
      expect(sleeps, hasLength(5));
      expect(sleeps.last, greaterThanOrEqualTo(const Duration(seconds: 16)));
    });

    test('are never part of an exception', () async {
      google.intercept = (request) => throw http.ClientException(
        'refresh-1 client-secret',
        Uri.parse('https://example.com/refresh-1'),
      );
      final store = createStore(storage: storage, client: google.client);
      await expectLater(
        store.list(),
        throwsA(
          isA<RemoteBackupException>().having(
            (e) => '$e',
            'text',
            allOf(isNot(contains('refresh-1')), isNot(contains('secret'))),
          ),
        ),
      );
    });

    test('sign-out clears them even if revoking fails', () async {
      google.intercept = (request) async {
        expect(request.url.path, '/revoke');
        expect(request.bodyFields, {'token': 'refresh-1'});
        expect(storage.values, isEmpty);
        throw http.ClientException('offline');
      };
      final store = createStore(storage: storage, client: google.client);
      await pumpEventQueue();
      await store.signOut();
      expect(store.account.value, isNull);
      expect(google.requests, hasLength(1));
      await expectLater(store.list(), throwsKind(.signInNeeded));
    });
  });

  test('is not configured without a client id', () async {
    final google = FakeGoogle();
    final store = createStore(
      storage: MemoryStorage.signedIn(),
      client: google.client,
      clientId: '',
    );
    expect(store.isConfigured, isFalse);
    await expectLater(store.signIn(), throwsKind(.other));
    expect(google.requests, isEmpty);
  });
}
