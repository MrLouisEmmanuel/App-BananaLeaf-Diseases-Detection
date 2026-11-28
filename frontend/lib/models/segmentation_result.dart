import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Kategori tingkat keparahan infeksi daun pisang yang mudah dipahami petani.
enum SeverityLevel {
  healthy,
  mild,
  moderate,
  severe;

  static SeverityLevel fromAreaPercentage(double areaPercent) {
    if (areaPercent < 1.0) return SeverityLevel.healthy;
    if (areaPercent < 5.0) return SeverityLevel.mild;
    if (areaPercent < 15.0) return SeverityLevel.moderate;
    return SeverityLevel.severe;
  }

  static SeverityLevel fromKey(String key) {
    return SeverityLevel.values.firstWhere(
      (e) => e.name == key,
      orElse: () => SeverityLevel.healthy,
    );
  }

  String get label {
    switch (this) {
      case SeverityLevel.healthy:
        return 'Daun Sehat';
      case SeverityLevel.mild:
        return 'Infeksi Ringan';
      case SeverityLevel.moderate:
        return 'Infeksi Sedang';
      case SeverityLevel.severe:
        return 'Infeksi Berat';
    }
  }

  String get shortSummary {
    switch (this) {
      case SeverityLevel.healthy:
        return 'Tidak ditemukan gejala bercak penyakit signifikan (< 1%).';
      case SeverityLevel.mild:
        return 'Gejala awal terdeteksi (1% – 5%). Segera lakukan sanitasi daun.';
      case SeverityLevel.moderate:
        return 'Sebaran infeksi cukup luas (5% – 15%). Perlu pemangkasan & perawatan aktif.';
      case SeverityLevel.severe:
        return 'Infeksi parah (≥ 15%). Segera pangkas daun sakit untuk cegah penularan.';
    }
  }

  Color get color {
    switch (this) {
      case SeverityLevel.healthy:
        return AppColors.healthy;
      case SeverityLevel.mild:
        return AppColors.mild;
      case SeverityLevel.moderate:
        return AppColors.moderate;
      case SeverityLevel.severe:
        return AppColors.severe;
    }
  }

  Color get backgroundColor {
    switch (this) {
      case SeverityLevel.healthy:
        return AppColors.healthyBg;
      case SeverityLevel.mild:
        return AppColors.mildBg;
      case SeverityLevel.moderate:
        return AppColors.moderateBg;
      case SeverityLevel.severe:
        return AppColors.severeBg;
    }
  }

  IconData get icon {
    switch (this) {
      case SeverityLevel.healthy:
        return Icons.verified_rounded;
      case SeverityLevel.mild:
        return Icons.info_rounded;
      case SeverityLevel.moderate:
        return Icons.warning_amber_rounded;
      case SeverityLevel.severe:
        return Icons.gpp_bad_rounded;
    }
  }
}

/// Hasil instan dari inferensi U-Net TFLite langsung di perangkat (on-device).
class SegmentationResult {
  final bool isHealthy;
  final double infectedAreaPercentage;
  final double confidencePercentage;
  final SeverityLevel severity;
  final Uint8List overlayImageBytes;
  final Uint8List compressedOriginalBytes;
  final int inferenceTimeMs;

  const SegmentationResult({
    required this.isHealthy,
    required this.infectedAreaPercentage,
    required this.confidencePercentage,
    required this.severity,
    required this.overlayImageBytes,
    required this.compressedOriginalBytes,
    required this.inferenceTimeMs,
  });

  String get confidenceLabel {
    if (confidencePercentage >= 90) return 'Sangat yakin';
    if (confidencePercentage >= 75) return 'Cukup yakin';
    return 'Perlu verifikasi foto';
  }
}
