import 'package:flutter/material.dart';
import '../core/config/app_config.dart';
import '../core/security/auth_validators.dart';
import '../core/theme/app_theme.dart';
import '../models/auth_user.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/auth_repository.dart';
import '../widgets/password_strength_meter.dart';

/// Layar Pengaturan yang bersih & ramah petani:
/// - Profil Akun (Ubah Sandi & Keluar)
/// - Kenyamanan Tampilan Lapangan (Mode Gelap & Mode Teks Besar Outdoor)
/// - Panel Pengembang & API Key terlipat rapi di bawah "Pengaturan Lanjutan"
class SettingsScreen extends StatefulWidget {
  final AuthUser currentUser;
  final AuthRepository authRepository;
  final AiDiagnosisService aiService;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final bool isLargeTextMode;
  final ValueChanged<bool> onLargeTextChanged;
  final Future<void> Function() onSignOut;

  const SettingsScreen({
    super.key,
    required this.currentUser,
    required this.authRepository,
    required this.aiService,
    required this.isDarkMode,
    required this.onThemeChanged,
    this.isLargeTextMode = false,
    required this.onLargeTextChanged,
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
        behavior: SnackBarBehavior.floating,
        content: Text(
          isOverride
              ? 'API Key Gemini tersimpan lokal di perangkat.'
              : 'API Key lokal dihapus (kembali ke pengaturan bawaan).',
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
          behavior: SnackBarBehavior.floating,
          content: Text('Kata sandi berhasil diperbarui.'),
        ),
      );
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.logout_rounded,
          color: AppColors.errorOnSurface(context),
        ),
        title: const Text('Keluar dari Akun?'),
        content: Text(
          'Sesi akun "${widget.currentUser.username}" akan ditutup di perangkat ini. '
          'Riwayat scan kebun Anda tetap tersimpan aman dan muncul lagi saat masuk kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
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
          // 1. Kartu Profil Akun Petani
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
                                fontWeight: FontWeight.w700,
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
                            minimumSize: const Size(0, 48),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _confirmSignOut,
                          icon: Icon(
                            Icons.logout_rounded,
                            size: 18,
                            color: AppColors.errorOnSurface(context),
                          ),
                          label: Text(
                            'Keluar',
                            style: TextStyle(
                              color: AppColors.errorOnSurface(context),
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: AppColors.errorSurface(context),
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

          // 2. Kenyamanan Tampilan Lapangan (Teks Besar & Mode Gelap)
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                  child: Text(
                    'Kenyamanan Tampilan di Kebun',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                SwitchListTile(
                  title: const Text(
                    'Teks Besar (Mode Lapangan)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Perbesar ukuran tulisan agar lebih nyaman dibaca di bawah matahari',
                  ),
                  secondary: const Icon(Icons.format_size_rounded),
                  value: widget.isLargeTextMode,
                  onChanged: widget.onLargeTextChanged,
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                SwitchListTile(
                  title: const Text(
                    'Mode Gelap (Dark Mode)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Lebih nyaman di mata saat dipakai di tempat teduh atau malam hari',
                  ),
                  secondary: Icon(
                    widget.isDarkMode
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_rounded,
                  ),
                  value: widget.isDarkMode,
                  onChanged: widget.onThemeChanged,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Panel Pengembang & API Key (Terlipat rapi agar tidak membingungkan petani)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 6,
              ),
              childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              leading: Icon(
                Icons.tune_rounded,
                color: theme.colorScheme.primary,
              ),
              title: Text(
                'Pengaturan Lanjutan & Pengembang',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                'Konfigurasi kunci layanan AI & info teknis aplikasi',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              children: [
                const Divider(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Konfigurasi Gemini AI (Prototipe B3)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Kunci API disimpan lokal di perangkat (tidak masuk Git) atau disuntikkan saat build dengan --dart-define=GEMINI_API_KEY=...',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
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
                      size: 15,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _hasLocalOverride
                            ? 'Sumber aktif: Pengaturan Lokal Perangkat'
                            : hasCompileTimeKey
                                ? 'Sumber aktif: Build --dart-define'
                                : 'Belum ada API Key aktif (tetap jalan offline dengan deteksi lokal)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(
                                Icons.wifi_tethering_rounded,
                                size: 18,
                              ),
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
                          ? AppColors.successSurface(context)
                          : AppColors.errorSurface(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _lastCheck!.success
                              ? Icons.check_circle_rounded
                              : Icons.error_outline_rounded,
                          color: _lastCheck!.success
                              ? AppColors.successOnSurface(context)
                              : AppColors.errorOnSurface(context),
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _lastCheck!.message,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: _lastCheck!.success
                                  ? AppColors.successOnSurface(context)
                                  : AppColors.errorOnSurface(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 28),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Info Teknis LeafScan v2.2',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const _InfoRow(
                  label: 'Segmentasi Lokal',
                  value: 'U-Net TFLite FP16 (RGB 224×224)',
                ),
                const _InfoRow(
                  label: 'Ambang Infeksi',
                  value: '≥ ${AppConfig.areaThresholdPercent}% luas frame',
                ),
                const _InfoRow(
                  label: 'Diagnosis Online',
                  value: 'Gemini REST API (Opsi B3 · Siap migrasi B1)',
                ),
                const _InfoRow(
                  label: 'Penyimpanan',
                  value: 'SQLite Lokal Terisolasi per Akun',
                ),
              ],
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
                    color: AppColors.errorSurface(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: AppColors.errorOnSurface(context),
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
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
            width: 126,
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
