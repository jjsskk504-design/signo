import 'package:flutter/widgets.dart';

/// What the camera screen does when the app's lifecycle changes.
enum CameraAction { none, release, restart }

/// FR-CAM-12: the camera is let go in the background and taken again on
/// return. The screen itself stays open: a system dialog over the app (the
/// camera permission prompt, the photo picker) only makes it inactive, and
/// the permission prompt pauses it while the camera is still being opened.
CameraAction cameraActionFor(AppLifecycleState state, {required bool holding, required bool starting}) {
  if (starting) return CameraAction.none;
  return switch (state) {
    AppLifecycleState.paused || AppLifecycleState.hidden || AppLifecycleState.detached => holding ? CameraAction.release : CameraAction.none,
    AppLifecycleState.resumed => holding ? CameraAction.none : CameraAction.restart,
    AppLifecycleState.inactive => CameraAction.none,
  };
}
