import 'package:flutter/material.dart';

/// Design System Material 3 untuk LeafScan.
/// Dirancang berkontras tinggi agar tetap nyaman dibaca petani di bawah sinar matahari,
/// dengan dukungan penuh untuk Mode Terang, Mode Gelap, dan Mode Teks Besar Lapangan.
class AppColors {
  AppColors._();

  // Brand Agronomi (Hijau Daun Pisang)
  static const Color primary = Color(0xFF1B5E3A);
  static const Color primaryDark = Color(0xFF113F27);
  static const Color primaryLight = Color(0xFF2D7D52);
  static const Color primaryContainer = Color(0xFFD8F3DC);
  static const Color surfaceLight = Color(0xFFF6F9F6);

  // Permukaan Mode Gelap yang tenang & tetap berkontras jelas
  static const Color surfaceDark = Color(0xFF0F1712);
  static const Color cardDark = Color(0xFF18241D);

  // Status Keparahan (Light)
  static const Color healthy = Color(0xFF1E7E4A);
  static const Color healthyBg = Color(0xFFDDF5E6);
  static const Color mild = Color(0xFFD97706);
  static const Color mildBg = Color(0xFFFEF3C7);
  static const Color moderate = Color(0xFFEA580C);
  static const Color moderateBg = Color(0xFFFFEDD5);
  static const Color severe = Color(0xFFDC2626);
  static const Color severeBg = Color(0xFFFEE2E2);

  // Helper warna adaptif Light/Dark agar tidak ada kotak pastel silau di Mode Gelap
  static bool _isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color warningSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF33260F) : const Color(0xFFFEF3C7);

  static Color warningBorder(BuildContext context) =>
      _isDark(context) ? const Color(0xFF925E16) : const Color(0xFFF59E0B);

  static Color warningOnSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFFFCD34D) : const Color(0xFF92400E);

  static Color infoSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF1B2830) : const Color(0xFFEDF4F7);

  static Color infoBorder(BuildContext context) =>
      _isDark(context) ? const Color(0xFF385364) : const Color(0xFFBBD0DC);

  static Color infoOnSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFFBAE6FD) : const Color(0xFF1E3A5F);

  static Color successSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF123020) : healthyBg;

  static Color successOnSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF6EE7B7) : healthy;

  static Color errorSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFF381616) : severeBg;

  static Color errorOnSurface(BuildContext context) =>
      _isDark(context) ? const Color(0xFFFCA5A5) : severe;

  /// Warna aksen status adaptif untuk teks/ikon di atas surface Light maupun Dark.
  static Color adaptiveStatusColor(BuildContext context, Color lightColor) {
    if (!_isDark(context)) return lightColor;
    if (lightColor == healthy) return const Color(0xFF6EE7B7);
    if (lightColor == mild) return const Color(0xFFFCD34D);
    if (lightColor == moderate) return const Color(0xFFFDBA74);
    if (lightColor == severe) return const Color(0xFFFCA5A5);
    return Color.lerp(lightColor, Colors.white, 0.35) ?? lightColor;
  }

  /// Warna latar badge/kartu status adaptif untuk Light maupun Dark.
  static Color adaptiveStatusBg(
    BuildContext context,
    Color lightBg,
    Color lightAccent,
  ) {
    if (!_isDark(context)) return lightBg;
    return lightAccent.withValues(alpha: 0.2);
  }
}

class AppTheme {
  AppTheme._();

  static TextTheme _buildReadableTextTheme(TextTheme base) {
    return base.copyWith(
      headlineSmall: base.headlineSmall?.copyWith(
        fontSize: 22,
        height: 1.25,
        letterSpacing: -0.3,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.25,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: 16.5,
        height: 1.35,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontSize: 15,
        height: 1.35,
      ),
      bodyLarge: base.bodyLarge?.copyWith(
        fontSize: 16,
        height: 1.5,
      ),
      bodyMedium: base.bodyMedium?.copyWith(
        fontSize: 14.5,
        height: 1.5,
      ),
      bodySmall: base.bodySmall?.copyWith(
        fontSize: 13.2,
        height: 1.45,
      ),
      labelLarge: base.labelLarge?.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: base.labelMedium?.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
      primary: AppColors.primary,
      secondary: const Color(0xFF40916C),
      surface: Colors.white,
    );

    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
    );

    return baseTheme.copyWith(
      textTheme: _buildReadableTextTheme(baseTheme.textTheme),
      scaffoldBackgroundColor: AppColors.surfaceLight,
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: AppColors.surfaceLight,
        foregroundColor: AppColors.primaryDark,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: const BorderSide(color: Color(0xFF95D5B2), width: 1.5),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: AppColors.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AppColors.primaryDark : Colors.grey.shade700,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
        ),
      ),
      chipTheme: ChipThemeData(
        color: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return Colors.grey.shade200;
          }
          if (states.contains(WidgetState.selected)) {
            return AppColors.primaryContainer;
          }
          return const Color(0xFFEEF5F0);
        }),
        backgroundColor: const Color(0xFFEEF5F0),
        selectedColor: AppColors.primaryContainer,
        secondarySelectedColor: AppColors.primaryContainer,
        disabledColor: Colors.grey.shade200,
        surfaceTintColor: Colors.transparent,
        checkmarkColor: AppColors.primaryDark,
        iconTheme: const IconThemeData(
          color: AppColors.primary,
          size: 18,
        ),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const BorderSide(color: AppColors.primary, width: 1.4);
          }
          return const BorderSide(color: Color(0xFFB7D3C2), width: 1.1);
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1D2D23),
        ),
        secondaryLabelStyle: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF40916C),
      brightness: Brightness.dark,
      surface: AppColors.cardDark,
    );

    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
    );

    return baseTheme.copyWith(
      textTheme: _buildReadableTextTheme(baseTheme.textTheme),
      scaffoldBackgroundColor: AppColors.surfaceDark,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: AppColors.surfaceDark,
        foregroundColor: colorScheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurface,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppColors.cardDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        margin: EdgeInsets.zero,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.55),
            width: 1.4,
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.cardDark,
        indicatorColor: colorScheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          );
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1F2E25),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 1.8),
        ),
      ),
      chipTheme: ChipThemeData(
        color: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return Colors.white.withValues(alpha: 0.08);
          }
          if (states.contains(WidgetState.selected)) {
            return colorScheme.primaryContainer;
          }
          return const Color(0xFF223329);
        }),
        backgroundColor: const Color(0xFF223329),
        selectedColor: colorScheme.primaryContainer,
        secondarySelectedColor: colorScheme.primaryContainer,
        disabledColor: Colors.white.withValues(alpha: 0.08),
        surfaceTintColor: Colors.transparent,
        checkmarkColor: colorScheme.onPrimaryContainer,
        iconTheme: IconThemeData(
          color: colorScheme.primary,
          size: 18,
        ),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return BorderSide(color: colorScheme.primary, width: 1.4);
          }
          return BorderSide(
            color: Colors.white.withValues(alpha: 0.22),
            width: 1.1,
          );
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: colorScheme.onPrimaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }
}
