import 'package:flutter/material.dart';

enum PasswordStrengthLevel {
  veryWeak,
  weak,
  medium,
  strong;

  String get label {
    switch (this) {
      case PasswordStrengthLevel.veryWeak:
        return 'Sangat Lemah';
      case PasswordStrengthLevel.weak:
        return 'Lemah';
      case PasswordStrengthLevel.medium:
        return 'Sedang';
      case PasswordStrengthLevel.strong:
        return 'Kuat';
    }
  }

  Color get color {
    switch (this) {
      case PasswordStrengthLevel.veryWeak:
        return const Color(0xFFDC2626);
      case PasswordStrengthLevel.weak:
        return const Color(0xFFEA580C);
      case PasswordStrengthLevel.medium:
        return const Color(0xFFD97706);
      case PasswordStrengthLevel.strong:
        return const Color(0xFF1E7E4A);
    }
  }

  double get progress {
    switch (this) {
      case PasswordStrengthLevel.veryWeak:
        return 0.2;
      case PasswordStrengthLevel.weak:
        return 0.45;
      case PasswordStrengthLevel.medium:
        return 0.72;
      case PasswordStrengthLevel.strong:
        return 1.0;
    }
  }
}

class PasswordStrengthReport {
  final bool hasMinLength;
  final bool hasUppercase;
  final bool hasLowercase;
  final bool hasDigit;
  final bool hasSpecialChar;
  final bool isNotCommonPassword;
  final bool doesNotContainIdentity;
  final PasswordStrengthLevel level;

  const PasswordStrengthReport({
    required this.hasMinLength,
    required this.hasUppercase,
    required this.hasLowercase,
    required this.hasDigit,
    required this.hasSpecialChar,
    required this.isNotCommonPassword,
    required this.doesNotContainIdentity,
    required this.level,
  });

  int get characterClassCount =>
      (hasUppercase ? 1 : 0) +
      (hasLowercase ? 1 : 0) +
      (hasDigit ? 1 : 0) +
      (hasSpecialChar ? 1 : 0);

  /// Kebijakan minimal OWASP: panjang >= 8, minimal 3 variasi karakter,
  /// bukan sandi pasaran, dan tidak mengandung username/email.
  bool get isAcceptable =>
      hasMinLength &&
      characterClassCount >= 3 &&
      isNotCommonPassword &&
      doesNotContainIdentity;
}

/// Validasi & sanitasi input autentikasi untuk mencegah injection, malformed input,
/// dan kredensial lemah.
class AuthValidators {
  AuthValidators._();

  static final RegExp _usernamePattern = RegExp(r'^[a-zA-Z0-9._]{3,30}$');
  static final RegExp _emailPattern = RegExp(
    r'^[a-zA-Z0-9.!#$%&*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$',
  );
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  static const Set<String> _commonPasswords = {
    '12345678',
    '123456789',
    '1234567890',
    'password',
    'password1',
    'password123',
    'qwerty123',
    'qwertyuiop',
    'admin123',
    'indonesia',
    'bismillah',
    'rahasia123',
    'pisang123',
    'leafscan123',
    'abcd1234',
    'iloveyou',
    'welcome1',
    'letmein1',
  };

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static String normalizeUsername(String username) =>
      username.trim().toLowerCase();

  static String sanitizeFullName(String name) =>
      name.replaceAll(_controlChars, '').trim().replaceAll(RegExp(r'\s+'), ' ');

  static String? validateFullName(String? value) {
    final cleaned = sanitizeFullName(value ?? '');
    if (cleaned.isEmpty) return 'Nama lengkap wajib diisi.';
    if (cleaned.length < 2) return 'Nama lengkap minimal 2 karakter.';
    if (cleaned.length > 80) return 'Nama lengkap maksimal 80 karakter.';
    return null;
  }

