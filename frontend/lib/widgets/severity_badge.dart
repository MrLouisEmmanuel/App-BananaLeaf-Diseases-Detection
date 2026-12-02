import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/segmentation_result.dart';

class SeverityBadge extends StatelessWidget {
  final SeverityLevel severity;
  final bool compact;

  const SeverityBadge({
    super.key,
    required this.severity,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final fg = AppColors.adaptiveStatusColor(context, severity.color);
    final bg = AppColors.adaptiveStatusBg(
      context,
      severity.backgroundColor,
      severity.color,
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            severity.icon,
            size: compact ? 15 : 17,
            color: fg,
          ),
          const SizedBox(width: 6),
          Text(
            severity.label,
            style: TextStyle(
              fontSize: compact ? 12 : 13.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
