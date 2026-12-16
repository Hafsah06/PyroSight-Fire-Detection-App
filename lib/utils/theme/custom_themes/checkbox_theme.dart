import 'package:firesafetyapp/utils/constants/colors.dart';
import 'package:flutter/material.dart';

//custom class for light and dqrk text themes
class TCheckboxTheme {
  TCheckboxTheme._(); // Private constructor to prevent instantiation

  // customize light text theme
  static CheckboxThemeData lightCheckboxTheme = CheckboxThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    checkColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return Colors.white; // Color of the check icon when selected
      } else {
        return Colors.black; // Color of the check icon when not selected
      }
    }),

    fillColor: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return TColors.secondary; // Color of the checkbox when selected
      } else {
        return Colors.transparent; // Color of the checkbox when not selected
      }
    }),
  );

  // customize dark text theme
  static CheckboxThemeData darkCheckboxTheme = CheckboxThemeData(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    checkColor: const WidgetStatePropertyAll(
      Colors.white,
    ), // Color of the check icon when selected
    fillColor: const WidgetStatePropertyAll(
      TColors.secondary,
    ), // Color of the checkbox when selected
  );
}
