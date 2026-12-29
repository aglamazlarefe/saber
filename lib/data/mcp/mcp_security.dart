import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Limits that keep a local client from using up the tablet.
abstract final class McpLimits {
  static const maxBodyBytes = 256 * 1024;
  static const maxConcurrentRequests = 4;
  static const maxResultChars = 200 * 1024;
  static const maxTextCharsPerPage = 20 * 1024;
  static const maxTextCharsPerCall = 120 * 1024;

  /// Claude Code gives up on a tool that takes too long. What was read is
  /// cached, so the next search gets further.
  static const maxSearchTime = Duration(seconds: 25);

  /// For `view_page`. The image is sent as base64, which adds a third.
  static const maxImageBytes = 1024 * 1024;

  /// Larger PNGs are sent as JPEG instead.
  static const maxPngBytes = 400 * 1024;

  /// For `create_note`.
  static const maxNoteContentBytes = 200 * 1024;
  static const maxNotePages = 60;
  static const maxTitleChars = 100;

  /// File systems allow 255 bytes, and the app adds a suffix.
  static const maxNameBytes = 200;
  static const maxNotesPerHour = 20;
}

/// Token and request checks for the loopback server.
abstract final class McpSecurity {
  /// A new random token: 256 bits, URL-safe base64 without padding.
  static String newToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Whether [presented] equals [expected].
  ///
  /// Both values are hashed first so the comparison takes the same time
  /// whatever the input, and then compared without stopping early.
  static bool tokensMatch(String? presented, String expected) {
    if (expected.isEmpty || presented == null) return false;
    final a = sha256.convert(utf8.encode(presented)).bytes;
    final b = sha256.convert(utf8.encode(expected)).bytes;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  /// The token in an `Authorization: Bearer <token>` header, or null.
  static String? bearerToken(String? header) {
    if (header == null) return null;
    final match = RegExp(
      r'^Bearer\s+(\S+)$',
      caseSensitive: false,
    ).firstMatch(header.trim());
    return match?.group(1);
  }

  /// Only the loopback names, on the port the server is listening on.
  static bool isAllowedHost(String? host, int port) =>
      host == '127.0.0.1:$port' || host == 'localhost:$port';
}
