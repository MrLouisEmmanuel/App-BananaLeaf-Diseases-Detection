import 'package:flutter/material.dart';
import '../models/auth_user.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/auth_repository.dart';
import '../services/history_database_service.dart';
import 'catalog_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// Kerangka navigasi utama (4 Tab: Scan, Riwayat, Katalog, Pengaturan)
/// yang terisolasi pada akun pengguna aktif (`currentUser`).
class MainShellScreen extends StatefulWidget {
  final AuthUser currentUser;
  final AuthRepository authRepository;
  final AiDiagnosisService aiService;
  final HistoryDatabaseService historyDb;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final Future<void> Function() onSignOut;

  const MainShellScreen({
    super.key,
    required this.currentUser,
    required this.authRepository,
    required this.aiService,
    required this.historyDb,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.onSignOut,
  });

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;
  int _historyRefreshToken = 0;

  void _triggerHistoryRefresh() {
    setState(() => _historyRefreshToken++);
  }

  void _switchTab(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        currentUser: widget.currentUser,
        aiService: widget.aiService,
        historyDb: widget.historyDb,
        refreshToken: _historyRefreshToken,
        onScanCompleted: _triggerHistoryRefresh,
        onOpenHistory: () => _switchTab(1),
        onOpenSettings: () => _switchTab(3),
      ),
      HistoryScreen(
        userId: widget.currentUser.id,
        historyDb: widget.historyDb,
        aiService: widget.aiService,
        refreshToken: _historyRefreshToken,
        onHistoryMutated: _triggerHistoryRefresh,
        onOpenSettings: () => _switchTab(3),
      ),
      const CatalogScreen(),
      SettingsScreen(
        currentUser: widget.currentUser,
        authRepository: widget.authRepository,
        aiService: widget.aiService,
        isDarkMode: widget.isDarkMode,
        onThemeChanged: widget.onThemeChanged,
        onSignOut: widget.onSignOut,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _switchTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.document_scanner_outlined),
            selectedIcon: Icon(Icons.document_scanner_rounded),
            label: 'Scan',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'Riwayat',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book_rounded),
            label: 'Katalog',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Pengaturan',
          ),
        ],
      ),
    );
  }
}
