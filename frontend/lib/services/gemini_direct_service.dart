import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../core/config/app_config.dart';
import '../models/ai_diagnosis.dart';
import 'ai_diagnosis_service.dart';

/// Implementasi Opsi B3 (Prototipe): Panggilan langsung ke Gemini Developer REST API.
///
/// Peningkatan dari backend lama:
/// - Mengirim DUA gambar (foto asli + overlay semi-transparan) agar Gemini bisa
///   melihat warna/tekstur asli bercak sekaligus lokasi segmentasi U-Net.
/// - Memakai Structured JSON Output (`responseMimeType` + `responseSchema`) pada
///   model Gemini Flash-Lite/Flash untuk latensi terendah & parsing bebas error.
/// - Menyertakan validasi `is_banana_leaf` agar foto bukan daun pisang ditolak sopan.
/// - Menggunakan header `x-goog-api-key` (aman dari URL query logging), timeout tegas,
///   dan `CancelToken` agar pengguna bisa membatalkan permintaan kapan saja.
class GeminiDirectService implements AiDiagnosisService {
  GeminiDirectService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
                connectTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 25),
                receiveTimeout: const Duration(seconds: 40),
                headers: {'Content-Type': 'application/json'},
              ),
            );

  final Dio _dio;

  static final Map<String, dynamic> _diagnosisJsonSchema = {
    'type': 'OBJECT',
    'properties': {
      'is_banana_leaf': {
        'type': 'BOOLEAN',
        'description':
            'true jika gambar benar-benar menunjukkan daun atau bagian tanaman pisang; false jika gambar bukan daun pisang.',
      },
      'disease_name': {
        'type': 'STRING',
        'description': 'Nama penyakit dalam Bahasa Indonesia (atau "Daun Pisang Sehat" / "Bukan Daun Pisang").',
      },
      'scientific_name': {
        'type': 'STRING',
        'description': 'Nama ilmiah patogen atau tanaman (kosongkan jika bukan daun pisang).',
      },
      'description': {
        'type': 'STRING',
        'description': 'Penjelasan singkat, jelas, dan mudah dipahami petani Indonesia mengenai kondisi daun, penyebab, serta dampaknya.',
      },
      'solutions': {
        'type': 'ARRAY',
        'items': {'type': 'STRING'},
        'description': '4-5 langkah penanganan praktis yang dapat langsung dilakukan petani.',
      },
      'prevention_tips': {
        'type': 'ARRAY',
        'items': {'type': 'STRING'},
        'description': '2-3 tips pencegahan agar penyakit tidak menyebar ke rumpun lain.',
      },
    },
    'required': [
      'is_banana_leaf',
      'disease_name',
      'scientific_name',
      'description',
      'solutions',
      'prevention_tips',
    ],
  };

  Future<bool> _hasNetworkConnection() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  String _buildPrompt({
    required bool isHealthy,
    required double infectedAreaPercentage,
    required double confidencePercentage,
  }) {
    if (isHealthy) {
      return '''Kamu adalah ahli agronomi dan penyakit tanaman pisang di Indonesia.
Analisis foto daun pisang ini. Sistem U-Net on-device mendeteksi luas bercak di bawah 1% (${infectedAreaPercentage.toStringAsFixed(2)}%, keyakinan sehat ${confidencePercentage.toStringAsFixed(1)}%).

Tugasmu:
1. Pertama, periksa apakah foto ini BENAR-BENAR daun/tanaman pisang. Jika bukan daun pisang (misalnya benda, wajah, lantai, atau tanaman lain), set "is_banana_leaf": false dan beri saran ramah agar pengguna memotret daun pisang.
2. Jika benar daun pisang dan tampak sehat, konfirmasi kondisinya dan jelaskan ciri daun pisang sehat secara ringkas.
3. Jika menurut pengamatan visualmu ternyata tetap ada gejala penyakit awal yang terlewat, sebutkan secara jujur nama penyakit lokal & ilmiahnya.
4. Berikan 4-5 tips perawatan rutin dan 2-3 langkah pencegahan praktis untuk petani Indonesia.

Jawab HANYA dengan JSON valid sesuai skema (bahasa Indonesia sederhana, tanpa blok markdown).''';
    }

    return '''Kamu adalah ahli agronomi dan penyakit tanaman pisang di Indonesia.
Kamu diberikan DUA foto dari daun pisang yang sama:
- Gambar 1: Foto ASLI daun pisang (gunakan untuk mengamati warna, tekstur bercak, halo kuning, garis hitam, atau nekrosis).
- Gambar 2: Foto OVERLAY semi-transparan berwarna merah hasil segmentasi U-Net (Luas Infeksi: ${infectedAreaPercentage.toStringAsFixed(2)}%, Keyakinan Model: ${confidencePercentage.toStringAsFixed(1)}%).

Tugasmu:
1. Pertama, validasi apakah gambar ini BENAR-BENAR daun pisang. Jika bukan daun pisang, set "is_banana_leaf": false dan minta pengguna memotret daun pisang yang jelas.
2. Jika benar daun pisang, identifikasi nama penyakit paling mungkin (lokal & ilmiah, misalnya Sigatoka Hitam / Pseudocercospora fijiensis, Sigatoka Kuning / Pseudocercospora musae, Bercak Cordana / Neocordana musae, Layu Fusarium / Fusarium oxysporum, Pestalotiopsis, dll.) berdasarkan Gambar 1 dan lokasi overlay di Gambar 2.
3. Jelaskan penyebab dan dampaknya dengan bahasa sederhana yang mudah dipahami petani Indonesia.
4. Berikan 4-5 langkah penanganan praktis yang aman dan bisa langsung dikerjakan petani, serta 2-3 tips pencegahan penularan.

Jawab HANYA dengan JSON valid sesuai skema (bahasa Indonesia sederhana, tanpa blok markdown).''';
  }

  @override
  Future<AiDiagnosis> analyzeLeaf({
    required Uint8List originalImageBytes,
    required Uint8List overlayImageBytes,
    required bool isHealthy,
    required double infectedAreaPercentage,
    required double confidencePercentage,
    CancelToken? cancelToken,
  }) async {
    final apiKey = await AppConfig.getActiveGeminiApiKey();
    if (apiKey.isEmpty) {
      throw const AiServiceException(
        AiErrorType.noApiKey,
        'API Key Gemini belum diatur. Buka menu Pengaturan untuk memasukkan API Key prototipe Anda.',
      );
    }

    final online = await _hasNetworkConnection();
    if (!online) {
      throw const AiServiceException(
        AiErrorType.noInternet,
        'Tidak ada koneksi internet. Menampilkan panduan offline lokal.',
      );
    }

    final prompt = _buildPrompt(
      isHealthy: isHealthy,
      infectedAreaPercentage: infectedAreaPercentage,
      confidencePercentage: confidencePercentage,
    );

    final parts = <Map<String, dynamic>>[
      {'text': prompt},
      {
        'inlineData': {
          'mimeType': 'image/jpeg',
          'data': base64Encode(originalImageBytes),
        },
      },
    ];

    // Kirim gambar overlay semi-transparan sebagai gambar ke-2 jika terdeteksi sakit
    if (!isHealthy) {
      parts.add({
        'inlineData': {
          'mimeType': 'image/jpeg',
          'data': base64Encode(overlayImageBytes),
        },
      });
    }

    AiServiceException? lastError;

    for (final spec in AppConfig.geminiModels) {
      try {
        final body = <String, dynamic>{
          'contents': [
            {'role': 'user', 'parts': parts},
          ],
          'generationConfig': <String, dynamic>{
            'temperature': 0.2,
            'maxOutputTokens': 1024,
            if (spec.supportsStructuredJson) ...{
              'responseMimeType': 'application/json',
              'responseSchema': _diagnosisJsonSchema,
            },
          },
        };

        final response = await _dio.post<Map<String, dynamic>>(
          '/models/${spec.id}:generateContent',
          data: body,
          cancelToken: cancelToken,
          options: Options(
            headers: {'x-goog-api-key': apiKey},
          ),
        );

        final text = extractCandidateText(response.data);
        if (text == null || text.isEmpty) {
          lastError = AiServiceException(
            AiErrorType.serverError,
            'Respons kosong dari ${spec.id}.',
          );
          continue;
        }

        final parsed = parseJsonResponse(text);
        if (parsed == null) {
          lastError = AiServiceException(
            AiErrorType.serverError,
            'Format JSON dari ${spec.id} tidak valid.',
          );
          continue;
        }

        return AiDiagnosis.fromJson(
          parsed,
          modelUsed: spec.id,
          fallbackHealthy: isHealthy,
        );
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) {
          throw const AiServiceException(
            AiErrorType.cancelled,
            'Analisis AI dibatalkan oleh pengguna.',
          );
        }

        final statusCode = e.response?.statusCode;
        debugPrint('Gemini ${spec.id} gagal ($statusCode): ${e.message}');

        if (statusCode == 401 || statusCode == 403) {
          throw const AiServiceException(
            AiErrorType.invalidApiKey,
            'API Key Gemini ditolak (401/403). Periksa kembali key Anda di menu Pengaturan.',
          );
        }

        if (statusCode == 429) {
          lastError = const AiServiceException(
            AiErrorType.quotaExceeded,
            'Batas kuota Gemini API sementara tercapai. Coba lagi beberapa saat.',
          );
          continue;
        }

        if (e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout) {
          lastError = const AiServiceException(
            AiErrorType.timeout,
            'Koneksi ke Gemini AI terlalu lambat (timeout).',
          );
          continue;
        }

        if (e.type == DioExceptionType.connectionError) {
          throw const AiServiceException(
            AiErrorType.noInternet,
            'Gagal terhubung ke server Gemini. Periksa jaringan internet Anda.',
          );
        }

        lastError = AiServiceException(
          AiErrorType.serverError,
          'Layanan Gemini sementara bermasalah (HTTP ${statusCode ?? '-'}).',
        );
      } catch (e) {
        debugPrint('Gemini ${spec.id} unexpected error: $e');
        lastError = AiServiceException(
          AiErrorType.serverError,
          'Terjadi kendala saat memproses respons AI.',
        );
      }
    }

    throw lastError ??
        const AiServiceException(
          AiErrorType.serverError,
          'Semua model Gemini sedang tidak tersedia. Coba lagi nanti.',
        );
  }

  @override
  Future<ApiConnectionCheck> testConnection({String? overrideApiKey}) async {
    final key = (overrideApiKey?.trim().isNotEmpty ?? false)
        ? overrideApiKey!.trim()
        : await AppConfig.getActiveGeminiApiKey();

    if (key.isEmpty) {
      return const ApiConnectionCheck(
        success: false,
        message: 'API Key masih kosong.',
      );
    }

    final online = await _hasNetworkConnection();
    if (!online) {
      return const ApiConnectionCheck(
        success: false,
        message: 'Perangkat sedang offline. Sambungkan internet untuk tes koneksi.',
      );
    }

    for (final spec in AppConfig.geminiModels) {
      final watch = Stopwatch()..start();
      try {
        final res = await _dio.post<Map<String, dynamic>>(
          '/models/${spec.id}:generateContent',
          data: {
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': 'Balas dengan satu kata: OK'},
                ],
              },
            ],
            'generationConfig': {'maxOutputTokens': 16},
          },
          options: Options(
            headers: {'x-goog-api-key': key},
            receiveTimeout: const Duration(seconds: 15),
          ),
        );
        watch.stop();
        if (res.statusCode == 200) {
          return ApiConnectionCheck(
            success: true,
            message: 'Terhubung ke ${spec.id} (${watch.elapsedMilliseconds} ms).',
            modelResponded: spec.id,
            latencyMs: watch.elapsedMilliseconds,
          );
        }
      } on DioException catch (e) {
        final code = e.response?.statusCode;
        if (code == 401 || code == 403) {
          return const ApiConnectionCheck(
            success: false,
            message: 'API Key tidak valid atau tidak memiliki izin akses (HTTP 401/403).',
          );
        }
        continue;
      } catch (_) {
        continue;
      }
    }

    return const ApiConnectionCheck(
      success: false,
      message: 'Gagal terhubung ke model Gemini. Periksa jaringan atau kuota API Key.',
    );
  }

  /// Mengekstrak teks kandidat utama dari payload REST API Gemini.
  @visibleForTesting
  static String? extractCandidateText(Map<String, dynamic>? data) {
    if (data == null) return null;
    final candidates = data['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final first = candidates.first;
    if (first is! Map<String, dynamic>) return null;
    final content = first['content'];
    if (content is! Map<String, dynamic>) return null;
    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) return null;

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map<String, dynamic> && part['text'] is String) {
        buffer.write(part['text'] as String);
      }
    }
    return buffer.toString().trim();
  }

  /// Parsing JSON yang toleran terhadap markdown code fence maupun trailing comma.
  @visibleForTesting
  static Map<String, dynamic>? parseJsonResponse(String rawText) {
    var cleaned = rawText.trim();
    if (cleaned.isEmpty) return null;

    // Hilangkan ```json ... ``` bila model cadangan (misal Gemma) membungkus output
    if (cleaned.startsWith('```')) {
      cleaned = cleaned
          .replaceFirst(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s*```$'), '')
          .trim();
    }

    final start = cleaned.indexOf('{');
    final end = cleaned.lastIndexOf('}');
    if (start != -1 && end > start) {
      cleaned = cleaned.substring(start, end + 1);
    }

    // Hapus trailing comma sebelum } atau ]
    cleaned = cleaned.replaceAllMapped(
      RegExp(r',\s*([}\]])'),
      (match) => match.group(1)!,
    );

    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (e) {
      debugPrint('Gagal parse JSON Gemini: $e');
    }
    return null;
  }
}
