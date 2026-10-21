import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/scan/camera_lifecycle.dart';

/// The camera screen stays open while a system dialog (the camera
/// permission prompt, the photo picker) covers the app; only the camera
/// itself is let go in the background and taken again on return.
void main() {
  test('a dialog over the app (inactive) neither closes nor releases anything', () {
    expect(cameraActionFor(AppLifecycleState.inactive, holding: true, starting: false), CameraAction.none);
    expect(cameraActionFor(AppLifecycleState.inactive, holding: false, starting: true), CameraAction.none);
  });

  test('in the background the camera is released, not while it is still being opened', () {
    expect(cameraActionFor(AppLifecycleState.paused, holding: true, starting: false), CameraAction.release);
    expect(cameraActionFor(AppLifecycleState.hidden, holding: true, starting: false), CameraAction.release);
    // The permission prompt pauses the app in the middle of opening the camera.
    expect(cameraActionFor(AppLifecycleState.paused, holding: false, starting: true), CameraAction.none);
  });

  test('back in the app a released camera is taken again', () {
    expect(cameraActionFor(AppLifecycleState.resumed, holding: false, starting: false), CameraAction.restart);
    expect(cameraActionFor(AppLifecycleState.resumed, holding: true, starting: false), CameraAction.none);
    expect(cameraActionFor(AppLifecycleState.resumed, holding: false, starting: true), CameraAction.none);
  });
}
