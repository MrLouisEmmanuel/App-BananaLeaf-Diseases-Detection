import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../services/unet_segmentation_service.dart';

/// Hasil aksi dari layar pratinjau foto.
class PhotoPreviewResult {
  final Uint8List? confirmedBytes;
  final bool shouldRetake;

  const PhotoPreviewResult._({
    this.confirmedBytes,
    this.shouldRetake = false,
  });

  const PhotoPreviewResult.confirmed(Uint8List bytes)
      : this._(confirmedBytes: bytes, shouldRetake: false);

  const PhotoPreviewResult.retake()
      : this._(confirmedBytes: null, shouldRetake: true);
}

/// Layar Pratinjau & Penyesuaian Foto sebelum dipindai.
///
/// Mendukung:
/// - Pengecekan otomatis cahaya (gelap/silau), ketajaman (buram/goyang), & resolusi.
/// - Putar 90° dan bingkai Fokus 1:1 yang dapat digeser langsung ke area bercak.
/// - Tombol "Foto Ulang" yang langsung membuka kamera/galeri kembali (1 klik).
class PhotoPreviewScreen extends StatefulWidget {
  final File imageFile;

  const PhotoPreviewScreen({super.key, required this.imageFile});

  @override
  State<PhotoPreviewScreen> createState() => _PhotoPreviewScreenState();
}

