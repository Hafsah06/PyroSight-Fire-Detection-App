import 'package:firesafetyapp/features/authentication/controllers/login/login_controller.dart';
import 'package:firesafetyapp/utils/constants/colors.dart';
import 'package:firesafetyapp/utils/constants/image_strings.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';
import 'package:flutter/material.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_instance/src/extension_instance.dart';

class TSocialButtons extends StatelessWidget {
  const TSocialButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(LoginController());
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: TColors.buttonSecondary),
            borderRadius: BorderRadius.circular(100),
          ),
          child: IconButton(
            onPressed: () {
              debugPrint('Google icon tapped');
              controller.googleSignIn();
            },
            icon: const Image(
              width: TSizes.iconMd,
              height: TSizes.iconMd,
              image: AssetImage(TImages.google),
            ),
          ),
        ),

        // only show Google sign-in icon now
        // const SizedBox(width: TSizes.spaceBtwItems),

        // Removed Facebook button per requirements
        // Container(
        //   decoration: BoxDecoration(
        //     border: Border.all(color: TColors.buttonSecondary),
        //     borderRadius: BorderRadius.circular(100),
        //   ),
        //   child: IconButton(
        //     onPressed: () {},
        //     icon: const Image(
        //       width: TSizes.iconMd,
        //       height: TSizes.iconMd,
        //       image: AssetImage(TImages.facebook),
        //     ),
        //   ),
        // ),
      ],
    ); // ✅ SEMICOLON here
  }
}
