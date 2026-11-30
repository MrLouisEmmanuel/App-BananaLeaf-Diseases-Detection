import 'package:flutter/material.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'models/auth_user.dart';
import 'screens/auth_gate.dart';
import 'services/ai_diagnosis_service.dart';
import 'services/auth_repository.dart';
import 'services/gemini_direct_service.dart';
import 'services/history_database_service.dart';
import 'services/local_secure_auth_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initialDark = await AppConfig.getDarkMode();
  runApp(BananaLeafApp(initialDarkMode: initialDark));
}

class BananaLeafApp extends StatefulWidget {
  final bool initialDarkMode;
  final AuthRepository? authRepositoryOverride;
  final AiDiagnosisService? aiServiceOverride;
  final HistoryDatabaseService? historyDbOverride;
  final AuthUser? initialUserOverride;

  const BananaLeafApp({
    super.key,
    this.initialDarkMode = false,
    this.authRepositoryOverride,
    this.aiServiceOverride,
    this.historyDbOverride,
    this.initialUserOverride,
  });

  @override
  State<BananaLeafApp> createState() => _BananaLeafAppState();
}

class _BananaLeafAppState extends State<BananaLeafApp> {
  late bool _isDarkMode;
  late final AuthRepository _authRepository;
  late final AiDiagnosisService _aiService;
  late final HistoryDatabaseService _historyDb;

  @override
  void initState() {
    super.initState();
    _isDarkMode = widget.initialDarkMode;
    _authRepository =
        widget.authRepositoryOverride ?? LocalSecureAuthRepository.instance;
    _aiService = widget.aiServiceOverride ?? GeminiDirectService();
    _historyDb = widget.historyDbOverride ?? HistoryDatabaseService.instance;
  }

  Future<void> _handleThemeChange(bool enabled) async {
    setState(() => _isDarkMode = enabled);
    await AppConfig.setDarkMode(enabled);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LeafScan - Deteksi Daun Pisang',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      debugShowCheckedModeBanner: false,
      home: AuthGate(
        authRepository: _authRepository,
        aiService: _aiService,
        historyDb: _historyDb,
        isDarkMode: _isDarkMode,
        onThemeChanged: _handleThemeChange,
        initialUser: widget.initialUserOverride,
      ),
    );
  }
}
