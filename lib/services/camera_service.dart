import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

enum CameraStatus {
  initializing,
  ready,
  permissionDenied,
  unavailable,
  error,
}

class CameraService extends ChangeNotifier {
  CameraService({ImagePicker? imagePicker})
      : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  CameraController? _controller;
  CameraStatus _status = CameraStatus.initializing;
  String? _statusMessage;
  bool _flashOn = false;
  bool _isCapturing = false;

  CameraController? get controller => _controller;
  CameraStatus get status => _status;
  String? get statusMessage => _statusMessage;
  bool get flashOn => _flashOn;
  bool get isCapturing => _isCapturing;
  bool get isReady =>
      _status == CameraStatus.ready &&
      _controller != null &&
      _controller!.value.isInitialized;

  Future<void> initialize() async {
    _status = CameraStatus.initializing;
    _statusMessage = 'Initializing camera...';
    notifyListeners();

    try {
      final List<CameraDescription> cameras = await availableCameras();
      if (cameras.isEmpty) {
        _status = CameraStatus.unavailable;
        _statusMessage = kIsWeb
            ? 'No camera detected in this browser. You can still choose an image file.'
            : 'No camera found on this device.';
        notifyListeners();
        return;
      }

      final CameraDescription selected = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final CameraController nextController = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await nextController.initialize();
      await _controller?.dispose();
      _controller = nextController;
      _flashOn = false;
      _status = CameraStatus.ready;
      _statusMessage = 'Camera ready';
    } on CameraException catch (e) {
      final String code = e.code.toLowerCase();
      if (code.contains('access') || code.contains('permission')) {
        _status = CameraStatus.permissionDenied;
        _statusMessage = kIsWeb
            ? 'Camera permission denied. Allow camera access in Chrome (localhost/HTTPS) or choose an image file.'
            : 'Camera permission denied. Please grant camera access in system settings.';
      } else {
        _status = CameraStatus.error;
        _statusMessage = e.description ?? 'Unable to initialize camera (${e.code}).';
      }
    } catch (e) {
      _status = CameraStatus.error;
      _statusMessage = kIsWeb
          ? 'Camera unavailable in this browser context (requires camera permission on HTTPS/localhost). You can choose an image file instead.'
          : 'Camera unavailable: $e';
    }
    notifyListeners();
  }

  Future<bool> toggleFlash() async {
    if (!isReady) return false;
    try {
      final FlashMode nextMode = _flashOn ? FlashMode.off : FlashMode.torch;
      await _controller!.setFlashMode(nextMode);
      _flashOn = !_flashOn;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Uint8List?> capturePhoto() async {
    if (!isReady || _isCapturing) return null;
    _isCapturing = true;
    notifyListeners();
    try {
      final XFile file = await _controller!.takePicture();
      return await file.readAsBytes();
    } catch (_) {
      return null;
    } finally {
      _isCapturing = false;
      notifyListeners();
    }
  }

  Future<Uint8List?> pickImageFromDevice() async {
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file == null) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}
