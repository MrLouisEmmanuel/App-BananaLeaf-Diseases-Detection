import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:banana_leaf_detection/core/security/auth_validators.dart';
import 'package:banana_leaf_detection/core/security/password_hasher.dart';
import 'package:banana_leaf_detection/models/scan_record.dart';
import 'package:banana_leaf_detection/models/segmentation_result.dart';
import 'package:banana_leaf_detection/services/auth_repository.dart';
import 'package:banana_leaf_detection/services/history_database_service.dart';
import 'package:banana_leaf_detection/services/local_secure_auth_repository.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _map = {};

  @override
  Future<void> delete(String key) async => _map.remove(key);

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

String _toHex(Uint8List bytes) {
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

void main() {
  sqfliteFfiInit();

  group('PasswordHasher (PBKDF2-HMAC-SHA256)', () {
    test('Cocok persis dengan test vector standar PBKDF2-HMAC-SHA256', () {
      // Standard PBKDF2-HMAC-SHA256 vector: password="password", salt="salt", c=1, dkLen=32
      final derived = PasswordHasher.deriveKey(
        passwordBytes: Uint8List.fromList(utf8.encode('password')),
        salt: Uint8List.fromList(utf8.encode('salt')),
        iterations: 1,
        keyLength: 32,
      );
      expect(
        _toHex(derived),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
    });

    test('Salt acak unik per hash dan verifikasi constant-time bekerja', () async {
      final h1 = await PasswordHasher.hashPassword('KebunPisang#2026', iterations: 2000);
      final h2 = await PasswordHasher.hashPassword('KebunPisang#2026', iterations: 2000);

      expect(h1, isNot(equals(h2))); // random salt unik
      expect(await PasswordHasher.verifyPassword('KebunPisang#2026', h1), isTrue);
      expect(await PasswordHasher.verifyPassword('KebunPisang#2026', h2), isTrue);
      expect(await PasswordHasher.verifyPassword('SalahSandi#2026', h1), isFalse);
    });
  });

  group('AuthValidators (Kebijakan Sandi & Sanitasi Input)', () {
    test('Menolak sandi umum dan sandi yang mengandung username/email', () {
      expect(
        AuthValidators.validateNewPassword('12345678', username: 'budi'),
        isNotNull,
      );
      expect(
        AuthValidators.validateNewPassword('BudiTani#2026', username: 'budi_tani'),
        isNull,
      );
      expect(
        AuthValidators.validateNewPassword('budi_tani#2026', username: 'budi_tani'),
        isNotNull, // mengandung username
      );
      expect(
        AuthValidators.validateNewPassword(
          'PetaniHebat!99',
          username: 'budi_tani',
          email: 'budi@kebun.id',
        ),
        isNull,
      );
    });

    test('Validasi username menolak spasi, simbol terlarang, dan titik ganda', () {
      expect(AuthValidators.validateUsername('budi_tani.01'), isNull);
      expect(AuthValidators.validateUsername('bu'), isNotNull);
      expect(AuthValidators.validateUsername('budi tani'), isNotNull);
      expect(AuthValidators.validateUsername('.budi'), isNotNull);
      expect(AuthValidators.validateUsername('budi..tani'), isNotNull);
    });
  });

  group('LocalSecureAuthRepository (Threat Controls)', () {
    late _InMemorySecureStore secureStore;
    late DateTime fakeNow;
    late LocalSecureAuthRepository repo;

    setUp(() {
      secureStore = _InMemorySecureStore();
      fakeNow = DateTime.utc(2026, 11, 30, 12, 0, 0);
      repo = LocalSecureAuthRepository(
        secureStore: secureStore,
        customDbPath: inMemoryDatabasePath,
        databaseFactoryOverride: databaseFactoryFfi,
        pbkdf2Iterations: 2000, // cepat untuk unit test; produksi pakai 100.000
        clock: () => fakeNow,
      );
    });

    tearDown(() async {
      await repo.close();
    });

    test('Sign-Up, auto-session, Logout, lalu Sign-In via Username & Email', () async {
      final created = await repo.signUp(
        fullName: 'Budi Santoso',
        username: 'Budi_Tani',
        email: 'Budi@Kebun.ID',
        password: 'DaunSehat#2026',
      );
      expect(created.email, 'budi@kebun.id');
      expect((await repo.getCurrentUser())?.id, created.id);

      await repo.signOut();
      expect(await repo.getCurrentUser(), isNull);

      // Login via username (case-insensitive)
      final byUsername = await repo.signIn(
        identifier: 'budi_tani',
        password: 'DaunSehat#2026',
      );
      expect(byUsername.id, created.id);

      await repo.signOut();

      // Login via email (case-insensitive)
      final byEmail = await repo.signIn(
        identifier: 'BUDI@KEBUN.ID',
        password: 'DaunSehat#2026',
      );
      expect(byEmail.id, created.id);
    });

    test('Anti Account Enumeration: pesan error akun tak ada == sandi salah', () async {
      await repo.signUp(
        fullName: 'Siti Aminah',
        username: 'siti_tani',
        email: 'siti@kebun.id',
        password: 'PisangSubur#99',
      );
      await repo.signOut();

      String? errUnknownUser;
      try {
        await repo.signIn(identifier: 'tidak_ada', password: 'AnyPassword#1');
      } on AuthException catch (e) {
        expect(e.code, AuthErrorCode.invalidCredentials);
        errUnknownUser = e.message;
      }

      String? errWrongPassword;
      try {
        await repo.signIn(identifier: 'siti_tani', password: 'WrongPassword#1');
      } on AuthException catch (e) {
        expect(e.code, AuthErrorCode.invalidCredentials);
        errWrongPassword = e.message;
      }

      expect(errUnknownUser, isNotNull);
      expect(errUnknownUser, equals(errWrongPassword));
    });

    test('Brute-force lockout aktif setelah 5 kali gagal & pulih setelah waktu jeda', () async {
      await repo.signUp(
        fullName: 'Pak Joko',
        username: 'joko_pisang',
        email: 'joko@kebun.id',
        password: 'KebunHijau#88',
      );
      await repo.signOut();

      for (int i = 0; i < 4; i++) {
        await expectLater(
          repo.signIn(identifier: 'joko_pisang', password: 'Salah#Password1'),
          throwsA(
            isA<AuthException>()
                .having((e) => e.code, 'code', AuthErrorCode.invalidCredentials),
          ),
        );
      }

      // Percobaan ke-5 memicu lockout 30 detik
      await expectLater(
        repo.signIn(identifier: 'joko_pisang', password: 'Salah#Password1'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', AuthErrorCode.lockedOut),
        ),
      );

      // Bahkan sandi benar tetap ditolak selama masa lockout
      await expectLater(
        repo.signIn(identifier: 'joko_pisang', password: 'KebunHijau#88'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', AuthErrorCode.lockedOut),
        ),
      );

      // Maju waktu 31 detik -> login valid kembali berhasil & counter direset
      fakeNow = fakeNow.add(const Duration(seconds: 31));
      final user = await repo.signIn(
        identifier: 'joko_pisang',
        password: 'KebunHijau#88',
      );
      expect(user.username, 'joko_pisang');
      expect((await repo.getLockoutStatus()).failedAttempts, 0);
    });

    test('Change password memverifikasi sandi lama dan merotasi token sesi', () async {
      await repo.signUp(
        fullName: 'Ani Petani',
        username: 'ani_kebun',
        email: 'ani@kebun.id',
        password: 'SandiLama#2026',
      );

      final oldToken = await secureStore.read('leafscan_auth_session_token');

      await expectLater(
        repo.changePassword(
          currentPassword: 'BukanSandiLama#1',
          newPassword: 'SandiBaru#2027',
        ),
        throwsA(
          isA<AuthException>()
              .having((e) => e.code, 'code', AuthErrorCode.wrongCurrentPassword),
        ),
      );

      await repo.changePassword(
        currentPassword: 'SandiLama#2026',
        newPassword: 'SandiBaru#2027',
      );

      final newToken = await secureStore.read('leafscan_auth_session_token');
      expect(newToken, isNotNull);
      expect(newToken, isNot(equals(oldToken)));

      await repo.signOut();
      final reLogin = await repo.signIn(
        identifier: 'ani_kebun',
        password: 'SandiBaru#2027',
      );
      expect(reLogin.username, 'ani_kebun');
    });
  });

  group('Multi-User SQLite History Isolation', () {
    test('Riwayat scan akun A tidak pernah bocor ke akun B', () async {
      final db = HistoryDatabaseService(
        customDbPath: inMemoryDatabasePath,
        databaseFactoryOverride: databaseFactoryFfi,
      );

      await db.insertRecord(
        ScanRecord(
          userId: 'user_A',
          createdAt: DateTime(2026, 11, 30, 9, 0),
          originalImagePath: '',
          overlayImagePath: '',
          isHealthy: false,
          isBananaLeaf: true,
          severity: SeverityLevel.severe,
          infectedAreaPercentage: 22.0,
          confidencePercentage: 94.0,
          diseaseName: 'Sigatoka Hitam Milik A',
          scientificName: '',
          description: '',
          solutions: const [],
          preventionTips: const [],
          modelUsed: 'U-Net',
          isOfflineFallback: true,
          inferenceTimeMs: 200,
        ),
      );

      await db.insertRecord(
        ScanRecord(
          userId: 'user_B',
          createdAt: DateTime(2026, 11, 30, 10, 0),
          originalImagePath: '',
          overlayImagePath: '',
          isHealthy: true,
          isBananaLeaf: true,
          severity: SeverityLevel.healthy,
          infectedAreaPercentage: 0.2,
          confidencePercentage: 98.5,
          diseaseName: 'Daun Sehat Milik B',
          scientificName: '',
          description: '',
          solutions: const [],
          preventionTips: const [],
          modelUsed: 'U-Net',
          isOfflineFallback: true,
          inferenceTimeMs: 190,
        ),
      );

      final listA = await db.getAllRecords(userId: 'user_A');
      final listB = await db.getAllRecords(userId: 'user_B');

      expect(listA.length, 1);
      expect(listA.first.diseaseName, 'Sigatoka Hitam Milik A');

      expect(listB.length, 1);
      expect(listB.first.diseaseName, 'Daun Sehat Milik B');

      final statsB = await db.getStats(userId: 'user_B');
      expect(statsB.totalScans, 1);
      expect(statsB.healthyCount, 1);
      expect(statsB.diseasedCount, 0);

      await db.close();
    });
  });
}
