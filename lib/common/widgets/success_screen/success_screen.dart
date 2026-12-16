import 'package:firesafetyapp/common/styles/spacing_styles.dart';
import 'package:firesafetyapp/utils/constants/colors.dart';
import 'package:firesafetyapp/utils/constants/sizes.dart';
import 'package:firesafetyapp/utils/constants/text_strings.dart';
import 'package:firesafetyapp/utils/helpers/helper_functions.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

class SuccessScreen extends StatelessWidget {
  const SuccessScreen({
    super.key,
    required this.image,
    required this.title,
    required this.subTitle,
    required this.onPressed,
  });

  final String image, title, subTitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isLottie = image.toLowerCase().endsWith('.json');
    return Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: TSpacingStyle.paddingWithAppBarHeight * 2,
          child: Column(
            children: [
              // image or animation
              isLottie
                  ? Lottie.asset(
                      image,
                      width: THelperFunctions.screenWidth() * 0.6,
                      delegates: LottieDelegates(
                        values: [
                          ValueDelegate.color(
                            const ['**'], // targets all layers
                            value: TColors.secondary,
                          ),
                        ],
                      ),
                    )
                  : Image(
                      image: AssetImage(image),
                      width: THelperFunctions.screenWidth() * 0.6,
                    ),
              // const SizedBox(height: TSizes.spaceBtwSections),

              //Title and subtitle
              Text(
                title,
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: TSizes.spaceBtwItems),

              Text(
                subTitle,
                style: Theme.of(context).textTheme.labelMedium,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: TSizes.spaceBtwItems),

              //  buttons
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: TColors.secondary,
                    side: const BorderSide(color: TColors.secondary),
                  ),
                  onPressed: onPressed,
                  child: const Text(TTexts.tContinue),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
