import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../widgets/camera_capture_view.dart';

class TextCaptureScreen extends StatelessWidget {
  const TextCaptureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CameraCaptureView(
      title: AppStrings.readText,
      viewportInstruction: AppStrings.holdSteadyAboveText,
      captureInstruction: AppStrings.tapCaptureTextInstruction,
      captureButtonLabel: AppStrings.captureText,
      captureIcon: Icons.description,
      showDashedFrame: true,
      onImageCaptured: (Uint8List bytes) {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.textResult,
          arguments: bytes,
        );
      },
    );
  }
}
