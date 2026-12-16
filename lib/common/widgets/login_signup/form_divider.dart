import 'package:firesafetyapp/utils/constants/colors.dart';
import 'package:firesafetyapp/utils/helpers/helper_functions.dart';
import 'package:flutter/material.dart';
import 'package:get/get_utils/src/extensions/string_extensions.dart';

class TFormDivider extends StatelessWidget {
  const TFormDivider({super.key, required this.dividerText});

  final String dividerText;

  @override
  Widget build(BuildContext context) {
    final dark = THelperFunctions.isDarkMode(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Divider(
            color: dark ? Colors.grey.shade700 : TColors.buttonSecondary,
            thickness: 0.5,
            indent: 60,
            endIndent: 5,
          ),
        ),

        Text(
          dividerText.capitalize!,
          style: Theme.of(context).textTheme.labelMedium,
        ),

        Flexible(
          child: Divider(
            color: dark ? Colors.grey.shade700 : TColors.buttonSecondary,
            thickness: 0.5,
            indent: 5,
            endIndent: 60,
          ),
        ),
      ],
    ); // ✅ semicolon here
  }
}
