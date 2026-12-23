import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

enum CameraStatus {
  initializing,
  ready,
  paused,
  permissionDenied,
  unavailable,
  error,
}

typedef CameraEnumerator = Future<List<CameraDescription>> Function();
typedef CameraControllerFactory = CameraController Function(
  CameraDescription description,
  ResolutionPreset resolutionPreset, {
  bool? enableAudio,
});

typedef OpenAppSettingsFn = Future<bool> Function();

class CameraService extends ChangeNotifier {
  CameraService({
    ImagePicker? imagePicker,
    CameraEnumerator? cameraEnumerator,
    CameraControllerFactory? cameraControllerFactory,
    OpenAppSettingsFn? openAppSettingsFn,
  })  : _imagePicker = imagePicker ?? ImagePicker(),
        _cameraEnumerator = cameraEnumerator ?? availableCameras,
        _openAppSettings = openAppSettingsFn ?? Geolocator.openAppSettings,
        _cameraControllerFactory = cameraControllerFactory ??
            ((description, preset, {enableAudio = false}) => CameraController(
                  description,
                  preset,
                  enableAudio: enableAudio ?? false,
                ));

  final ImagePicker _imagePicker;
  final CameraEnumerator _cameraEnumerator;
  final CameraControllerFactory _cameraControllerFactory;
  final OpenAppSettingsFn _openAppSettings;

  CameraController? _controller;
  CameraStatus _status = CameraStatus.initializing;
  String? _statusMessage;
  String? _lastOperationError;
  bool _flashOn = false;
  bool _isCapturing = false;
  bool _disposed = false;
  int _generation = 0;

  CameraController? get controller => _controller;
  CameraStatus get status => _status;
  String? get statusMessage => _statusMessage;
  String? get lastOperationError => _lastOperationError;
  bool get flashOn => _flashOn;
  bool get isCapturing => _isCapturing;
  bool get isReady =>
      _status == CameraStatus.ready &&
      _controller != null &&
      _controller!.value.isInitialized;

  Future<void> initialize() async {
    if (_disposed) return;
    final int generation = ++_generation;
    _status = CameraStatus.initializing;
    _statusMessage = 'Initializing camera...';
    _lastOperationError = null;
    _notifyIfActive();

    CameraController? nextController;
    try {
      final List<CameraDescription> cameras = await _cameraEnumerator();
      if (!_isCurrent(generation)) return;
      if (cameras.isEmpty) {
        _status = CameraStatus.unavailable;
        _statusMessage = kIsWeb
            ? 'Camera unavailable. No camera detected in this browser. You can still choose an image file.'
            : 'Camera unavailable. No camera found on this device.';
        _notifyIfActive();
        return;
      }

      final CameraDescription selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      nextController = _cameraControllerFactory(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await nextController.initialize();
      if (!_isCurrent(generation)) {
        await nextController.dispose();
        return;
      }
      final CameraController? previousController = _controller;
      _controller = nextController;
      nextController = null;
      await _disposeController(previousController);
      _flashOn = false;
      _status = CameraStatus.ready;
      _statusMessage = 'Camera ready';
    } on CameraException catch (e) {
      await _disposeController(nextController);
      if (!_isCurrent(generation)) return;
      final String code = e.code.toLowerCase();
      if (code.contains('access') ||
          code.contains('permission') ||
          code.contains('denied') ||
          code.contains('restricted')) {
        _status = CameraStatus.permissionDenied;
        _statusMessage = kIsWeb
            ? 'Camera permission denied. Allow camera access in Chrome (localhost/HTTPS) or choose an image file.'
            : 'Camera permission denied. Please grant camera access in system settings.';
      } else {
        _status = CameraStatus.error;
        _statusMessage =
            'Unable to start the camera. Retry or choose an image instead.';
      }
    } catch (_) {
      await _disposeController(nextController);
      if (!_isCurrent(generation)) return;
      _status = CameraStatus.error;
      _statusMessage = kIsWeb
          ? 'Camera unavailable in this browser context (requires camera permission on HTTPS/localhost). You can choose an image file instead.'
          : 'Camera unavailable. Check camera permission or choose an image instead.';
    }
    _notifyIfActive();
  }

  /// Releases the native camera while the app is not in the foreground.
  Future<void> pause() async {
    if (_disposed) return;
    _generation++;
    final CameraController? controller = _controller;
    _controller = null;
    _flashOn = false;
    _status = CameraStatus.paused;
    _statusMessage = 'Camera paused. Return to the app to restart it.';
    _notifyIfActive();
    await _disposeController(controller);
  }

  Future<bool> toggleFlash() async {
    if (!isReady) return false;
    try {
      final FlashMode nextMode = _flashOn ? FlashMode.off : FlashMode.torch;
      await _controller!.setFlashMode(nextMode);
      _flashOn = !_flashOn;
      _lastOperationError = null;
      _notifyIfActive();
      return true;
    } catch (_) {
      _lastOperationError = 'Flash is not supported on this camera.';
      _notifyIfActive();
      return false;
    }
  }

  Future<Uint8List?> capturePhoto() async {
    if (!isReady || _isCapturing) return null;
    _isCapturing = true;
    _lastOperationError = null;
    _notifyIfActive();
    try {
      final XFile file = await _controller!.takePicture();
      return await file.readAsBytes();
    } catch (_) {
      _lastOperationError =
          'The photo could not be captured. Please retry or choose an image.';
      return null;
    } finally {
      _isCapturing = false;
      _notifyIfActive();
    }
  }

  Future<bool> openDeviceSettings() async {
    try {
      return await _openAppSettings();
    } catch (_) {
      _lastOperationError =
          'Could not open device settings. Please open Settings manually to allow camera access.';
      _notifyIfActive();
      return false;
    }
  }

  Future<Uint8List?> pickImageFromDevice() async {
    _lastOperationError = null;
    _notifyIfActive();
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } catch (_) {
      _lastOperationError =
          'The image could not be opened. Check photo access and try again.';
      _notifyIfActive();
      return null;
    }
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _notifyIfActive() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _disposeController(CameraController? controller) async {
    if (controller == null) return;
    try {
      await controller.dispose();
    } catch (_) {
      // Cleanup errors should not replace the camera error shown to the user.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    final CameraController? controller = _controller;
    _controller = null;
    if (controller != null) _disposeController(controller);
    super.dispose();
  }
}
