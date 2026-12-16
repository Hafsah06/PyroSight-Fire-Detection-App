import 'package:firesafetyapp/data/repositories/authentication/authentication_repository.dart';
import 'package:firesafetyapp/data/repositories/user/user_repository.dart';
import 'package:firesafetyapp/features/authentication/screens/signup/verify_email.dart';
import 'package:firesafetyapp/features/personalization/user_model.dart';
import 'package:firesafetyapp/utils/helpers/network_manager.dart';
import 'package:firesafetyapp/utils/constants/image_strings.dart';
import 'package:firesafetyapp/utils/exceptions/firebase_auth_exceptions.dart';
import 'package:firesafetyapp/utils/popups/full_screen_loader.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../utils/popups/loaders.dart';

class SignupController extends GetxController {
  static SignupController get instance => Get.find();

  //variables
  final hidePassword = true.obs; // Observable for password hiding/showing
  final privacyPolicy = true.obs; // Observable for privacy policy agreement
  final email = TextEditingController(); // Controller for email input
  final lastname = TextEditingController(); // Controller for last name input
  final firstname = TextEditingController(); // Controller for first name input
  final username = TextEditingController(); // Controller for username input
  final password = TextEditingController(); // Controller for password input
  final phoneNumber =
      TextEditingController(); // Controller for phone number input
  final confirmPassword =
      TextEditingController(); // Controller for confirm password input
  GlobalKey<FormState> signupFormKey =
      GlobalKey<FormState>(); // Form key for form validation

  // signup

  void signup() async {
    try {
      // start loading dialog
      TFullScreenLoader.openLoadingDialog(
        'We are processing your information...',
        TImages.decorAnimation,
      );

      // check internet connection
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        TFullScreenLoader.stopLoading();
        TLoaders.errorSnackBar(
          title: 'No Internet',
          message: 'Please check your connection and try again.',
        );
        return;
      }

      // form validation
      if (!signupFormKey.currentState!.validate()) {
        TFullScreenLoader.stopLoading();
        return;
      }

      // Privacy policy check
      if (!privacyPolicy.value) {
        TFullScreenLoader.stopLoading();
        TLoaders.warningSnackBar(
          title: 'Accept Privacy Policy',
          message:
              'In order to create an account, you must accept our privacy policy and terms of use.',
        );
        return;
      }

      // Register user in the Firebase Authentication & save user data in the firebase
      final userCredential = await AuthenticationRepository.instance
          .registerWithEmailAndPassword(
            email.text.trim(),
            password.text.trim(),
          );

      // Save authenticated user data in the firebase firestore
      final newUser = UserModel(
        id: userCredential.user!.uid,
        firstName: firstname.text.trim(),
        lastName: lastname.text.trim(),
        username: username.text.trim(),
        email: email.text.trim(),
        phoneNumber: phoneNumber.text.trim(),
        profilePicture: "",
      );

      final userRepository = Get.put(UserRepository());
      await userRepository.saveUserRecord(newUser);

      // close loader before showing success or navigating
      TFullScreenLoader.stopLoading();

      // show success message
      TLoaders.successSnackBar(
        title: 'Congratulations!',
        message:
            'Your account has been created! Verify your Email to continue.',
      );

      // move to verify email screen (pass the registered email)
      Get.to(() => VerifyEmailScreen(email: email.text.trim()));
    } catch (e) {
      // remove loader
      TFullScreenLoader.stopLoading();
      final message = e is TFirebaseAuthException ? e.message : e.toString();
      TLoaders.errorSnackBar(title: "Oh Snap!", message: message);
    }
  }
}
