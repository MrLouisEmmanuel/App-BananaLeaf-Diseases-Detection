import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../core/security/auth_validators.dart';
import '../core/security/password_hasher.dart';
import '../models/auth_user.dart';
import 'auth_repository.dart';

/// Implementasi Opsi Auth 1: Local Secure Auth (Prototipe 100% Offline, Siap Swap ke Firebase).
///
/// Kontrol keamanan yang diterapkan:
/// 1. PBKDF2-HMAC-SHA256 (100.000 iterasi, random salt 32-byte) di Isolate.
/// 2. Anti Account Enumeration: pesan error login generik + dummy PBKDF2 work jika akun tidak ada.
/// 3. Brute-Force Exponential Lockout disimpan di Secure Storage (tahan restart aplikasi).
/// 4. Token sesi 256-bit acak disimpan di Android Keystore / iOS Keychain (hash SHA-256 di DB).
/// 5. Parameterized SQL queries di seluruh akses database (anti SQL injection).
class LocalSecureAuthRepository implements AuthRepository {
  LocalSecureAuthRepository({
    SecureKeyValueStore? secureStore,
    this.customDbPath,
    this.databaseFactoryOverride,
    this.pbkdf2Iterations = PasswordHasher.defaultIterations,
    this.sessionDuration = const Duration(days: 30),
    DateTime Function()? clock,
  })  : _secureStore = secureStore ?? FlutterSecureKeyValueStore(),
        _clock = clock ?? DateTime.now;

  static final LocalSecureAuthRepository instance = LocalSecureAuthRepository();

  static const String _dbName = 'leafscan_auth.db';
  static const int _dbVersion = 1;
  static const String _usersTable = 'users';

  static const String _keySessionToken = 'leafscan_auth_session_token';
  static const String _keySessionUserId = 'leafscan_auth_session_uid';
  static const String _keySessionExpiresAt = 'leafscan_auth_session_exp';
  static const String _keyFailedAttempts = 'leafscan_auth_failed_attempts';
  static const String _keyLockoutUntil = 'leafscan_auth_lockout_until';

  static const String _genericSignInError =
      'Username/email atau kata sandi tidak valid.';

  final SecureKeyValueStore _secureStore;
  final String? customDbPath;
  final DatabaseFactory? databaseFactoryOverride;
  final int pbkdf2Iterations;
  final Duration sessionDuration;
  final DateTime Function() _clock;

  Database? _db;

