import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../models/sign_photo.dart';
import 'photo_image.dart';

/// A sign photo filling a frame of any shape without being cropped: the
/// whole photo, sharp and as large as fits inside [padding], and behind it a
/// soft dark blur of the same photo over the whole frame instead of empty
/// bars.
class PhotoFill extends StatelessWidget {
  const PhotoFill({super.key, required this.photo, this.padding = EdgeInsets.zero, this.radius = 0});

  final SignPhoto photo;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      ExcludeSemantics(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: PhotoImage(photo, fit: BoxFit.cover, cacheWidth: 96),
        ),
      ),
      const ColoredBox(color: Color(0x59000000)),
      Padding(
        padding: padding,
        child: Center(
          child: AspectRatio(
            aspectRatio: photo.width / photo.height,
            child: DecoratedBox(
              decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 18)]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: PhotoImage(photo, semanticLabel: 'Korean sign photo'),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