class _PhotoPreviewScreenState extends State<PhotoPreviewScreen> {
  Uint8List? _originalBytes;
  Uint8List? _displayBytes;
  ImageQualityReport? _qualityReport;
  int _quarterTurns = 0;
  bool _cropSquare = false;
  double _cropAlignX = 0.0;
  double _cropAlignY = 0.0;
  bool _isTransforming = false;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    final bytes = await widget.imageFile.readAsBytes();
    final quality = await UnetSegmentationService.inspectImageQuality(
      widget.imageFile,
    );
    if (!mounted) return;
    setState(() {
      _originalBytes = bytes;
      _displayBytes = bytes;
      _qualityReport = quality;
    });
  }

  Future<void> _rotatePhoto() async {
    if (_originalBytes == null || _isTransforming) return;
    final nextTurns = (_quarterTurns + 1) % 4;
    setState(() {
      _quarterTurns = nextTurns;
      _cropAlignX = 0.0;
      _cropAlignY = 0.0;
      _isTransforming = true;
    });

    try {
      final rotated = await UnetSegmentationService.transformImageBytes(
        _originalBytes!,
        rotateQuarterTurns: nextTurns,
        centerSquareCrop: false,
      );
      if (!mounted) return;
      setState(() {
        _displayBytes = rotated;
        _isTransforming = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isTransforming = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memutar foto: $e')),
      );
    }
  }

  Future<void> _confirmAndAnalyze() async {
    if (_originalBytes == null || _isTransforming) return;

    // Jika tidak ada rotasi dan tidak memakai fokus 1:1, langsung kembalikan bytes asli
    if (_quarterTurns == 0 && !_cropSquare) {
      Navigator.of(context).pop(PhotoPreviewResult.confirmed(_originalBytes!));
      return;
    }

    setState(() => _isTransforming = true);
    try {
      final finalBytes = await UnetSegmentationService.transformImageBytes(
        _originalBytes!,
        rotateQuarterTurns: _quarterTurns,
        centerSquareCrop: _cropSquare,
        cropAlignX: _cropAlignX,
        cropAlignY: _cropAlignY,
      );
      if (!mounted) return;
      Navigator.of(context).pop(PhotoPreviewResult.confirmed(finalBytes));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isTransforming = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memproses foto: $e')),
      );
    }
  }

  double _currentImageAspectRatio() {
    final q = _qualityReport;
    if (q == null || q.width <= 0 || q.height <= 0) return 1.0;
    final isOddTurn = _quarterTurns % 2 == 1;
    final w = isOddTurn ? q.height : q.width;
    final h = isOddTurn ? q.width : q.height;
    return w / h;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = _qualityReport;
    final warning = report?.warningMessage;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Periksa Foto Daun'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
          child: Column(
            children: [
              // Peringatan kualitas cahaya / buram / resolusi atau panduan singkat
              if (warning != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.warningSurface(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.warningBorder(context)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        (report?.isBlurry ?? false)
                            ? Icons.blur_on_rounded
                            : Icons.light_mode_rounded,
                        color: AppColors.warningOnSurface(context),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          warning,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.warningOnSurface(context),
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.infoSurface(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.infoBorder(context)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _cropSquare
                            ? Icons.open_with_rounded
                            : Icons.center_focus_strong_rounded,
                        size: 18,
                        color: AppColors.infoOnSurface(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _cropSquare
                              ? 'Geser kotak hijau tepat ke bagian bercak daun yang ingin diperiksa.'
                              : 'Pastikan helai daun jelas & fokus. Aktifkan "Fokus 1:1" bila latar terlalu luas.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.infoOnSurface(context),
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Preview gambar + bingkai Fokus 1:1 interaktif
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final boxW = constraints.maxWidth;
                      final boxH = constraints.maxHeight;
                      final imgAspect = _currentImageAspectRatio();
                      final boxAspect = boxW / math.max(1.0, boxH);

                      double renderW;
                      double renderH;
                      if (imgAspect > boxAspect) {
                        renderW = boxW;
                        renderH = boxW / imgAspect;
                      } else {
                        renderH = boxH;
                        renderW = boxH * imgAspect;
                      }
                      final offsetX = (boxW - renderW) / 2;
                      final offsetY = (boxH - renderH) / 2;
                      final squareSide = math.min(renderW, renderH);
                      final maxMoveX = math.max(0.0, renderW - squareSide);
                      final maxMoveY = math.max(0.0, renderH - squareSide);

                      final cropLeft = offsetX +
                          ((_cropAlignX + 1.0) * 0.5) * maxMoveX;
                      final cropTop = offsetY +
                          ((_cropAlignY + 1.0) * 0.5) * maxMoveY;

                      return GestureDetector(
                        onPanUpdate: _cropSquare
                            ? (details) {
                                setState(() {
                                  if (maxMoveX > 1) {
                                    _cropAlignX = (_cropAlignX +
                                            (details.delta.dx * 2.0 / maxMoveX))
                                        .clamp(-1.0, 1.0);
                                  }
                                  if (maxMoveY > 1) {
                                    _cropAlignY = (_cropAlignY +
                                            (details.delta.dy * 2.0 / maxMoveY))
                                        .clamp(-1.0, 1.0);
                                  }
                                });
                              }
                            : null,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_displayBytes != null)
                              Image.memory(
                                _displayBytes!,
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                              )
                            else
                              const Center(child: CircularProgressIndicator()),

                            // Overlay bingkai Fokus 1:1 yang bisa digeser
                            if (_cropSquare && _displayBytes != null)
                              CustomPaint(
                                painter: _CropFrameOverlayPainter(
                                  cropRect: Rect.fromLTWH(
                                    cropLeft,
                                    cropTop,
                                    squareSide,
                                    squareSide,
                                  ),
                                ),
                              ),

                            if (_isTransforming)
                              Container(
                                color: Colors.black54,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Alat penyesuaian cepat (Putar & Fokus 1:1)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isTransforming ? null : _rotatePhoto,
                      icon: const Icon(Icons.rotate_right_rounded, size: 20),
                      label: const Text('Putar 90°'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isTransforming
                          ? null
                          : () {
                              setState(() {
                                _cropSquare = !_cropSquare;
                                if (!_cropSquare) {
                                  _cropAlignX = 0.0;
                                  _cropAlignY = 0.0;
                                }
                              });
                            },
                      icon: Icon(
                        _cropSquare
                            ? Icons.crop_free_rounded
                            : Icons.crop_square_rounded,
                        size: 20,
                      ),
                      label: Text(_cropSquare ? 'Foto Penuh' : 'Fokus 1:1'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _cropSquare
                            ? theme.colorScheme.primaryContainer
                            : null,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Tombol aksi utama
              Row(
                children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: _isTransforming
                          ? null
                          : () => Navigator.of(context)
                              .pop(const PhotoPreviewResult.retake()),
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Foto Ulang'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 54),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: (_displayBytes == null || _isTransforming)
                          ? null
                          : _confirmAndAnalyze,
                      icon: const Icon(Icons.document_scanner_rounded),
                      label: const Text('Mulai Deteksi'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropFrameOverlayPainter extends CustomPainter {
  final Rect cropRect;
  const _CropFrameOverlayPainter({required this.cropRect});

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;

    // Area luar kotak fokus digelapkan semi-transparan
    final maskPath = Path()
      ..addRect(fullRect)
      ..addRRect(RRect.fromRectAndRadius(cropRect, const Radius.circular(12)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      maskPath,
      Paint()..color = Colors.black.withValues(alpha: 0.56),
    );

    // Garis tepi kotak fokus hijau cerah
    final borderPaint = Paint()
      ..color = const Color(0xFF4ADE80)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas.drawRRect(
      RRect.fromRectAndRadius(cropRect, const Radius.circular(12)),
      borderPaint,
    );

    // Garis panduan sepertiga (rule of thirds) halus
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1.0;
    final thirdW = cropRect.width / 3;
    final thirdH = cropRect.height / 3;
    for (int i = 1; i <= 2; i++) {
      canvas.drawLine(
        Offset(cropRect.left + thirdW * i, cropRect.top),
        Offset(cropRect.left + thirdW * i, cropRect.bottom),
        gridPaint,
      );
      canvas.drawLine(
        Offset(cropRect.left, cropRect.top + thirdH * i),
        Offset(cropRect.right, cropRect.top + thirdH * i),
        gridPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CropFrameOverlayPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect;
}
