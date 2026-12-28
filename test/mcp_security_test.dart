import 'package:flutter_test/flutter_test.dart';
import 'package:saber/data/mcp/mcp_security.dart';

void main() {
  group('McpSecurity', () {
    test('new tokens are 256 bits of URL-safe base64, and differ', () {
      final a = McpSecurity.newToken();
      final b = McpSecurity.newToken();
      expect(a, isNot(b));
      expect(a.length, 43); // 32 bytes, base64url without padding
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(a), isTrue);
    });

    test('tokensMatch compares the whole value', () {
      expect(McpSecurity.tokensMatch('abc', 'abc'), isTrue);
      expect(McpSecurity.tokensMatch('abd', 'abc'), isFalse);
      expect(McpSecurity.tokensMatch('abcd', 'abc'), isFalse);
      expect(McpSecurity.tokensMatch('ab', 'abc'), isFalse);
      expect(McpSecurity.tokensMatch(null, 'abc'), isFalse);
      // An unset token never matches, even an empty one.
      expect(McpSecurity.tokensMatch('', ''), isFalse);
    });

    test('bearerToken reads only a single Bearer value', () {
      expect(McpSecurity.bearerToken('Bearer abc'), 'abc');
      expect(McpSecurity.bearerToken('bearer abc'), 'abc');
      expect(McpSecurity.bearerToken('Basic abc'), isNull);
      expect(McpSecurity.bearerToken('Bearer a b'), isNull);
      expect(McpSecurity.bearerToken('Bearer '), isNull);
      expect(McpSecurity.bearerToken(null), isNull);
    });

    test('only loopback host names on the right port are allowed', () {
      expect(McpSecurity.isAllowedHost('127.0.0.1:8766', 8766), isTrue);
      expect(McpSecurity.isAllowedHost('localhost:8766', 8766), isTrue);
      expect(McpSecurity.isAllowedHost('127.0.0.1:8767', 8766), isFalse);
      expect(McpSecurity.isAllowedHost('evil.example:8766', 8766), isFalse);
      expect(McpSecurity.isAllowedHost('127.0.0.1', 8766), isFalse);
      expect(McpSecurity.isAllowedHost(null, 8766), isFalse);
    });
  });
}
