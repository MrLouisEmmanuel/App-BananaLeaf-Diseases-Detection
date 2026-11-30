import 'dart:async';
import 'package:flutter/material.dart';
import '../core/security/auth_validators.dart';
import '../core/theme/app_theme.dart';
import '../models/auth_user.dart';
import '../services/auth_repository.dart';
import 'sign_up_screen.dart';

/// Halaman Sign-In wajib (tanpa Mode Tamu) dengan login via Username atau Email.
///
/// Kontrol keamanan UI:
/// - Pesan error generik (anti Account Enumeration).
/// - Penghitung mundur real-time saat brute-force lockout aktif.
/// - Field sandi menonaktifkan autocorrect, suggestions, dan copy selection.
class SignInScreen extends StatefulWidget {
  final AuthRepository authRepository;
  final ValueChanged<AuthUser> onAuthenticated;

  const SignInScreen({
    super.key,
    required this.authRepository,
    required this.onAuthenticated,
  });

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _identifierController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  int _lockoutSecondsLeft = 0;
  Timer? _lockoutTimer;

  @override
  void initState() {
    super.initState();
    _checkInitialLockout();
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _checkInitialLockout() async {
    try {
      final status = await widget.authRepository.getLockoutStatus();
      if (!mounted) return;
      if (status.isLocked) {
        _startLockoutCountdown(status.remaining.inSeconds);
      }
    } catch (_) {}
  }

  void _startLockoutCountdown(int seconds) {
    _lockoutTimer?.cancel();
    final clamped = seconds.clamp(1, 3600);
    setState(() {
      _lockoutSecondsLeft = clamped;
      _errorMessage = null;
    });

    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lockoutSecondsLeft <= 1) {
        timer.cancel();
        setState(() => _lockoutSecondsLeft = 0);
      } else {
        setState(() => _lockoutSecondsLeft--);
      }
    });
  }

  Future<void> _submitSignIn() async {
    if (_isSubmitting || _lockoutSecondsLeft > 0) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.authRepository.signIn(
        identifier: _identifierController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      _passwordController.clear();
      widget.onAuthenticated(user);
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == AuthErrorCode.lockedOut && e.lockoutRemaining != null) {
        _startLockoutCountdown(e.lockoutRemaining!.inSeconds);
      } else {
        setState(() => _errorMessage = e.message);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Terjadi kendala saat masuk. Silakan coba lagi.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _openSignUp() async {
    final registeredUser = await Navigator.of(context).push<AuthUser?>(
      MaterialPageRoute(
        builder: (_) => SignUpScreen(authRepository: widget.authRepository),
      ),
    );
    if (registeredUser != null && mounted) {
      widget.onAuthenticated(registeredUser);
    }
  }

  void _showForgotPasswordInfo() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.lock_reset_rounded, color: AppColors.primary),
        title: const Text('Lupa Kata Sandi?'),
        content: const Text(
          'Saat ini aplikasi berjalan dalam mode Prototipe Local Secure Auth '
          '(tanpa server email). Demi keamanan, kata sandi Anda disimpan dalam '
          'bentuk hash terenkripsi satu arah (PBKDF2-SHA256) sehingga tidak dapat '
          'dilihat kembali.\n\n'
          'Fitur kirim tautan reset sandi via email akan aktif otomatis saat '
          'aplikasi dimigrasi ke Firebase Authentication pada tahap rilis publik.',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  String _formatCountdown(int seconds) {
    if (seconds < 60) return '$seconds detik';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return s == 0 ? '$m menit' : '$m menit $s detik';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLocked = _lockoutSecondsLeft > 0;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Brand Hero
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.primary, AppColors.primaryDark],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.25),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.eco_rounded,
                        color: Colors.white,
                        size: 38,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Masuk ke LeafScan',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Deteksi penyakit daun pisang secara aman dan terisolasi per akun.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Banner Lockout Brute-Force
                  if (isLocked) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.severeBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.severe.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.timer_outlined,
                            color: AppColors.severe,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Terlalu banyak percobaan gagal. Silakan tunggu '
                              '${_formatCountdown(_lockoutSecondsLeft)} sebelum mencoba lagi.',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.severe,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Banner Error Generik (Anti Account Enumeration)
                  if (_errorMessage != null && !isLocked) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.severeBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.severe.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.severe,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.severe,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Form Sign-In
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _identifierController,
                              enabled: !_isSubmitting && !isLocked,
                              autocorrect: false,
                              enableSuggestions: false,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.username,
                                AutofillHints.email,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Username atau Email',
                                hintText: 'contoh: budi.tani atau budi@email.com',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                              validator: AuthValidators.validateSignInIdentifier,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              enabled: !_isSubmitting && !isLocked,
                              obscureText: _obscurePassword,
                              autocorrect: false,
                              enableSuggestions: false,
                              enableInteractiveSelection: false,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submitSignIn(),
                              decoration: InputDecoration(
                                labelText: 'Kata Sandi',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'Tampilkan kata sandi'
                                      : 'Sembunyikan kata sandi',
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_rounded
                                        : Icons.visibility_off_rounded,
                                  ),
                                ),
                              ),
                              validator: (v) {
                                if ((v ?? '').isEmpty) {
                                  return 'Kata sandi wajib diisi.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _showForgotPasswordInfo,
                                child: const Text('Lupa kata sandi?'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton(
                              onPressed:
                                  (_isSubmitting || isLocked) ? null : _submitSignIn,
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Masuk'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Navigasi ke Sign-Up
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Belum punya akun?',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        onPressed: _isSubmitting ? null : _openSignUp,
                        child: const Text(
                          'Daftar Sekarang',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Badge Keamanan
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 15,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Enkripsi PBKDF2-SHA256 & Keystore Perangkat',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
