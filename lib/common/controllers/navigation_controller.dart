import 'package:get/get.dart';

/// Tracks which of the 4 main tabs (Home/Alerts/Control/Settings) is
/// currently shown in the persistent bottom-nav shell (`NavigationMenu`).
/// Lives in its own file so both `navigation_menu.dart` and `home.dart`
/// can reference it without a circular import between the two.
class NavigationController extends GetxController {
  final selectedIndex = 0.obs;
}
