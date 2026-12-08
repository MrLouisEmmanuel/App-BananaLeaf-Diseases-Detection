import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import '../core/theme/app_theme.dart';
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

/// Aksi lanjutan saat menutup layar hasil.
enum ResultScreenAction { done, rescan }

/// Halaman Hasil Deteksi Progresif yang berorientasi tindakan petani:
/// 1. Foto Bercak (tanpa terpotong) + Status & Metrik (termasuk kecepatan ms).
/// 2. Checklist Langkah Penanganan Interaktif + Jadwal Cek Ulang di kebun.
/// 3. Penjelasan Penyakit & Tips Pencegahan.
/// 4. Catatan Lokasi/Pohon dengan quick-tag & auto-save saat keluar.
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
  final VoidCallback? onOpenCatalog;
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
    this.onOpenCatalog,
    this.onOpenSettings,
  });

  factory ResultScreen.fromSegmentation({
    required String userId,
    required SegmentationResult segmentation,
    required AiDiagnosisService aiService,
    required HistoryDatabaseService historyDb,
    VoidCallback? onOpenCatalog,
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
      onOpenCatalog: onOpenCatalog,
      onOpenSettings: onOpenSettings,
    );
  }

  factory ResultScreen.fromRecord({
    required ScanRecord record,
    required Uint8List originalBytes,
    required Uint8List overlayBytes,
    required AiDiagnosisService aiService,
    required HistoryDatabaseService historyDb,
    VoidCallback? onOpenCatalog,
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
      onOpenCatalog: onOpenCatalog,
      onOpenSettings: onOpenSettings,
    );
  }

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  static const List<String> _quickNoteTags = [
    'Blok A',
    'Blok B',
    'Blok C',
    'Sudah Dipangkas',
    'Sudah Disemprot',
  ];

  AiDiagnosis? _diagnosis;
  bool _isLoadingAi = false;
  AiErrorType? _lastErrorType;
  String? _lastErrorMessage;
  CancelToken? _cancelToken;

  int? _savedRecordId;
  bool _isSharing = false;
  late final TextEditingController _noteController;
  bool _noteDirty = false;
  Set<int> _completedSteps = {};
  DateTime? _followUpDate;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(
      text: widget.existingRecord?.farmerNote ?? '',
    );

    if (widget.existingRecord != null) {
      _savedRecordId = widget.existingRecord!.id;
      _diagnosis = widget.existingRecord!.toAiDiagnosis();
      _completedSteps = widget.existingRecord!.completedSteps.toSet();
      _followUpDate = widget.existingRecord!.followUpDate;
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
        setState(() => _savedRecordId = id);
      }
    } catch (e) {
      debugPrint('Gagal auto-save riwayat awal: $e');
    }

    // 2. Jalankan analisis detail AI di latar belakang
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
        // Reset checklist bila daftar solusi baru datang berbeda
        if (_completedSteps.any((i) => i >= diagnosis.solutions.length)) {
          _completedSteps = _completedSteps
              .where((i) => i < diagnosis.solutions.length)
              .toSet();
        }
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
    } catch (_) {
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
        _lastErrorMessage =
            'Analisis online gagal. Menampilkan panduan lokal offline.';
      });
    }
  }

  Future<void> _toggleTreatmentStep(int index) async {
    final next = Set<int>.from(_completedSteps);
    if (next.contains(index)) {
      next.remove(index);
    } else {
      next.add(index);
    }
    setState(() => _completedSteps = next);
    if (_savedRecordId != null) {
      await widget.historyDb.updateCompletedSteps(
        _savedRecordId!,
        next.toList(),
      );
    }
  }

  Future<void> _setFollowUpDate(DateTime? date) async {
    setState(() => _followUpDate = date);
    if (_savedRecordId != null) {
      await widget.historyDb.updateFollowUpDate(_savedRecordId!, date);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          date == null
              ? 'Jadwal cek ulang dihapus.'
              : 'Jadwal cek ulang dicatat untuk ${DateFormatter.formatDateOnly(date)}.',
        ),
      ),
    );
  }

  Future<void> _pickCustomFollowUpDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUpDate ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 180)),
      helpText: 'Pilih Tanggal Cek Ulang Pohon',
    );
    if (picked != null) {
      await _setFollowUpDate(picked);
    }
  }

  Future<void> _saveNote({bool showToast = true}) async {
    if (_savedRecordId == null) return;
    await widget.historyDb.updateFarmerNote(
      _savedRecordId!,
      _noteController.text,
    );
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _noteDirty = false);
    if (showToast) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Catatan kebun berhasil disimpan.'),
        ),
      );
    }
  }

  Future<void> _autoSaveNoteIfDirty() async {
    if (_noteDirty && _savedRecordId != null) {
      await widget.historyDb.updateFarmerNote(
        _savedRecordId!,
        _noteController.text,
      );
      _noteDirty = false;
    }
  }

  void _appendQuickTag(String tag) {
    final current = _noteController.text.trim();
    if (current.toLowerCase().contains(tag.toLowerCase())) return;
    final nextText = current.isEmpty ? tag : '$current · $tag';
    _noteController.text = nextText;
    _noteController.selection = TextSelection.fromPosition(
      TextPosition(offset: nextText.length),
    );
    setState(() => _noteDirty = true);
  }

  Future<void> _closeWithAction(ResultScreenAction action) async {
    await _autoSaveNoteIfDirty();
    if (!mounted) return;
    Navigator.of(context).pop(action);
  }

  Future<void> _shareReport() async {
    if (_isSharing) return;
    await _autoSaveNoteIfDirty();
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

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _closeWithAction(ResultScreenAction.done);
      },
      child: Scaffold(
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
              // Timestamp & status tersimpan
              Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        DateFormatter.formatShort(widget.timestamp),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  if (_savedRecordId != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bookmark_added_rounded,
                          size: 15,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Tersimpan di Riwayat',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              const SizedBox(height: 12),

              // 1. Interactive Before/After + Pinch-to-Zoom Image Viewer (utuh tanpa terpotong)
              BeforeAfterImageViewer(
                originalBytes: widget.originalBytes,
                overlayBytes: widget.overlayBytes,
                isHealthy: widget.isHealthy || !isBananaLeaf,
              ),

              const SizedBox(height: 16),

              // 2. Metric & Severity Card (tetap menampilkan metrik kecepatan ms)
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

              // 3. Banner jika offline / API key belum diatur (adaptif Light & Dark)
              if (!_isLoadingAi && (diagnosis?.isOfflineFallback ?? false))
                _buildOfflineOrRetryBanner(context),

              // 4. Urutan Berorientasi Aksi: Tindakan Segera (Checklist) lebih dulu!
              if (_isLoadingAi)
                AiShimmerCard(
                  onCancel: () {
                    _cancelToken?.cancel('Dibatalkan pengguna');
                  },
                )
              else if (diagnosis != null) ...[
                if (diagnosis.solutions.isNotEmpty) ...[
                  _buildActionChecklistCard(
                    context,
                    title: !diagnosis.isBananaLeaf
                        ? 'Saran Pengambilan Foto'
                        : widget.isHealthy
                            ? 'Perawatan Rutin yang Dianjurkan'
                            : 'Langkah Penanganan Hari Ini',
                    icon: widget.isHealthy
                        ? Icons.spa_rounded
                        : Icons.checklist_rounded,
                    items: diagnosis.solutions,
                    accentColor: AppColors.adaptiveStatusColor(
                      context,
                      widget.severity.color,
                    ),
                    interactive: diagnosis.isBananaLeaf && _savedRecordId != null,
                  ),
                  const SizedBox(height: 16),
                ],

                // Jadwal Cek Ulang di Kebun (khusus daun sakit yang tersimpan)
                if (diagnosis.isBananaLeaf &&
                    !widget.isHealthy &&
                    _savedRecordId != null) ...[
                  _buildFollowUpCard(context),
                  const SizedBox(height: 16),
                ],

                // Penjelasan Penyakit
                _buildDiagnosisCard(context, diagnosis),

                if (diagnosis.preventionTips.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildStaticListCard(
                    context,
                    title: 'Tips Pencegahan Penularan',
                    icon: Icons.shield_outlined,
                    items: diagnosis.preventionTips,
                    accentColor: const Color(0xFF0D9488),
                  ),
                ],
              ],

              const SizedBox(height: 16),

              // 5. Catatan Kebun Petani + Quick-Tag Chips (auto-save saat keluar)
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
                      onPressed: () =>
                          _closeWithAction(ResultScreenAction.rescan),
                      icon: const Icon(Icons.camera_alt_rounded, size: 19),
                      label: const Text('Scan Lagi'),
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

  Widget _buildOfflineOrRetryBanner(BuildContext context) {
    final isMissingKey = _lastErrorType == AiErrorType.noApiKey ||
        _lastErrorType == AiErrorType.invalidApiKey;

    final bgColor = isMissingKey
        ? AppColors.warningSurface(context)
        : AppColors.infoSurface(context);
    final borderColor = isMissingKey
        ? AppColors.warningBorder(context)
        : AppColors.infoBorder(context);
    final fgColor = isMissingKey
        ? AppColors.warningOnSurface(context)
        : AppColors.infoOnSurface(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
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
                  size: 19,
                  color: fgColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isMissingKey
                        ? 'Analisis Online Belum Aktif'
                        : 'Mode Offline — Panduan Lokal Aktif',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                      color: fgColor,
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
                  fontSize: 13.5,
                  color: fgColor.withValues(alpha: 0.9),
                  height: 1.45,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _runGeminiAnalysis,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                  label: const Text('Analisis Online'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
                if (widget.onOpenCatalog != null && !widget.isHealthy)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _autoSaveNoteIfDirty();
                      if (!context.mounted) return;
                      Navigator.of(context).pop(ResultScreenAction.done);
                      widget.onOpenCatalog?.call();
                    },
                    icon: const Icon(Icons.menu_book_rounded, size: 17),
                    label: const Text('Bandingkan di Katalog'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                  ),
                if (isMissingKey && widget.onOpenSettings != null)
                  OutlinedButton.icon(
                    onPressed: () async {
                      await _autoSaveNoteIfDirty();
                      if (!context.mounted) return;
                      Navigator.of(context).pop(ResultScreenAction.done);
                      widget.onOpenSettings?.call();
                    },
                    icon: const Icon(Icons.settings_rounded, size: 17),
                    label: const Text('Buka Pengaturan'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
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

  Widget _buildActionChecklistCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> items,
    required Color accentColor,
    required bool interactive,
  }) {
    final theme = Theme.of(context);
    final doneCount = _completedSteps.where((i) => i < items.length).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 20, color: accentColor),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                if (interactive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: doneCount == items.length
                          ? AppColors.successSurface(context)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$doneCount/${items.length} selesai',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: doneCount == items.length
                            ? AppColors.successOnSurface(context)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            if (interactive) ...[
              const SizedBox(height: 6),
              Text(
                'Ketuk setiap langkah setelah Anda kerjakan di kebun:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            ...items.asMap().entries.map((entry) {
              final index = entry.key;
              final text = entry.value;
              final isDone = interactive && _completedSteps.contains(index);

              final isDark = theme.brightness == Brightness.dark;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: isDone
                      ? AppColors.successSurface(context).withValues(alpha: 0.72)
                      : (isDark
                          ? const Color(0xFF1F2E25)
                          : const Color(0xFFF3F8F5)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: isDone
                          ? AppColors.successOnSurface(context)
                              .withValues(alpha: 0.35)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : const Color(0xFFD5E6DC)),
                    ),
                  ),
                  child: InkWell(
                    onTap:
                        interactive ? () => _toggleTreatmentStep(index) : null,
                    borderRadius: BorderRadius.circular(14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (interactive)
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Icon(
                                  isDone
                                      ? Icons.check_box_rounded
                                      : Icons.check_box_outline_blank_rounded,
                                  size: 24,
                                  color: isDone
                                      ? AppColors.successOnSurface(context)
                                      : accentColor,
                                ),
                              )
                            else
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
                                      fontSize: 13,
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
                                styleSheet:
                                    MarkdownStyleSheet.fromTheme(theme).copyWith(
                                  p: theme.textTheme.bodyMedium?.copyWith(
                                    height: 1.5,
                                    decoration: isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: isDone
                                        ? theme.colorScheme.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildFollowUpCard(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.event_repeat_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Jadwal Cek Ulang Pohon',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_followUpDate != null)
                  TextButton(
                    onPressed: () => _setFollowUpDate(null),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Hapus'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _followUpDate != null
                  ? 'Dijadwalkan cek ulang pada ${DateFormatter.formatDateOnly(_followUpDate!)} untuk memantau pemulihan daun.'
                  : 'Catat jadwal kunjungan ulang agar mudah memastikan penyakit berhenti menyebar.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: _followUpDate != null
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight:
                    _followUpDate != null ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.today_rounded, size: 17),
                  label: const Text('7 Hari Lagi'),
                  onPressed: () =>
                      _setFollowUpDate(now.add(const Duration(days: 7))),
                ),
                ActionChip(
                  avatar: const Icon(Icons.date_range_rounded, size: 17),
                  label: const Text('14 Hari Lagi'),
                  onPressed: () =>
                      _setFollowUpDate(now.add(const Duration(days: 14))),
                ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_month_rounded, size: 17),
                  label: const Text('Pilih Tanggal'),
                  onPressed: _pickCustomFollowUpDate,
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
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  diagnosis.isOfflineFallback
                      ? Icons.offline_pin_rounded
                      : Icons.auto_awesome_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.isHealthy
                        ? 'Analisis Kondisi Daun'
                        : 'Penjelasan Penyakit',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    diagnosis.isOfflineFallback
                        ? 'Panduan Offline'
                        : 'Analisis AI',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            MarkdownBody(
              data: diagnosis.description,
              styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                p: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStaticListCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> items,
    required Color accentColor,
  }) {
    final theme = Theme.of(context);
    final adaptiveAccent = AppColors.adaptiveStatusColor(context, accentColor);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: adaptiveAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...items.asMap().entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: adaptiveAccent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${entry.key + 1}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: adaptiveAccent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: MarkdownBody(
                        data: entry.value,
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
                  size: 21,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Catatan Lokasi / Pohon',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Tag cepat 1-ketuk agar petani tidak perlu mengetik panjang di kebun
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickNoteTags
                  .map(
                    (tag) => ActionChip(
                      label: Text('+ $tag'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _appendQuickTag(tag),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              maxLines: 2,
              onChanged: (_) {
                if (!_noteDirty) setState(() => _noteDirty = true);
              },
              decoration: const InputDecoration(
                hintText: 'Contoh: Blok B - Baris 3, Pohon #5',
              ),
            ),
            if (_noteDirty) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () => _saveNote(),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Simpan Catatan'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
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
