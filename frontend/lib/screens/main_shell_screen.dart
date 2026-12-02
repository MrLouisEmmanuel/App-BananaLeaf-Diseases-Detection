import 'package:flutter/material.dart';
import '../models/auth_user.dart';
import '../services/ai_diagnosis_service.dart';
import '../services/auth_repository.dart';
import '../services/history_database_service.dart';
import 'catalog_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// Kerangka navigasi utama (4 Tab: Beranda, Riwayat, Katalog, Pengaturan)
/// dengan tombol pindai cepat (FAB) pada tab Riwayat & Katalog agar petani bisa
/// langsung membuka kamera 1-tap dari halaman mana pun.
class MainShellScreen extends StatefulWidget {
  final AuthUser currentUser;
  final AuthRepository authRepository;
  final AiDiagnosisService aiService;
  final HistoryDatabaseService historyDb;
  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final bool isLargeTextMode;
  final ValueChanged<bool> onLargeTextChanged;
  final Future<void> Function() onSignOut;

  const MainShellScreen({
    super.key,
    required this.currentUser,
    required this.authRepository,
    required this.aiService,
    required this.historyDb,
    required this.isDarkMode,
    required this.onThemeChanged,
    this.isLargeTextMode = false,
    required this.onLargeTextChanged,
    required this.onSignOut,
  });

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;
  int _historyRefreshToken = 0;
  int _quickScanTrigger = 0;
  HistoryFilter _requestedHistoryFilter = HistoryFilter.all;
  int _historyFilterToken = 0;

  void _triggerHistoryRefresh() {
    setState(() => _historyRefreshToken++);
  }

  void _switchTab(int index) {
    setState(() => _selectedIndex = index);
  }

  void _openHistoryWithFilter([HistoryFilter filter = HistoryFilter.all]) {
    setState(() {
      _requestedHistoryFilter = filter;
      _historyFilterToken++;
      _selectedIndex = 1;
    });
  }

  void _triggerQuickScan() {
    setState(() {
      _selectedIndex = 0;
      _quickScanTrigger++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(
        currentUser: widget.currentUser,
        aiService: widget.aiService,
        historyDb: widget.historyDb,
        refreshToken: _historyRefreshToken,
        quickScanTrigger: _quickScanTrigger,
        onScanCompleted: _triggerHistoryRefresh,
        onOpenHistory: _openHistoryWithFilter,
        onOpenCatalog: () => _switchTab(2),
        onOpenSettings: () => _switchTab(3),
      ),
      HistoryScreen(
        userId: widget.currentUser.id,
        historyDb: widget.historyDb,
        aiService: widget.aiService,
        refreshToken: _historyRefreshToken,
        requestedFilter: _requestedHistoryFilter,
        filterRequestToken: _historyFilterToken,
        onHistoryMutated: _triggerHistoryRefresh,
        onStartScan: _triggerQuickScan,
        onOpenCatalog: () => _switchTab(2),
        onOpenSettings: () => _switchTab(3),
      ),
      CatalogScreen(
        onStartScan: _triggerQuickScan,
      ),
      SettingsScreen(
        currentUser: widget.currentUser,
        authRepository: widget.authRepository,
        aiService: widget.aiService,
        isDarkMode: widget.isDarkMode,
        onThemeChanged: widget.onThemeChanged,
        isLargeTextMode: widget.isLargeTextMode,
        onLargeTextChanged: widget.onLargeTextChanged,
        onSignOut: widget.onSignOut,
      ),
    ];

    final showQuickScanFab = _selectedIndex == 1 || _selectedIndex == 2;

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      floatingActionButton: showQuickScanFab
          ? FloatingActionButton.extended(
              onPressed: _triggerQuickScan,
              icon: const Icon(Icons.camera_alt_rounded),
              label: const Text('Pindai Daun'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _switchTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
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
