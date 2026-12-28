import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:saber/data/backup/drive/drive_http.dart';
import 'package:saber/data/backup/drive/drive_loopback.dart';
import 'package:saber/data/backup/remote_backup.dart';

/// Where the sign-in is kept between runs.
abstract interface class DriveStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class const SecureDriveStorage() implements DriveStorage {
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Signs in to Google with the system browser and hands out access tokens.
class DriveAuth {
  new({
    required this.clientId,
    required this.clientSecret,
    required this._http,
    required this._storage,
    required this._now,
    required this._launchBrowser,
    required this._isTurkish,
    this._bindLoopback = HttpDriveLoopback.bind,
    this._waitUntilForeground = waitUntilForeground,
    this.signInTimeout = const Duration(minutes: 10),
  });

  static const scope = 'https://www.googleapis.com/auth/drive.file';

  static const refreshTokenKey = 'driveRefreshToken';
  static const accountKey = 'driveAccount';
  static const folderIdKey = 'driveFolderId';

  /// Tokens are renewed this long before they expire.
  static const _expiryMargin = Duration(minutes: 5);

  static final _tokenUri = Uri.https('oauth2.googleapis.com', '/token');
  static final _revokeUri = Uri.https('oauth2.googleapis.com', '/revoke');
  static final _log = Logger('DriveAuth');

  final String clientId;
  final String clientSecret;
  final Duration signInTimeout;

  final DriveHttp _http;
  final DriveStorage _storage;
  final DateTime Function() _now;
  final Future<bool> Function(Uri url) _launchBrowser;
  final bool Function() _isTurkish;
  final Future<DriveLoopback> Function(DriveRedirectHandler) _bindLoopback;
  final Future<void> Function() _waitUntilForeground;

  final account = ValueNotifier<String?>(null);

  _SignInAttempt? _attempt;
  _AccessToken? _accessToken;
  ({String refreshToken, Future<String> result})? _refreshing;

  /// Increases when the sign-in changes, so that slower work can notice.
  var _generation = 0;

  Future<void> loadAccount() async {
    final generation = _generation;
    try {
      final hasToken = await _storage.read(refreshTokenKey) != null;
      final name = hasToken ? await _storage.read(accountKey) : null;
      if (generation == _generation) account.value = name;
    } catch (e) {
      _log.warning('Failed to load the account: ${e.runtimeType}');
    }
  }

  Future<void> signIn() async {
    cancelSignIn();
    final attempt = _attempt = _SignInAttempt();
    final timer = Timer(signInTimeout, () => attempt.cancel('Timed out'));
    DriveLoopback? loopback;
    try {
      final verifier = randomToken();
      final handler = DriveRedirectHandler(
        state: randomToken(),
        turkish: _isTurkish(),
      );
      loopback = await _bindLoopback(handler);
      attempt.throwIfCancelled();

      final redirectUri = 'http://127.0.0.1:${loopback.port}';
      final url = authorizationUrl(
        clientId: clientId,
        redirectUri: redirectUri,
        state: handler.state,
        verifier: verifier,
      );
      if (!await attempt.race(_launchBrowser(url))) {
        throw const RemoteBackupException(.other, 'No browser');
      }
      final code = await attempt.race(handler.code);

      // Android may block the network of apps in the background.
      await attempt.race(_waitUntilForeground());

      final token = await attempt.race(
        _exchangeCode(code, verifier: verifier, redirectUri: redirectUri),
      );
      final name = await attempt.race(_fetchAccount(token.value));

      attempt.commit();
      _generation++;
      await _storage.delete(folderIdKey);
      await _storage.write(accountKey, name);
      await _storage.write(refreshTokenKey, token.refreshToken);
      _accessToken = token;
      account.value = name;
    } finally {
      timer.cancel();
      if (loopback != null) unawaited(loopback.close());
      if (identical(_attempt, attempt)) _attempt = null;
    }
  }

  void cancelSignIn() => _attempt?.cancel('Cancelled');

