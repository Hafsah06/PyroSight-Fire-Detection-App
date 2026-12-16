import 'package:firesafetyapp/bindings/general_bindings.dart';
import 'package:firesafetyapp/utils/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'utils/constants/colors.dart';

// Key + helpers for the user-facing Appearance setting (Settings >
// Appearance). Defaults to following the system theme when unset.
const String kThemeModeStorageKey = 'themeMode';

ThemeMode readStoredThemeMode() {
  final stored = GetStorage().read<String>(kThemeModeStorageKey);
  switch (stored) {
    case 'light':
      return ThemeMode.light;
    case 'dark':
      return ThemeMode.dark;
    default:
      return ThemeMode.system;
  }
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      themeMode: readStoredThemeMode(),
      theme: TAppTheme.lightTheme,
      darkTheme: TAppTheme.darkTheme,
      initialBinding: GeneralBindings(),
      //show loader or circular progress indicator meanwhile Authentication Repository is deciding to show the relevant screen
      home: const Scaffold(
        backgroundColor: TColors.primary,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      ),
    );
  }
}
