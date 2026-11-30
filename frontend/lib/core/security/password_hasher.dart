import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// Utilitas kriptografi password (RFC 2898 PBKDF2-HMAC-SHA256).
///
/// Keamanan yang diterapkan:
/// - Salt acak kriptografis 32 byte (`Random.secure()`) unik per akun.
/// - 100.000 iterasi HMAC-SHA256 (key stretching untuk memperlambat brute-force offline).
/// - Dijalankan di background `Isolate.run` agar UI tidak macet saat login/register.
/// - Verifikasi memakai *constant-time comparison* untuk mencegah *timing attack*.
class PasswordHasher {
  PasswordHasher._();

  static const String algorithmId = 'pbkdf2_sha256';
  static const int defaultIterations = 100000;
  static const int saltLengthBytes = 32;
  static const int derivedKeyLengthBytes = 32;

  /// Menghasilkan salt acak kriptografis.
  static Uint8List generateSalt([int length = saltLengthBytes]) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  /// Menghasilkan token sesi acak berentropi tinggi (256-bit, URL-safe base64).
  static String generateSecureToken({int byteLength = 32}) {
    final bytes = generateSalt(byteLength);
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Menghasilkan hash SHA-256 dari token sesi (disimpan di DB agar token mentah
  /// hanya hidup di Secure Storage perangkat).
  static String hashSessionToken(String token) {
    return sha256.convert(utf8.encode(token)).toString();
  }

  /// Menghasilkan hash password format terstruktur:
  /// `pbkdf2_sha256$<iterations>$<base64Salt>$<base64Key>`
  static Future<String> hashPassword(
    String password, {
    int iterations = defaultIterations,
  }) async {
    final salt = generateSalt(saltLengthBytes);
    final key = await Isolate.run(
      () => deriveKey(
        passwordBytes: Uint8List.fromList(utf8.encode(password)),
        salt: salt,
        iterations: iterations,
        keyLength: derivedKeyLengthBytes,
      ),
    );
    return '$algorithmId\$$iterations\$${base64Encode(salt)}\$${base64Encode(key)}';
  }

  /// Memverifikasi password terhadap hash tersimpan dengan perbandingan constant-time.
  static Future<bool> verifyPassword(String password, String storedHash) async {
    final parts = storedHash.split('\$');
    if (parts.length != 4 || parts[0] != algorithmId) {
      return false;
    }

    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1000) {
      return false;
    }

    Uint8List salt;
    Uint8List expectedKey;
    try {
      salt = base64Decode(parts[2]);
      expectedKey = base64Decode(parts[3]);
    } catch (_) {
      return false;
    }

    final actualKey = await Isolate.run(
      () => deriveKey(
        passwordBytes: Uint8List.fromList(utf8.encode(password)),
        salt: salt,
        iterations: iterations,
        keyLength: expectedKey.length,
      ),
    );

    return constantTimeEquals(actualKey, expectedKey);
  }

  /// Menjalankan dummy PBKDF2 agar waktu respons akun tidak ditemukan tetap setara
  /// dengan akun yang ada (mitigasi timing-based Account Enumeration).
  static Future<void> runDummyWork({int iterations = defaultIterations}) async {
    final dummySalt = Uint8List.fromList(List<int>.filled(16, 0x5A));
    await Isolate.run(
      () => deriveKey(
        passwordBytes: Uint8List.fromList(utf8.encode('dummy-timing-pad')),
        salt: dummySalt,
        iterations: iterations,
        keyLength: derivedKeyLengthBytes,
      ),
    );
  }

  /// Implementasi murni RFC 2898 PBKDF2-HMAC-SHA256 (teruji terhadap RFC test vector).
  static Uint8List deriveKey({
    required Uint8List passwordBytes,
    required Uint8List salt,
    required int iterations,
    required int keyLength,
  }) {
    const hashLen = 32; // SHA-256 digest size
    final blockCount = (keyLength + hashLen - 1) ~/ hashLen;
    final hmac = Hmac(sha256, passwordBytes);
    final output = Uint8List(blockCount * hashLen);

    final saltWithIndex = Uint8List(salt.length + 4);
    saltWithIndex.setRange(0, salt.length, salt);

    for (int block = 1; block <= blockCount; block++) {
      saltWithIndex[salt.length] = (block >> 24) & 0xff;
      saltWithIndex[salt.length + 1] = (block >> 16) & 0xff;
      saltWithIndex[salt.length + 2] = (block >> 8) & 0xff;
      saltWithIndex[salt.length + 3] = block & 0xff;

      var u = Uint8List.fromList(hmac.convert(saltWithIndex).bytes);
      final t = Uint8List.fromList(u);

      for (int i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (int j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }

      output.setRange((block - 1) * hashLen, block * hashLen, t);
    }

    return Uint8List.sublistView(output, 0, keyLength);
  }

  /// Perbandingan byte berwaktu konstan (mencegah side-channel timing leak).
  static bool constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
