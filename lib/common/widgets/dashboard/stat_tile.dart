import 'package:flutter/material.dart';
import 'package:firesafetyapp/common/widgets/dashboard/rounded_card.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';

/// Vertical icon + label + value tile, used in the Home quick-stats row.
/// Generalizes the old private `_statCard` helper.
class TStatTile extends StatelessWidget {
  const TStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.iconBgColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  // Optional explicit icon-circle background; falls back to a tint of
  // [color] when not given (used by tiles that need distinct neutral vs.
  // alert-state bg/fg pairs, e.g. Home's Fire/Smoke/Spark stat tiles).
  final Color? iconBgColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: TRoundedCard(
        padding: const EdgeInsets.symmetric(vertical: TSizes.sm + 6, horizontal: TSizes.xs),
        child: Column(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: iconBgColor ?? color.withValues(alpha: 0.12),
              child: Icon(icon, color: color, size: TSizes.iconSm + 2),
            ),
            const SizedBox(height: TSizes.xs + 2),
            Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 10),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal icon + label: value row, used inside info cards.
/// Generalizes the old private `_infoRow` helper.
class TInfoRow extends StatelessWidget {
  const TInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: TSizes.iconSm, color: Colors.grey.shade500),
        const SizedBox(width: TSizes.sm),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