  static String? validateUsername(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return 'Username wajib diisi.';
    if (raw.length < 3 || raw.length > 30) {
      return 'Username harus terdiri dari 3–30 karakter.';
    }
    if (!_usernamePattern.hasMatch(raw)) {
      return 'Username hanya boleh huruf, angka, titik (.), atau garis bawah (_).';
    }
    if (raw.startsWith('.') ||
        raw.endsWith('.') ||
        raw.startsWith('_') ||
        raw.endsWith('_') ||
        raw.contains('..') ||
        raw.contains('__')) {
      return 'Username tidak boleh diawali/diakhiri simbol atau memiliki simbol ganda.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final normalized = normalizeEmail(value ?? '');
    if (normalized.isEmpty) return 'Email wajib diisi.';
    if (normalized.length > 254) return 'Email terlalu panjang.';
    if (!_emailPattern.hasMatch(normalized)) {
      return 'Format email tidak valid (contoh: petani@email.com).';
    }
    return null;
  }

  static String? validateSignInIdentifier(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Masukkan username atau email Anda.';
    if (trimmed.length > 254) return 'Username/email terlalu panjang.';
    if (_controlChars.hasMatch(trimmed)) return 'Input mengandung karakter tidak valid.';
    return null;
  }

  static PasswordStrengthReport evaluatePasswordStrength(
    String password, {
    String? username,
    String? email,
  }) {
    final hasMinLength = password.length >= 8;
    final hasUppercase = RegExp(r'[A-Z]').hasMatch(password);
    final hasLowercase = RegExp(r'[a-z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSpecialChar =
        RegExp(r'[!@#\$%^&*(),.?":{}|<>\[\]\\/_+=\-~`;]').hasMatch(password);

    final lowerPass = password.toLowerCase();
    final isNotCommon = !_commonPasswords.contains(lowerPass);

    bool doesNotContainIdentity = true;
    final cleanUser = normalizeUsername(username ?? '');
    if (cleanUser.length >= 3 && lowerPass.contains(cleanUser)) {
      doesNotContainIdentity = false;
    }
    final cleanEmail = normalizeEmail(email ?? '');
    if (cleanEmail.contains('@')) {
      final localPart = cleanEmail.split('@').first;
      if (localPart.length >= 3 && lowerPass.contains(localPart)) {
        doesNotContainIdentity = false;
      }
    }

    final classCount = (hasUppercase ? 1 : 0) +
        (hasLowercase ? 1 : 0) +
        (hasDigit ? 1 : 0) +
        (hasSpecialChar ? 1 : 0);

    PasswordStrengthLevel level;
    if (password.isEmpty || !hasMinLength || !isNotCommon || !doesNotContainIdentity) {
      level = password.length < 6
          ? PasswordStrengthLevel.veryWeak
          : PasswordStrengthLevel.weak;
    } else if (classCount >= 4 && password.length >= 10) {
      level = PasswordStrengthLevel.strong;
    } else if (classCount >= 3) {
      level = password.length >= 12
          ? PasswordStrengthLevel.strong
          : PasswordStrengthLevel.medium;
    } else {
      level = PasswordStrengthLevel.weak;
    }

    return PasswordStrengthReport(
      hasMinLength: hasMinLength,
      hasUppercase: hasUppercase,
      hasLowercase: hasLowercase,
      hasDigit: hasDigit,
      hasSpecialChar: hasSpecialChar,
      isNotCommonPassword: isNotCommon,
      doesNotContainIdentity: doesNotContainIdentity,
      level: level,
    );
  }

  static String? validateNewPassword(
    String? value, {
    String? username,
    String? email,
  }) {
    final password = value ?? '';
    if (password.isEmpty) return 'Kata sandi wajib diisi.';
    if (password.length > 128) return 'Kata sandi maksimal 128 karakter.';

    final report = evaluatePasswordStrength(
      password,
      username: username,
      email: email,
    );
    if (!report.hasMinLength) {
      return 'Kata sandi minimal 8 karakter.';
    }
    if (!report.isNotCommonPassword) {
      return 'Kata sandi terlalu umum. Gunakan kombinasi yang lebih unik.';
    }
    if (!report.doesNotContainIdentity) {
      return 'Kata sandi tidak boleh mengandung username atau email Anda.';
    }
    if (report.characterClassCount < 3) {
      return 'Gunakan minimal 3 jenis karakter (huruf besar, kecil, angka, simbol).';
    }
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if ((value ?? '').isEmpty) return 'Konfirmasi kata sandi wajib diisi.';
    if (value != password) return 'Konfirmasi kata sandi tidak cocok.';
    return null;
  }
}
