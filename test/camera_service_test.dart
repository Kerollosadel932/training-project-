import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:guidepath/services/camera_service.dart';
import 'package:guidepath/widgets/camera_capture_view.dart';

class _FakeCameraController extends CameraController {
  _FakeCameraController(CameraDescription description, this.imageBytes)
      : super(description, ResolutionPreset.medium, enableAudio: false);

  final Uint8List imageBytes;
  int disposeCalls = 0;

  @override
  Future<void> initialize() async {
    value = value.copyWith(
      isInitialized: true,
      previewSize: const Size(640, 480),
    );
  }

  @override
  Future<XFile> takePicture() async => XFile.fromData(imageBytes);

  @override
  Future<void> setFlashMode(FlashMode mode) async {}

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await super.dispose();
  }
}

class _FakeImagePicker extends ImagePicker {
  _FakeImagePicker({this.bytes, this.error});

  final Uint8List? bytes;
  final Object? error;
  ImageSource? requestedSource;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    requestedSource = source;
    if (error != null) throw error!;
    final Uint8List? data = bytes;
    return data == null ? null : XFile.fromData(data);
  }
}

const CameraDescription _camera = CameraDescription(
  name: 'fake-back-camera',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('captures image bytes from an initialized camera', () async {
    final Uint8List expected = Uint8List.fromList([1, 2, 3, 4]);
    late _FakeCameraController controller;
    final CameraService service = CameraService(
      cameraEnumerator: () async => const [_camera],
      cameraControllerFactory: (description, _, {enableAudio = false}) =>
          controller = _FakeCameraController(description, expected),
    );
    await service.initialize();

    expect(service.isReady, isTrue);
    expect(await service.capturePhoto(), expected);
    expect(service.isCapturing, isFalse);

    service.dispose();
    expect(controller.disposeCalls, 1);
  });

  test('reports camera permission denial and keeps image selection available',
      () async {
    final CameraService service = CameraService(
      cameraEnumerator: () async => const [_camera],
      cameraControllerFactory: (_, __, {enableAudio = false}) =>
          throw CameraException('CameraAccessDenied', 'Permission denied'),
    );
    await service.initialize();

    expect(service.status, CameraStatus.permissionDenied);
    expect(service.statusMessage, contains('permission'));
    service.dispose();
  });

  testWidgets('gallery fallback passes selected bytes to the feature callback',
      (WidgetTester tester) async {
    final Uint8List expected = Uint8List.fromList([5, 6, 7]);
    final _FakeImagePicker picker = _FakeImagePicker(bytes: expected);
    final List<Uint8List> received = [];

    await tester.pumpWidget(
      MaterialApp(
        home: CameraCaptureView(
          title: 'Capture test',
          viewportInstruction: 'Test instruction',
          captureInstruction: 'Select a photo',
          captureButtonLabel: 'Capture',
          captureIcon: Icons.camera_alt,
          cameraServiceFactory: () => CameraService(
            imagePicker: picker,
            cameraEnumerator: () async => const [],
          ),
          onImageCaptured: received.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose image'));
    await tester.pumpAndSettle();

    expect(picker.requestedSource, ImageSource.gallery);
    expect(received, hasLength(1));
    expect(received.single, expected);
  });

  testWidgets('gallery permission errors are shown without crashing',
      (WidgetTester tester) async {
    final _FakeImagePicker picker = _FakeImagePicker(
      error: PlatformException(code: 'photo_access_denied'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CameraCaptureView(
          title: 'Capture test',
          viewportInstruction: 'Test instruction',
          captureInstruction: 'Select a photo',
          captureButtonLabel: 'Capture',
          captureIcon: Icons.camera_alt,
          cameraServiceFactory: () => CameraService(
            imagePicker: picker,
            cameraEnumerator: () async => const [],
          ),
          onImageCaptured: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose image'));
    await tester.pumpAndSettle();

    expect(
      find.text(
          'The image could not be opened. Check photo access and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('empty gallery images show a clear message',
      (WidgetTester tester) async {
    final _FakeImagePicker picker =
        _FakeImagePicker(bytes: Uint8List.fromList([]));

    await tester.pumpWidget(
      MaterialApp(
        home: CameraCaptureView(
          title: 'Capture test',
          viewportInstruction: 'Test instruction',
          captureInstruction: 'Select a photo',
          captureButtonLabel: 'Capture',
          captureIcon: Icons.camera_alt,
          cameraServiceFactory: () => CameraService(
            imagePicker: picker,
            cameraEnumerator: () async => const [],
          ),
          onImageCaptured: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose image'));
    await tester.pumpAndSettle();

    expect(find.text('The selected image is empty. Choose another image.'),
        findsOneWidget);
  });

  testWidgets('releases camera in background and reinitializes on resume',
      (WidgetTester tester) async {
    final List<_FakeCameraController> controllers = [];
    final CameraService service = CameraService(
      cameraEnumerator: () async => const [_camera],
      cameraControllerFactory: (description, _, {enableAudio = false}) {
        final _FakeCameraController controller =
            _FakeCameraController(description, Uint8List.fromList([1]));
        controllers.add(controller);
        return controller;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CameraCaptureView(
          title: 'Capture test',
          viewportInstruction: 'Test instruction',
          captureInstruction: 'Capture a photo',
          captureButtonLabel: 'Capture',
          captureIcon: Icons.camera_alt,
          cameraServiceFactory: () => service,
          onImageCaptured: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.isReady, isTrue);
    expect(controllers, hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(service.status, CameraStatus.paused);
    expect(controllers.first.disposeCalls, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(service.isReady, isTrue);
    expect(controllers, hasLength(2));

    await tester.pumpWidget(const SizedBox.shrink());
    expect(controllers.last.disposeCalls, 1);
  });

  testWidgets('camera denial still allows the capture button gallery fallback',
      (WidgetTester tester) async {
    final Uint8List selectedBytes = Uint8List.fromList([7, 8, 9]);
    final _FakeImagePicker picker = _FakeImagePicker(bytes: selectedBytes);
    final List<Uint8List> received = [];

    await tester.pumpWidget(
      MaterialApp(
        home: CameraCaptureView(
          title: 'Capture test',
          viewportInstruction: 'Test instruction',
          captureInstruction: 'Select a photo',
          captureButtonLabel: 'Capture',
          captureIcon: Icons.camera_alt,
          cameraServiceFactory: () => CameraService(
            imagePicker: picker,
            cameraEnumerator: () async => const [_camera],
            cameraControllerFactory: (_, __, {enableAudio = false}) =>
                throw CameraException(
                    'CameraAccessDenied', 'Permission denied'),
          ),
          onImageCaptured: received.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Capture (Choose Image)'));
    await tester.tap(find.text('Capture (Choose Image)'));
    await tester.pumpAndSettle();

    expect(picker.requestedSource, ImageSource.gallery);
    expect(received, hasLength(1));
    expect(received.single, selectedBytes);
  });

  testWidgets('camera denial shows Open Settings action and invokes callback',
      (WidgetTester tester) async {
    bool openedSettings = false;
    await tester.pumpWidget(
      MaterialApp(
        home: CameraCaptureView(
          title: 'Capture test',
          viewportInstruction: 'Test instruction',
          captureInstruction: 'Select a photo',
          captureButtonLabel: 'Capture',
          captureIcon: Icons.camera_alt,
          cameraServiceFactory: () => CameraService(
            cameraEnumerator: () async => const [_camera],
            openAppSettingsFn: () async {
              openedSettings = true;
              return true;
            },
            cameraControllerFactory: (_, __, {enableAudio = false}) =>
                throw CameraException(
                    'CameraAccessDenied', 'Permission denied'),
          ),
          onImageCaptured: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Open Settings'), findsOneWidget);
    await tester.ensureVisible(find.text('Open Settings'));
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();

    expect(openedSettings, isTrue);
  });
}
