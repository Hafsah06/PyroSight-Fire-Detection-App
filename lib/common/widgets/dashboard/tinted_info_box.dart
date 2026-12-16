import 'package:flutter/material.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';

/// The "tinted background + colored border + icon + text" info-box pattern,
/// previously hand-rolled 3x with 3 different hardcoded colors across
/// Control / Notification Settings / Sensor Thresholds.
class TTintedInfoBox extends StatelessWidget {
  const TTintedInfoBox({
    super.key,
    required this.icon,
    required this.color,
    required this.child,
  });

  final IconData icon;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(TSizes.md - 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(TSizes.cardRadiusMd),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: TSizes.iconSm + 2),
          const SizedBox(width: TSizes.sm + 2),
          Expanded(child: child),
        ],
      ),
    );
  }
}
