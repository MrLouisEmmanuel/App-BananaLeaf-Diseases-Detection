import 'package:flutter/material.dart';
import 'core/config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'screens/main_shell_screen.dart';
import 'services/ai_diagnosis_service.dart';
import 'services/gemini_direct_service.dart';
import 'services/history_database_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final initialDark = await AppConfig.getDarkMode();
  runApp(BananaLeafApp(initialDarkMode: initialDark));
}

class BananaLeafApp extends StatefulWidget {
  final bool initialDarkMode;
  final AiDiagnosisService? aiServiceOverride;
  final HistoryDatabaseService? historyDbOverride;

  const BananaLeafApp({
    super.key,
    this.initialDarkMode = false,
    this.aiServiceOverride,
    this.historyDbOverride,
  });

  @override
  State<BananaLeafApp> createState() => _BananaLeafAppState();
}

class _BananaLeafAppState extends State<BananaLeafApp> {
  late bool _isDarkMode;
  late final AiDiagnosisService _aiService;
  late final HistoryDatabaseService _historyDb;

  @override
  void initState() {
    super.initState();
    _isDarkMode = widget.initialDarkMode;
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
      home: MainShellScreen(
        aiService: _aiService,
        historyDb: _historyDb,
        isDarkMode: _isDarkMode,
        onThemeChanged: _handleThemeChange,
      ),
    );
  }
}
