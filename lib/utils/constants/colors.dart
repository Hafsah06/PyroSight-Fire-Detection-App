import 'package:flutter/material.dart';

class TColors {
  TColors._();

  // App themes colors
  static const Color primary = Color.fromARGB(255, 255, 6, 6);
  static const Color secondary = Color(0xFF1A2B4C);
  static const Color accent = Color.fromARGB(221, 214, 212, 212);
  static const Color white = Color.fromARGB(255, 255, 255, 255);

  // Dashboard Specific Colors
  static const Color dashboardAppbarBackground = Color.fromARGB(255, 255, 6, 6);

  // App Gradient colors
  static const Gradient linearGradient = LinearGradient(
    begin: Alignment(0.0, 0.0),
    end: Alignment(0.707, -0.707),
    colors: [Color.fromARGB(255, 255, 6, 6), Color.fromARGB(255, 255, 168, 6)],
  );

  // App Text colors
  static const Color textPrimary = Color.fromARGB(255, 0, 0, 0);
  static const Color textSecondary = Colors.grey;
  static const Color textDarkPrimary = Color.fromARGB(255, 255, 255, 255);
  static const Color textDarkSecondary = Color.fromARGB(255, 209, 213, 219);
  static const Color textWhite = Colors.white;

  static const Color disabledTextLight = Color(0xFFD1D5DB);
  static const Color disabledBackgroundLight = Color(0xFFF3F4F6);

  static const Color disabledTextDark = textSecondary;
  static const Color disabledBackgroundDark = Color(0xFF222A3D);

  // App Background colors
  static const Color light = Color.fromARGB(255, 255, 255, 255);
  static const Color dark = Color.fromARGB(232, 255, 86, 34);
  static const Color primaryBackground = Color.fromARGB(255, 255, 255, 255);

  // App Container colors
  static const Color lightContainer = Color.fromARGB(255, 255, 255, 255);
  // ignore: deprecated_member_use
  static Color darkContainer = TColors.light.withOpacity(0.1);
  static const Color cardBackgroundColor = Color(0xFFF7F5F1);

  // Button Colors
  static const Color buttonPrimary = Colors.deepOrange;
  static const Color buttonSecondary = Color.fromARGB(255, 203, 202, 202);
  static const Color buttonDisabled = Colors.white;

  // border colors
  static const Color borderPrimary = Colors.grey;
  static const Color borderSecondary = Color.fromARGB(255, 203, 202, 202);

  // Social Button Colors
  static const Color googleBackgroundColor = Color(0xFFDFEFFF);
  static const Color googleForegroundColor = Color(0xFF167EE6);
  // facebookBackgroundColor removed as facebook option is no longer available
  // static const Color facebookBackgroundColor = Color(0xFF1877F2);

  // ON-BOARDING COLORS
  static const Color onBoardingPage1Color = Colors.white;
  static const Color onBoardingPage2Color = Color(0xfffddcdf);
  static const Color onBoardingPage3Color = Color(0xffffdcbd);

  // Icon colors
  static const Color iconPrimaryLight = Color(0xFF284C76);
  static const Color iconSecondaryLight = Color(0xFF9CA3AF);
  static const Color iconPrimaryDark = Color(0xFFFFFFFF);
  static const Color iconSecondaryDark = Color(0xFF9CA3AF);

  // Error and validation colors
  static const Color error = Color(0xFFD32F2F);
  static const Color success = Color(0xFF388E3C);
  static const Color warning = Color(0xFFF57C00);
  static const Color info = Color(0xFF1976D2);

  // Neutral Shades
  static const Color black = Color(0xFF232323);
  static const Color teal90 = Color(0xFF004D40);
  static const Color teal80 = Color(0xFF00695C);
  static const Color teal20 = Color(0xFF99F6E4);
  static const Color darkerGrey = Color(0xFF4F4F4F);
  static const Color darkGrey = Color(0xFF939393);
  static const Color grey = Color(0xFFE0E0E0);
  static const Color grey10 = Color(0xFFF3F4F6);
  static const Color softGrey = Color(0xFFF4F4F4);
  static const Color lightGrey = Color(0xFFF9F9F9);
  static const Color red = Color(0xfff43F5E);
}
