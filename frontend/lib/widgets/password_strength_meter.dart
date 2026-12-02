import 'package:flutter/material.dart';
import '../core/security/auth_validators.dart';
import '../core/theme/app_theme.dart';

/// Indikator kekuatan kata sandi secara real-time yang ramah petani
/// (menjelaskan secara jujur bahwa cukup 3 dari 4 variasi karakter).
class PasswordStrengthMeter extends StatelessWidget {
  final PasswordStrengthReport report;
  final bool visible;

  const PasswordStrengthMeter({
    super.key,
    required this.report,
    required this.visible,
  });

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final level = report.level;
    final levelColor = AppColors.adaptiveStatusColor(context, level.color);

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Kekuatan Sandi:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                level.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: levelColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: level.progress,
              minHeight: 7,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              color: levelColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Minimal 8 karakter dengan gabungan 3 jenis (contoh: Pisang2026):',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 12.2,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _RuleChip(ok: report.hasMinLength, label: 'Min. 8 huruf'),
              _RuleChip(ok: report.hasUppercase, label: 'Huruf besar (A–Z)'),
              _RuleChip(ok: report.hasLowercase, label: 'Huruf kecil (a–z)'),
              _RuleChip(ok: report.hasDigit, label: 'Angka (0–9)'),
              _RuleChip(ok: report.hasSpecialChar, label: 'Simbol (opsional)'),
            ],
          ),
          if (!report.isNotCommonPassword) ...[
            const SizedBox(height: 8),
            const _WarningText(
              'Hindari kata sandi yang terlalu umum atau mudah ditebak.',
            ),
          ],
          if (!report.doesNotContainIdentity) ...[
            const SizedBox(height: 6),
            const _WarningText(
              'Kata sandi tidak boleh mengandung username atau email Anda.',
            ),
          ],
        ],
      ),
    );
  }
}

class _RuleChip extends StatelessWidget {
  final bool ok;
  final String label;

  const _RuleChip({required this.ok, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = ok
        ? AppColors.successOnSurface(context)
        : theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          ok
              ? Icons.check_circle_rounded
              : Icons.radio_button_unchecked_rounded,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.2,
            fontWeight: ok ? FontWeight.w700 : FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _WarningText extends StatelessWidget {
  final String message;
  const _WarningText(this.message);

  @override
  Widget build(BuildContext context) {
    final errColor = AppColors.errorOnSurface(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.warning_amber_rounded,
          size: 16,
          color: errColor,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            style: TextStyle(
              fontSize: 12.5,
              color: errColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
