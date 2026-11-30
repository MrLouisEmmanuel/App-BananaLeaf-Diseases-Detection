import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../core/config/app_config.dart';
import '../core/theme/app_theme.dart';
import '../models/auth_user.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/history_database_service.dart';
import '../services/unet_segmentation_service.dart';
import 'photo_preview_screen.dart';
import 'result_screen.dart';

/// Beranda Utama LeafScan (Strategi B: On-Device U-Net + Progressive Gemini AI).
class HomeScreen extends StatefulWidget {
  final AuthUser currentUser;
  final AiDiagnosisService aiService;
  final HistoryDatabaseService historyDb;
  final int refreshToken;
  final VoidCallback onScanCompleted;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenSettings;

  const HomeScreen({
    super.key,
    required this.currentUser,
    required this.aiService,
    required this.historyDb,
    required this.refreshToken,
    required this.onScanCompleted,
    required this.onOpenHistory,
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
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  void initState() {
    super.initState();
    _loadStats();
    _initConnectivity();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadStats();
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

  Future<void> _loadStats() async {
    try {
      final stats = await widget.historyDb.getStats(
        userId: widget.currentUser.id,
      );
      if (!mounted) return;
      setState(() => _stats = stats);
    } catch (_) {}
  }

  Future<void> _startScanFlow(ImageSource source) async {
    if (_isSegmenting) return;

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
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
            ? 'Izin akses ${source == ImageSource.camera ? "kamera" : "galeri"} ditolak. Aktifkan izin di Pengaturan HP Anda.'
            : 'Gagal membuka ${source == ImageSource.camera ? "kamera" : "galeri"}: ${e.message ?? e.code}',
        isError: true,
      );
      return;
    } catch (e) {
      if (!mounted) return;
      _showSnack('Gagal mengambil gambar: $e', isError: true);
      return;
    }

    if (picked == null || !mounted) return;

    // 1. Layar Pratinjau & Penyesuaian Foto (putar / fokus 1:1 / cek cahaya)
    final Uint8List? confirmedBytes = await Navigator.of(context).push<Uint8List?>(
      MaterialPageRoute(
        builder: (_) => PhotoPreviewScreen(imageFile: File(picked!.path)),
      ),
    );

    if (confirmedBytes == null || !mounted) return;

    // 2. Jalankan Segmentasi U-Net On-Device (TFLite FP16 di Isolate ~150-300ms)
    setState(() => _isSegmenting = true);
    try {
      final segResult = await UnetSegmentationService.instance
          .analyzeImageBytes(confirmedBytes);

      if (!mounted) return;
      setState(() => _isSegmenting = false);

      // 3. Langsung buka halaman hasil (tahap 1 instan, Gemini menyusul di background)
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ResultScreen.fromSegmentation(
            userId: widget.currentUser.id,
            segmentation: segResult,
            aiService: widget.aiService,
            historyDb: widget.historyDb,
            onOpenSettings: widget.onOpenSettings,
          ),
        ),
      );

      if (!mounted) return;
      widget.onScanCompleted();
      await _loadStats();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSegmenting = false);
      _showSnack(
        'Gagal menganalisis daun secara lokal: $e',
        isError: true,
      );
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
        toolbarHeight: 68,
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
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              // Hero Card Scanner
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.primary, AppColors.primaryDark],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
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
                              Icons.bolt_rounded,
                              size: 14,
                              color: Color(0xFFA7F3D0),
                            ),
                            SizedBox(width: 5),
                            Text(
                              'U-Net On-Device · Jalan Offline',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Periksa Kesehatan\nDaun Pisang Anda',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Deteksi bercak penyakit langsung di HP dalam hitungan milidetik, lalu diperkaya solusi perawatan oleh Gemini AI.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 20),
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
                          minimumSize: const Size(double.infinity, 50),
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

                const SizedBox(height: 18),

                // Ringkasan Pemantauan Kebun (Dari SQLite Lokal)
                Card(
                  child: InkWell(
                    onTap: widget.onOpenHistory,
                    borderRadius: BorderRadius.circular(18),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Ringkasan Kebun Anda',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Lihat Riwayat →',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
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
                                  color: AppColors.healthy,
                                ),
                              ),
                              Expanded(
                                child: _StatTile(
                                  label: 'Sakit',
                                  value: '${_stats.diseasedCount}',
                                  color: AppColors.severe,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // Panduan Pengambilan Foto Ideal
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.tips_and_updates_rounded,
                              size: 18,
                              color: Colors.amber.shade700,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Tips Foto Agar Deteksi Akurat',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const _PhotoTipRow(
                          icon: Icons.center_focus_strong_rounded,
                          text: 'Dekatkan kamera (20–40 cm) sehingga daun memenuhi sebagian besar layar.',
                        ),
                        const _PhotoTipRow(
                          icon: Icons.wb_sunny_outlined,
                          text: 'Ambil foto di cahaya terang merata dan hindari bayangan tangan menutupi bercak.',
                        ),
                        const _PhotoTipRow(
                          icon: Icons.crop_square_rounded,
                          text: 'Gunakan fitur "Fokus 1:1" di pratinjau jika latar belakang tanah/langit terlalu luas.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // Overlay singkat saat U-Net memproses di HP (~150-300ms)
            if (_isSegmenting)
              Container(
                color: Colors.black.withValues(alpha: 0.45),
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
                            'Memindai daun dengan U-Net...',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Proses cepat di perangkat',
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isOnline ? AppColors.healthyBg : AppColors.mildBg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: isOnline ? AppColors.healthy : AppColors.mild,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            isOnline ? 'Online' : 'Offline',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isOnline ? AppColors.healthy : AppColors.mild,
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
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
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
          Icon(icon, size: 17, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                height: 1.45,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
