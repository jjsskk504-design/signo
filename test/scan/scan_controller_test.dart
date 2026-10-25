import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/scan_controller.dart';

/// A camera that answers "which cameras are there?" only when told to, and
/// counts the cameras opened and closed.
class _SlowCamera extends CameraPlatform {
  final found = Completer<List<CameraDescription>>();
  int opened = 0, closed = 0;

  @override
  Future<List<CameraDescription>> availableCameras() => found.future;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();

  @override
  Future<int> createCameraWithSettings(CameraDescription description, MediaSettings settings) async => ++opened;

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(CameraInitializedEvent(cameraId, 1280, 720, ExposureMode.auto, false, FocusMode.auto, false));

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => StreamController<CameraErrorEvent>().stream; // no errors

  @override
  Future<void> initializeCamera(int cameraId, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}

  @override
  Future<void> dispose(int cameraId) async => closed++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // ML Kit's language identifier is let go when the screen closes.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('google_mlkit_language_identifier'), (_) async => null);
  });

  test('closed while the cameras are still being looked up, the screen opens no camera', () async {
    final platform = _SlowCamera();
    CameraPlatform.instance = platform;
    final scan = ScanController();

    // The camera screen opened and closed at once (the first lookup of a
    // session can take a while on a phone).
    final started = scan.start();
    scan.dispose();
    platform.found.complete(const [
      CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
    ]);
    await started;
    await pumpEventQueue();

    expect(platform.opened, platform.closed, reason: 'every camera opened is closed again');
    expect(platform.opened, 0, reason: 'nothing to open for a screen that is gone');
    expect(scan.camera, isNull);
  });

  test('opened as usual, the camera is closed with the screen', () async {
    final platform = _SlowCamera();
    CameraPlatform.instance = platform;
    final scan = ScanController();

    platform.found.complete(const [
      CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
    ]);
    await scan.start();
    expect(platform.opened, 1);
    scan.dispose();
    await pumpEventQueue();
    expect(platform.closed, 1);
  });
}
