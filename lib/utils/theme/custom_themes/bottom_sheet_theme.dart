import 'package:flutter/material.dart';

class TBottomSheetTheme {
  TBottomSheetTheme._(); // Private constructor to prevent instantiation

  static BottomSheetThemeData lightBottomSheetTheme = BottomSheetThemeData(
    showDragHandle: true,
    backgroundColor: Colors.white,
    modalBackgroundColor: Colors.white,
    constraints: const BoxConstraints(minWidth: double.infinity),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  );

  static const darkBottomSheetTheme = BottomSheetThemeData(
    backgroundColor: Colors.black,
    surfaceTintColor: Colors.black,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
  );
}
