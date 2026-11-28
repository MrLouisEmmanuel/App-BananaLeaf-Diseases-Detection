import 'package:flutter/material.dart';
import '../core/config/app_config.dart';
import '../services/ai_diagnosis_service.dart';

/// Layar Pengaturan untuk konfigurasi API Key Prototipe (Opsi B3),
/// tema gelap/terang, dan informasi arsitektur aplikasi.
class SettingsScreen extends StatefulWidget {
  final AiDiagnosisService aiService;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;

  const SettingsScreen({
    super.key,
    required this.aiService,
    required this.isDarkMode,
    required this.onThemeChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  bool _obscureKey = true;
  bool _hasLocalOverride = false;
  bool _isTesting = false;
  ApiConnectionCheck? _lastCheck;

  @override
  void initState() {
    super.initState();
    _loadCurrentConfig();
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentConfig() async {
    final activeKey = await AppConfig.getActiveGeminiApiKey();
    final isOverride = await AppConfig.isUsingLocalOverrideKey();
    if (!mounted) return;
    setState(() {
      _apiKeyController.text = activeKey;
      _hasLocalOverride = isOverride;
    });
  }

  Future<void> _saveApiKey() async {
    await AppConfig.saveLocalGeminiApiKey(_apiKeyController.text);
    final isOverride = await AppConfig.isUsingLocalOverrideKey();
    if (!mounted) return;
    setState(() {
      _hasLocalOverride = isOverride;
      _lastCheck = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isOverride
              ? 'API Key Gemini tersimpan lokal di perangkat.'
              : 'API Key lokal dihapus (kembali ke --dart-define).',
        ),
      ),
    );
  }

  Future<void> _testConnection() async {
    setState(() {
      _isTesting = true;
      _lastCheck = null;
    });
    final result = await widget.aiService.testConnection(
      overrideApiKey: _apiKeyController.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _lastCheck = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCompileTimeKey = AppConfig.compileTimeGeminiApiKey.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          // Tampilan
          Card(
            child: SwitchListTile(
              title: const Text(
                'Mode Gelap (Dark Mode)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Sesuaikan kenyamanan tampilan layar'),
              secondary: Icon(
                widget.isDarkMode
                    ? Icons.dark_mode_rounded
                    : Icons.light_mode_rounded,
              ),
              value: widget.isDarkMode,
              onChanged: widget.onThemeChanged,
            ),
          ),

          const SizedBox(height: 16),

          // Konfigurasi Gemini API Key (Opsi B3 Prototipe)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.key_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Konfigurasi Gemini AI (Prototipe B3)',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'API Key disimpan lokal di perangkat (tidak masuk Git). '
                    'Anda juga dapat menyuntikkannya saat build dengan '
                    '--dart-define=GEMINI_API_KEY=...',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _apiKeyController,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: 'GEMINI_API_KEY',
                      hintText: 'AQ.xxxx atau AIzaSyxxxx',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                        ),
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 14,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _hasLocalOverride
                              ? 'Sumber aktif: Pengaturan Lokal Perangkat'
                              : hasCompileTimeKey
                                  ? 'Sumber aktif: Build --dart-define'
                                  : 'Belum ada API Key aktif (aplikasi tetap berjalan offline dengan U-Net)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saveApiKey,
                          icon: const Icon(Icons.save_rounded, size: 18),
                          label: const Text('Simpan Key'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isTesting ? null : _testConnection,
                          icon: _isTesting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.wifi_tethering_rounded, size: 18),
                          label: const Text('Tes Koneksi'),
                        ),
                      ),
                    ],
                  ),
                  if (_lastCheck != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _lastCheck!.success
                            ? const Color(0xFFDDF5E6)
                            : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _lastCheck!.success
                                ? Icons.check_circle_rounded
                                : Icons.error_outline_rounded,
                            color: _lastCheck!.success
                                ? const Color(0xFF1E7E4A)
                                : const Color(0xFFDC2626),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _lastCheck!.message,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _lastCheck!.success
                                    ? const Color(0xFF1E7E4A)
                                    : const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Informasi Arsitektur & Catatan Keamanan
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.architecture_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Arsitektur LeafScan v2.0',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _InfoRow(
                    label: 'Segmentasi Daun',
                    value: 'U-Net TFLite FP16 (On-Device, 14.8 MB)',
                  ),
                  const _InfoRow(
                    label: 'Input Model',
                    value: 'RGB 224×224 (Sesuai Training)',
                  ),
                  const _InfoRow(
                    label: 'Ambang Infeksi',
                    value: '≥ ${AppConfig.areaThresholdPercent}% area frame',
                  ),
                  const _InfoRow(
                    label: 'Diagnosis AI',
                    value: 'Gemini REST API (Opsi B3 · Siap migrasi B1)',
                  ),
                  const _InfoRow(
                    label: 'Penyimpanan Riwayat',
                    value: 'SQLite Lokal (100% Offline)',
                  ),
                  const Divider(height: 24),
                  Text(
                    'Catatan Rilis Publik: Sebelum publikasi ke Google Play / App Store, '
                    'ganti implementasi AiDiagnosisService ke Firebase AI Logic + Firebase App Check '
                    '(Opsi B1) agar tidak ada API key di sisi klien.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
