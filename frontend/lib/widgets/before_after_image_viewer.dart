import 'dart:typed_data';
import 'package:flutter/material.dart';

enum ImageCompareMode { overlay, split, original }

/// Penampil gambar interaktif dengan mode Overlay AI, Foto Asli,
/// Slider Before/After, dan Full-Screen Pinch-to-Zoom.
class BeforeAfterImageViewer extends StatefulWidget {
  final Uint8List originalBytes;
  final Uint8List overlayBytes;
  final bool isHealthy;

  const BeforeAfterImageViewer({
    super.key,
    required this.originalBytes,
    required this.overlayBytes,
    required this.isHealthy,
  });

  @override
  State<BeforeAfterImageViewer> createState() => _BeforeAfterImageViewerState();
}

class _BeforeAfterImageViewerState extends State<BeforeAfterImageViewer> {
  late ImageCompareMode _mode;
  double _splitRatio = 0.5;

  @override
  void initState() {
    super.initState();
    _mode = widget.isHealthy ? ImageCompareMode.original : ImageCompareMode.overlay;
  }

  void _openFullScreenZoom() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenZoomViewer(
          originalBytes: widget.originalBytes,
          overlayBytes: widget.overlayBytes,
          initialShowOverlay: !widget.isHealthy && _mode != ImageCompareMode.original,
          isHealthy: widget.isHealthy,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  onHorizontalDragUpdate: _mode == ImageCompareMode.split
                      ? (details) {
                          setState(() {
                            _splitRatio = (details.localPosition.dx / width)
                                .clamp(0.05, 0.95);
                          });
                        }
                      : null,
                  onDoubleTap: _openFullScreenZoom,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Layer dasar: Foto Asli
                      Image.memory(
                        widget.originalBytes,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),

                      // Layer atas: Overlay (penuh atau terpotong sesuai slider)
                      if (!widget.isHealthy && _mode == ImageCompareMode.overlay)
                        Image.memory(
                          widget.overlayBytes,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),

                      if (!widget.isHealthy && _mode == ImageCompareMode.split)
                        ClipRect(
                          clipper: _HorizontalSplitClipper(_splitRatio),
                          child: Image.memory(
                            widget.overlayBytes,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                          ),
                        ),

                      // Garis & Handle Slider
                      if (!widget.isHealthy && _mode == ImageCompareMode.split)
                        Positioned(
                          left: width * _splitRatio - 18,
                          top: 0,
                          bottom: 0,
                          width: 36,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 2.5,
                                color: Colors.white,
                              ),
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.3),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.compare_arrows_rounded,
                                  size: 18,
                                  color: Color(0xFF1B5E3A),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Label sudut kiri atas
                      Positioned(
                        top: 12,
                        left: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: widget.isHealthy
                                      ? const Color(0xFF4ADE80)
                                      : const Color(0xFFEF4444),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.isHealthy
                                    ? 'Foto Daun (Sehat)'
                                    : _mode == ImageCompareMode.original
                                        ? 'Foto Asli'
                                        : _mode == ImageCompareMode.split
                                            ? 'Kiri: Overlay · Kanan: Asli'
                                            : 'Area Bercak (Overlay AI)',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Tombol Zoom layar penuh
                      Positioned(
                        bottom: 12,
                        right: 12,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: _openFullScreenZoom,
                            borderRadius: BorderRadius.circular(12),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.zoom_in_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Perbesar',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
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
        if (!widget.isHealthy) ...[
          const SizedBox(height: 10),
          SegmentedButton<ImageCompareMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: ImageCompareMode.overlay,
                label: Text('Overlay'),
                icon: Icon(Icons.layers_rounded, size: 16),
              ),
              ButtonSegment(
                value: ImageCompareMode.split,
                label: Text('Geser'),
                icon: Icon(Icons.compare_rounded, size: 16),
              ),
              ButtonSegment(
                value: ImageCompareMode.original,
                label: Text('Asli'),
                icon: Icon(Icons.image_outlined, size: 16),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (selection) {
              setState(() => _mode = selection.first);
            },
          ),
        ],
      ],
    );
  }
}

class _HorizontalSplitClipper extends CustomClipper<Rect> {
  final double ratio;
  const _HorizontalSplitClipper(this.ratio);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * ratio, size.height);

  @override
  bool shouldReclip(covariant _HorizontalSplitClipper oldClipper) {
    return oldClipper.ratio != ratio;
  }
}

class _FullScreenZoomViewer extends StatefulWidget {
  final Uint8List originalBytes;
  final Uint8List overlayBytes;
  final bool initialShowOverlay;
  final bool isHealthy;

  const _FullScreenZoomViewer({
    required this.originalBytes,
    required this.overlayBytes,
    required this.initialShowOverlay,
    required this.isHealthy,
  });

  @override
  State<_FullScreenZoomViewer> createState() => _FullScreenZoomViewerState();
}

class _FullScreenZoomViewerState extends State<_FullScreenZoomViewer> {
  late bool _showOverlay;

  @override
  void initState() {
    super.initState();
    _showOverlay = widget.initialShowOverlay;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _showOverlay && !widget.isHealthy ? 'Detail Overlay AI' : 'Detail Foto Asli',
          style: const TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          if (!widget.isHealthy)
            TextButton.icon(
              onPressed: () => setState(() => _showOverlay = !_showOverlay),
              icon: Icon(
                _showOverlay ? Icons.visibility_off_rounded : Icons.layers_rounded,
                color: Colors.white,
                size: 18,
              ),
              label: Text(
                _showOverlay ? 'Lihat Asli' : 'Overlay',
                style: const TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1.0,
          maxScale: 5.0,
          child: Image.memory(
            _showOverlay && !widget.isHealthy
                ? widget.overlayBytes
                : widget.originalBytes,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
