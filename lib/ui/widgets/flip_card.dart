import 'dart:math';

import 'package:flutter/material.dart';

/// Y-axis 3D flip between [front] and [back] (FR-SWP-02, 300 ms).
class FlipCard extends StatelessWidget {
  const FlipCard({super.key, required this.showBack, required this.front, required this.back});

  final bool showBack;
  final Widget front;
  final Widget back;

  static const duration = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: showBack ? pi : 0),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration,
      curve: Curves.easeInOut,
      builder: (context, angle, _) {
        final backVisible = angle > pi / 2;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(angle),
          child: backVisible
              ? Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationY(pi),
                  child: back,
                )
              : front,
        );
      },
    );
  }
}
