import 'package:flutter/material.dart';

/// Skeleton loading card saat diagnosis detail diproses di latar belakang,
/// sementara hasil deteksi bercak lokal sudah tampil instan di atas.
class AiShimmerCard extends StatefulWidget {
  final VoidCallback? onCancel;

  const AiShimmerCard({super.key, this.onCancel});

  @override
  State<AiShimmerCard> createState() => _AiShimmerCardState();
}

class _AiShimmerCardState extends State<AiShimmerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Sedang mengidentifikasi jenis penyakit & solusi...',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.onCancel != null)
                  TextButton(
                    onPressed: widget.onCancel,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Batal'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final alpha = 0.08 + (_controller.value * 0.1);
                final barColor = colorScheme.onSurface.withValues(alpha: alpha);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _shimmerLine(double.infinity, 14, barColor),
                    const SizedBox(height: 10),
                    _shimmerLine(double.infinity, 14, barColor),
                    const SizedBox(height: 10),
                    _shimmerLine(220, 14, barColor),
                    const SizedBox(height: 18),
                    _shimmerLine(160, 12, barColor),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _shimmerLine(double width, double height, Color color) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}
