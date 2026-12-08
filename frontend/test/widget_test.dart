import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:banana_leaf_detection/core/theme/app_theme.dart';
import 'package:banana_leaf_detection/main.dart';
import 'package:banana_leaf_detection/models/ai_diagnosis.dart';
import 'package:banana_leaf_detection/models/auth_user.dart';
import 'package:banana_leaf_detection/models/scan_record.dart';
import 'package:banana_leaf_detection/models/segmentation_result.dart';
import 'package:banana_leaf_detection/services/ai_diagnosis_service.dart';
import 'package:banana_leaf_detection/services/auth_repository.dart';
import 'package:banana_leaf_detection/services/gemini_direct_service.dart';
import 'package:banana_leaf_detection/services/history_database_service.dart';
import 'package:banana_leaf_detection/services/unet_segmentation_service.dart';
import 'package:banana_leaf_detection/widgets/metric_progress_card.dart';

class _FakeAiService implements AiDiagnosisService {
  @override
  Future<AiDiagnosis> analyzeLeaf({
    required Uint8List originalImageBytes,
    required Uint8List overlayImageBytes,
    required bool isHealthy,
    required double infectedAreaPercentage,
    required double confidencePercentage,
    CancelToken? cancelToken,
  }) async {
    return AiDiagnosis.offlineFallback(
      isHealthy: isHealthy,
      infectedAreaPercentage: infectedAreaPercentage,
    );
  }

  @override
  Future<ApiConnectionCheck> testConnection({String? overrideApiKey}) async {
    return const ApiConnectionCheck(
      success: true,
      message: 'Mock OK',
      modelResponded: 'mock-gemini',
      latencyMs: 120,
    );
  }
}

class _FakeAuthRepository implements AuthRepository {
  AuthUser? current;

  _FakeAuthRepository({this.current});

  @override
  Future<AuthUser?> getCurrentUser() async => current;

  @override
  Future<LockoutStatus> getLockoutStatus() async => LockoutStatus.none;

  @override
  Future<AuthUser> signIn({
    required String identifier,
    required String password,
  }) async {
    current = AuthUser(
      id: 'usr_test',
      fullName: 'Budi Petani',
      username: 'budi_tani',
      email: 'budi@kebun.id',
      createdAt: DateTime(2026, 11, 30),
    );
    return current!;
  }

  @override
  Future<AuthUser> signUp({
    required String fullName,
    required String username,
    required String email,
    required String password,
  }) async {
    current = AuthUser(
      id: 'usr_new',
      fullName: fullName,
      username: username,
      email: email,
      createdAt: DateTime(2026, 11, 30),
    );
    return current!;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<void> signOut() async {
    current = null;
  }
}

class _InMemoryHistoryService extends HistoryDatabaseService {
  final List<ScanRecord> _items = [];

  @override
  Future<List<ScanRecord>> getAllRecords({String? userId}) async {
    if (userId == null) return List.unmodifiable(_items);
    return List.unmodifiable(_items.where((r) => r.userId == userId));
  }

  @override
  Future<HistoryStats> getStats({String? userId}) async {
    final scoped = await getAllRecords(userId: userId);
    return HistoryStats(
      totalScans: scoped.length,
      healthyCount: scoped.where((r) => r.isHealthy).length,
      diseasedCount: scoped.where((r) => !r.isHealthy).length,
    );
  }

  @override
  Future<int> insertRecord(ScanRecord record) async {
    final id = _items.length + 1;
    _items.add(record.copyWith(id: id));
    return id;
  }

