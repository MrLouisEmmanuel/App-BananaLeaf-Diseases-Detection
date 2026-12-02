import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/segmentation_result.dart';
import 'severity_badge.dart';

class MetricProgressCard extends StatelessWidget {
  final SeverityLevel severity;
  final String title;
  final String subtitle;
  final double infectedAreaPercentage;
  final double confidencePercentage;
  final int inferenceTimeMs;
  final bool isBananaLeaf;

  const MetricProgressCard({
    super.key,
    required this.severity,
    required this.title,
    required this.subtitle,
    required this.infectedAreaPercentage,
    required this.confidencePercentage,
    required this.inferenceTimeMs,
    this.isBananaLeaf = true,
  });

  String get _confidenceFriendlyLabel {
    if (confidencePercentage >= 90) return 'Sangat yakin';
    if (confidencePercentage >= 75) return 'Cukup yakin';
    return 'Perlu cek ulang foto';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final confidenceProgress = (confidencePercentage / 100.0).clamp(0.0, 1.0);
    final areaProgress = (infectedAreaPercentage / 100.0).clamp(0.0, 1.0);
    final statusColor = AppColors.adaptiveStatusColor(context, severity.color);
    final statusBg = AppColors.adaptiveStatusBg(
      context,
      severity.backgroundColor,
      severity.color,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header memakai Wrap agar aman dari overflow saat teks diperbesar
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (isBananaLeaf)
                  SeverityBadge(severity: severity)
                else
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningSurface(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.help_outline_rounded,
                          size: 17,
                          color: AppColors.warningOnSurface(context),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Bukan Daun Pisang',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.warningOnSurface(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                // Metrik kecepatan inferensi (ms) tetap dipertahankan sesuai kebutuhan
                if (inferenceTimeMs > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 14,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$inferenceTimeMs ms',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (isBananaLeaf) ...[
              const SizedBox(height: 16),
              _MetricRow(
                label: severity == SeverityLevel.healthy
                    ? 'Keyakinan Kondisi Sehat'
                    : 'Tingkat Keyakinan',
                valueText:
                    '$_confidenceFriendlyLabel · ${confidencePercentage.toStringAsFixed(1)}%',
                progress: confidenceProgress,
                color: statusColor,
              ),
              const SizedBox(height: 14),
              _MetricRow(
                label: 'Luas Bercak Daun',
                valueText: '${infectedAreaPercentage.toStringAsFixed(2)}%',
                progress: areaProgress,
                color: severity == SeverityLevel.healthy
                    ? AppColors.adaptiveStatusColor(context, AppColors.healthy)
                    : statusColor,
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: statusColor.withValues(alpha: 0.25)),
                ),
                child: Text(
                  severity.shortSummary,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.45,
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  final String label;
  final String valueText;
  final double progress;
  final Color color;

  const _MetricRow({
    required this.label,
    required this.valueText,
    required this.progress,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 2,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              valueText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 9,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            color: color,
          ),
        ),
      ],
    );
  }
}