  /// Clears the sign-in on this device first, so that this succeeds offline.
  Future<void> signOut() async {
    cancelSignIn();
    String? refreshToken;
    try {
      refreshToken = await _storage.read(refreshTokenKey);
    } finally {
      await _clear();
    }
    if (refreshToken == null) return;
    try {
      final response = await _postForm(_revokeUri, {
        'token': refreshToken,
      }, retry: false);
      if (response.statusCode != 200) {
        _log.warning('Failed to revoke: HTTP ${response.statusCode}');
      }
    } on RemoteBackupException catch (e) {
      _log.warning('Failed to revoke', e);
    }
  }

  /// Returns a token that is valid for at least a few more minutes.
  ///
  /// The refresh token is read each time because another isolate may have
  /// signed out in the meantime.
  Future<String> accessToken() async {
    final refreshToken = await _storage.read(refreshTokenKey);
    if (refreshToken == null) {
      _accessToken = null;
      account.value = null;
      throw const RemoteBackupException(.signInNeeded);
    }

    final cached = _accessToken;
    if (cached != null &&
        cached.refreshToken == refreshToken &&
        _now().isBefore(cached.expiresAt.subtract(_expiryMargin))) {
      return cached.value;
    }

    final running = _refreshing;
    if (running != null && running.refreshToken == refreshToken) {
      return running.result;
    }
    final result = _refresh(refreshToken);
    final refreshing = (refreshToken: refreshToken, result: result);
    _refreshing = refreshing;
    try {
      return await result;
    } finally {
      if (_refreshing == refreshing) _refreshing = null;
    }
  }

  /// Makes [accessToken] fetch a new token if [token] is still the current one.
  void invalidate(String token) {
    if (_accessToken?.value == token) _accessToken = null;
  }

  Future<String> _refresh(String refreshToken) async {
    final generation = _generation;
    final response = await _postForm(_tokenUri, {
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
    });
    if (response.statusCode != 200) {
      final error = _tokenException(response);
      if (error.kind == .signInNeeded &&
          await _storage.read(refreshTokenKey) == refreshToken) {
        await _clear();
      }
      throw error;
    }

    final json = decodeJsonObject(response);
    var newRefreshToken = refreshToken;
    final rotated = json?['refresh_token'];
    if (generation != _generation) {
      throw const RemoteBackupException(.signInNeeded, 'Sign-in changed');
    }
    if (rotated is String && rotated.isNotEmpty && rotated != refreshToken) {
      newRefreshToken = rotated;
      await _storage.write(refreshTokenKey, rotated);
    }
    return (_accessToken = _parseAccessToken(json, newRefreshToken)).value;
  }

  Future<_AccessToken> _exchangeCode(
    String code, {
    required String verifier,
    required String redirectUri,
  }) async {
    final response = await _postForm(_tokenUri, {
      'grant_type': 'authorization_code',
      'code': code,
      'code_verifier': verifier,
      'redirect_uri': redirectUri,
      'client_id': clientId,
      if (clientSecret.isNotEmpty) 'client_secret': clientSecret,
    });
    if (response.statusCode != 200) throw _tokenException(response);

    final json = decodeJsonObject(response);
    final granted = json?['scope'];
    if (granted is String && !granted.split(' ').contains(scope)) {
      throw const RemoteBackupException(.cancelled, 'Drive access not granted');
    }
    final refreshToken = json?['refresh_token'];
    if (refreshToken is! String || refreshToken.isEmpty) {
      throw const RemoteBackupException(.other, 'No refresh token');
    }
    return _parseAccessToken(json, refreshToken);
  }

  Future<String> _fetchAccount(String token) async {
    final response = await _http.sendRetrying(
      'GET',
      Uri.https('www.googleapis.com', '/drive/v3/about', {
        'fields': 'user(emailAddress,displayName)',
      }),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode != 200) throw driveException(response);
    final user = decodeJsonObject(response)?['user'];
    if (user is Map) {
      for (final name in [user['emailAddress'], user['displayName']]) {
        if (name is String && name.isNotEmpty) return name;
      }
    }
    return 'Google Drive';
  }

