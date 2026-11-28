import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final confidenceProgress = (confidencePercentage / 100.0).clamp(0.0, 1.0);
    final areaProgress = (infectedAreaPercentage / 100.0).clamp(0.0, 1.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.help_outline_rounded,
                          size: 16,
                          color: Colors.amber.shade900,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Bukan Daun Pisang',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                if (inferenceTimeMs > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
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
                          size: 13,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$inferenceTimeMs ms',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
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
              const SizedBox(height: 18),
              _MetricRow(
                label: severity == SeverityLevel.healthy
                    ? 'Keyakinan Daun Sehat'
                    : 'Keyakinan Deteksi U-Net',
                valueText: '${confidencePercentage.toStringAsFixed(1)}%',
                progress: confidenceProgress,
                color: severity.color,
              ),
              const SizedBox(height: 14),
              _MetricRow(
                label: 'Luas Area Bercak (Frame)',
                valueText: '${infectedAreaPercentage.toStringAsFixed(2)}%',
                progress: areaProgress,
                color: severity == SeverityLevel.healthy
                    ? const Color(0xFF40916C)
                    : severity.color,
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: severity.backgroundColor.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  severity.shortSummary,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: severity.color,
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            color: color,
          ),
        ),
      ],
    );
  }
}
