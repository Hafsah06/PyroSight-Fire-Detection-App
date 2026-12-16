import 'package:firesafetyapp/common/styles/spacing_styles.dart';
import 'package:firesafetyapp/common/widgets/login_signup/form_divider.dart';
import 'package:firesafetyapp/common/widgets/login_signup/social_buttons.dart';
import 'package:firesafetyapp/features/authentication/screens/login/widgets/login_form.dart';
import 'package:firesafetyapp/features/authentication/screens/login/widgets/login_header.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';
import 'package:firesafetyapp/utils/constants/text_strings.dart';
import 'package:flutter/material.dart';
import 'package:get/get_utils/src/extensions/string_extensions.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: TSpacingStyle.paddingWithAppBarHeight,
          child: Column(
            children: [
              // logo, title and sub-title
              const TLoginHeader(),

              // Form
              const TLoginForm(),

              // dividers
              TFormDivider(dividerText: TTexts.orSignInWith.capitalize!),

              const SizedBox(height: TSizes.spaceBtwSections),

              //footer
              const TSocialButtons(),
            ],
          ),
        ),
      ),
    );
  }
}
