import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../core/utils/date_formatter.dart';
import '../models/ai_diagnosis.dart';
import '../models/scan_record.dart';
import '../models/segmentation_result.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/history_database_service.dart';
import '../services/share_report_service.dart';
import '../widgets/ai_shimmer_card.dart';
import '../widgets/before_after_image_viewer.dart';
import '../widgets/metric_progress_card.dart';

/// Halaman Hasil Deteksi Progresif (Two-Stage):
/// - Tahap 1 (Instan ~200ms): Menampilkan gambar Before/After overlay U-Net,
///   tingkat keparahan, luas area infeksi, dan keyakinan AI.
/// - Tahap 2 (Background): Memperkaya diagnosis & langkah penanganan lewat Gemini AI,
///   dengan fallback panduan lokal otomatis jika petani sedang offline.
class ResultScreen extends StatefulWidget {
  final String userId;
  final Uint8List originalBytes;
  final Uint8List overlayBytes;
  final bool isHealthy;
  final SeverityLevel severity;
  final double infectedAreaPercentage;
  final double confidencePercentage;
  final int inferenceTimeMs;
  final DateTime timestamp;
  final AiDiagnosisService aiService;
  final HistoryDatabaseService historyDb;
  final ScanRecord? existingRecord;
  final VoidCallback? onOpenSettings;

  const ResultScreen._({
    required this.userId,
    required this.originalBytes,
    required this.overlayBytes,
    required this.isHealthy,
    required this.severity,
    required this.infectedAreaPercentage,
    required this.confidencePercentage,
    required this.inferenceTimeMs,
    required this.timestamp,
    required this.aiService,
    required this.historyDb,
    this.existingRecord,
    this.onOpenSettings,
  });

  factory ResultScreen.fromSegmentation({
    required String userId,
    required SegmentationResult segmentation,
    required AiDiagnosisService aiService,
    required HistoryDatabaseService historyDb,
    VoidCallback? onOpenSettings,
  }) {
    return ResultScreen._(
      userId: userId,
      originalBytes: segmentation.compressedOriginalBytes,
      overlayBytes: segmentation.overlayImageBytes,
      isHealthy: segmentation.isHealthy,
      severity: segmentation.severity,
      infectedAreaPercentage: segmentation.infectedAreaPercentage,
      confidencePercentage: segmentation.confidencePercentage,
      inferenceTimeMs: segmentation.inferenceTimeMs,
      timestamp: DateTime.now(),
      aiService: aiService,
      historyDb: historyDb,
      onOpenSettings: onOpenSettings,
    );
  }

  factory ResultScreen.fromRecord({
    required ScanRecord record,
    required Uint8List originalBytes,
    required Uint8List overlayBytes,
    required AiDiagnosisService aiService,
    required HistoryDatabaseService historyDb,
    VoidCallback? onOpenSettings,
  }) {
    return ResultScreen._(
      userId: record.userId,
      originalBytes: originalBytes,
      overlayBytes: overlayBytes,
      isHealthy: record.isHealthy,
      severity: record.severity,
      infectedAreaPercentage: record.infectedAreaPercentage,
      confidencePercentage: record.confidencePercentage,
      inferenceTimeMs: record.inferenceTimeMs,
      timestamp: record.createdAt,
      aiService: aiService,
      historyDb: historyDb,
      existingRecord: record,
      onOpenSettings: onOpenSettings,
    );
  }

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  AiDiagnosis? _diagnosis;
  bool _isLoadingAi = false;
  AiErrorType? _lastErrorType;
  String? _lastErrorMessage;
  CancelToken? _cancelToken;

  int? _savedRecordId;
  bool _isSharing = false;
  late final TextEditingController _noteController;
  bool _noteDirty = false;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(
      text: widget.existingRecord?.farmerNote ?? '',
    );

