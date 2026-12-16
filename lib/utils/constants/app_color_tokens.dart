import 'package:flutter/material.dart';

/// Theme-aware color tokens for the dashboard UI (Home/Alerts/Control/
/// Settings + the persistent bottom nav). Neutral surfaces and text adapt
/// between light/dark; alert colors (warning/critical) intentionally stay
/// saturated and warm in both themes rather than auto-inverting, and must
/// only be applied to elements that are actually in an alert state -- never
/// as a static/default color on something that's currently normal.
class TAppColors {
  TAppColors._();

  // ── Header / AppBar ──────────────────────────────────────────────
  static Color headerBg(bool dark) =>
      dark ? const Color(0xFF0F1A2E) : const Color(0xFF1A2B4C);
  static const Color headerFg = Colors.white;

  // ── Surfaces ──────────────────────────────────────────────────────
  static Color appBg(bool dark) =>
      dark ? const Color(0xFF121212) : const Color(0xFFF7F6F4);
  static Color cardBg(bool dark) =>
      dark ? const Color(0xFF1E232B) : Colors.white;
  static Color bodyText(bool dark) =>
      dark ? const Color(0xFFE6E6E6) : const Color(0xFF3A3A3A);

  // ── Neutral icon circle (default / non-alert stat tiles) ──────────
  static Color neutralIconBg(bool dark) =>
      dark ? const Color(0xFF2A3040) : const Color(0xFFE8EAF0);
  static Color neutralIconFg(bool dark) =>
      dark ? const Color(0xFF8FA0C7) : const Color(0xFF5C6B8A);

  // ── Inactive alert icon (fire/spark count == 0) ────────────────────
  static Color inactiveAlertIconBg(bool dark) =>
      dark ? const Color(0xFF3A2E1A) : const Color(0xFFFDEBD3);
  static Color inactiveAlertIconFg(bool dark) =>
      dark ? const Color(0xFFF0A94E) : const Color(0xFFC97A2B);

  // ── Risk banners ────────────────────────────────────────────────────
  static Color lowRiskBg(bool dark) =>
      dark ? const Color(0xFF2E7D32) : const Color(0xFF4CAF50);
  static const Color lowRiskFg = Colors.white;

  static const Color warningBg = Color(0xFFF57C00); // same in both themes
  static Color warningFg(bool dark) =>
      dark ? const Color(0xFF1A1A1A) : Colors.white;

  static Color criticalBg(bool dark) =>
      dark ? const Color(0xFFE53935) : const Color(0xFFD32F2F);
  static const Color criticalFg = Colors.white;

  // ── Emergency Call quick action ─────────────────────────────────────
  static const Color emergencyIconBg = Color(0xFFFADBD8);
  static const Color emergencyIconFg = Color(0xFFD32F2F);

  // ── Bottom nav ───────────────────────────────────────────────────────
  static Color navActiveBg(bool dark) =>
      dark ? const Color(0xFF3A1F1F) : const Color(0xFFFADBD8);
  static Color navActiveFg(bool dark) =>
      dark ? const Color(0xFFEF5350) : const Color(0xFFD32F2F);
  static const Color navInactiveFg = Color(0xFF8A8A8A);
}
