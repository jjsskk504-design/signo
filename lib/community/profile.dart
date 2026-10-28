import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'community_api.dart';
import 'community_state.dart';

/// The signed-in member's profile, as the server keeps it; null when no one
/// is signed in, so nothing of a previous member stays after signing out.
class MyProfileNotifier extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final member = ref.watch(accountProvider);
    final api = ref.watch(communityApiProvider);
    if (member == null || api == null) return null;
    return api.myProfile();
  }

  /// What the server answered after a save, shown at once.
  void saved(Profile profile) => state = AsyncData(profile);
}

final myProfileProvider = AsyncNotifierProvider<MyProfileNotifier, Profile?>(MyProfileNotifier.new);

/// Why a chosen picture can't be a profile photo, as an l10n key.
class AvatarError implements Exception {
  const AvatarError(this.message);

  final String message;

  @override
  String toString() => 'AvatarError($message)';
}

/// The largest picture file taken as it comes from the camera or gallery.
const maxAvatarSourceBytes = 15 * 1024 * 1024;

/// The side of the square profile photo sent to the server.
const avatarSide = 512;

/// A chosen picture made into a profile photo: checked (a JPG, PNG, WebP,
/// GIF or BMP the app can read, at most 15 MB), turned upright, cut to the
/// centre square, at most 512 px, as a JPEG without metadata. Throws
/// [AvatarError] for anything else.
Uint8List prepareAvatar(Uint8List bytes) {
  if (bytes.length > maxAvatarSourceBytes) throw const AvatarError('The photo is too large. Choose one under 15 MB.');
  img.Image? decoded;
  try {
    decoded = bytes.isEmpty ? null : img.decodeImage(bytes);
  } catch (_) {
    decoded = null;
  }
  if (decoded == null || decoded.width < 1 || decoded.height < 1) {
    throw const AvatarError("This file can't be used as a photo. Choose a JPG, PNG or WebP picture.");
  }
  final upright = img.bakeOrientation(decoded);
  final side = math.min(upright.width, upright.height);
  var square = img.copyCrop(upright, x: (upright.width - side) ~/ 2, y: (upright.height - side) ~/ 2, width: side, height: side);
  if (side > avatarSide) square = img.copyResize(square, width: avatarSide, height: avatarSide, interpolation: img.Interpolation.average);
  return Uint8List.fromList(img.encodeJpg(square, quality: 85));
}

/// Picks a picture from the gallery or the camera; null when cancelled.
typedef PhotoPicker = Future<Uint8List?> Function(ImageSource source);

/// The device's picker (tests use their own).
final profilePhotoPickerProvider = Provider<PhotoPicker>((ref) => (source) async {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 2048, maxHeight: 2048, imageQuality: 92);
      return file == null ? null : await file.readAsBytes();
    });
