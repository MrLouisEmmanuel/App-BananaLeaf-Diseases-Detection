import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/auth_user.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/auth_repository.dart';
import '../services/history_database_service.dart';
import 'main_shell_screen.dart';
import 'sign_in_screen.dart';

/// Pintu autentikasi utama aplikasi (Wajib Sign-In, tanpa Mode Tamu).
///
/// Memulihkan sesi tersimpan di Secure Storage secara instan & offline-friendly.
class AuthGate extends StatefulWidget {
  final AuthRepository authRepository;
  final AiDiagnosisService aiService;
  final HistoryDatabaseService historyDb;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final bool isLargeTextMode;
  final ValueChanged<bool>? onLargeTextChanged;
  final AuthUser? initialUser;

  const AuthGate({
    super.key,
    required this.authRepository,
    required this.aiService,
    required this.historyDb,
    required this.isDarkMode,
    required this.onThemeChanged,
    this.isLargeTextMode = false,
    this.onLargeTextChanged,
    this.initialUser,
  });

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  AuthUser? _currentUser;
  bool _isCheckingSession = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialUser != null) {
      _currentUser = widget.initialUser;
      _isCheckingSession = false;
    } else {
      _restoreSession();
    }
  }

  Future<void> _restoreSession() async {
    try {
      final user = await widget.authRepository.getCurrentUser();
      if (!mounted) return;
      setState(() {
        _currentUser = user;
        _isCheckingSession = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _currentUser = null;
        _isCheckingSession = false;
      });
    }
  }

  void _handleAuthenticated(AuthUser user) {
    setState(() => _currentUser = user);
  }

  Future<void> _handleSignOut() async {
    await widget.authRepository.signOut();
    if (!mounted) return;
    setState(() => _currentUser = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingSession) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.eco_rounded,
                  color: Colors.white,
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              const CircularProgressIndicator(),
            ],
          ),
        ),
      );
    }

    if (_currentUser == null) {
      return SignInScreen(
        authRepository: widget.authRepository,
        onAuthenticated: _handleAuthenticated,
      );
    }

    return MainShellScreen(
      key: ValueKey(_currentUser!.id),
      currentUser: _currentUser!,
      authRepository: widget.authRepository,
      aiService: widget.aiService,
      historyDb: widget.historyDb,
      isDarkMode: widget.isDarkMode,
      onThemeChanged: widget.onThemeChanged,
      isLargeTextMode: widget.isLargeTextMode,
      onLargeTextChanged: widget.onLargeTextChanged ?? (_) {},
      onSignOut: _handleSignOut,
    );
  }
}
