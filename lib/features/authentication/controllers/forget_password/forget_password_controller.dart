import 'package:firesafetyapp/data/repositories/authentication/authentication_repository.dart';
import 'package:firesafetyapp/features/authentication/screens/password_configuration/reset_password.dart';
import 'package:firesafetyapp/utils/constants/image_strings.dart';
import 'package:firesafetyapp/utils/exceptions/firebase_auth_exceptions.dart';
import 'package:firesafetyapp/utils/helpers/network_manager.dart';
import 'package:firesafetyapp/utils/popups/full_screen_loader.dart';
import 'package:firesafetyapp/utils/popups/loaders.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ForgetPasswordController extends GetxController {
  static ForgetPasswordController get instance => Get.find();

  //variables
  final email = TextEditingController();
  GlobalKey<FormState> forgetPasswordFormKey = GlobalKey<FormState>();

  //send password reset email
  Future<void> sendPasswordResetEmail() async {
    try {
      //start loading
      TFullScreenLoader.openLoadingDialog(
        'Processing your request...',
        TImages.docerAnimation,
      );

      // check internet connectivity
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        TFullScreenLoader.stopLoading();
        return;
      }

      //form validation
      if (!forgetPasswordFormKey.currentState!.validate()) {
        TFullScreenLoader.stopLoading();
        return;
      }

      await AuthenticationRepository.instance.sendPasswordResetEmail(
        email.text.trim(),
      );

      //remove loader
      TFullScreenLoader.stopLoading();

      // show success screen
      TLoaders.successSnackBar(
        title: 'Email Sent',
        message: 'Email Link Sent to Rest your Password'.tr,
      );

      //Redirect
      Get.to(() => ResetPasswordScreen(email: email.text.trim()));
    } catch (e) {
      TFullScreenLoader.stopLoading();
      if (e is TFirebaseAuthException) {
        TLoaders.errorSnackBar(title: 'Oh Snap', message: e.message);
      } else {
        TLoaders.errorSnackBar(title: 'Oh Snap', message: e.toString());
      }
    }
  }

  Future<void> resendPasswordResetEmail(String email) async {
    try {
      //start loading
      TFullScreenLoader.openLoadingDialog(
        'Processing your request...',
        TImages.docerAnimation,
      );

      // check internet connectivity
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        TFullScreenLoader.stopLoading();
        return;
      }

      //send password reset email
      await AuthenticationRepository.instance.sendPasswordResetEmail(email);

      //remove loader
      TFullScreenLoader.stopLoading();

      // show success screen
      TLoaders.successSnackBar(
        title: 'Email Sent',
        message: 'Email Link Sent to Rest your Password'.tr,
      );
    } catch (e) {
      //remove loader
      TFullScreenLoader.stopLoading();
      TLoaders.errorSnackBar(title: 'Oh Snap', message: e.toString());
    }
  }
}