  Future<Database> get _database async {
    if (_db != null && _db!.isOpen) return _db!;

    final factory = databaseFactoryOverride ?? databaseFactory;
    final dbPath =
        customDbPath ?? p.join(await factory.getDatabasesPath(), _dbName);

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_usersTable (
              id TEXT PRIMARY KEY,
              full_name TEXT NOT NULL,
              username TEXT NOT NULL,
              username_normalized TEXT NOT NULL UNIQUE,
              email TEXT NOT NULL,
              email_normalized TEXT NOT NULL UNIQUE,
              password_hash TEXT NOT NULL,
              active_session_hash TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
        },
      ),
    );
    return _db!;
  }

  @override
  Future<LockoutStatus> getLockoutStatus() async {
    final attemptsStr = await _secureStore.read(_keyFailedAttempts);
    final lockoutStr = await _secureStore.read(_keyLockoutUntil);

    final attempts = int.tryParse(attemptsStr ?? '') ?? 0;
    final lockoutUntilMs = int.tryParse(lockoutStr ?? '');
    if (lockoutUntilMs == null) {
      return LockoutStatus(
        isLocked: false,
        remaining: Duration.zero,
        failedAttempts: attempts,
      );
    }

    final now = _clock().toUtc();
    final until = DateTime.fromMillisecondsSinceEpoch(lockoutUntilMs, isUtc: true);
    if (until.isAfter(now)) {
      return LockoutStatus(
        isLocked: true,
        remaining: until.difference(now),
        failedAttempts: attempts,
      );
    }

    return LockoutStatus(
      isLocked: false,
      remaining: Duration.zero,
      failedAttempts: attempts,
    );
  }

  Future<LockoutStatus> _recordFailedAttempt() async {
    final current = await getLockoutStatus();
    final nextAttempts = current.failedAttempts + 1;
    await _secureStore.write(_keyFailedAttempts, nextAttempts.toString());

    Duration? lockDuration;
    if (nextAttempts >= 10) {
      lockDuration = const Duration(minutes: 15);
    } else if (nextAttempts >= 8) {
      lockDuration = const Duration(minutes: 2);
    } else if (nextAttempts >= 5) {
      lockDuration = const Duration(seconds: 30);
    }

    if (lockDuration != null) {
      final until = _clock().toUtc().add(lockDuration);
      await _secureStore.write(
        _keyLockoutUntil,
        until.millisecondsSinceEpoch.toString(),
      );
      return LockoutStatus(
        isLocked: true,
        remaining: lockDuration,
        failedAttempts: nextAttempts,
      );
    }

    return LockoutStatus(
      isLocked: false,
      remaining: Duration.zero,
      failedAttempts: nextAttempts,
    );
  }

  Future<void> _resetFailedAttempts() async {
    await _secureStore.delete(_keyFailedAttempts);
    await _secureStore.delete(_keyLockoutUntil);
  }

  Future<void> _establishSession(String userId) async {
    final token = PasswordHasher.generateSecureToken(byteLength: 32);
    final tokenHash = PasswordHasher.hashSessionToken(token);
    final expiresAt = _clock().toUtc().add(sessionDuration);

    final db = await _database;
    await db.update(
      _usersTable,
      {
        'active_session_hash': tokenHash,
        'updated_at': _clock().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );

    await _secureStore.write(_keySessionToken, token);
    await _secureStore.write(_keySessionUserId, userId);
    await _secureStore.write(
      _keySessionExpiresAt,
      expiresAt.millisecondsSinceEpoch.toString(),
    );
  }

  @override
  Future<AuthUser?> getCurrentUser() async {
    try {
      final token = await _secureStore.read(_keySessionToken);
      final userId = await _secureStore.read(_keySessionUserId);
      final expStr = await _secureStore.read(_keySessionExpiresAt);

      if (token == null || userId == null || expStr == null) {
        return null;
      }

      final expMs = int.tryParse(expStr);
      if (expMs == null) {
        await _clearLocalSessionOnly();
        return null;
      }

      final expiresAt = DateTime.fromMillisecondsSinceEpoch(expMs, isUtc: true);
      if (_clock().toUtc().isAfter(expiresAt)) {
        await signOut();
        return null;
      }

      final db = await _database;
      final rows = await db.query(
        _usersTable,
        where: 'id = ?',
        whereArgs: [userId],
        limit: 1,
      );
      if (rows.isEmpty) {
        await _clearLocalSessionOnly();
        return null;
      }

      final storedHash = rows.first['active_session_hash']?.toString();
      final actualHash = PasswordHasher.hashSessionToken(token);
      if (storedHash == null || storedHash != actualHash) {
        await _clearLocalSessionOnly();
        return null;
      }

      return AuthUser.fromDbMap(rows.first);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AuthUser> signUp({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    final nameErr = AuthValidators.validateFullName(fullName);
    if (nameErr != null) {
      throw AuthException(AuthErrorCode.validationError, nameErr);
    }
    final userErr = AuthValidators.validateUsername(username);
    if (userErr != null) {
      throw AuthException(AuthErrorCode.validationError, userErr);
    }
    final emailErr = AuthValidators.validateEmail(email);
    if (emailErr != null) {
      throw AuthException(AuthErrorCode.validationError, emailErr);
    }
    final passErr = AuthValidators.validateNewPassword(
      password,
      username: username,
      email: email,
    );
    if (passErr != null) {
      throw AuthException(AuthErrorCode.weakPassword, passErr);
    }

    final cleanName = AuthValidators.sanitizeFullName(fullName);
    final cleanUsername = username.trim();
    final normUsername = AuthValidators.normalizeUsername(cleanUsername);
    final normEmail = AuthValidators.normalizeEmail(email);

    final db = await _database;

    final existingUser = await db.query(
      _usersTable,
      columns: ['id'],
      where: 'username_normalized = ?',
      whereArgs: [normUsername],
      limit: 1,
    );
    if (existingUser.isNotEmpty) {
      throw const AuthException(
        AuthErrorCode.usernameTaken,
        'Username tersebut sudah digunakan. Silakan pilih username lain.',
      );
    }

    final existingEmail = await db.query(
      _usersTable,
      columns: ['id'],
      where: 'email_normalized = ?',
      whereArgs: [normEmail],
      limit: 1,
    );
    if (existingEmail.isNotEmpty) {
      throw const AuthException(
        AuthErrorCode.emailTaken,
        'Email tersebut sudah terdaftar. Silakan masuk atau gunakan email lain.',
      );
    }

    final passwordHash = await PasswordHasher.hashPassword(
      password,
      iterations: pbkdf2Iterations,
    );
    final now = _clock().toUtc();
    final userId = 'usr_${PasswordHasher.generateSecureToken(byteLength: 12)}';

    await db.insert(_usersTable, {
      'id': userId,
      'full_name': cleanName,
      'username': cleanUsername,
      'username_normalized': normUsername,
      'email': normEmail,
      'email_normalized': normEmail,
      'password_hash': passwordHash,
      'active_session_hash': null,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });

    await _resetFailedAttempts();
    await _establishSession(userId);

    return AuthUser(
      id: userId,
      fullName: cleanName,
      username: cleanUsername,
      email: normEmail,
      createdAt: now,
    );
  }

  @override
  Future<AuthUser> signIn({
    required String identifier,
    required String password,
  }) async {
    final lockout = await getLockoutStatus();
    if (lockout.isLocked) {
      final secs = lockout.remaining.inSeconds.clamp(1, 3600);
      throw AuthException(
        AuthErrorCode.lockedOut,
        'Terlalu banyak percobaan gagal. Coba lagi dalam ${_formatDuration(lockout.remaining)}.',
        lockoutRemaining: Duration(seconds: secs),
      );
    }

    final idErr = AuthValidators.validateSignInIdentifier(identifier);
    if (idErr != null || password.isEmpty) {
      throw const AuthException(
        AuthErrorCode.validationError,
        'Username/email dan kata sandi wajib diisi.',
      );
    }

    final normalized = identifier.trim().toLowerCase();
    final db = await _database;

    final rows = await db.query(
      _usersTable,
      where: 'username_normalized = ? OR email_normalized = ?',
      whereArgs: [normalized, normalized],
      limit: 1,
    );

    if (rows.isEmpty) {
      // Lakukan dummy PBKDF2 work agar timing respons identik (anti-enumeration)
      await PasswordHasher.runDummyWork(iterations: pbkdf2Iterations);
      final afterFail = await _recordFailedAttempt();
      if (afterFail.isLocked) {
        throw AuthException(
          AuthErrorCode.lockedOut,
          'Terlalu banyak percobaan gagal. Coba lagi dalam ${_formatDuration(afterFail.remaining)}.',
          lockoutRemaining: afterFail.remaining,
        );
      }
      throw const AuthException(
        AuthErrorCode.invalidCredentials,
        _genericSignInError,
      );
    }

    final row = rows.first;
    final storedHash = row['password_hash']?.toString() ?? '';
    final valid = await PasswordHasher.verifyPassword(password, storedHash);

    if (!valid) {
      final afterFail = await _recordFailedAttempt();
      if (afterFail.isLocked) {
        throw AuthException(
          AuthErrorCode.lockedOut,
          'Terlalu banyak percobaan gagal. Coba lagi dalam ${_formatDuration(afterFail.remaining)}.',
          lockoutRemaining: afterFail.remaining,
        );
      }
      throw const AuthException(
        AuthErrorCode.invalidCredentials,
        _genericSignInError,
      );
    }

    await _resetFailedAttempts();
    final user = AuthUser.fromDbMap(row);
    await _establishSession(user.id);
    return user;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = await getCurrentUser();
    if (user == null) {
      throw const AuthException(
        AuthErrorCode.sessionExpired,
        'Sesi Anda telah berakhir. Silakan masuk kembali.',
      );
    }

    final db = await _database;
    final rows = await db.query(
      _usersTable,
      where: 'id = ?',
      whereArgs: [user.id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const AuthException(
        AuthErrorCode.sessionExpired,
        'Akun tidak ditemukan. Silakan masuk kembali.',
      );
    }

    final valid = await PasswordHasher.verifyPassword(
      currentPassword,
      rows.first['password_hash']?.toString() ?? '',
    );
    if (!valid) {
      throw const AuthException(
        AuthErrorCode.wrongCurrentPassword,
        'Kata sandi saat ini tidak sesuai.',
      );
    }

    final passErr = AuthValidators.validateNewPassword(
      newPassword,
      username: user.username,
      email: user.email,
    );
    if (passErr != null) {
      throw AuthException(AuthErrorCode.weakPassword, passErr);
    }

    final newHash = await PasswordHasher.hashPassword(
      newPassword,
      iterations: pbkdf2Iterations,
    );
    await db.update(
      _usersTable,
      {
        'password_hash': newHash,
        'updated_at': _clock().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [user.id],
    );

    // Rotasi token sesi setelah perubahan kata sandi
    await _establishSession(user.id);
  }

  Future<void> _clearLocalSessionOnly() async {
    await _secureStore.delete(_keySessionToken);
    await _secureStore.delete(_keySessionUserId);
    await _secureStore.delete(_keySessionExpiresAt);
  }

  @override
  Future<void> signOut() async {
    final userId = await _secureStore.read(_keySessionUserId);
    if (userId != null) {
      try {
        final db = await _database;
        await db.update(
          _usersTable,
          {'active_session_hash': null},
          where: 'id = ?',
          whereArgs: [userId],
        );
      } catch (_) {}
    }
    await _clearLocalSessionOnly();
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static String _formatDuration(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(1, 3600);
    if (totalSeconds < 60) return '$totalSeconds detik';
    final minutes = totalSeconds ~/ 60;
    final remSeconds = totalSeconds % 60;
    if (remSeconds == 0) return '$minutes menit';
    return '$minutes menit $remSeconds detik';
  }
}
