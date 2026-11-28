import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../models/ai_diagnosis.dart';

enum AiErrorType {
  noApiKey,
  noInternet,
  timeout,
  cancelled,
  invalidApiKey,
  quotaExceeded,
  serverError,
}

class AiServiceException implements Exception {
  final AiErrorType type;
  final String message;

  const AiServiceException(this.type, this.message);

  @override
  String toString() => message;
}

class ApiConnectionCheck {
  final bool success;
  final String message;
  final String? modelResponded;
  final int? latencyMs;

  const ApiConnectionCheck({
    required this.success,
    required this.message,
    this.modelResponded,
    this.latencyMs,
  });
}

/// Kontrak abstrak layanan diagnosis AI.
///
/// Memudahkan migrasi dari:
/// - Opsi B3 (`GeminiDirectService` untuk prototipe lokal)
/// ke:
/// - Opsi B1 (`FirebaseAiService` + Firebase App Check untuk rilis publik)
/// tanpa mengubah layar UI maupun logika bisnis lainnya.
abstract class AiDiagnosisService {
  Future<AiDiagnosis> analyzeLeaf({
    required Uint8List originalImageBytes,
    required Uint8List overlayImageBytes,
    required bool isHealthy,
    required double infectedAreaPercentage,
    required double confidencePercentage,
    CancelToken? cancelToken,
  });

  Future<ApiConnectionCheck> testConnection({String? overrideApiKey});
}
