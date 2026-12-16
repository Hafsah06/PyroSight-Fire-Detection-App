import 'package:flutter/material.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';

/// The rounded card + soft shadow container used throughout the dashboard
/// screens (Home, Alerts, Control, Settings) -- centralizes what used to be
/// ~8 separately hand-rolled `Container`/`BoxDecoration` copies. Background
/// follows the theme's card color so it stays readable in dark mode too.
class TRoundedCard extends StatelessWidget {
  const TRoundedCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(TSizes.md),
    this.margin,
    this.color,
    this.borderRadius = TSizes.cardRadiusMd,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}
