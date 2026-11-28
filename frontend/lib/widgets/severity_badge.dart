import 'package:flutter/material.dart';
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
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: severity.backgroundColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: severity.color.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            severity.icon,
            size: compact ? 14 : 16,
            color: severity.color,
          ),
          const SizedBox(width: 6),
          Text(
            severity.label,
            style: TextStyle(
              fontSize: compact ? 11 : 13,
              fontWeight: FontWeight.w700,
              color: severity.color,
            ),
          ),
        ],
      ),
    );
  }
}
