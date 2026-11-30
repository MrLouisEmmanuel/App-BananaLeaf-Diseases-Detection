import 'package:flutter/material.dart';
import '../core/config/app_config.dart';
import '../core/security/auth_validators.dart';
import '../core/theme/app_theme.dart';
import '../models/auth_user.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/auth_repository.dart';
import '../widgets/password_strength_meter.dart';

/// Layar Pengaturan untuk Profil Akun (Ubah Sandi & Logout),
/// konfigurasi API Key Prototipe (Opsi B3), tema gelap/terang, dan info arsitektur.
class SettingsScreen extends StatefulWidget {
  final AuthUser currentUser;
  final AuthRepository authRepository;
  final AiDiagnosisService aiService;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final Future<void> Function() onSignOut;

  const SettingsScreen({
    super.key,
    required this.currentUser,
    required this.authRepository,
    required this.aiService,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.onSignOut,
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

  Future<void> _openChangePasswordDialog() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => _ChangePasswordSheet(
        currentUser: widget.currentUser,
        authRepository: widget.authRepository,
      ),
    );
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kata sandi berhasil diperbarui dan token sesi dirotasi.'),
        ),
      );
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.logout_rounded, color: AppColors.severe),
        title: const Text('Keluar dari Akun?'),
        content: Text(
          'Sesi akun "${widget.currentUser.username}" akan dihapus dari perangkat. '
          'Riwayat scan Anda tetap tersimpan aman dan muncul lagi saat masuk kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 42),
              backgroundColor: AppColors.severe,
            ),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.onSignOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCompileTimeKey = AppConfig.compileTimeGeminiApiKey.isNotEmpty;
    final user = widget.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          // Kartu Profil Akun Pengguna
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        child: Text(
                          user.initials,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.fullName,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '@${user.username}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              user.email,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _openChangePasswordDialog,
                          icon: const Icon(Icons.lock_reset_rounded, size: 18),
                          label: const Text('Ubah Sandi'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _confirmSignOut,
                          icon: const Icon(
                            Icons.logout_rounded,
                            size: 18,
                            color: AppColors.severe,
                          ),
                          label: const Text(
                            'Keluar',
                            style: TextStyle(color: AppColors.severe),
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            backgroundColor: AppColors.severeBg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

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
                        'Arsitektur LeafScan v2.1',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _InfoRow(
                    label: 'Autentikasi',
                    value: 'Local Secure Auth (PBKDF2-SHA256 + Keystore)',
                  ),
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
                    value: 'SQLite Lokal Terisolasi per Akun',
                  ),
                  const Divider(height: 24),
                  Text(
                    'Catatan Rilis Publik: Sebelum publikasi ke Google Play / App Store, '
                    'tukar AuthRepository ke Firebase Authentication dan AiDiagnosisService ke '
                    'Firebase AI Logic + Firebase App Check (Opsi B1).',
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

class _ChangePasswordSheet extends StatefulWidget {
  final AuthUser currentUser;
  final AuthRepository authRepository;

  const _ChangePasswordSheet({
    required this.currentUser,
    required this.authRepository,
  });

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _newController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.authRepository.changePassword(
        currentPassword: _currentController.text,
        newPassword: _newController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = 'Gagal memperbarui kata sandi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final report = AuthValidators.evaluatePasswordStrength(
      _newController.text,
      username: widget.currentUser.username,
      email: widget.currentUser.email,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 24),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ubah Kata Sandi',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.severeBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.severe,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _currentController,
                obscureText: _obscureCurrent,
                autocorrect: false,
                enableSuggestions: false,
                enableInteractiveSelection: false,
                decoration: InputDecoration(
                  labelText: 'Kata Sandi Saat Ini',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscureCurrent = !_obscureCurrent),
                    icon: Icon(
                      _obscureCurrent
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                  ),
                ),
                validator: (v) =>
                    (v ?? '').isEmpty ? 'Masukkan kata sandi saat ini.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _newController,
                obscureText: _obscureNew,
                autocorrect: false,
                enableSuggestions: false,
                enableInteractiveSelection: false,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Kata Sandi Baru',
                  prefixIcon: const Icon(Icons.lock_reset_rounded),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscureNew = !_obscureNew),
                    icon: Icon(
                      _obscureNew
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                  ),
                ),
                validator: (v) => AuthValidators.validateNewPassword(
                  v,
                  username: widget.currentUser.username,
                  email: widget.currentUser.email,
                ),
              ),
              PasswordStrengthMeter(
                report: report,
                visible: _newController.text.isNotEmpty,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmController,
                obscureText: _obscureConfirm,
                autocorrect: false,
                enableSuggestions: false,
                enableInteractiveSelection: false,
                decoration: InputDecoration(
                  labelText: 'Konfirmasi Kata Sandi Baru',
                  prefixIcon: const Icon(Icons.lock_person_outlined),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                  ),
                ),
                validator: (v) => AuthValidators.validateConfirmPassword(
                  v,
                  _newController.text,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _isSaving ? null : _submit,
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Simpan Kata Sandi Baru'),
              ),
            ],
          ),
        ),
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
