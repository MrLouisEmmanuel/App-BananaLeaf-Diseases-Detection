import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';
import '../core/config/app_config.dart';
import '../models/segmentation_result.dart';

/// Hasil metrik murni dari probabilitas mask 224x224 (mudah di-unit-test).
class MaskMetrics {
  final bool isHealthy;
  final double infectedAreaPercentage;
  final double confidencePercentage;
  final SeverityLevel severity;

  const MaskMetrics({
    required this.isHealthy,
    required this.infectedAreaPercentage,
    required this.confidencePercentage,
    required this.severity,
  });
}

/// Hasil pengecekan kualitas foto ringan sebelum pemindaian (cahaya, ketajaman, resolusi).
class ImageQualityReport {
  final int width;
  final int height;
  final double meanBrightness; // 0 - 255
  final double sharpnessScore; // Laplacian variance
  final bool isTooDark;
  final bool isTooBright;
  final bool isBlurry;
  final bool isLowResolution;

  const ImageQualityReport({
    required this.width,
    required this.height,
    required this.meanBrightness,
    this.sharpnessScore = 100.0,
    required this.isTooDark,
    required this.isTooBright,
    this.isBlurry = false,
    required this.isLowResolution,
  });

  bool get hasWarning =>
      isTooDark || isTooBright || isBlurry || isLowResolution;

  String? get warningMessage {
    if (isTooDark) {
      return 'Foto terlalu gelap. Pindah ke tempat lebih terang agar bercak daun terlihat jelas.';
    }
    if (isTooBright) {
      return 'Foto terlalu silau/terang. Hindari pantulan matahari langsung pada daun.';
    }
    if (isBlurry) {
      return 'Foto tampak buram atau goyang. Tahan HP lebih stabil agar pola bercak terlihat tajam.';
    }
    if (isLowResolution) {
      return 'Resolusi gambar cukup rendah (${width}x$height px). Gunakan foto yang lebih tajam jika memungkinkan.';
    }
    return null;
  }
}

class _PreprocessedData {
  final Float32List inputTensorFlat;
  final Uint8List compressedOriginalBytes;
  final int displayWidth;
  final int displayHeight;

  const _PreprocessedData({
    required this.inputTensorFlat,
    required this.compressedOriginalBytes,
    required this.displayWidth,
    required this.displayHeight,
  });
}

/// Layanan segmentasi U-Net On-Device (TFLite FP16) yang berjalan 100% offline.
///
/// Menjamin kesesuaian preprocessing dengan notebook training:
/// - Input: RGB 224x224 Float32 dalam rentang [0.0 .. 255.0]
///   (layer Rescaling(1/255) sudah tertanam native di dalam file .tflite).
/// - Output: Probabilitas mask [1, 224, 224, 1] dalam rentang [0.0 .. 1.0].
class UnetSegmentationService {
  UnetSegmentationService._();
  static final UnetSegmentationService instance = UnetSegmentationService._();

  Interpreter? _interpreter;
  IsolateInterpreter? _isolateInterpreter;
  bool _isInitializing = false;

  bool get isReady => _isolateInterpreter != null;

  /// Memuat model TFLite ke memori sekali saja (singleton).
  Future<void> initialize() async {
    if (_isolateInterpreter != null) return;
    if (_isInitializing) {
      while (_isInitializing) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      return;
    }

    _isInitializing = true;
    try {
      final options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset(
        AppConfig.modelAssetPath,
        options: options,
      );
      _isolateInterpreter = await IsolateInterpreter.create(
        address: _interpreter!.address,
      );
      debugPrint('LeafScan: Model U-Net TFLite berhasil dimuat.');
    } catch (e) {
      debugPrint('LeafScan: Gagal memuat model U-Net TFLite: $e');
      rethrow;
    } finally {
      _isInitializing = false;
    }
  }

