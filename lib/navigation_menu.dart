import 'package:firesafetyapp/common/controllers/navigation_controller.dart';
import 'package:firesafetyapp/home.dart';
import 'package:firesafetyapp/utils/constants/app_color_tokens.dart';
import 'package:firesafetyapp/utils/constants/colors.dart';
import 'package:firesafetyapp/utils/helpers/helper_functions.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';

/// Persistent bottom-nav shell for the 4 main app screens. Each screen
/// (HomePage/AlertsScreen/ControlScreen/SettingsScreen) keeps its own
/// Scaffold+AppBar and all its existing business logic/state untouched --
/// this widget only supplies the always-visible bottom NavigationBar and
/// keeps all 4 screens mounted via IndexedStack, replacing the old
/// push-a-new-page-and-lose-the-tab-bar navigation.
class NavigationMenu extends StatelessWidget {
  const NavigationMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(NavigationController());
    final darkMode = THelperFunctions.isDarkMode(context);

    return Scaffold(
      body: Obx(
        () => IndexedStack(
          index: controller.selectedIndex.value,
          children: const [
            HomePage(),
            AlertsScreen(),
            ControlScreen(),
            SettingsScreen(),
          ],
        ),
      ),
      bottomNavigationBar: Obx(
        () => NavigationBar(
          height: 68,
          elevation: 2,
          selectedIndex: controller.selectedIndex.value,
          onDestinationSelected: (index) =>
              controller.selectedIndex.value = index,
          backgroundColor: darkMode ? TColors.black : Colors.white,
          indicatorColor: TAppColors.navActiveBg(darkMode),
          destinations: [
            NavigationDestination(
              icon: const Icon(Iconsax.home, color: TAppColors.navInactiveFg),
              selectedIcon: Icon(Iconsax.home, color: TAppColors.navActiveFg(darkMode)),
              label: 'Home',
            ),
            NavigationDestination(
              icon: const Icon(Iconsax.notification, color: TAppColors.navInactiveFg),
              selectedIcon: Icon(Iconsax.notification, color: TAppColors.navActiveFg(darkMode)),
              label: 'Alerts',
            ),
            NavigationDestination(
              icon: const Icon(Iconsax.setting_2, color: TAppColors.navInactiveFg),
              selectedIcon: Icon(Iconsax.setting_2, color: TAppColors.navActiveFg(darkMode)),
              label: 'Control',
            ),
            NavigationDestination(
              icon: const Icon(Iconsax.setting, color: TAppColors.navInactiveFg),
              selectedIcon: Icon(Iconsax.setting, color: TAppColors.navActiveFg(darkMode)),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
