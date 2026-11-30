import 'package:flutter/material.dart';
import '../core/security/auth_validators.dart';
import '../services/auth_repository.dart';
import '../widgets/password_strength_meter.dart';

/// Halaman Pendaftaran Akun Baru (Sign-Up) dengan 5 field tervalidasi:
/// Nama Lengkap, Username, Email, Kata Sandi, dan Konfirmasi Kata Sandi.
class SignUpScreen extends StatefulWidget {
  final AuthRepository authRepository;

  const SignUpScreen({
    super.key,
    required this.authRepository,
  });

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _acceptedPrivacy = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  PasswordStrengthReport get _passwordReport =>
      AuthValidators.evaluatePasswordStrength(
        _passwordController.text,
        username: _usernameController.text,
        email: _emailController.text,
      );

  Future<void> _submitSignUp() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (!_acceptedPrivacy) {
      setState(() {
        _errorMessage =
            'Harap setujui Kebijakan Privasi & Ketentuan Penggunaan terlebih dahulu.';
      });
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final user = await widget.authRepository.signUp(
        fullName: _fullNameController.text,
        username: _usernameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      _passwordController.clear();
      _confirmPasswordController.clear();
      Navigator.of(context).pop(user);
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal membuat akun. Silakan coba lagi.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _showPrivacyPolicy() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Kebijakan Privasi & Keamanan LeafScan',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 12),
              const Text(
                '1. Keamanan Akun Lokal: Kata sandi Anda dienkripsi satu arah '
                'memakai PBKDF2-HMAC-SHA256 dengan salt acak unik per akun dan '
                'tidak pernah disimpan dalam teks polos.\n\n'
                '2. Isolasi Data: Riwayat pemindaian daun di SQLite lokal '
                'dipisahkan berdasarkan akun aktif agar data antar pengguna '
                'tidak tercampur.\n\n'
                '3. Pemrosesan Gambar AI: Segmentasi U-Net berjalan 100% di '
                'perangkat Anda (offline). Saat online dan API Key Gemini aktif, '
                'gambar daun terkompresi dikirim melalui HTTPS untuk analisis '
                'diagnosis penyakit tanaman.',
                style: TextStyle(fontSize: 13.5, height: 1.55),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Tutup'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final passwordText = _passwordController.text;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daftar Akun Baru'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Buat Akun Petani LeafScan',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Riwayat pemindaian daun pisang Anda tersimpan rapi dan aman per akun.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 18),

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFDC2626),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Nama Lengkap
                            TextFormField(
                              controller: _fullNameController,
                              enabled: !_isSubmitting,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.name],
                              decoration: const InputDecoration(
                                labelText: 'Nama Lengkap',
                                hintText: 'Contoh: Budi Santoso',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                              validator: AuthValidators.validateFullName,
                            ),
                            const SizedBox(height: 14),

                            // 2. Username
                            TextFormField(
                              controller: _usernameController,
                              enabled: !_isSubmitting,
                              autocorrect: false,
                              enableSuggestions: false,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.newUsername],
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Username',
                                hintText: 'Contoh: budi_tani',
                                helperText:
                                    '3–30 karakter (huruf, angka, titik, atau garis bawah)',
                                prefixIcon: Icon(Icons.alternate_email_rounded),
                              ),
                              validator: AuthValidators.validateUsername,
                            ),
                            const SizedBox(height: 14),

                            // 3. Email
                            TextFormField(
                              controller: _emailController,
                              enabled: !_isSubmitting,
                              autocorrect: false,
                              enableSuggestions: false,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                hintText: 'contoh: budi@email.com',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              validator: AuthValidators.validateEmail,
                            ),
                            const SizedBox(height: 14),

                            // 4. Kata Sandi + Strength Meter
                            TextFormField(
                              controller: _passwordController,
                              enabled: !_isSubmitting,
                              obscureText: _obscurePassword,
                              autocorrect: false,
                              enableSuggestions: false,
                              enableInteractiveSelection: false,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.newPassword],
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                labelText: 'Kata Sandi',
                                prefixIcon:
                                    const Icon(Icons.lock_outline_rounded),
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
                              validator: (v) =>
                                  AuthValidators.validateNewPassword(
                                v,
                                username: _usernameController.text,
                                email: _emailController.text,
                              ),
                            ),

                            PasswordStrengthMeter(
                              report: _passwordReport,
                              visible: passwordText.isNotEmpty,
                            ),

                            const SizedBox(height: 14),

                            // 5. Konfirmasi Kata Sandi
                            TextFormField(
                              controller: _confirmPasswordController,
                              enabled: !_isSubmitting,
                              obscureText: _obscureConfirm,
                              autocorrect: false,
                              enableSuggestions: false,
                              enableInteractiveSelection: false,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submitSignUp(),
                              decoration: InputDecoration(
                                labelText: 'Konfirmasi Kata Sandi',
                                prefixIcon:
                                    const Icon(Icons.lock_person_outlined),
                                suffixIcon: IconButton(
                                  tooltip: _obscureConfirm
                                      ? 'Tampilkan konfirmasi sandi'
                                      : 'Sembunyikan konfirmasi sandi',
                                  onPressed: () => setState(
                                    () => _obscureConfirm = !_obscureConfirm,
                                  ),
                                  icon: Icon(
                                    _obscureConfirm
                                        ? Icons.visibility_rounded
                                        : Icons.visibility_off_rounded,
                                  ),
                                ),
                              ),
                              validator: (v) =>
                                  AuthValidators.validateConfirmPassword(
                                v,
                                _passwordController.text,
                              ),
                            ),

                            const SizedBox(height: 14),

                            // Persetujuan Privasi
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Checkbox(
                                  value: _acceptedPrivacy,
                                  onChanged: _isSubmitting
                                      ? null
                                      : (val) => setState(() {
                                            _acceptedPrivacy = val ?? false;
                                            if (_acceptedPrivacy) {
                                              _errorMessage = null;
                                            }
                                          }),
                                ),
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          'Saya menyetujui ',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        GestureDetector(
                                          onTap: _showPrivacyPolicy,
                                          child: Text(
                                            'Kebijakan Privasi & Keamanan LeafScan',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme.colorScheme.primary,
                                              fontWeight: FontWeight.w700,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 16),

                            FilledButton(
                              onPressed: _isSubmitting ? null : _submitSignUp,
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Buat Akun'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Sudah punya akun?',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        onPressed:
                            _isSubmitting ? null : () => Navigator.of(context).pop(),
                        child: const Text(
                          'Masuk',
                          style: TextStyle(fontWeight: FontWeight.w700),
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
