import 'dart:typed_data';
import 'package:flutter/material.dart';

enum ImageCompareMode { overlay, split, original }

/// Penampil gambar interaktif dengan mode Overlay Bercak, Foto Asli,
/// Slider Before/After, dan Full-Screen Pinch-to-Zoom tanpa memotong tepi daun.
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
    _mode = widget.isHealthy
        ? ImageCompareMode.original
        : ImageCompareMode.overlay;
  }

  @override
  void didUpdateWidget(covariant BeforeAfterImageViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isHealthy != widget.isHealthy) {
      _mode = widget.isHealthy
          ? ImageCompareMode.original
          : ImageCompareMode.overlay;
    }
  }

  void _openFullScreenZoom() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenZoomViewer(
          originalBytes: widget.originalBytes,
          overlayBytes: widget.overlayBytes,
          initialShowOverlay:
              !widget.isHealthy && _mode != ImageCompareMode.original,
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
          child: Container(
            color: const Color(0xFF101713),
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
                        // Layer dasar: Foto Asli utuh (BoxFit.contain agar bercak tepi tidak terpotong)
                        Image.memory(
                          widget.originalBytes,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),

                        // Layer atas: Overlay (penuh atau terpotong sesuai slider)
                        if (!widget.isHealthy &&
                            _mode == ImageCompareMode.overlay)
                          Image.memory(
                            widget.overlayBytes,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          ),

                        if (!widget.isHealthy &&
                            _mode == ImageCompareMode.split)
                          ClipRect(
                            clipper: _HorizontalSplitClipper(_splitRatio),
                            child: Image.memory(
                              widget.overlayBytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                          ),

                        // Garis & Handle Slider yang lebih besar untuk jari di kebun
                        if (!widget.isHealthy &&
                            _mode == ImageCompareMode.split)
                          Positioned(
                            left: width * _splitRatio - 22,
                            top: 0,
                            bottom: 0,
                            width: 44,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 2.5,
                                  color: Colors.white,
                                ),
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.35),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.compare_arrows_rounded,
                                    size: 21,
                                    color: Color(0xFF1B5E3A),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Label sudut kiri atas (font lebih besar agar jelas di bawah matahari)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.68),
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
                                              ? 'Kiri: Bercak · Kanan: Asli'
                                              : 'Tanda Area Bercak',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Tombol Zoom layar penuh
                        Positioned(
                          bottom: 10,
                          right: 10,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              onTap: _openFullScreenZoom,
                              borderRadius: BorderRadius.circular(12),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.zoom_in_rounded,
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Perbesar',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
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
        ),
        if (!widget.isHealthy) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ImageCompareMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: ImageCompareMode.overlay,
                  label: Text('Bercak'),
                  icon: Icon(Icons.layers_rounded, size: 17),
                ),
                ButtonSegment(
                  value: ImageCompareMode.split,
                  label: Text('Geser'),
                  icon: Icon(Icons.compare_rounded, size: 17),
                ),
                ButtonSegment(
                  value: ImageCompareMode.original,
                  label: Text('Asli'),
                  icon: Icon(Icons.image_outlined, size: 17),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (selection) {
                setState(() => _mode = selection.first);
              },
            ),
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
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * ratio, size.height);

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
          _showOverlay && !widget.isHealthy
              ? 'Detail Area Bercak'
              : 'Detail Foto Asli',
          style: const TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          if (!widget.isHealthy)
            TextButton.icon(
              onPressed: () => setState(() => _showOverlay = !_showOverlay),
              icon: Icon(
                _showOverlay
                    ? Icons.visibility_off_rounded
                    : Icons.layers_rounded,
                color: Colors.white,
                size: 18,
              ),
              label: Text(
                _showOverlay ? 'Lihat Asli' : 'Lihat Bercak',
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
