import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../models/detection_result.dart';

class ResultScreen extends StatefulWidget {
  final DetectionResult result;
  final File originalImage;

  const ResultScreen({
    Key? key,
    required this.result,
    required this.originalImage,
  }) : super(key: key);

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {

  // --- Colors based on health status ---
  Color _getStatusColor() {
    if (widget.result.isHealthy) return const Color(0xFF2D6A4F);
    if (widget.result.infectedAreaPercentage >= 5.0) return const Color(0xFFE63946);
    return const Color(0xFFF77F00);
  }

  String _getAccuracyLabel() {
    if (widget.result.isHealthy) return 'Daun sehat';
    if (widget.result.accuracy >= 90) return 'Tingkat keyakinan tinggi';
    return 'Penyakit terdeteksi';
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getStatusColor();
    final bool isHealthy = widget.result.isHealthy;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF7),
      body: CustomScrollView(
        slivers: [
          // === COLLAPSING APP BAR ===
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            backgroundColor: isHealthy ? const Color(0xFF2D6A4F) : const Color(0xFF1B4332),
            leading: IconButton(
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.3),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 20),
              ),
              onPressed: () => Navigator.pop(context),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Image: heatmap for diseased, original for healthy
                  isHealthy
                      ? Image.file(widget.originalImage, fit: BoxFit.cover)
                      : CachedNetworkImage(
                          imageUrl: widget.result.heatmapImageUrl,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => Container(
                            color: Colors.grey[200],
                            child: const Center(child: CircularProgressIndicator()),
                          ),
                          errorWidget: (context, url, error) => Image.file(
                            widget.originalImage,
                            fit: BoxFit.cover,
                          ),
                        ),
                  // Gradient overlay
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 120,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withOpacity(0.6),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Badge on image
                  Positioned(
                    bottom: 16,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isHealthy
                            ? const Color(0xFF2D6A4F).withOpacity(0.8)
                            : Colors.black.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: isHealthy 
                                  ? const Color(0xFF95D5B2) 
                                  : const Color(0xFFFF0000), // Pure Red dot
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isHealthy 
                                ? 'Daun sehat' 
                                : 'Area terinfeksi (AI Overlay)',
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // === CONTENT ===
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // === STATUS CARD (HEALTHY / DISEASED) ===
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isHealthy ? const Color(0xFFD8F3DC) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: isHealthy
                          ? Border.all(color: const Color(0xFF95D5B2), width: 1)
                          : null,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Status indicator
                        Row(
                          children: [
                            Icon(
                              isHealthy ? Icons.check_circle_rounded : Icons.warning_rounded,
                              size: 20,
                              color: statusColor,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isHealthy ? 'Daun Sehat' : 'Penyakit Terdeteksi',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Disease name
                        Text(
                          widget.result.diseaseName,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: isHealthy ? const Color(0xFF1B4332) : const Color(0xFF1B4332),
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Accuracy Score bar
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Akurasi AI',
                              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                            ),
                            Text(
                              '${widget.result.accuracy}%  ·  ${_getAccuracyLabel()}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: widget.result.accuracy / 100,
                            backgroundColor: Colors.grey[100],
                            color: statusColor,
                            minHeight: 6,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Area Coverage
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Luas Area Infeksi',
                              style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                            ),
                            Text(
                              '${widget.result.infectedAreaPercentage}%',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: widget.result.infectedAreaPercentage / 100,
                            backgroundColor: Colors.grey[100],
                            color: isHealthy ? const Color(0xFF95D5B2) : const Color(0xFFE63946),
                            minHeight: 6,
                          ),
                        ),

                        const SizedBox(height: 12),
                        Text(
                          isHealthy
                              ? 'Area infeksi di bawah 1% menunjukkan tidak ada gejala penyakit yang signifikan.'
                              : 'Akurasi menunjukkan tingkat keyakinan AI. Area infeksi menunjukkan persentase sebaran penyakit pada daun.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[500],
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // === AI ANALYSIS CARD (Always shown) ===
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.smart_toy_rounded, size: 18, color: Colors.grey[600]),
                            const SizedBox(width: 8),
                            Text(
                              isHealthy ? 'Analisis AI' : 'Penjelasan AI',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1B4332),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFD8F3DC),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                widget.result.modelUsed,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF2D6A4F),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          widget.result.description,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[700],
                            height: 1.7,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // === SOLUTIONS CARD (Always shown - different title) ===
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isHealthy ? Icons.spa_rounded : Icons.lightbulb_outline_rounded,
                              size: 18,
                              color: Colors.grey[600],
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isHealthy ? 'Tips Perawatan & Pencegahan' : 'Solusi & Pencegahan',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1B4332),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        ...widget.result.solutions.asMap().entries.map((entry) {
                          final index = entry.key;
                          final solution = entry.value;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  decoration: BoxDecoration(
                                    color: isHealthy
                                        ? const Color(0xFFD8F3DC)
                                        : const Color(0xFFFFF3E0),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${index + 1}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isHealthy
                                            ? const Color(0xFF2D6A4F)
                                            : const Color(0xFFF57C00),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    solution,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.grey[700],
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Scan again button
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      label: const Text(
                        'Scan Ulang',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2D6A4F),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