  /// Evaluasi cepat kualitas foto (kecerahan, ketajaman/blur & resolusi) di Isolate.
  static Future<ImageQualityReport> inspectImageQuality(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    return Isolate.run(() {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        return const ImageQualityReport(
          width: 0,
          height: 0,
          meanBrightness: 128,
          sharpnessScore: 0,
          isTooDark: false,
          isTooBright: false,
          isBlurry: false,
          isLowResolution: true,
        );
      }

      final oriented = img.bakeOrientation(decoded);
      const sampleSize = 128;
      final sample = img.copyResize(
        oriented,
        width: sampleSize,
        height: sampleSize,
      );

      final lumaGrid = Float64List(sampleSize * sampleSize);
      double sumLuma = 0;
      for (int y = 0; y < sampleSize; y++) {
        for (int x = 0; x < sampleSize; x++) {
          final p = sample.getPixel(x, y);
          final luma = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
          lumaGrid[y * sampleSize + x] = luma;
          sumLuma += luma;
        }
      }
      final meanBrightness = sumLuma / (sampleSize * sampleSize);

      // Hitung Laplacian variance pada piksel interior untuk deteksi buram/goyang
      double sumLap = 0;
      double sumLapSq = 0;
      int lapCount = 0;
      for (int y = 1; y < sampleSize - 1; y++) {
        final row = y * sampleSize;
        for (int x = 1; x < sampleSize - 1; x++) {
          final center = lumaGrid[row + x];
          final lap = (4.0 * center) -
              lumaGrid[row + x - 1] -
              lumaGrid[row + x + 1] -
              lumaGrid[(y - 1) * sampleSize + x] -
              lumaGrid[(y + 1) * sampleSize + x];
          sumLap += lap;
          sumLapSq += lap * lap;
          lapCount++;
        }
      }
      final meanLap = lapCount > 0 ? sumLap / lapCount : 0.0;
      final sharpnessScore =
          lapCount > 0 ? (sumLapSq / lapCount) - (meanLap * meanLap) : 100.0;

      return ImageQualityReport(
        width: oriented.width,
        height: oriented.height,
        meanBrightness: meanBrightness,
        sharpnessScore: sharpnessScore,
        isTooDark: meanBrightness < 42,
        isTooBright: meanBrightness > 228,
        isBlurry: sharpnessScore < 28.0,
        isLowResolution: oriented.width < 224 || oriented.height < 224,
      );
    });
  }

  /// Memutar atau memotong foto menjadi kotak 1:1 (posisi geser `cropAlignX/Y` -1..1) di Isolate.
  static Future<Uint8List> transformImageBytes(
    Uint8List sourceBytes, {
    int rotateQuarterTurns = 0,
    bool centerSquareCrop = false,
    double cropAlignX = 0.0,
    double cropAlignY = 0.0,
  }) async {
    return Isolate.run(() {
      final decoded = img.decodeImage(sourceBytes);
      if (decoded == null) {
        throw const FormatException('Format gambar tidak dapat dibaca.');
      }
      img.Image processed = img.bakeOrientation(decoded);

      final turns = rotateQuarterTurns % 4;
      if (turns != 0) {
        processed = img.copyRotate(processed, angle: turns * 90);
      }

      if (centerSquareCrop) {
        final side = processed.width < processed.height
            ? processed.width
            : processed.height;
        final maxX = processed.width - side;
        final maxY = processed.height - side;
        final normX = ((cropAlignX.clamp(-1.0, 1.0) + 1.0) * 0.5);
        final normY = ((cropAlignY.clamp(-1.0, 1.0) + 1.0) * 0.5);
        final x = (normX * maxX).round().clamp(0, maxX);
        final y = (normY * maxY).round().clamp(0, maxY);
        processed = img.copyCrop(processed, x: x, y: y, width: side, height: side);
      }

      return Uint8List.fromList(img.encodeJpg(processed, quality: 90));
    });
  }

  /// Menghitung metrik luas infeksi, status sehat/sakit, keparahan, dan confidence.
  ///
  /// Perbaikan dari versi lama:
  /// - Saat daun SEHAT (< 1%), confidence dihitung dari rata-rata `(1 - p)`
  ///   sehingga menampilkan keyakinan sehat (misal 98.5%), bukan 0.0%.
  static MaskMetrics computeMetrics(
    List<double> probabilities, {
    double threshold = AppConfig.maskThreshold,
    double areaThresholdPercent = AppConfig.areaThresholdPercent,
  }) {
    if (probabilities.isEmpty) {
      return const MaskMetrics(
        isHealthy: true,
        infectedAreaPercentage: 0.0,
        confidencePercentage: 0.0,
        severity: SeverityLevel.healthy,
      );
    }

    int infectedCount = 0;
    double infectedProbSum = 0.0;
    double healthyProbSum = 0.0;

    for (final p in probabilities) {
      final clamped = p.clamp(0.0, 1.0);
      if (clamped > threshold) {
        infectedCount++;
        infectedProbSum += clamped;
      } else {
        healthyProbSum += (1.0 - clamped);
      }
    }

    final totalPixels = probabilities.length;
    final rawAreaPct = (infectedCount / totalPixels) * 100.0;
    final areaPct = double.parse(rawAreaPct.toStringAsFixed(2));
    final isHealthy = areaPct < areaThresholdPercent;
    final severity = SeverityLevel.fromAreaPercentage(areaPct);

    double rawConfidence;
    if (!isHealthy && infectedCount > 0) {
      rawConfidence = (infectedProbSum / infectedCount) * 100.0;
    } else {
      final healthyCount = totalPixels - infectedCount;
      rawConfidence =
          healthyCount > 0 ? (healthyProbSum / healthyCount) * 100.0 : 0.0;
    }

    final confidencePct =
        double.parse(rawConfidence.clamp(0.0, 100.0).toStringAsFixed(1));

    return MaskMetrics(
      isHealthy: isHealthy,
      infectedAreaPercentage: areaPct,
      confidencePercentage: confidencePct,
      severity: severity,
    );
  }

  /// Menjalankan full pipeline on-device: preprocess -> TFLite U-Net -> overlay semi-transparan.
  Future<SegmentationResult> analyzeImageBytes(Uint8List rawImageBytes) async {
    await initialize();
    final totalWatch = Stopwatch()..start();

    // 1. Preprocess gambar di background Isolate (decode, EXIF fix, RGB 224x224)
    final prep = await Isolate.run(() => _preprocessInIsolate(rawImageBytes));

    // 2. Jalankan inferensi TFLite di IsolateInterpreter
    final inputTensor = prep.inputTensorFlat.reshape([
      1,
      AppConfig.unetInputSize,
      AppConfig.unetInputSize,
      3,
    ]);
    final outputBuffer = List.generate(
      1,
      (_) => List.generate(
        AppConfig.unetInputSize,
        (_) => List.generate(
          AppConfig.unetInputSize,
          (_) => List<double>.filled(1, 0.0),
        ),
      ),
    );

    await _isolateInterpreter!.run(inputTensor, outputBuffer);

    // 3. Flatten probabilities 224x224
    const size = AppConfig.unetInputSize;
    final flatProbs = Float32List(size * size);
    int idx = 0;
    for (int y = 0; y < size; y++) {
      final row = outputBuffer[0][y];
      for (int x = 0; x < size; x++) {
        flatProbs[idx++] = row[x][0];
      }
    }

    // 4. Hitung metrik akurat
    final metrics = computeMetrics(flatProbs);

    // 5. Render overlay merah semi-transparan + garis kontur (agar tekstur lesi tetap terlihat!)
    final overlayBytes = await Isolate.run(
      () => _renderOverlayInIsolate(
        compressedOriginalBytes: prep.compressedOriginalBytes,
        maskProbs: flatProbs,
        maskSize: size,
        isHealthy: metrics.isHealthy,
      ),
    );

    totalWatch.stop();
    debugPrint(
      'LeafScan On-Device U-Net: ${totalWatch.elapsedMilliseconds} ms | '
      'area=${metrics.infectedAreaPercentage}% | conf=${metrics.confidencePercentage}%',
    );

    return SegmentationResult(
      isHealthy: metrics.isHealthy,
      infectedAreaPercentage: metrics.infectedAreaPercentage,
      confidencePercentage: metrics.confidencePercentage,
      severity: metrics.severity,
      overlayImageBytes: overlayBytes,
      compressedOriginalBytes: prep.compressedOriginalBytes,
      inferenceTimeMs: totalWatch.elapsedMilliseconds,
    );
  }

  static _PreprocessedData _preprocessInIsolate(Uint8List rawBytes) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Gambar tidak valid atau rusak.');
    }

    // Perbaiki orientasi EXIF kamera ponsel
    img.Image oriented = img.bakeOrientation(decoded);

    // Kompres resolusi tampilan/upload ke maks 1024px agar hemat RAM & kuota
    const maxDisplayDim = 1024;
    if (oriented.width > maxDisplayDim || oriented.height > maxDisplayDim) {
      if (oriented.width >= oriented.height) {
        oriented = img.copyResize(oriented, width: maxDisplayDim);
      } else {
        oriented = img.copyResize(oriented, height: maxDisplayDim);
      }
    }

    final compressedOriginal = Uint8List.fromList(
      img.encodeJpg(oriented, quality: 88),
    );

    // Resize ke 224x224 RGB sesuai notebook training U-Net
    const target = AppConfig.unetInputSize;
    final resized = img.copyResize(
      oriented,
      width: target,
      height: target,
      interpolation: img.Interpolation.linear,
    );

    final flat = Float32List(target * target * 3);
    int ptr = 0;
    for (int y = 0; y < target; y++) {
      for (int x = 0; x < target; x++) {
        final pixel = resized.getPixel(x, y);
        // Urutan RGB [0..255] sesuai skimage.io.imread / PIL RGB pada training
        flat[ptr++] = pixel.r.toDouble();
        flat[ptr++] = pixel.g.toDouble();
        flat[ptr++] = pixel.b.toDouble();
      }
    }

    return _PreprocessedData(
      inputTensorFlat: flat,
      compressedOriginalBytes: compressedOriginal,
      displayWidth: oriented.width,
      displayHeight: oriented.height,
    );
  }

  static Uint8List _renderOverlayInIsolate({
    required Uint8List compressedOriginalBytes,
    required Float32List maskProbs,
    required int maskSize,
    required bool isHealthy,
  }) {
    if (isHealthy) {
      return compressedOriginalBytes;
    }

    final base = img.decodeImage(compressedOriginalBytes);
    if (base == null) return compressedOriginalBytes;

    final w = base.width;
    final h = base.height;

    // Precompute binary mask 224x224 dan deteksi tepi (contour)
    final binary = Uint8List(maskSize * maskSize);
    for (int i = 0; i < maskProbs.length; i++) {
      binary[i] = maskProbs[i] > AppConfig.maskThreshold ? 1 : 0;
    }

    final isEdge = Uint8List(maskSize * maskSize);
    for (int y = 0; y < maskSize; y++) {
      for (int x = 0; x < maskSize; x++) {
        final idx = y * maskSize + x;
        if (binary[idx] == 0) continue;
        final top = y > 0 ? binary[(y - 1) * maskSize + x] : 0;
        final bottom = y < maskSize - 1 ? binary[(y + 1) * maskSize + x] : 0;
        final left = x > 0 ? binary[y * maskSize + (x - 1)] : 0;
        final right = x < maskSize - 1 ? binary[y * maskSize + (x + 1)] : 0;
        if (top == 0 || bottom == 0 || left == 0 || right == 0) {
          isEdge[idx] = 1;
        }
      }
    }

    // Alpha-blend semi-transparan agar tekstur bercak tetap terlihat jelas oleh petani & Gemini
    const double fillAlpha = 0.42;
    const double edgeAlpha = 0.85;

    for (int y = 0; y < h; y++) {
      final my = ((y * maskSize) ~/ h).clamp(0, maskSize - 1);
      final rowOffset = my * maskSize;
      for (int x = 0; x < w; x++) {
        final mx = ((x * maskSize) ~/ w).clamp(0, maskSize - 1);
        final mIdx = rowOffset + mx;
        if (binary[mIdx] == 0) continue;

        final pixel = base.getPixel(x, y);
        final alpha = isEdge[mIdx] == 1 ? edgeAlpha : fillAlpha;
        final inv = 1.0 - alpha;

        final nr = (pixel.r * inv + 240.0 * alpha).round().clamp(0, 255);
        final ng = (pixel.g * inv + 35.0 * alpha).round().clamp(0, 255);
        final nb = (pixel.b * inv + 35.0 * alpha).round().clamp(0, 255);

        base.setPixelRgb(x, y, nr, ng, nb);
      }
    }

    return Uint8List.fromList(img.encodeJpg(base, quality: 88));
  }

  Future<void> dispose() async {
    await _isolateInterpreter?.close();
    _interpreter?.close();
    _isolateInterpreter = null;
    _interpreter = null;
  }
}
