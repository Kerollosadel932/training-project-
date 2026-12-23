import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../core/constants/app_dimens.dart';
import '../core/constants/app_strings.dart';
import '../core/routes/app_routes.dart';
import '../core/theme/app_colors.dart';
import '../services/camera_service.dart';
import 'camera_viewport.dart';
import 'pill_back_button.dart';

class CameraCaptureView extends StatefulWidget {
  const CameraCaptureView({
    super.key,
    required this.title,
    required this.viewportInstruction,
    required this.captureInstruction,
    required this.captureButtonLabel,
    required this.captureIcon,
    required this.onImageCaptured,
    this.showDashedFrame = false,
    this.bottomNavigationBar,
    this.cameraServiceFactory,
  });

  final String title;
  final String viewportInstruction;
  final String captureInstruction;
  final String captureButtonLabel;
  final IconData captureIcon;
  final ValueChanged<Uint8List> onImageCaptured;
  final bool showDashedFrame;
  final Widget? bottomNavigationBar;
  final CameraService Function()? cameraServiceFactory;

  @override
  State<CameraCaptureView> createState() => _CameraCaptureViewState();
}

class _CameraCaptureViewState extends State<CameraCaptureView>
    with WidgetsBindingObserver {
  late final CameraService _cameraService;
  Future<void> _lifecycleWork = Future<void>.value();
  bool _cameraPaused = false;
  bool _resumeCamera = false;
  CameraStatus? _lastAnnouncedStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cameraService = widget.cameraServiceFactory?.call() ?? CameraService();
    _cameraService.addListener(_onCameraStatusChanged);
    _cameraService.initialize();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_cameraService.status == CameraStatus.initializing) {
        _speakStatus(
          'SightPath needs camera permission to capture scenes and printed English text.',
        );
      }
    });
  }

  void _onCameraStatusChanged() {
    if (!mounted) return;
    final CameraStatus status = _cameraService.status;
    if (status == _lastAnnouncedStatus) return;
    _lastAnnouncedStatus = status;
    switch (status) {
      case CameraStatus.ready:
        _speakStatus(AppStrings.cameraReady);
      case CameraStatus.permissionDenied:
        _speakStatus(
          'Camera permission denied. SightPath needs camera access to capture photos. Open Settings to allow camera permission.',
        );
      case CameraStatus.unavailable:
      case CameraStatus.error:
        _speakStatus('Camera unavailable.');
      case CameraStatus.initializing:
      case CameraStatus.paused:
        break;
    }
  }

  void _speakStatus(String message) {
    final AppServices? services = AppScope.maybeOf(context);
    if (services == null) return;
    unawaited(
      services.tts.speak(message).catchError((_) {}),
    );
  }

  Future<void> _handleOpenSettings() async {
    final bool opened = await _cameraService.openDeviceSettings();
    if (!mounted || opened) return;
    _showOperationError(_cameraService.lastOperationError);
  }

  void _goHome() {
    final AppServices? services = AppScope.maybeOf(context);
    if (services != null) {
      unawaited(services.tts.stop().catchError((_) {}));
    }
    Navigator.popUntil(
      context,
      (Route<dynamic> route) =>
          route.settings.name == AppRoutes.home || route.isFirst,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_cameraPaused) return;
      _cameraPaused = false;
      final bool shouldResume = _resumeCamera;
      _resumeCamera = false;
      if (shouldResume) {
        _lifecycleWork = _lifecycleWork.then((_) async {
          if (mounted) await _cameraService.initialize();
        });
      }
      return;
    }

    if (_cameraPaused) return;
    _cameraPaused = true;
    _resumeCamera = _cameraService.status == CameraStatus.ready ||
        _cameraService.status == CameraStatus.initializing;
    _lifecycleWork = _lifecycleWork.then((_) async {
      if (mounted) await _cameraService.pause();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraService.removeListener(_onCameraStatusChanged);
    _cameraService.dispose();
    super.dispose();
  }

  Future<void> _handleCapture() async {
    Uint8List? bytes;
    final bool captureFromCamera = _cameraService.isReady;
    if (captureFromCamera) {
      bytes = await _cameraService.capturePhoto();
    } else {
      bytes = await _cameraService.pickImageFromDevice();
    }
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _showOperationError(
        _cameraService.lastOperationError ??
            (bytes != null
                ? 'The selected image is empty. Choose another image.'
                : captureFromCamera
                    ? 'No image was captured. Please try again.'
                    : null),
      );
      return;
    }
    _speakStatus('Photo captured.');
    widget.onImageCaptured(bytes);
  }

  Future<void> _handlePickImage() async {
    final Uint8List? bytes = await _cameraService.pickImageFromDevice();
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _showOperationError(
        _cameraService.lastOperationError ??
            (bytes != null
                ? 'The selected image is empty. Choose another image.'
                : null),
      );
      return;
    }
    _speakStatus('Photo captured.');
    widget.onImageCaptured(bytes);
  }

  void _showOperationError(String? message) {
    if (!mounted || message == null || message.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleFlashToggle() async {
    final bool ok = await _cameraService.toggleFlash();
    if (!mounted || ok) return;
    _showOperationError(_cameraService.lastOperationError);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Color navy = scheme.onSurface;
    final Color primary = scheme.primary;
    final bool isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppDimens.maxContentWidth),
            child: ListenableBuilder(
              listenable: _cameraService,
              builder: (context, _) {
                final bool ready = _cameraService.isReady;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          const PillBackButton(),
                          OutlinedButton.icon(
                            onPressed: ready ? _handleFlashToggle : null,
                            icon: Icon(
                              _cameraService.flashOn
                                  ? Icons.flash_on
                                  : Icons.bolt,
                              size: 18,
                              color: ready ? navy : scheme.onSurfaceVariant,
                            ),
                            label: Text(
                              _cameraService.flashOn
                                  ? AppStrings.flashOn
                                  : AppStrings.flashOff,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: ready ? navy : scheme.onSurfaceVariant,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: scheme.surface,
                              minimumSize: const Size(56, 56),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              shape: const StadiumBorder(),
                              side: BorderSide(color: primary, width: 1.5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Semantics(
                        header: true,
                        child: Text(
                          widget.title,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: navy,
                          ),
                        ),
                      ),
                      if (_cameraService.status == CameraStatus.initializing ||
                          _cameraService.status ==
                              CameraStatus.permissionDenied) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Camera access is required to capture scenes and printed English text.',
                          style: TextStyle(
                            fontSize: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      CameraViewport(
                        cameraService: _cameraService,
                        instructionLabel: widget.viewportInstruction,
                        showDashedFrame: widget.showDashedFrame,
                        onPickImage: _handlePickImage,
                        onOpenSettings: _handleOpenSettings,
                        onGoHome: _goHome,
                      ),
                      const SizedBox(height: 16),
                      _buildStatusRow(navy, scheme, isDark),
                      const SizedBox(height: 10),
                      Text(
                        widget.captureInstruction,
                        textAlign: widget.showDashedFrame
                            ? TextAlign.center
                            : TextAlign.start,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: navy,
                        ),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        onPressed:
                            _cameraService.isCapturing ? null : _handleCapture,
                        icon: _cameraService.isCapturing
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: AppColors.navy,
                                ),
                              )
                            : Icon(widget.captureIcon,
                                size: 26, color: AppColors.navy),
                        label: Text(
                          ready
                              ? widget.captureButtonLabel
                              : '${widget.captureButtonLabel} (Choose Image)',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.yellow,
                          foregroundColor: AppColors.navy,
                          minimumSize: const Size.fromHeight(72),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: widget.bottomNavigationBar,
    );
  }

  Widget _buildStatusRow(Color navy, ColorScheme scheme, bool isDark) {
    final CameraStatus status = _cameraService.status;
    final Color green = isDark ? AppColors.darkGreen : AppColors.green;
    final IconData icon;
    final Color color;
    switch (status) {
      case CameraStatus.ready:
        icon = Icons.check_circle;
        color = green;
      case CameraStatus.initializing:
        icon = Icons.hourglass_top;
        color = scheme.primary;
      case CameraStatus.permissionDenied:
      case CameraStatus.unavailable:
      case CameraStatus.paused:
      case CameraStatus.error:
        icon = Icons.info;
        color = scheme.error;
    }

    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisAlignment: widget.showDashedFrame
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              _cameraService.statusMessage ?? AppStrings.cameraReady,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: status == CameraStatus.ready ? green : navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