    if (widget.existingRecord != null) {
      _savedRecordId = widget.existingRecord!.id;
      _diagnosis = widget.existingRecord!.toAiDiagnosis();
    } else {
      _initializeFreshScan();
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Layar ditutup');
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _initializeFreshScan() async {
    final initialOffline = AiDiagnosis.offlineFallback(
      isHealthy: widget.isHealthy,
      infectedAreaPercentage: widget.infectedAreaPercentage,
    );

    // 1. Simpan otomatis ke SQLite terlebih dahulu agar tidak pernah hilang
    try {
      final paths = await widget.historyDb.persistScanImages(
        originalBytes: widget.originalBytes,
        overlayBytes: widget.overlayBytes,
      );
      final record = ScanRecord(
        userId: widget.userId,
        createdAt: widget.timestamp,
        originalImagePath: paths.originalPath,
        overlayImagePath: paths.overlayPath,
        isHealthy: widget.isHealthy,
        isBananaLeaf: true,
        severity: widget.severity,
        infectedAreaPercentage: widget.infectedAreaPercentage,
        confidencePercentage: widget.confidencePercentage,
        diseaseName: initialOffline.diseaseName,
        scientificName: initialOffline.scientificName,
        description: initialOffline.description,
        solutions: initialOffline.solutions,
        preventionTips: initialOffline.preventionTips,
        modelUsed: initialOffline.modelUsed,
        isOfflineFallback: true,
        inferenceTimeMs: widget.inferenceTimeMs,
      );
      final id = await widget.historyDb.insertRecord(record);
      if (mounted) {
        _savedRecordId = id;
      }
    } catch (e) {
      debugPrint('Gagal auto-save riwayat awal: $e');
    }

    // 2. Jalankan analisis Gemini AI di latar belakang
    await _runGeminiAnalysis();
  }

  Future<void> _runGeminiAnalysis() async {
    _cancelToken?.cancel();
    _cancelToken = CancelToken();

    setState(() {
      _isLoadingAi = true;
      _lastErrorType = null;
      _lastErrorMessage = null;
    });

    try {
      final diagnosis = await widget.aiService.analyzeLeaf(
        originalImageBytes: widget.originalBytes,
        overlayImageBytes: widget.overlayBytes,
        isHealthy: widget.isHealthy,
        infectedAreaPercentage: widget.infectedAreaPercentage,
        confidencePercentage: widget.confidencePercentage,
        cancelToken: _cancelToken,
      );

      if (!mounted) return;
      setState(() {
        _diagnosis = diagnosis;
        _isLoadingAi = false;
      });

      if (_savedRecordId != null) {
        await widget.historyDb.updateDiagnosis(_savedRecordId!, diagnosis);
      }
    } on AiServiceException catch (e) {
      if (!mounted) return;
      final fallback = AiDiagnosis.offlineFallback(
        isHealthy: widget.isHealthy,
        infectedAreaPercentage: widget.infectedAreaPercentage,
        reason: e.message,
      );
      setState(() {
        _diagnosis = fallback;
        _isLoadingAi = false;
        _lastErrorType = e.type;
        _lastErrorMessage = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      final fallback = AiDiagnosis.offlineFallback(
        isHealthy: widget.isHealthy,
        infectedAreaPercentage: widget.infectedAreaPercentage,
        reason: 'Analisis online tidak tersedia saat ini.',
      );
      setState(() {
        _diagnosis = fallback;
        _isLoadingAi = false;
        _lastErrorType = AiErrorType.serverError;
        _lastErrorMessage = 'Analisis online gagal. Menampilkan panduan offline.';
      });
    }
  }

  Future<void> _saveNote() async {
    if (_savedRecordId == null) return;
    await widget.historyDb.updateFarmerNote(
      _savedRecordId!,
      _noteController.text,
    );
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _noteDirty = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Catatan kebun berhasil disimpan.')),
    );
  }

  Future<void> _shareReport() async {
    if (_isSharing) return;
    final currentDiagnosis = _diagnosis ??
        AiDiagnosis.offlineFallback(
          isHealthy: widget.isHealthy,
          infectedAreaPercentage: widget.infectedAreaPercentage,
        );

    setState(() => _isSharing = true);
    try {
      await ShareReportService.shareReport(
        overlayBytes: widget.overlayBytes,
        timestamp: widget.timestamp,
        severity: widget.severity,
        infectedAreaPercentage: widget.infectedAreaPercentage,
        confidencePercentage: widget.confidencePercentage,
        diagnosis: currentDiagnosis,
        farmerNote: _noteController.text,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membagikan laporan: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diagnosis = _diagnosis;
    final isBananaLeaf = diagnosis?.isBananaLeaf ?? true;

    final displayTitle = diagnosis?.diseaseName ??
        (widget.isHealthy ? 'Daun Pisang Sehat' : 'Bercak Penyakit Terdeteksi');
    final displaySubtitle = diagnosis?.scientificName ??
        (_isLoadingAi ? 'Mengidentifikasi jenis penyakit...' : '');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hasil Analisis Daun'),
        actions: [
          IconButton(
            tooltip: 'Bagikan ke WhatsApp / PPL',
            onPressed: _isSharing ? null : _shareReport,
            icon: _isSharing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.share_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            // Timestamp info
            Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Text(
                  DateFormatter.formatShort(widget.timestamp),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                if (_savedRecordId != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bookmark_added_rounded,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Tersimpan di Riwayat',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
              ],
            ),

            const SizedBox(height: 12),

            // 1. Interactive Before/After + Pinch-to-Zoom Image Viewer
            BeforeAfterImageViewer(
              originalBytes: widget.originalBytes,
              overlayBytes: widget.overlayBytes,
              isHealthy: widget.isHealthy || !isBananaLeaf,
            ),

            const SizedBox(height: 16),

            // 2. Metric & Severity Card (Instan dari U-Net On-Device)
            MetricProgressCard(
              severity: widget.severity,
              title: displayTitle,
              subtitle: displaySubtitle,
              infectedAreaPercentage: widget.infectedAreaPercentage,
              confidencePercentage: widget.confidencePercentage,
              inferenceTimeMs: widget.inferenceTimeMs,
              isBananaLeaf: isBananaLeaf,
            ),

            const SizedBox(height: 16),

            // 3. Banner jika offline / API key belum diatur / retry
            if (!_isLoadingAi && (diagnosis?.isOfflineFallback ?? false))
              _buildOfflineOrRetryBanner(context),

            // 4. Kartu Analisis & Solusi AI (Shimmer saat loading, Markdown saat selesai)
            if (_isLoadingAi)
              AiShimmerCard(
                onCancel: () {
                  _cancelToken?.cancel('Dibatalkan pengguna');
                },
              )
            else if (diagnosis != null) ...[
              _buildDiagnosisCard(context, diagnosis),
              const SizedBox(height: 16),
              if (diagnosis.solutions.isNotEmpty)
                _buildSolutionsCard(
                  context,
                  title: !diagnosis.isBananaLeaf
                      ? 'Saran Pengambilan Foto'
                      : widget.isHealthy
                          ? 'Tips Perawatan Rutin'
                          : 'Langkah Penanganan',
                  icon: widget.isHealthy
                      ? Icons.spa_rounded
                      : Icons.healing_rounded,
                  items: diagnosis.solutions,
                  accentColor: widget.severity.color,
                ),
              if (diagnosis.preventionTips.isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildSolutionsCard(
                  context,
                  title: 'Tips Pencegahan Penularan',
                  icon: Icons.shield_outlined,
                  items: diagnosis.preventionTips,
                  accentColor: const Color(0xFF0D9488),
                ),
              ],
            ],

            const SizedBox(height: 16),

            // 5. Catatan Kebun Petani (tersimpan di SQLite)
            if (_savedRecordId != null) _buildFarmerNoteCard(context),

            const SizedBox(height: 20),

            // 6. Tombol Aksi Bawah
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSharing ? null : _shareReport,
                    icon: const Icon(Icons.share_rounded, size: 19),
                    label: const Text('Bagikan'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.camera_alt_rounded, size: 19),
                    label: const Text('Scan Lagi'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfflineOrRetryBanner(BuildContext context) {
    final isMissingKey = _lastErrorType == AiErrorType.noApiKey ||
        _lastErrorType == AiErrorType.invalidApiKey;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isMissingKey ? Colors.amber.shade50 : Colors.blueGrey.shade50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color:
                isMissingKey ? Colors.amber.shade300 : Colors.blueGrey.shade200,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isMissingKey
                      ? Icons.key_off_rounded
                      : Icons.cloud_off_rounded,
                  size: 18,
                  color: isMissingKey
                      ? Colors.amber.shade900
                      : Colors.blueGrey.shade800,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isMissingKey
                        ? 'API Key Gemini Belum Aktif'
                        : 'Mode Offline / Analisis Online Tertunda',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: isMissingKey
                          ? Colors.amber.shade900
                          : Colors.blueGrey.shade900,
                    ),
                  ),
                ),
              ],
            ),
            if (_lastErrorMessage != null) ...[
              const SizedBox(height: 6),
              Text(
                _lastErrorMessage!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Colors.grey.shade800,
                  height: 1.4,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _runGeminiAnalysis,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('Analisis Gemini AI'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
                if (isMissingKey && widget.onOpenSettings != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop(true);
                      widget.onOpenSettings?.call();
                    },
                    icon: const Icon(Icons.settings_rounded, size: 16),
                    label: const Text('Buka Pengaturan'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiagnosisCard(BuildContext context, AiDiagnosis diagnosis) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  widget.isHealthy ? 'Analisis Kondisi Daun' : 'Penjelasan Penyakit',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      diagnosis.modelUsed,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            MarkdownBody(
              data: diagnosis.description,
              styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                p: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSolutionsCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> items,
    required Color accentColor,
  }) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 19, color: accentColor),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...items.asMap().entries.map((entry) {
              final index = entry.key;
              final text = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: accentColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MarkdownBody(
                        data: text,
                        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                          p: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildFarmerNoteCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.edit_note_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Catatan Lokasi / Pohon',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              maxLines: 2,
              onChanged: (_) {
                if (!_noteDirty) setState(() => _noteDirty = true);
              },
              decoration: const InputDecoration(
                hintText: 'Contoh: Blok B - Baris 3, Pohon #5 (sudah dipangkas)',
              ),
            ),
            if (_noteDirty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: _saveNote,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Simpan Catatan'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
