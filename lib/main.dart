import 'package:firesafetyapp/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'data/repositories/authentication/authentication_repository.dart';
import 'firebase_options.dart';
import 'package:google_sign_in/google_sign_in.dart';

Future<void> main() async {
  // adding widget binidings
  final WidgetsBinding widgetsBinding =
      WidgetsFlutterBinding.ensureInitialized();

  // getx local storage
  await GetStorage.init();

  // await splash screen
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  ).then((FirebaseApp value) => Get.put(AuthenticationRepository()));

  // For web builds we must provide the OAuth client ID (or use a meta tag).
  if (kIsWeb) {
    // Replace the placeholder with your Web OAuth client ID
    await GoogleSignIn.instance.initialize(
      clientId:
          '705402496054-kci8tv8njlr4r13hro9a243ng132taam.apps.googleusercontent.com',
    );
  } else {
    await GoogleSignIn.instance.initialize();
  }

  // reload all the material design / themes / bindings
  runApp(const App());
}
