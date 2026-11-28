import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/unet_segmentation_service.dart';

/// Layar Pratinjau & Penyesuaian Foto sebelum dipindai oleh U-Net.
///
/// Membantu petani memastikan foto tidak gelap, buram, atau terpotong
/// (plus opsi Putar 90° dan Potong Fokus 1:1 agar proporsi sesuai input U-Net).
class PhotoPreviewScreen extends StatefulWidget {
  final File imageFile;

  const PhotoPreviewScreen({super.key, required this.imageFile});

  @override
  State<PhotoPreviewScreen> createState() => _PhotoPreviewScreenState();
}

class _PhotoPreviewScreenState extends State<PhotoPreviewScreen> {
  Uint8List? _originalBytes;
  Uint8List? _previewBytes;
  ImageQualityReport? _qualityReport;
  int _quarterTurns = 0;
  bool _cropSquare = false;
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
      _previewBytes = bytes;
      _qualityReport = quality;
    });
  }

  Future<void> _applyTransform({int? turns, bool? square}) async {
    if (_originalBytes == null || _isTransforming) return;
    final nextTurns = turns ?? _quarterTurns;
    final nextSquare = square ?? _cropSquare;

    setState(() {
      _quarterTurns = nextTurns;
      _cropSquare = nextSquare;
      _isTransforming = true;
    });

    try {
      final transformed = await UnetSegmentationService.transformImageBytes(
        _originalBytes!,
        rotateQuarterTurns: nextTurns,
        centerSquareCrop: nextSquare,
      );
      if (!mounted) return;
      setState(() {
        _previewBytes = transformed;
        _isTransforming = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isTransforming = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memproses foto: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warning = _qualityReport?.warningMessage;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Periksa Foto Daun'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            children: [
              // Peringatan kualitas cahaya / resolusi jika ada
              if (warning != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.amber.shade400),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.light_mode_rounded,
                        color: Colors.amber.shade900,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          warning,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.amber.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Preview gambar
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_previewBytes != null)
                        Image.memory(
                          _previewBytes!,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        )
                      else
                        const Center(child: CircularProgressIndicator()),
                      if (_isTransforming)
                        Container(
                          color: Colors.black45,
                          child: const Center(
                            child: CircularProgressIndicator(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Alat penyesuaian cepat (Putar & Fokus 1:1)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isTransforming
                          ? null
                          : () => _applyTransform(turns: (_quarterTurns + 1) % 4),
                      icon: const Icon(Icons.rotate_right_rounded, size: 20),
                      label: const Text('Putar 90°'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isTransforming
                          ? null
                          : () => _applyTransform(square: !_cropSquare),
                      icon: Icon(
                        _cropSquare
                            ? Icons.crop_free_rounded
                            : Icons.crop_square_rounded,
                        size: 20,
                      ),
                      label: Text(_cropSquare ? 'Penuh' : 'Fokus 1:1'),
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
                      onPressed: () => Navigator.of(context).pop<Uint8List?>(null),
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
                      onPressed: (_previewBytes == null || _isTransforming)
                          ? null
                          : () => Navigator.of(context).pop<Uint8List?>(_previewBytes),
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
