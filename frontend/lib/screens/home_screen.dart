import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/date_formatter.dart';
import '../models/auth_user.dart';
import '../models/scan_record.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/history_database_service.dart';
import '../services/unet_segmentation_service.dart';
import '../widgets/severity_badge.dart';
import 'history_screen.dart';
import 'photo_preview_screen.dart';
import 'result_screen.dart';

/// Beranda Utama LeafScan yang ramah petani di lapangan (offline-first & 1-tap kamera).
class HomeScreen extends StatefulWidget {
  final AuthUser currentUser;
  final AiDiagnosisService aiService;
  final HistoryDatabaseService historyDb;
  final int refreshToken;
  final int quickScanTrigger;
  final VoidCallback onScanCompleted;
  final void Function([HistoryFilter filter]) onOpenHistory;
  final VoidCallback onOpenCatalog;
  final VoidCallback onOpenSettings;

  const HomeScreen({
    super.key,
    required this.currentUser,
    required this.aiService,
    required this.historyDb,
    required this.refreshToken,
    this.quickScanTrigger = 0,
    required this.onScanCompleted,
    required this.onOpenHistory,
    required this.onOpenCatalog,
    required this.onOpenSettings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _isSegmenting = false;
  bool _isOnline = true;
  HistoryStats _stats = const HistoryStats(
    totalScans: 0,
    healthyCount: 0,
    diseasedCount: 0,
  );
  List<ScanRecord> _recentAlerts = const [];
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
    _initConnectivity();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadDashboardData();
    }
    if (oldWidget.quickScanTrigger != widget.quickScanTrigger &&
        widget.quickScanTrigger > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startScanFlow(ImageSource.camera);
      });
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  Future<void> _initConnectivity() async {
    try {
      final results = await Connectivity().checkConnectivity();
      if (!mounted) return;
      setState(() {
        _isOnline = results.any((r) => r != ConnectivityResult.none);
      });
      _connectivitySub = Connectivity().onConnectivityChanged.listen((list) {
        if (!mounted) return;
        setState(() {
          _isOnline = list.any((r) => r != ConnectivityResult.none);
        });
      });
    } catch (_) {
      // Abaikan di lingkungan test tanpa plugin connectivity
    }
  }

  Future<void> _loadDashboardData() async {
    try {
      final stats = await widget.historyDb.getStats(
        userId: widget.currentUser.id,
      );
      final allRecords = await widget.historyDb.getAllRecords(
        userId: widget.currentUser.id,
      );
      // Prioritaskan catatan yang perlu perhatian (jadwal cek ulang tiba atau daun sakit)
      final alerts = allRecords
          .where((r) => r.isFollowUpDue || (!r.isHealthy && r.isBananaLeaf))
          .take(2)
          .toList();

      if (!mounted) return;
      setState(() {
        _stats = stats;
        _recentAlerts = alerts;
      });
    } catch (_) {}
  }

  Future<void> _startScanFlow(ImageSource source) async {
    if (_isSegmenting) return;

    var currentSource = source;
    while (mounted) {
      XFile? picked;
      try {
        picked = await _picker.pickImage(
          source: currentSource,
          maxWidth: AppConfig.maxPickDimension,
          maxHeight: AppConfig.maxPickDimension,
          imageQuality: AppConfig.imagePickQuality,
        );
      } on PlatformException catch (e) {
        if (!mounted) return;
        final isDenied = e.code.toLowerCase().contains('denied') ||
            e.code.toLowerCase().contains('permission');
        _showSnack(
          isDenied
              ? 'Izin akses ${currentSource == ImageSource.camera ? "kamera" : "galeri"} ditolak. Aktifkan izin di Pengaturan HP Anda.'
              : 'Gagal membuka ${currentSource == ImageSource.camera ? "kamera" : "galeri"}: ${e.message ?? e.code}',
          isError: true,
        );
        return;
      } catch (e) {
        if (!mounted) return;
        _showSnack('Gagal mengambil gambar: $e', isError: true);
        return;
      }

      if (picked == null || !mounted) return;

      // 1. Layar Pratinjau & Penyesuaian Foto (putar / geser fokus 1:1 / cek buram & cahaya)
      final previewResult = await Navigator.of(context).push<PhotoPreviewResult?>(
        MaterialPageRoute(
          builder: (_) => PhotoPreviewScreen(imageFile: File(picked!.path)),
        ),
      );

      if (!mounted || previewResult == null) return;
      if (previewResult.shouldRetake) {
        // Langsung buka kamera/galeri lagi tanpa kembali ke Beranda
        continue;
      }

      final confirmedBytes = previewResult.confirmedBytes;
      if (confirmedBytes == null) return;

      // 2. Jalankan Segmentasi On-Device di Isolate
      setState(() => _isSegmenting = true);
      try {
        final segResult = await UnetSegmentationService.instance
            .analyzeImageBytes(confirmedBytes);

        if (!mounted) return;
        setState(() => _isSegmenting = false);

        // 3. Buka halaman hasil (tahap 1 instan, diagnosis detail menyusul di background)
        final resultAction = await Navigator.of(context).push<ResultScreenAction?>(
          MaterialPageRoute(
            builder: (_) => ResultScreen.fromSegmentation(
              userId: widget.currentUser.id,
              segmentation: segResult,
              aiService: widget.aiService,
              historyDb: widget.historyDb,
              onOpenCatalog: widget.onOpenCatalog,
              onOpenSettings: widget.onOpenSettings,
            ),
          ),
        );

        if (!mounted) return;
        widget.onScanCompleted();
        await _loadDashboardData();

        if (resultAction == ResultScreenAction.rescan) {
          currentSource = ImageSource.camera;
          continue;
        }
        return;
      } catch (e) {
        if (!mounted) return;
        setState(() => _isSegmenting = false);
        _showSnack(
          'Gagal menganalisis daun secara lokal: $e',
          isError: true,
        );
        return;
      }
    }
  }

