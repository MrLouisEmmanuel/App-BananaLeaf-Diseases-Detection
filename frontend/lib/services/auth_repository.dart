import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/auth_user.dart';

enum AuthErrorCode {
  invalidCredentials,
  lockedOut,
  usernameTaken,
  emailTaken,
  weakPassword,
  validationError,
  sessionExpired,
  wrongCurrentPassword,
  storageError,
}

class AuthException implements Exception {
  final AuthErrorCode code;
  final String message;
  final Duration? lockoutRemaining;

  const AuthException(
    this.code,
    this.message, {
    this.lockoutRemaining,
  });

  @override
  String toString() => message;
}

class LockoutStatus {
  final bool isLocked;
  final Duration remaining;
  final int failedAttempts;

  const LockoutStatus({
    required this.isLocked,
    required this.remaining,
    required this.failedAttempts,
  });

  static const LockoutStatus none = LockoutStatus(
    isLocked: false,
    remaining: Duration.zero,
    failedAttempts: 0,
  );
}

/// Abstraksi penyimpanan rahasia (Android Keystore / iOS Keychain) agar mudah diuji.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Implementasi produksi memakai `flutter_secure_storage`.
class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  FlutterSecureKeyValueStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Kontrak abstrak layanan autentikasi.
///
/// Memungkinkan perpindahan mulus dari:
/// - `LocalSecureAuthRepository` (Opsi Auth 1 — Prototipe Offline Aman)
/// ke:
/// - `FirebaseAuthRepository` (Opsi Auth 2 — Produksi Publik + Firebase App Check)
/// tanpa perlu mengubah halaman Sign-In, Sign-Up, maupun MainShellScreen.
abstract class AuthRepository {
  /// Memulihkan sesi aktif yang tersimpan aman secara lokal (offline-ready).
  Future<AuthUser?> getCurrentUser();

  /// Mendaftar akun baru dengan validasi lengkap & hash sandi aman.
  Future<AuthUser> signUp({
    required String fullName,
    required String username,
    required String email,
    required String password,
  });

  /// Masuk memakai Username ATAU Email + Kata Sandi (dengan proteksi brute-force).
  Future<AuthUser> signIn({
    required String identifier,
    required String password,
  });

  /// Mengubah kata sandi pengguna aktif (wajib verifikasi sandi lama + rotasi token).
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Memeriksa status lockout brute-force saat ini.
  Future<LockoutStatus> getLockoutStatus();

  /// Keluar dan menghapus seluruh token sesi dari secure storage & database.
  Future<void> signOut();
}
