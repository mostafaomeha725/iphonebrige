import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import '../constants/app_constants.dart';

/// Cryptographic utilities for pairing tokens, HMAC signing, and replay protection.
class CryptoService {
  final Random _secureRandom = Random.secure();

  /// Generates a cryptographically secure URL-safe random token (32 bytes / 256 bits).
  String generateSecureToken({int byteLength = 32}) {
    final bytes = List<int>.generate(byteLength, (_) => _secureRandom.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Generates a short random nonce for individual message frames.
  String generateNonce() => generateSecureToken(byteLength: 12);

  /// Computes HMAC-SHA256 signature over canonical payload fields.
  String signPayload({
    required String secretToken,
    required String messageId,
    required String type,
    required int timestampMs,
    required String nonce,
    required String bodyJson,
  }) {
    final canonical = '$messageId|$type|$timestampMs|$nonce|$bodyJson';
    final key = utf8.encode(secretToken);
    final bytes = utf8.encode(canonical);
    final hmacSha256 = Hmac(sha256, key);
    return hmacSha256.convert(bytes).toString();
  }

  /// Constant-time string comparison to prevent timing side-channels.
  bool verifySignature({
    required String secretToken,
    required String messageId,
    required String type,
    required int timestampMs,
    required String nonce,
    required String bodyJson,
    required String providedSignature,
  }) {
    final expected = signPayload(
      secretToken: secretToken,
      messageId: messageId,
      type: type,
      timestampMs: timestampMs,
      nonce: nonce,
      bodyJson: bodyJson,
    );
    if (expected.length != providedSignature.length) return false;
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected.codeUnitAt(i) ^ providedSignature.codeUnitAt(i);
    }
    return diff == 0;
  }
}

/// Sliding-window replay protection cache.
class ReplayProtector {
  final int windowMs;
  final Map<String, int> _seenNonces = {};

  ReplayProtector({this.windowMs = AppConstants.replayWindowMs});

  /// Returns true if the message timestamp is fresh and the nonce has not been seen.
  bool validateAndRecord({
    required String messageId,
    required String nonce,
    required int timestampMs,
    int? nowMs,
  }) {
    final currentMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    if ((currentMs - timestampMs).abs() > windowMs) {
      return false;
    }
    _pruneExpired(currentMs);
    final cacheKey = '$messageId:$nonce';
    if (_seenNonces.containsKey(cacheKey)) {
      return false;
    }
    _seenNonces[cacheKey] = timestampMs;
    return true;
  }

  void _pruneExpired(int currentMs) {
    _seenNonces.removeWhere((_, ts) => (currentMs - ts).abs() > windowMs);
  }

  void clear() => _seenNonces.clear();
}
