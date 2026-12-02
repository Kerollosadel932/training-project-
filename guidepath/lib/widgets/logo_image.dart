import 'package:flutter/material.dart';

import '../core/constants/app_assets.dart';

class LogoImage extends StatelessWidget {
  const LogoImage({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(AppAssets.logo, width: size, height: size);
  }
}
