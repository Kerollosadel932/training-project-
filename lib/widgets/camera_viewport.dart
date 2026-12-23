import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/camera_service.dart';

class CameraViewport extends StatelessWidget {
  const CameraViewport({
    super.key,
    required this.cameraService,
    required this.instructionLabel,
    this.showDashedFrame = false,
    this.onPickImage,
    this.onOpenSettings,
    this.onGoHome,
  });

  final CameraService cameraService;
  final String instructionLabel;
  final bool showDashedFrame;
  final VoidCallback? onPickImage;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onGoHome;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.05,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.cameraBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _buildPreviewBody(context),
            if (showDashedFrame)
              IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(26, 26, 26, 56),
                  child: CustomPaint(painter: _DashedRectPainter()),
                ),
              ),
            const IgnorePointer(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: CustomPaint(painter: _CornerBracketsPainter()),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Text(
                    instructionLabel,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewBody(BuildContext context) {
    if (cameraService.isReady) {
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: cameraService.controller!.value.previewSize?.height ?? 480,
          height: cameraService.controller!.value.previewSize?.width ?? 640,
          child: CameraPreview(cameraService.controller!),
        ),
      );
    }

    if (cameraService.status == CameraStatus.initializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.white),
            SizedBox(height: 12),
            Text(
              'Starting camera...',
              style: TextStyle(color: AppColors.white, fontSize: 15),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 60),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_off_outlined,
                    color: Colors.white70,
                    size: 40,
                  ),
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      cameraService.statusMessage ?? 'Camera unavailable',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                  if (cameraService.status ==
                      CameraStatus.permissionDenied) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'SightPath needs camera permission to capture scenes and printed English text.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (cameraService.status ==
                              CameraStatus.permissionDenied &&
                          onOpenSettings != null)
                        ElevatedButton.icon(
                          onPressed: onOpenSettings,
                          icon: const Icon(Icons.settings, size: 18),
                          label: const Text('Open Settings'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.yellow,
                            foregroundColor: AppColors.navy,
                            minimumSize: const Size(56, 56),
                          ),
                        ),
                      OutlinedButton.icon(
                        onPressed: cameraService.initialize,
                        icon: const Icon(
                          Icons.refresh,
                          size: 18,
                          color: AppColors.white,
                        ),
                        label: const Text(
                          'Try Again',
                          style: TextStyle(color: AppColors.white),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(56, 56),
                          side: const BorderSide(color: Colors.white70),
                        ),
                      ),
                      if (onPickImage != null)
                        ElevatedButton.icon(
                          onPressed: onPickImage,
                          icon: const Icon(Icons.photo_library_outlined,
                              size: 18),
                          label: const Text('Choose image'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.yellow,
                            foregroundColor: AppColors.navy,
                            minimumSize: const Size(56, 56),
                          ),
                        ),
                      if (onGoHome != null)
                        OutlinedButton.icon(
                          onPressed: onGoHome,
                          icon: const Icon(
                            Icons.home,
                            size: 18,
                            color: AppColors.white,
                          ),
                          label: const Text(
                            'Home',
                            style: TextStyle(color: AppColors.white),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(56, 56),
                            side: const BorderSide(color: Colors.white70),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  const _CornerBracketsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.white
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const double len = 24;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, 0)
        ..lineTo(len, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width, len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - len)
        ..lineTo(0, size.height)
        ..lineTo(len, size.height),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DashedRectPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final RRect rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(14),
    );
    final Path path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const double dash = 7;
      const double gap = 5;
      while (distance < metric.length) {
        final double next = (distance + dash).clamp(0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