  Future<void> _openRecord(ScanRecord record) async {
    final origFile = File(record.originalImagePath);
    final overlayFile = File(record.overlayImagePath);

    if (!await origFile.exists()) {
      if (mounted) {
        _showSnack('File foto tidak ditemukan di perangkat.', isError: true);
      }
      return;
    }

    final origBytes = await origFile.readAsBytes();
    final overlayBytes = await overlayFile.exists()
        ? await overlayFile.readAsBytes()
        : origBytes;

    if (!mounted) return;
    final action = await Navigator.of(context).push<ResultScreenAction?>(
      MaterialPageRoute(
        builder: (_) => ResultScreen.fromRecord(
          record: record,
          originalBytes: origBytes,
          overlayBytes: overlayBytes,
          aiService: widget.aiService,
          historyDb: widget.historyDb,
          onOpenCatalog: widget.onOpenCatalog,
          onOpenSettings: widget.onOpenSettings,
        ),
      ),
    );
    if (!mounted) return;
    widget.onScanCompleted();
    await _loadDashboardData();

    if (action == ResultScreenAction.rescan) {
      await _startScanFlow(ImageSource.camera);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 66,
        titleSpacing: 20,
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.eco_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'LeafScan',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    'Halo, ${widget.currentUser.fullName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _ConnectivityChip(isOnline: _isOnline),
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
            children: [
              // 1. Hero Card Ringkas & Berorientasi Aksi di Kebun
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.24),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.offline_bolt_rounded,
                            size: 15,
                            color: Color(0xFFA7F3D0),
                          ),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Siap di Kebun · Bisa Tanpa Sinyal',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Periksa Kesehatan Daun Pisang',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Foto helai daun untuk cek bercak penyakit dan panduan penanganan cepat langsung di HP.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () => _startScanFlow(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded, size: 22),
                      label: const Text(
                        'Ambil Foto Daun',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.primaryDark,
                        minimumSize: const Size(double.infinity, 54),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _startScanFlow(ImageSource.gallery),
                      icon: const Icon(
                        Icons.photo_library_rounded,
                        size: 20,
                        color: Colors.white,
                      ),
                      label: const Text(
                        'Pilih dari Galeri',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.45),
                          width: 1.3,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // 2. Ringkasan Pemantauan Kebun + Indikator Prioritas
              Card(
                child: InkWell(
                  onTap: () => widget.onOpenHistory(HistoryFilter.all),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Ringkasan Kebun Anda',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              'Lihat Riwayat →',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_stats.totalScans == 0)
                          Text(
                            'Belum ada catatan pemindaian. Ambil foto daun pisang pertama Anda untuk mulai memantau kesehatan kebun.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: _StatTile(
                                  label: 'Total Scan',
                                  value: '${_stats.totalScans}',
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              Expanded(
                                child: _StatTile(
                                  label: 'Sehat',
                                  value: '${_stats.healthyCount}',
                                  color: AppColors.adaptiveStatusColor(
                                    context,
                                    AppColors.healthy,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _StatTile(
                                  label: 'Sakit',
                                  value: '${_stats.diseasedCount}',
                                  color: AppColors.adaptiveStatusColor(
                                    context,
                                    AppColors.severe,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_stats.severeCount > 0 ||
                              _stats.dueFollowUpCount > 0 ||
                              _stats.pendingOfflineCount > 0) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (_stats.severeCount > 0)
                                  _AlertPill(
                                    icon: Icons.gpp_bad_rounded,
                                    label: '${_stats.severeCount} Infeksi Berat',
                                    bgColor: AppColors.errorSurface(context),
                                    fgColor: AppColors.errorOnSurface(context),
                                    onTap: () => widget
                                        .onOpenHistory(HistoryFilter.severe),
                                  ),
                                if (_stats.dueFollowUpCount > 0)
                                  _AlertPill(
                                    icon: Icons.event_available_rounded,
                                    label:
                                        '${_stats.dueFollowUpCount} Perlu Cek Ulang',
                                    bgColor: AppColors.warningSurface(context),
                                    fgColor: AppColors.warningOnSurface(context),
                                    onTap: () => widget
                                        .onOpenHistory(HistoryFilter.followUp),
                                  ),
                                if (_stats.pendingOfflineCount > 0)
                                  _AlertPill(
                                    icon: Icons.cloud_sync_rounded,
                                    label:
                                        '${_stats.pendingOfflineCount} Scan Offline',
                                    bgColor: AppColors.infoSurface(context),
                                    fgColor: AppColors.infoOnSurface(context),
                                    onTap: () => widget
                                        .onOpenHistory(HistoryFilter.offline),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Daftar Kasus Terbaru yang Perlu Perhatian
              if (_recentAlerts.isNotEmpty) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                      color: AppColors.adaptiveStatusColor(
                        context,
                        AppColors.moderate,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Perlu Perhatian di Kebun',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ..._recentAlerts.map(
                  (rec) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CompactAlertRecordCard(
                      record: rec,
                      onTap: () => _openRecord(rec),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // 4. Panduan Foto Lipat (Collapsible agar Beranda tetap ringkas)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  leading: Icon(
                    Icons.tips_and_updates_rounded,
                    color: AppColors.warningOnSurface(context),
                  ),
                  title: Text(
                    'Panduan Foto Daun yang Jelas',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    'Ketuk untuk melihat 3 tips hasil akurat',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  children: const [
                    _PhotoTipRow(
                      icon: Icons.center_focus_strong_rounded,
                      text:
                          'Dekatkan kamera (20–40 cm) sehingga bercak daun terlihat besar dan tajam.',
                    ),
                    _PhotoTipRow(
                      icon: Icons.wb_sunny_outlined,
                      text:
                          'Ambil foto di cahaya terang merata dan hindari bayangan tangan menutupi daun.',
                    ),
                    _PhotoTipRow(
                      icon: Icons.crop_square_rounded,
                      text:
                          'Gunakan "Fokus 1:1" di layar pratinjau lalu geser kotak hijau tepat ke bercak.',
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Overlay singkat saat analisis lokal berjalan
          if (_isSegmenting)
            Container(
              color: Colors.black.withValues(alpha: 0.48),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 24,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(
                          'Menganalisis bercak daun...',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Diproses cepat langsung di HP Anda',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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
  }
}

class _ConnectivityChip extends StatelessWidget {
  final bool isOnline;
  const _ConnectivityChip({required this.isOnline});

  @override
  Widget build(BuildContext context) {
    final bg = isOnline
        ? AppColors.successSurface(context)
        : AppColors.warningSurface(context);
    final fg = isOnline
        ? AppColors.successOnSurface(context)
        : AppColors.warningOnSurface(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            isOnline ? 'Online' : 'Offline',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AlertPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback onTap;

  const _AlertPill({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fgColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactAlertRecordCard extends StatelessWidget {
  final ScanRecord record;
  final VoidCallback onTap;

  const _CompactAlertRecordCard({
    required this.record,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final thumbPath = record.overlayImagePath.isNotEmpty
        ? record.overlayImagePath
        : record.originalImagePath;
    final thumbFile = File(thumbPath);

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: thumbFile.existsSync()
                      ? Image.file(thumbFile, fit: BoxFit.cover)
                      : Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.eco_rounded),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SeverityBadge(severity: record.severity, compact: true),
                        if (record.isFollowUpDue)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.warningSurface(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Cek ulang tiba',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warningOnSurface(context),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      record.diseaseName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      record.farmerNote.isNotEmpty
                          ? record.farmerNote
                          : DateFormatter.formatShort(record.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoTipRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _PhotoTipRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
