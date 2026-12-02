import 'package:flutter/material.dart';

import '../core/constants/app_strings.dart';

class BrandName extends StatelessWidget {
  const BrandName({
    super.key,
    required this.style,
    required this.guideColor,
    this.prefix = '',
  });

  final TextStyle? style;
  final Color guideColor;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$prefix${AppStrings.guide}',
            style: TextStyle(color: guideColor),
          ),
          TextSpan(
            text: AppStrings.path,
            style: TextStyle(color: Theme.of(context).colorScheme.secondary),
          ),
        ],
      ),
      style: style,
      textAlign: TextAlign.center,
    );
  }
}
