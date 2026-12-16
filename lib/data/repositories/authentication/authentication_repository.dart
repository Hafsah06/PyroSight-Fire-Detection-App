import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firesafetyapp/features/authentication/screens/login/login.dart';
import 'package:firesafetyapp/features/authentication/screens/onboarding/onboarding.dart';
import 'package:firesafetyapp/features/authentication/screens/signup/verify_email.dart';
import 'package:firesafetyapp/navigation_menu.dart';
import 'package:firesafetyapp/utils/constants/backend_constants.dart';
import 'package:firesafetyapp/utils/exceptions/firebase_auth_exceptions.dart';
import 'package:firesafetyapp/utils/exceptions/firebase_exceptions.dart';
import 'package:firesafetyapp/utils/exceptions/format_exceptions.dart';
import 'package:firesafetyapp/utils/exceptions/platform_exceptions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

class AuthenticationRepository extends GetxController {
  static AuthenticationRepository get instance => Get.find();

  // variables
  final deviceStorage = GetStorage();
  final _auth = FirebaseAuth.instance;

  String? get getUserID => _auth.currentUser?.uid;

  /// email of current signed-in user
  String? get currentUserEmail => _auth.currentUser?.email;

  //called from main..dart on app launch
  @override
  void onReady() {
    // removed the native splash screen
    FlutterNativeSplash.remove();
    //re direct to the appropriate  screen
    // return the future so callers can await if desired
    screenRedirect();
  }

  //funvtion to show relevant screen
  Future<void> screenRedirect() async {
    final user = _auth.currentUser;

    if (user != null) {
      // Tell the fire-detection backend which account is now watching, so
      // it tags newly-generated alerts with this UID in Firestore. Fired
      // in the background (not awaited) so an offline/unreachable backend
      // never delays navigation.
      registerViewerWithBackend();

      //if the suer is logged in
      if (user.emailVerified) {
        //navigate to main navigation menu (persistent bottom-nav shell)
        Get.offAll(() => const NavigationMenu());
      } else {
        // ifthe user's email is not verified, navogat eto the verifiemailscreen
        Get.offAll(() => VerifyEmailScreen(email: _auth.currentUser?.email));
      }
    } else {
      deviceStorage.writeIfNull('IsFirstTime', true);

      // checks it it is first time launching the app
      deviceStorage.read('IsFirstTime') != true
          ? Get.offAll(
              () => const LoginScreen(),
            ) // redirect to login screen if not first time
          : Get.offAll(() => const OnBoardgingScreen());
    }
  }

  /// Notifies fusion_system.py of the currently logged-in account's UID so
  /// it can tag newly-generated fire alerts with it in Firestore. Silently
  /// does nothing if the backend is offline/unreachable -- this is a
  /// best-effort side channel, never something that should block login.
  ///
  /// Public (not just called at login) because the backend's memory of
  /// "who's watching" is lost every time it restarts -- HomePage re-calls
  /// this whenever it detects the backend coming back online, so alerts
  /// keep getting tagged correctly without requiring a fresh login.
  Future<void> registerViewerWithBackend() async {
    final uid = getUserID;
    if (uid == null) return;
    try {
      await http
          .post(
            Uri.parse('$kBackendBaseUrl/register-viewer'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'uid': uid}),
          )
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Backend unreachable -- fine, alerts just won't be tagged until
      // it comes back and the app registers again on next login/launch.
    }
  }

  /*---------------------- EMAIL AND PASSWORD SIGN-IN ----------------------*/

  // [EmailAuthentication] LOG-In
  Future<UserCredential> loginWithEmailAndPassword(
    String email,
    String password,
  ) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw TFirebaseAuthException(e.code);
    } on FirebaseException catch (e) {
      throw TFirebaseException(e.code).message;
    } on FormatException catch (_) {
      throw const TFormatException();
    } on PlatformException catch (e) {
      throw TPlatformException(e.code).message;
    } catch (e) {
      throw 'Something went wrong. Please try again';
    }
  }

  // [EmailAuthentication] register
  Future<UserCredential> registerWithEmailAndPassword(
    String email,
    String password,
  ) async {
    try {
      return await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw TFirebaseAuthException(e.code);
    } on FirebaseException catch (e) {
      throw TFirebaseException(e.code).message;
    } on FormatException catch (_) {
      throw const TFormatException();
    } on PlatformException catch (e) {
      throw TPlatformException(e.code).message;
    } catch (e) {
      throw 'Something went wrong. Please try again';
    }
  }

  // [EmailVerification] Mail verification
  Future<void> sendEmailVerification() async {
    try {
      await _auth.currentUser?.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw TFirebaseAuthException(e.code);
    } on FirebaseException catch (e) {
      throw TFirebaseException(e.code).message;
    } on FormatException catch (_) {
      throw const TFormatException();
    } on PlatformException catch (e) {
      throw TPlatformException(e.code).message;
    } catch (e) {
      throw 'Something went wrong. Please try again';
    }
  }

  // [ReAuthenticate] ReAuthehnticate user

  // [EmailAuthentication] forget password
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw TFirebaseAuthException(e.code);
    } on FirebaseException catch (e) {
      throw TFirebaseException(e.code).message;
    } on FormatException catch (_) {
      throw const TFormatException();
    } on PlatformException catch (e) {
      throw TPlatformException(e.code).message;
    } catch (e) {
      throw 'Something went wrong. Please try again';
    }
  }

  /*---------------------- Federated identy and social signin ----------------------*/

  // [GoogleAuthentication] Google
  Future<UserCredential?> signInWithGoogle() async {
    try {
      debugPrint('AuthenticationRepository.signInWithGoogle() invoked');

      // Ensure the GoogleSignIn singleton is initialized.  This is required
      // by the 7.x API before calling authenticate/sign-out/etc.
      await GoogleSignIn.instance.initialize();

      // the account chooser and return a user or null if cancelled.
      final GoogleSignInAccount? googleUser = await GoogleSignIn.instance
          .authenticate();
      debugPrint('googleUser obtained: $googleUser');

      if (googleUser == null) return null;

      // The authentication tokens object is synchronous and only contains an
      // ID token in this release; there is no access token getter.
      final GoogleSignInAuthentication googleAuth = googleUser.authentication;
      debugPrint('googleAuth id token: ${googleAuth.idToken}');

      final OAuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      final result = await FirebaseAuth.instance.signInWithCredential(
        credential,
      );
      debugPrint('Firebase signInWithCredential result: $result');
      return result;
    } on FirebaseAuthException catch (e) {
      throw TFirebaseAuthException(e.code);
    } on FirebaseException catch (e) {
      throw TFirebaseException(e.code).message;
    } on FormatException catch (_) {
      throw const TFormatException();
    } on PlatformException catch (e) {
      throw TPlatformException(e.code).message;
    } catch (e) {
      debugPrint('Google sign-in failed: $e');
      return null;
    }
  }

  /*---------------------- ./end federated identy and social signin ----------------------*/

  // [LogoutUser] valid for any authentication
  Future<void> logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      Get.offAll(const LoginScreen());
    } on FirebaseAuthException catch (e) {
      throw TFirebaseAuthException(e.code);
    } on FirebaseException catch (e) {
      throw TFirebaseException(e.code).message;
    } on FormatException catch (_) {
      throw const TFormatException();
    } on PlatformException catch (e) {
      throw TPlatformException(e.code).message;
    } catch (e) {
      throw 'Something went wrong. Please try again';
    }
  }

  // [DeleteUser] remove user auth and firebase account
}
