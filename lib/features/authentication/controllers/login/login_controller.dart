import 'package:firesafetyapp/data/repositories/authentication/authentication_repository.dart';
import 'package:firesafetyapp/features/personalization/controllers/user_controller.dart';
import 'package:firesafetyapp/utils/constants/image_strings.dart';
import 'package:firesafetyapp/utils/exceptions/firebase_auth_exceptions.dart';
import 'package:firesafetyapp/utils/helpers/network_manager.dart';
import 'package:firesafetyapp/utils/popups/full_screen_loader.dart';
import 'package:firesafetyapp/utils/popups/loaders.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class LoginController extends GetxController {
  // variables
  final rememberMe = false.obs;
  final hidePassword = true.obs;
  final localStorage = GetStorage();
  final email = TextEditingController();
  final password = TextEditingController();
  GlobalKey<FormState> loginFormKey = GlobalKey<FormState>();
  final userController = Get.put(UserController());

  @override
  void onInit() {
    // storage may return null the first time; default to empty string to avoid type errors
    email.text = localStorage.read('REMEMBER_ME_EMAIL') ?? '';
    password.text = localStorage.read('REMEMBER_ME_PASSWORD') ?? '';
    super.onInit();
  }

  /*---------------------- LOGIN LOCKOUT (brute-force protection) ----------------------*/
  // 3 wrong passwords in a row for the same email locks that email out for
  // 15 minutes, tracked locally on this device. A successful login clears
  // the counter. Codes that mean "wrong email/password combo" are counted;
  // other failures (network, disabled account, etc.) are not.
  static const int _maxFailedAttempts = 3;
  static const Duration _lockoutDuration = Duration(minutes: 15);
  static const _wrongCredentialCodes = {
    'wrong-password',
    'invalid-credential',
    'user-not-found',
    'INVALID_LOGIN_CREDENTIALS',
  };

  String _attemptsKey(String email) => 'LOGIN_ATTEMPTS_$email';
  String _lockoutKey(String email) => 'LOGIN_LOCKOUT_UNTIL_$email';

  /// Time left on the lockout, or null if not currently locked out (also
  /// clears an expired lockout so attempts start fresh afterwards).
  Duration? _getRemainingLockout(String email) {
    final lockoutMillis = localStorage.read(_lockoutKey(email)) as int?;
    if (lockoutMillis == null) return null;

    final remaining = DateTime.fromMillisecondsSinceEpoch(
      lockoutMillis,
    ).difference(DateTime.now());
    if (remaining.isNegative) {
      localStorage.remove(_lockoutKey(email));
      localStorage.remove(_attemptsKey(email));
      return null;
    }
    return remaining;
  }

  void _recordFailedAttempt(String email) {
    final attempts = (localStorage.read(_attemptsKey(email)) as int? ?? 0) + 1;
    localStorage.write(_attemptsKey(email), attempts);
    if (attempts >= _maxFailedAttempts) {
      final lockoutUntil = DateTime.now().add(_lockoutDuration);
      localStorage.write(
        _lockoutKey(email),
        lockoutUntil.millisecondsSinceEpoch,
      );
    }
  }

  void _resetFailedAttempts(String email) {
    localStorage.remove(_attemptsKey(email));
    localStorage.remove(_lockoutKey(email));
  }

  String _lockoutMessage(Duration remaining) {
    final minutesLeft = (remaining.inSeconds / 60).ceil();
    return 'You have entered the wrong password too many times. Please try again in $minutesLeft minute${minutesLeft == 1 ? '' : 's'}.';
  }

  // email and password login
  Future<void> emailAndPasswordLogin() async {
    final normalizedEmail = email.text.trim().toLowerCase();
    try {
      // Start Loading
      TFullScreenLoader.openLoadingDialog(
        'Logging you in...',
        TImages.docerAnimation,
      );

      // Check Internet Connectivity
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        TFullScreenLoader.stopLoading();
        TLoaders.customToast(message: 'No Internet Connection');
        return;
      }

      // Form Validation
      if (!loginFormKey.currentState!.validate()) {
        TFullScreenLoader.stopLoading();
        return;
      }

      // Blocked if this email has failed too many times recently
      final remainingLockout = _getRemainingLockout(normalizedEmail);
      if (remainingLockout != null) {
        TFullScreenLoader.stopLoading();
        TLoaders.warningSnackBar(
          title: 'Too Many Attempts',
          message: _lockoutMessage(remainingLockout),
        );
        return;
      }

      // save data if remember me is selected
      if (rememberMe.value) {
        localStorage.write('REMEMBER_ME_EMAIL', email.text.trim());
        localStorage.write('REMEMBER_ME_PASSWORD', password.text.trim());
      }

      // Login user using EMail & Password Authentication
      // ignore: unused_local_variable
      final userCredentials = await AuthenticationRepository.instance
          .loginWithEmailAndPassword(email.text.trim(), password.text.trim());

      // Successful login -- clear any failed-attempt history for this email
      _resetFailedAttempts(normalizedEmail);

      // Remove Loader
      TFullScreenLoader.stopLoading();

      // Redirect
      await AuthenticationRepository.instance.screenRedirect();
    } catch (e) {
      TFullScreenLoader.stopLoading();

      if (e is TFirebaseAuthException &&
          _wrongCredentialCodes.contains(e.code)) {
        _recordFailedAttempt(normalizedEmail);
        final remainingLockout = _getRemainingLockout(normalizedEmail);
        if (remainingLockout != null) {
          TLoaders.warningSnackBar(
            title: 'Too Many Attempts',
            message: _lockoutMessage(remainingLockout),
          );
          return;
        }
        final attemptsLeft =
            _maxFailedAttempts -
            (localStorage.read(_attemptsKey(normalizedEmail)) as int? ?? 0);
        TLoaders.warningSnackBar(
          title: 'Oh Snap',
          message:
              '${e.message} ($attemptsLeft attempt${attemptsLeft == 1 ? '' : 's'} remaining)',
        );
        return;
      }

      if (e is TFirebaseAuthException) {
        TLoaders.errorSnackBar(title: 'Oh Snap', message: e.message);
      } else {
        TLoaders.errorSnackBar(title: 'Oh Snap', message: e.toString());
      }
    }
  }

  // Google Sign-In
  Future<void> googleSignIn() async {
    debugPrint('googleSignIn() called');
    try {
      // Start Loading
      TFullScreenLoader.openLoadingDialog(
        'Logging you in...',
        TImages.docerAnimation,
      );

      // Check Internet Connectivity
      final isConnected = await NetworkManager.instance.isConnected();
      if (!isConnected) {
        TFullScreenLoader.stopLoading();
        return;
      }

      // google authentication
      final userCredentials = await AuthenticationRepository.instance
          .signInWithGoogle();

      if (userCredentials == null) {
        // user cancelled or sign-in failed, just close loader and return
        debugPrint('Google sign-in returned null (cancelled or error)');
        TFullScreenLoader.stopLoading();
        TLoaders.customToast(message: 'Google sign-in cancelled or failed');
        return;
      }

      // save user record
      await userController.saveUserRecord(userCredentials);

      // Remove Loader
      TFullScreenLoader.stopLoading();

      // Redirect
      await AuthenticationRepository.instance.screenRedirect();
    } catch (e) {
      TFullScreenLoader.stopLoading();
      TLoaders.errorSnackBar(title: 'Oh Snap', message: e.toString());
    }
  }
}
