import 'package:flutter/material.dart';
import 'package:firesafetyapp/utils/constants/app_color_tokens.dart';
import 'package:firesafetyapp/utils/constants/colors.dart';
import 'custom_themes/text_theme.dart';
import 'custom_themes/elevated_button_theme.dart';
import 'custom_themes/text_field_theme.dart';
import 'custom_themes/appbar_theme.dart';
import 'custom_themes/checkbox_theme.dart';
import 'custom_themes/bottom_sheet_theme.dart';
import 'custom_themes/chip_theme.dart';
import 'custom_themes/outlined_button_theme.dart';

class TAppTheme {
  TAppTheme._(); // Private constructor to prevent instantiation

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    brightness: Brightness.light,
    // primaryColor kept in sync with colorScheme.primary -- lots of
    // existing screens read Theme.of(context).primaryColor directly.
    primaryColor: TColors.primary,
    scaffoldBackgroundColor: TAppColors.appBg(false),
    cardColor: TAppColors.cardBg(false),
    colorScheme: ColorScheme.fromSeed(
      seedColor: TColors.primary,
      brightness: Brightness.light,
      primary: TColors.primary,
      secondary: TColors.secondary,
      error: TColors.error,
      surface: TColors.white,
    ),
    textTheme: TTextTheme.lightTextTheme,
    elevatedButtonTheme: TElevatedButtonTheme.lightElevatedButtonTheme,
    chipTheme: TChipTheme.lightChipTheme,
    appBarTheme: TAppBarTheme.lightAppBarTheme,
    checkboxTheme: TCheckboxTheme.lightCheckboxTheme,
    bottomSheetTheme: TBottomSheetTheme.lightBottomSheetTheme,
    outlinedButtonTheme: TOutlinedButtonTheme.lightOutlinedButtonTheme,
    inputDecorationTheme: TTextFormFieldTheme.lightTextFieldTheme,
  );
  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    brightness: Brightness.dark,
    primaryColor: TColors.primary,
    scaffoldBackgroundColor: TAppColors.appBg(true),
    cardColor: TAppColors.cardBg(true),
    colorScheme: ColorScheme.fromSeed(
      seedColor: TColors.primary,
      brightness: Brightness.dark,
      primary: TColors.primary,
      secondary: TColors.secondary,
      error: TColors.error,
    ),
    textTheme: TTextTheme.darkTextTheme,
    elevatedButtonTheme: TElevatedButtonTheme.darkElevatedButtonTheme,
    chipTheme: TChipTheme.darkChipTheme,
    appBarTheme: TAppBarTheme.darkAppBarTheme,
    checkboxTheme: TCheckboxTheme.darkCheckboxTheme,
    bottomSheetTheme: TBottomSheetTheme.darkBottomSheetTheme,
    outlinedButtonTheme: TOutlinedButtonTheme.darkOutlinedButtonTheme,
    inputDecorationTheme: TTextFormFieldTheme.darkTextFieldTheme,
  );
}
