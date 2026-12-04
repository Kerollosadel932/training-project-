import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/constants/app_strings.dart';
import '../../core/routes/app_routes.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/camera_capture_view.dart';

class SceneCaptureScreen extends StatelessWidget {
  const SceneCaptureScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CameraCaptureView(
      title: AppStrings.describeScene,
      viewportInstruction: AppStrings.pointForwardInstruction,
      captureInstruction: AppStrings.tapCaptureInstruction,
      captureButtonLabel: AppStrings.capture,
      captureIcon: Icons.camera_alt,
      bottomNavigationBar: const AppNavBar(currentTab: AppNavTab.describeScene),
      onImageCaptured: (Uint8List bytes) {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.sceneDescription,
          arguments: bytes,
        );
      },
    );
  }
}
