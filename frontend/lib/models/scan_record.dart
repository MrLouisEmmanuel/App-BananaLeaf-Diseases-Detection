import 'dart:convert';
import 'ai_diagnosis.dart';
import 'segmentation_result.dart';

/// Model data persisten untuk Riwayat Scan petani di database lokal SQLite.
class ScanRecord {
  final int? id;
  final String userId;
  final DateTime createdAt;
  final String originalImagePath;
  final String overlayImagePath;
  final bool isHealthy;
  final bool isBananaLeaf;
  final SeverityLevel severity;
  final double infectedAreaPercentage;
  final double confidencePercentage;
  final String diseaseName;
  final String scientificName;
  final String description;
  final List<String> solutions;
  final List<String> preventionTips;
  final String modelUsed;
  final bool isOfflineFallback;
  final int inferenceTimeMs;
  final String farmerNote;

  const ScanRecord({
    this.id,
    this.userId = '',
    required this.createdAt,
    required this.originalImagePath,
    required this.overlayImagePath,
    required this.isHealthy,
    required this.isBananaLeaf,
    required this.severity,
    required this.infectedAreaPercentage,
    required this.confidencePercentage,
    required this.diseaseName,
    required this.scientificName,
    required this.description,
    required this.solutions,
    required this.preventionTips,
    required this.modelUsed,
    required this.isOfflineFallback,
    required this.inferenceTimeMs,
    this.farmerNote = '',
  });

  ScanRecord copyWith({
    int? id,
    bool? isBananaLeaf,
    String? diseaseName,
    String? scientificName,
    String? description,
    List<String>? solutions,
    List<String>? preventionTips,
    String? modelUsed,
    bool? isOfflineFallback,
    String? farmerNote,
  }) {
    return ScanRecord(
      id: id ?? this.id,
      userId: userId,
      createdAt: createdAt,
      originalImagePath: originalImagePath,
      overlayImagePath: overlayImagePath,
      isHealthy: isHealthy,
      isBananaLeaf: isBananaLeaf ?? this.isBananaLeaf,
      severity: severity,
      infectedAreaPercentage: infectedAreaPercentage,
      confidencePercentage: confidencePercentage,
      diseaseName: diseaseName ?? this.diseaseName,
      scientificName: scientificName ?? this.scientificName,
      description: description ?? this.description,
      solutions: solutions ?? this.solutions,
      preventionTips: preventionTips ?? this.preventionTips,
      modelUsed: modelUsed ?? this.modelUsed,
      isOfflineFallback: isOfflineFallback ?? this.isOfflineFallback,
      inferenceTimeMs: inferenceTimeMs,
      farmerNote: farmerNote ?? this.farmerNote,
    );
  }

  AiDiagnosis toAiDiagnosis() {
    return AiDiagnosis(
      isBananaLeaf: isBananaLeaf,
      diseaseName: diseaseName,
      scientificName: scientificName,
      description: description,
      solutions: solutions,
      preventionTips: preventionTips,
      modelUsed: modelUsed,
      isOfflineFallback: isOfflineFallback,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'created_at': createdAt.toIso8601String(),
      'original_image_path': originalImagePath,
      'overlay_image_path': overlayImagePath,
      'is_healthy': isHealthy ? 1 : 0,
      'is_banana_leaf': isBananaLeaf ? 1 : 0,
      'severity': severity.name,
      'infected_area_percentage': infectedAreaPercentage,
      'confidence_percentage': confidencePercentage,
      'disease_name': diseaseName,
      'scientific_name': scientificName,
      'description': description,
      'solutions_json': jsonEncode(solutions),
      'prevention_json': jsonEncode(preventionTips),
      'model_used': modelUsed,
      'is_offline_fallback': isOfflineFallback ? 1 : 0,
      'inference_time_ms': inferenceTimeMs,
      'farmer_note': farmerNote,
    };
  }

  factory ScanRecord.fromMap(Map<String, dynamic> map) {
    List<String> decodeList(dynamic raw) {
      if (raw is! String || raw.isEmpty) return const [];
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
      return const [];
    }

    return ScanRecord(
      id: map['id'] as int?,
      userId: map['user_id']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now(),
      originalImagePath: map['original_image_path']?.toString() ?? '',
      overlayImagePath: map['overlay_image_path']?.toString() ?? '',
      isHealthy: (map['is_healthy'] as int? ?? 1) == 1,
      isBananaLeaf: (map['is_banana_leaf'] as int? ?? 1) == 1,
      severity: SeverityLevel.fromKey(map['severity']?.toString() ?? 'healthy'),
      infectedAreaPercentage:
          (map['infected_area_percentage'] as num? ?? 0).toDouble(),
      confidencePercentage:
          (map['confidence_percentage'] as num? ?? 0).toDouble(),
      diseaseName: map['disease_name']?.toString() ?? 'Tidak Diketahui',
      scientificName: map['scientific_name']?.toString() ?? '',
      description: map['description']?.toString() ?? '',
      solutions: decodeList(map['solutions_json']),
      preventionTips: decodeList(map['prevention_json']),
      modelUsed: map['model_used']?.toString() ?? '',
      isOfflineFallback: (map['is_offline_fallback'] as int? ?? 0) == 1,
      inferenceTimeMs: (map['inference_time_ms'] as num? ?? 0).toInt(),
      farmerNote: map['farmer_note']?.toString() ?? '',
    );
  }
}