  @override
  Future<void> deleteRecord(ScanRecord record) async {
    _items.removeWhere((r) => r.id == record.id);
  }
}

void main() {
  sqfliteFfiInit();

  group('UnetSegmentationService.computeMetrics', () {
    test('Daun sehat (<1%) menghasilkan confidence sehat tinggi, bukan 0%', () {
      final probs = List<double>.filled(1000, 0.02);
      final metrics = UnetSegmentationService.computeMetrics(probs);

      expect(metrics.isHealthy, isTrue);
      expect(metrics.severity, SeverityLevel.healthy);
      expect(metrics.infectedAreaPercentage, 0.0);
      expect(metrics.confidencePercentage, closeTo(98.0, 0.1));
    });

    test('Infeksi ringan (3%), sedang (10%), dan berat (25%) terklasifikasi tepat', () {
      List<double> makeMask(int infectedOutOf100, double infectedProb) {
        return List<double>.generate(
          100,
          (i) => i < infectedOutOf100 ? infectedProb : 0.05,
        );
      }

      final mild = UnetSegmentationService.computeMetrics(makeMask(3, 0.88));
      expect(mild.isHealthy, isFalse);
      expect(mild.severity, SeverityLevel.mild);
      expect(mild.infectedAreaPercentage, 3.0);
      expect(mild.confidencePercentage, 88.0);

      final moderate = UnetSegmentationService.computeMetrics(makeMask(10, 0.92));
      expect(moderate.severity, SeverityLevel.moderate);

      final severe = UnetSegmentationService.computeMetrics(makeMask(25, 0.95));
      expect(severe.severity, SeverityLevel.severe);
      expect(severe.infectedAreaPercentage, 25.0);
    });
  });

  group('GeminiDirectService JSON parsing & non-leaf detection', () {
    test('Parsing JSON berbungkus markdown fence + trailing comma', () {
      const raw = '''
```json
{
  "is_banana_leaf": true,
  "disease_name": "Bercak Daun Sigatoka Hitam",
  "scientific_name": "Pseudocercospora fijiensis",
  "description": "Serangan jamur pada daun pisang.",
  "solutions": ["Pangkas daun sakit", "Bakar sisa daun",],
  "prevention_tips": ["Jaga drainase",],
}
```
''';
      final parsed = GeminiDirectService.parseJsonResponse(raw);
      expect(parsed, isNotNull);

      final diag = AiDiagnosis.fromJson(parsed!, modelUsed: 'gemini-3.5-flash-lite');
      expect(diag.isBananaLeaf, isTrue);
      expect(diag.diseaseName, 'Bercak Daun Sigatoka Hitam');
      expect(diag.scientificName, 'Pseudocercospora fijiensis');
      expect(diag.solutions.length, 2);
      expect(diag.preventionTips.length, 1);
    });

    test('Mendeteksi foto bukan daun pisang (is_banana_leaf: false)', () {
      const raw = '''
{
  "is_banana_leaf": false,
  "disease_name": "Bukan Daun Pisang",
  "scientific_name": "",
  "description": "Foto ini menampilkan meja, bukan daun pisang.",
  "solutions": ["Arahkan kamera ke helai daun pisang yang jelas."],
  "prevention_tips": []
}
''';
      final parsed = GeminiDirectService.parseJsonResponse(raw);
      final diag = AiDiagnosis.fromJson(parsed!, modelUsed: 'gemini-3.5-flash-lite');
      expect(diag.isBananaLeaf, isFalse);
      expect(diag.diseaseName, 'Bukan Daun Pisang');
    });
  });

  group('HistoryDatabaseService (SQLite FFI)', () {
    late HistoryDatabaseService dbService;

    setUp(() {
      dbService = HistoryDatabaseService(
        customDbPath: inMemoryDatabasePath,
        databaseFactoryOverride: databaseFactoryFfi,
      );
    });

    tearDown(() async {
      await dbService.close();
    });

    test('Insert, update note, update diagnosis, stats, dan delete bekerja penuh', () async {
      final id = await dbService.insertRecord(
        ScanRecord(
          userId: 'usr_1',
          createdAt: DateTime(2026, 11, 28, 10, 30),
          originalImagePath: '',
          overlayImagePath: '',
          isHealthy: false,
          isBananaLeaf: true,
          severity: SeverityLevel.moderate,
          infectedAreaPercentage: 8.5,
          confidencePercentage: 91.2,
          diseaseName: 'Mode Offline',
          scientificName: '',
          description: 'Deteksi lokal',
          solutions: const ['Pangkas daun'],
          preventionTips: const ['Sterilkan alat'],
          modelUsed: 'U-Net Lokal',
          isOfflineFallback: true,
          inferenceTimeMs: 210,
        ),
      );

      await dbService.updateFarmerNote(id, 'Blok A - Pohon #3');
      await dbService.updateDiagnosis(
        id,
        const AiDiagnosis(
          isBananaLeaf: true,
          diseaseName: 'Sigatoka Hitam',
          scientificName: 'Pseudocercospora fijiensis',
          description: 'Bercak gelap sejajar tulang daun.',
          solutions: ['Pangkas daun sakit'],
          preventionTips: ['Jaga jarak tanam'],
          modelUsed: 'gemini-3.5-flash-lite',
        ),
      );

      final fetched = await dbService.getRecordById(id);
      expect(fetched, isNotNull);
      expect(fetched!.diseaseName, 'Sigatoka Hitam');
      expect(fetched.farmerNote, 'Blok A - Pohon #3');
      expect(fetched.isOfflineFallback, isFalse);

      final stats = await dbService.getStats(userId: 'usr_1');
      expect(stats.totalScans, 1);
      expect(stats.diseasedCount, 1);
      expect(stats.healthyCount, 0);

      await dbService.deleteRecord(fetched);
      final remaining = await dbService.getAllRecords(userId: 'usr_1');
      expect(remaining, isEmpty);
    });

    test('Checklist langkah penanganan & jadwal cek ulang tersimpan di SQLite v3', () async {
      final dueDate = DateTime.now().subtract(const Duration(hours: 1));
      final id = await dbService.insertRecord(
        ScanRecord(
          userId: 'usr_farmer',
          createdAt: DateTime(2026, 12, 1, 8, 0),
          originalImagePath: '',
          overlayImagePath: '',
          isHealthy: false,
          isBananaLeaf: true,
          severity: SeverityLevel.severe,
          infectedAreaPercentage: 22.4,
          confidencePercentage: 95.1,
          diseaseName: 'Indikasi Penyakit Daun (Mode Offline)',
          scientificName: '',
          description: 'Deteksi offline',
          solutions: const ['Pangkas daun parah', 'Sterilkan parang'],
          preventionTips: const ['Perbaiki drainase'],
          modelUsed: 'Mode Offline (U-Net Lokal)',
          isOfflineFallback: true,
          inferenceTimeMs: 195,
        ),
      );

      await dbService.updateCompletedSteps(id, [0, 1]);
      await dbService.updateFollowUpDate(id, dueDate);

      final fetched = await dbService.getRecordById(id);
      expect(fetched, isNotNull);
      expect(fetched!.completedSteps, [0, 1]);
      expect(fetched.isTreatmentComplete, isTrue);
      expect(fetched.followUpDate, isNotNull);
      expect(fetched.isFollowUpDue, isTrue);

      final stats = await dbService.getStats(userId: 'usr_farmer');
      expect(stats.severeCount, 1);
      expect(stats.pendingOfflineCount, 1);
      expect(stats.followUpScheduledCount, 1);
      expect(stats.dueFollowUpCount, 1);
    });
  });

  group('BananaLeafApp AuthGate & Widget Tests', () {
    testWidgets('Wajib Sign-In saat belum login (tanpa Mode Tamu) dan bisa buka Sign-Up',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final authRepo = _FakeAuthRepository(current: null);
      final fakeDb = _InMemoryHistoryService();

      await tester.pumpWidget(
        BananaLeafApp(
          authRepositoryOverride: authRepo,
          aiServiceOverride: _FakeAiService(),
          historyDbOverride: fakeDb,
        ),
      );
      await tester.pumpAndSettle();

      // Harus mendarat di SignInScreen dan tidak ada tombol Mode Tamu
      expect(find.text('Masuk ke LeafScan'), findsOneWidget);
      expect(find.text('Username atau Email'), findsOneWidget);
      expect(find.textContaining('Tamu'), findsNothing);

      // Buka halaman Sign-Up & pastikan 5 field wajib tersedia
      await tester.tap(find.text('Daftar Sekarang'));
      await tester.pumpAndSettle();

      expect(find.text('Daftar Akun Baru'), findsOneWidget);
      expect(find.text('Nama Lengkap'), findsOneWidget);
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Kata Sandi'), findsOneWidget);
      expect(find.text('Konfirmasi Kata Sandi'), findsOneWidget);
    });

    testWidgets('Navigasi 4 tab & profil akun di Pengaturan saat sudah login',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final loggedUser = AuthUser(
        id: 'usr_test',
        fullName: 'Budi Petani',
        username: 'budi_tani',
        email: 'budi@kebun.id',
        createdAt: DateTime(2026, 11, 30),
      );
      final authRepo = _FakeAuthRepository(current: loggedUser);
      final fakeDb = _InMemoryHistoryService();

      await tester.pumpWidget(
        BananaLeafApp(
          authRepositoryOverride: authRepo,
          aiServiceOverride: _FakeAiService(),
          historyDbOverride: fakeDb,
          initialUserOverride: loggedUser,
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi Beranda Scan menyapa pengguna aktif
      expect(find.text('LeafScan'), findsOneWidget);
      expect(find.text('Halo, Budi Petani'), findsOneWidget);

      // Pindah ke Tab Riwayat
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Belum Ada Riwayat Scan'), findsOneWidget);

      // Pindah ke Tab Katalog Penyakit Offline
      await tester.tap(find.text('Katalog'));
      await tester.pumpAndSettle();
      expect(find.text('Katalog Penyakit'), findsOneWidget);
      expect(find.text('Bercak Daun Sigatoka Hitam'), findsOneWidget);

      // Uji filter pencarian di Katalog
      final catalogSearch = find.descendant(
        of: find.byWidgetPredicate((w) => w.runtimeType.toString() == 'CatalogScreen'),
        matching: find.byType(TextField),
      );
      await tester.enterText(catalogSearch, 'Cordana');
      await tester.pumpAndSettle();
      expect(find.text('Bercak Daun Cordana'), findsOneWidget);
      expect(find.text('Bercak Daun Sigatoka Hitam'), findsNothing);

      // Uji filter kategori gejala di Katalog
      await tester.enterText(catalogSearch, '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Layu & Kuning'));
      await tester.pumpAndSettle();
      expect(find.text('Layu Fusarium (Penyakit Panama)'), findsOneWidget);
      expect(find.text('Bercak Daun Sigatoka Hitam'), findsNothing);

      // Pindah ke Tab Pengaturan & cek profil akun + mode teks besar + panel pengembang terlipat
      await tester.tap(find.text('Pengaturan'));
      await tester.pumpAndSettle();
      expect(find.text('Budi Petani'), findsOneWidget);
      expect(find.text('@budi_tani'), findsOneWidget);
      expect(find.text('Ubah Sandi'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
      expect(find.text('Teks Besar (Mode Lapangan)'), findsOneWidget);
      expect(find.text('Pengaturan Lanjutan & Pengembang'), findsOneWidget);
      // Panel API Key harus terlipat secara default agar tidak membingungkan petani
      expect(find.text('GEMINI_API_KEY'), findsNothing);
    });

    testWidgets('MetricProgressCard tetap menampilkan metrik ms & label keyakinan ramah petani',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.35)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: MetricProgressCard(
                  severity: SeverityLevel.moderate,
                  title: 'Bercak Daun Sigatoka Hitam',
                  subtitle: 'Pseudocercospora fijiensis',
                  infectedAreaPercentage: 9.4,
                  confidencePercentage: 93.2,
                  inferenceTimeMs: 245,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('245 ms'), findsOneWidget);
      expect(find.text('Infeksi Sedang'), findsOneWidget);
      expect(find.text('Sangat yakin · 93.2%'), findsOneWidget);
      expect(find.text('Luas Bercak Daun'), findsOneWidget);
    });

    testWidgets('Chip, ChoiceChip, dan ActionChip memiliki warna teks berkontras tinggi di Light & Dark Mode',
        (WidgetTester tester) async {
      Widget buildChipGallery(ThemeData theme) {
        return MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Wrap(
              spacing: 8,
              children: [
                const Chip(label: Text('Offline')),
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: true,
                  onSelected: (_) {},
                ),
                ChoiceChip(
                  label: const Text('Bercak Daun'),
                  selected: false,
                  onSelected: (_) {},
                ),
                ActionChip(
                  label: const Text('7 Hari Lagi'),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        );
      }

      // 1. Light Mode: teks chip HARUS gelap (bukan putih tak terlihat)
      await tester.pumpWidget(buildChipGallery(AppTheme.light()));
      await tester.pumpAndSettle();

      for (final label in ['Offline', 'Semua', 'Bercak Daun', '7 Hari Lagi']) {
        final ctx = tester.element(find.text(label));
        final effectiveColor = DefaultTextStyle.of(ctx).style.color;
        expect(effectiveColor, isNotNull, reason: 'Warna teks "$label" di Light Mode null');
        expect(
          effectiveColor!.computeLuminance(),
          lessThan(0.25),
          reason: 'Teks "$label" di Light Mode terlalu terang ($effectiveColor)',
        );
      }

      // 2. Dark Mode: teks chip HARUS terang agar terbaca di atas latar gelap
      await tester.pumpWidget(buildChipGallery(AppTheme.dark()));
      await tester.pumpAndSettle();

      for (final label in ['Offline', 'Semua', 'Bercak Daun', '7 Hari Lagi']) {
        final ctx = tester.element(find.text(label));
        final effectiveColor = DefaultTextStyle.of(ctx).style.color;
        expect(effectiveColor, isNotNull, reason: 'Warna teks "$label" di Dark Mode null');
        expect(
          effectiveColor!.computeLuminance(),
          greaterThan(0.45),
          reason: 'Teks "$label" di Dark Mode terlalu gelap ($effectiveColor)',
        );
      }
    });
  });
}
