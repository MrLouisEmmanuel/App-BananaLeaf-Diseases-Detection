import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import '../models/ai_diagnosis.dart';
import '../models/scan_record.dart';
import '../models/segmentation_result.dart';

class HistoryStats {
  final int totalScans;
  final int healthyCount;
  final int diseasedCount;
  final int severeCount;
  final int pendingOfflineCount;
  final int followUpScheduledCount;
  final int dueFollowUpCount;

  const HistoryStats({
    required this.totalScans,
    required this.healthyCount,
    required this.diseasedCount,
    this.severeCount = 0,
    this.pendingOfflineCount = 0,
    this.followUpScheduledCount = 0,
    this.dueFollowUpCount = 0,
  });
}

/// Layanan database SQLite lokal untuk menyimpan Riwayat Scan petani secara permanen.
class HistoryDatabaseService {
  HistoryDatabaseService({
    this.customDbPath,
    this.databaseFactoryOverride,
  });

  static final HistoryDatabaseService instance = HistoryDatabaseService();

  static const String _dbName = 'leafscan_history.db';
  static const int _dbVersion = 3;
  static const String _tableName = 'scan_records';

  final String? customDbPath;
  final DatabaseFactory? databaseFactoryOverride;
  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;

    final factory = databaseFactoryOverride ?? databaseFactory;
    final dbPath = customDbPath ??
        p.join(await factory.getDatabasesPath(), _dbName);

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE $_tableName (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              user_id TEXT NOT NULL DEFAULT '',
              created_at TEXT NOT NULL,
              original_image_path TEXT NOT NULL,
              overlay_image_path TEXT NOT NULL,
              is_healthy INTEGER NOT NULL,
              is_banana_leaf INTEGER NOT NULL DEFAULT 1,
              severity TEXT NOT NULL,
              infected_area_percentage REAL NOT NULL,
              confidence_percentage REAL NOT NULL,
              disease_name TEXT NOT NULL,
              scientific_name TEXT NOT NULL DEFAULT '',
              description TEXT NOT NULL,
              solutions_json TEXT NOT NULL,
              prevention_json TEXT NOT NULL,
              model_used TEXT NOT NULL,
              is_offline_fallback INTEGER NOT NULL DEFAULT 0,
              inference_time_ms INTEGER NOT NULL DEFAULT 0,
              farmer_note TEXT NOT NULL DEFAULT '',
              completed_steps_json TEXT NOT NULL DEFAULT '[]',
              follow_up_date TEXT
            )
          ''');
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              "ALTER TABLE $_tableName ADD COLUMN user_id TEXT NOT NULL DEFAULT ''",
            );
          }
          if (oldVersion < 3) {
            await db.execute(
              "ALTER TABLE $_tableName ADD COLUMN completed_steps_json TEXT NOT NULL DEFAULT '[]'",
            );
            await db.execute(
              'ALTER TABLE $_tableName ADD COLUMN follow_up_date TEXT',
            );
          }
        },
      ),
    );
    return _db!;
  }

  /// Menyimpan gambar asli & overlay ke direktori dokumen permanen aplikasi.
  Future<({String originalPath, String overlayPath})> persistScanImages({
    required Uint8List originalBytes,
    required Uint8List overlayBytes,
  }) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final scansDir = Directory(p.join(docsDir.path, 'leafscan_images'));
    if (!await scansDir.exists()) {
      await scansDir.create(recursive: true);
    }

    final stamp = DateTime.now().microsecondsSinceEpoch;
    final origFile = File(p.join(scansDir.path, 'orig_$stamp.jpg'));
    final overlayFile = File(p.join(scansDir.path, 'overlay_$stamp.jpg'));

    await origFile.writeAsBytes(originalBytes, flush: true);
    await overlayFile.writeAsBytes(overlayBytes, flush: true);

    return (originalPath: origFile.path, overlayPath: overlayFile.path);
  }

  Future<int> insertRecord(ScanRecord record) async {
    final db = await database;
    return db.insert(_tableName, record.toMap());
  }

  Future<void> updateDiagnosis(int id, AiDiagnosis diagnosis) async {
    final db = await database;
    await db.update(
      _tableName,
      {
        'is_banana_leaf': diagnosis.isBananaLeaf ? 1 : 0,
        'disease_name': diagnosis.diseaseName,
        'scientific_name': diagnosis.scientificName,
        'description': diagnosis.description,
        'solutions_json': jsonEncode(diagnosis.solutions),
        'prevention_json': jsonEncode(diagnosis.preventionTips),
        'model_used': diagnosis.modelUsed,
        'is_offline_fallback': diagnosis.isOfflineFallback ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateFarmerNote(int id, String note) async {
    final db = await database;
    await db.update(
      _tableName,
      {'farmer_note': note.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateCompletedSteps(int id, List<int> completedSteps) async {
    final db = await database;
    final uniqueSorted = completedSteps.toSet().toList()..sort();
    await db.update(
      _tableName,
      {'completed_steps_json': jsonEncode(uniqueSorted)},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> updateFollowUpDate(int id, DateTime? followUpDate) async {
    final db = await database;
    await db.update(
      _tableName,
      {'follow_up_date': followUpDate?.toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<ScanRecord?> getRecordById(int id) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ScanRecord.fromMap(rows.first);
  }

  Future<List<ScanRecord>> getAllRecords({String? userId}) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      where: userId != null ? 'user_id = ?' : null,
      whereArgs: userId != null ? [userId] : null,
      orderBy: 'created_at DESC',
    );
    return rows.map(ScanRecord.fromMap).toList();
  }

  Future<HistoryStats> getStats({String? userId}) async {
    final records = await getAllRecords(userId: userId);
    final healthy = records.where((r) => r.isHealthy && r.isBananaLeaf).length;
    final diseased = records.where((r) => !r.isHealthy && r.isBananaLeaf).length;
    final severe = records
        .where((r) => r.isBananaLeaf && r.severity == SeverityLevel.severe)
        .length;
    final pendingOffline = records
        .where((r) => !r.isHealthy && r.isBananaLeaf && r.isOfflineFallback)
        .length;
    final followUpScheduled =
        records.where((r) => r.followUpDate != null).length;
    final dueFollowUp = records.where((r) => r.isFollowUpDue).length;

    return HistoryStats(
      totalScans: records.length,
      healthyCount: healthy,
      diseasedCount: diseased,
      severeCount: severe,
      pendingOfflineCount: pendingOffline,
      followUpScheduledCount: followUpScheduled,
      dueFollowUpCount: dueFollowUp,
    );
  }

  /// Menghapus record beserta file foto lokalnya agar penyimpanan HP tidak menumpuk.
  Future<void> deleteRecord(ScanRecord record) async {
    if (record.id == null) return;
    final db = await database;
    await db.delete(_tableName, where: 'id = ?', whereArgs: [record.id]);

    for (final path in [record.originalImagePath, record.overlayImagePath]) {
      if (path.isNotEmpty) {
        final file = File(path);
        if (await file.exists()) {
          try {
            await file.delete();
          } catch (_) {}
        }
      }
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
