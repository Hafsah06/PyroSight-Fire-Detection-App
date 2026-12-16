import 'package:firesafetyapp/common/widgets/loaders/animation_loader.dart';
import 'package:firesafetyapp/utils/helpers/helper_functions.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../constants/colors.dart';

// a utility class for managing a full-screen loading dialogue
class TFullScreenLoader {
  //open a full-screen loading dialog with a givem text and animation
  //this method doesn't return anything

  // parameters
  //  -text: the text to be displayed in the loading dialog

  //  -animation: the animation to be shown

  static void openLoadingDialog(String text, String animation) {
    showDialog(
      context: Get.overlayContext!,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Container(
          color: THelperFunctions.isDarkMode(Get.context!)
              ? const Color(0xFF121212)
              : TColors.white,
          width: double.infinity,
          height: double.infinity,
          child: Column(
            children: [
              const SizedBox(height: 250),
              TAnimationLoaderWidget(text: text, animation: animation),
            ],
          ),
        ),
      ),
    );
  }

  // stop the currently open loading dialog
  // this method doesnt return aything
  static stopLoading() {
    Navigator.of(Get.overlayContext!).pop(); // close the dialog using navigator
  }
}
