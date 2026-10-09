import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// The photo ready to share: turned upright, at most [maxSide] px on its
/// longer side, and re-encoded as a JPEG with no metadata at all, so GPS
/// position, camera serial numbers and the like never leave the phone. The
/// server strips metadata again on its side.
Uint8List cleanPhoto(Uint8List bytes, {int maxSide = 1600}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Not an image');
  var im = img.bakeOrientation(decoded);
  final longer = im.width > im.height ? im.width : im.height;
  if (longer > maxSide) {
    im = im.width >= im.height ? img.copyResize(im, width: maxSide) : img.copyResize(im, height: maxSide);
  }
  im.exif = img.ExifData();
  im.iccProfile = null;
  im.textData = null;
  return img.encodeJpg(im, quality: 88);
}

/// Whether [bytes] carry a GPS position in their EXIF data.
bool hasLocation(Uint8List bytes) {
  final exif = img.decodeJpgExif(bytes);
  if (exif == null) return false;
  return !exif.gpsIfd.isEmpty;
}
