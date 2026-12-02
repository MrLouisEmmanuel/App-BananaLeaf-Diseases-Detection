import 'package:shared_preferences/shared_preferences.dart';

/// Konfigurasi aplikasi terpusat.
///
/// Prioritas sumber API Key untuk Opsi B3 (Prototipe):
/// 1. Override lokal di Pengaturan perangkat (SharedPreferences - tidak masuk Git)
/// 2. Compile-time `--dart-define=GEMINI_API_KEY=...` (untuk CI/CD & CLI run)
///
/// Catatan Migrasi Produksi:
/// Saat aplikasi siap dipublikasikan ke Play Store / App Store, ganti implementasi
/// `AiDiagnosisService` dari `GeminiDirectService` (B3) ke `FirebaseAiService` (B1)
/// yang dilindungi Firebase App Check tanpa menanam API key di APK.
class AppConfig {
  AppConfig._();

  static const String modelAssetPath = 'assets/models/unet_banana_fp16.tflite';
  static const int unetInputSize = 224;
  static const double maskThreshold = 0.5;

  /// Ambang luas area terinfeksi (%) untuk mengklasifikasikan daun sakit.
  static const double areaThresholdPercent = 1.0;

  /// Resolusi maksimum gambar yang diambil/dikompres untuk efisiensi memori & kuota.
  static const double maxPickDimension = 1280;
  static const int imagePickQuality = 88;

  /// API Key opsional yang disuntikkan saat build:
  /// `flutter run --dart-define=GEMINI_API_KEY=AQ.xxxx`
  static const String compileTimeGeminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  static const String _prefGeminiKey = 'prototype_gemini_api_key';
  static const String _prefDarkMode = 'app_dark_mode';
  static const String _prefLargeTextMode = 'app_large_text_mode';

  /// Urutan fallback model Gemini (diurutkan dari yang tercepat untuk UX instan).
  static const List<GeminiModelSpec> geminiModels = [
    GeminiModelSpec(
      id: 'gemini-3.5-flash-lite',
      label: 'Gemini 3.5 Flash-Lite (Cepat)',
      supportsStructuredJson: true,
    ),
    GeminiModelSpec(
      id: 'gemini-3.5-flash',
      label: 'Gemini 3.5 Flash',
      supportsStructuredJson: true,
    ),
    GeminiModelSpec(
      id: 'gemini-3.1-flash-lite',
      label: 'Gemini 3.1 Flash-Lite',
      supportsStructuredJson: true,
    ),
    GeminiModelSpec(
      id: 'gemma-4-31b-it',
      label: 'Gemma 4 31B (Cadangan)',
      supportsStructuredJson: false,
    ),
  ];

  /// Mengambil Gemini API key aktif (prioritas: input lokal Settings -> dart-define).
  static Future<String> getActiveGeminiApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final savedKey = prefs.getString(_prefGeminiKey)?.trim() ?? '';
    if (savedKey.isNotEmpty) {
      return savedKey;
    }
    return compileTimeGeminiApiKey.trim();
  }

  /// Menyimpan API key lokal khusus prototipe di perangkat (tidak pernah di-commit).
  static Future<void> saveLocalGeminiApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_prefGeminiKey);
    } else {
      await prefs.setString(_prefGeminiKey, trimmed);
    }
  }

  static Future<bool> isUsingLocalOverrideKey() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_prefGeminiKey)?.trim() ?? '').isNotEmpty;
  }

  static Future<bool> getDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefDarkMode) ?? false;
  }

  static Future<void> setDarkMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefDarkMode, enabled);
  }

  static Future<bool> getLargeTextMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefLargeTextMode) ?? false;
  }

  static Future<void> setLargeTextMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefLargeTextMode, enabled);
  }
}

class GeminiModelSpec {
  final String id;
  final String label;
  final bool supportsStructuredJson;

  const GeminiModelSpec({
    required this.id,
    required this.label,
    required this.supportsStructuredJson,
  });
}
