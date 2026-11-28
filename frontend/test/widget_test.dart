import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:banana_leaf_detection/main.dart';
import 'package:banana_leaf_detection/models/ai_diagnosis.dart';
import 'package:banana_leaf_detection/models/scan_record.dart';
import 'package:banana_leaf_detection/models/segmentation_result.dart';
import 'package:banana_leaf_detection/services/ai_diagnosis_service.dart';
import 'package:banana_leaf_detection/services/gemini_direct_service.dart';
import 'package:banana_leaf_detection/services/history_database_service.dart';
import 'package:banana_leaf_detection/services/unet_segmentation_service.dart';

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

class _InMemoryHistoryService extends HistoryDatabaseService {
  final List<ScanRecord> _items = [];

  @override
  Future<List<ScanRecord>> getAllRecords() async => List.unmodifiable(_items);

  @override
  Future<HistoryStats> getStats() async => HistoryStats(
        totalScans: _items.length,
        healthyCount: _items.where((r) => r.isHealthy).length,
        diseasedCount: _items.where((r) => !r.isHealthy).length,
      );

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
      // 1000 piksel semuanya probabilitas rendah (0.02 -> yakin sehat 98%)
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

      final stats = await dbService.getStats();
      expect(stats.totalScans, 1);
      expect(stats.diseasedCount, 1);
      expect(stats.healthyCount, 0);

      await dbService.deleteRecord(fetched);
      final remaining = await dbService.getAllRecords();
      expect(remaining, isEmpty);
    });
  });

  group('BananaLeafApp Widget Tests', () {
    testWidgets('Navigasi antar tab Scan, Riwayat, Katalog, dan Pengaturan bekerja',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeDb = _InMemoryHistoryService();

      await tester.pumpWidget(
        BananaLeafApp(
          aiServiceOverride: _FakeAiService(),
          historyDbOverride: fakeDb,
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi Beranda Scan
      expect(find.text('LeafScan'), findsOneWidget);
      expect(find.text('Ambil Foto Daun'), findsOneWidget);
      expect(find.text('Pilih dari Galeri'), findsOneWidget);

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

      // Pindah ke Tab Pengaturan
      await tester.tap(find.text('Pengaturan'));
      await tester.pumpAndSettle();
      expect(find.text('Konfigurasi Gemini AI (Prototipe B3)'), findsOneWidget);
    });
  });
}
