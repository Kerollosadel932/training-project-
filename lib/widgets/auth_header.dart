import 'package:flutter/material.dart';

import '../core/constants/app_dimens.dart';
import '../core/theme/app_colors.dart';
import 'logo_image.dart';

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title});

  final Widget title;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.blue,
      padding: const EdgeInsets.all(AppDimens.padding),
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const LogoImage(size: AppDimens.headerLogoSize),
            const SizedBox(height: 12),
            title,
          ],
        ),
      ),
    );
  }
}
