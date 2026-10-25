import 'package:flutter/material.dart';

import '../../models/sign_photo.dart';
import 'file_image_stub.dart' if (dart.library.io) 'file_image_io.dart';

export 'file_image_stub.dart' if (dart.library.io) 'file_image_io.dart' show deleteLocalFile, initLocalFiles, keepLocalFile, keepPhotoBytes;

/// A bundled or user-taken sign photo. Callers choose [fit]; card and list
/// views use [BoxFit.contain] so the photo is never cropped.
class PhotoImage extends StatelessWidget {
  const PhotoImage(this.photo, {super.key, this.fit = BoxFit.contain, this.cacheWidth, this.semanticLabel});

  final SignPhoto photo;
  final BoxFit fit;
  final int? cacheWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final asset = photo.asset;
    if (asset != null) {
      return Image.asset(asset, fit: fit, cacheWidth: cacheWidth, semanticLabel: semanticLabel, excludeFromSemantics: semanticLabel == null);
    }
    return localFileImage(photo.file!, fit: fit, cacheWidth: cacheWidth, semanticLabel: semanticLabel);
  }
}
