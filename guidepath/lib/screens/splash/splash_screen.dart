import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/constants/app_dimens.dart';
import '../../core/routes/app_routes.dart';
import '../../widgets/brand_name.dart';
import '../../widgets/logo_image.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        Navigator.pushReplacementNamed(context, AppRoutes.auth);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          builder: (context, value, child) =>
              Opacity(opacity: value, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LogoImage(size: AppDimens.splashLogoSize),
              const SizedBox(height: 16),
              BrandName(
                style: theme.textTheme.displaySmall,
                guideColor: theme.colorScheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
