import 'package:firesafetyapp/features/authentication/controllers/onboarding/onboarding_controller.dart';
import 'package:firesafetyapp/features/authentication/screens/onboarding/widgets/onboarding_dot_navigation.dart';
import 'package:firesafetyapp/features/authentication/screens/onboarding/widgets/onboarding_next_button.dart';
import 'package:firesafetyapp/features/authentication/screens/onboarding/widgets/onboarding_page.dart';
import 'package:firesafetyapp/features/authentication/screens/onboarding/widgets/onboarding_skip.dart';
import 'package:firesafetyapp/utils/constants/image_strings.dart';
import 'package:firesafetyapp/utils/constants/text_strings.dart';
import 'package:flutter/material.dart';
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_instance/src/extension_instance.dart';

class OnBoardgingScreen extends StatelessWidget {
  const OnBoardgingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(OnBoardingController());

    return Scaffold(
      body: Stack(
        children: [
          // horizontal scrollable pages
          PageView(
            controller: controller.pageController,
            onPageChanged: controller.updatePageIndicator,
            children: const [
              OnBoardingPage(
                image: TImages.onBoardingImage1,
                title: TTexts.onBoardingTitle1,
                subTitle: TTexts.onBoardingSubTitle1,
              ),
              OnBoardingPage(
                image: TImages.onBoardingImage2,
                title: TTexts.onBoardingTitle2,
                subTitle: TTexts.onBoardingSubTitle2,
              ),
              OnBoardingPage(
                image: TImages.onBoardingImage3,
                title: TTexts.onBoardingTitle3,
                subTitle: TTexts.onBoardingSubTitle3,
              ),
            ],
          ),

          // skip button
          const OnBoardingSkip(),

          // Dot Navigation smoothpageindicator
          const OnBoardingDotNavigation(),

          //circular button
          const OnBoardingNextButton(),
        ],
      ),
    );
  }
}