  _AccessToken _parseAccessToken(
    Map<String, Object?>? json,
    String refreshToken,
  ) {
    final value = json?['access_token'];
    final expiresIn = json?['expires_in'];
    if (value is! String || value.isEmpty) {
      throw const RemoteBackupException(.other, 'No access token');
    }
    return .new(
      value: value,
      refreshToken: refreshToken,
      expiresAt: _now().add(
        Duration(seconds: expiresIn is num ? expiresIn.toInt() : 3600),
      ),
    );
  }

  Future<http.Response> _postForm(
    Uri uri,
    Map<String, String> fields, {
    bool retry = true,
  }) {
    const headers = {'Content-Type': 'application/x-www-form-urlencoded'};
    final body = utf8.encode(Uri(queryParameters: fields).query);
    return retry
        ? _http.sendRetrying('POST', uri, headers: headers, body: body)
        : _http.send(
            'POST',
            uri,
            headers: headers,
            body: body,
            timeout: const Duration(seconds: 15),
          );
  }

  Future<void> _clear() async {
    _generation++;
    _accessToken = null;
    account.value = null;
    // The token goes first, since it is what makes this device signed in.
    await _storage.delete(refreshTokenKey);
    await _storage.delete(accountKey);
    await _storage.delete(folderIdKey);
  }

  static RemoteBackupException _tokenException(http.Response response) {
    final error = decodeJsonObject(response)?['error'];
    return .new(switch (error) {
      'invalid_grant' || 'unauthorized_client' => .signInNeeded,
      _ when isTransient(response) => .network,
      _ => .other,
    }, 'HTTP ${response.statusCode}${error is String ? ' $error' : ''}');
  }

  static Uri authorizationUrl({
    required String clientId,
    required String redirectUri,
    required String state,
    required String verifier,
  }) => .https('accounts.google.com', '/o/oauth2/v2/auth', {
    'client_id': clientId,
    'redirect_uri': redirectUri,
    'response_type': 'code',
    'scope': scope,
    'state': state,
    'code_challenge': codeChallenge(verifier),
    'code_challenge_method': 'S256',
    'access_type': 'offline',
    'prompt': 'consent',
  });

  static String codeChallenge(String verifier) => base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');

  /// 256 random bits as 43 characters that are safe in a URL.
  static String randomToken() {
    final random = Random.secure();
    return base64Url
        .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
        .replaceAll('=', '');
  }
}

/// Completes once the app is visible, e.g. next to the browser or in front.
Future<void> waitUntilForeground() {
  bool isVisible(AppLifecycleState? state) =>
      state == null || state == .resumed || state == .inactive;

  if (isVisible(WidgetsBinding.instance.lifecycleState)) return Future.value();
  final completer = Completer<void>();
  late final AppLifecycleListener listener;
  listener = AppLifecycleListener(
    onStateChange: (state) {
      if (completer.isCompleted || !isVisible(state)) return;
      completer.complete();
      listener.dispose();
    },
  );
  return completer.future;
}

class _AccessToken {
  const new({
    required this.value,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String value;
  final String refreshToken;
  final DateTime expiresAt;
}

class _SignInAttempt {
  new() {
    _cancelled.future.ignore();
  }

  final _cancelled = Completer<Never>();
  var _isCommitted = false;

  void cancel(String reason) {
    if (_isCommitted || _cancelled.isCompleted) return;
    _cancelled.completeError(RemoteBackupException(.cancelled, reason));
  }

  void throwIfCancelled() {
    if (_cancelled.isCompleted) {
      throw const RemoteBackupException(.cancelled);
    }
  }

  /// From here on the sign-in can't be cancelled any more.
  void commit() {
    throwIfCancelled();
    _isCommitted = true;
  }

  Future<T> race<T>(Future<T> work) => Future.any<T>([_cancelled.future, work]);
}
