import 'package:flutter/material.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';

/// Consistent title (+ optional subtitle) row shown above a card/list
/// section on the dashboard screens.
class TSectionHeader extends StatelessWidget {
  const TSectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: TSizes.fontSizeSm + 1,
            fontWeight: FontWeight.bold,
          ),
        ),
        trailing ?? const SizedBox.shrink(),
      ],
    );
  }
}
