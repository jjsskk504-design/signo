import 'dart:typed_data';

import 'package:flutter/material.dart';

/// A member's profile photo in a round frame with the lime ring: a picture
/// just chosen ([bytes]), the saved one ([url]), or the default figure.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, this.url, this.bytes, this.size = 96, this.glow = true});

  final String? url;
  final Uint8List? bytes;
  final double size;

  /// The soft lime glow around it (off where it sits small).
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = Icon(Icons.person_rounded, size: size * .56, color: scheme.primary);
    final picture = bytes != null
        ? Image.memory(bytes!, key: const ValueKey('profile-avatar-new'), fit: BoxFit.cover, width: size, height: size)
        : url != null
            ? Image.network(url!,
                key: const ValueKey('profile-avatar-saved'),
                fit: BoxFit.cover,
                width: size,
                height: size,
                errorBuilder: (_, __, ___) => Center(child: fallback))
            : Center(key: const ValueKey('profile-avatar-default'), child: fallback);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: scheme.primary.withValues(alpha: .08),
        border: Border.all(color: scheme.primary, width: size >= 64 ? 2.5 : 1.5),
        boxShadow: [if (glow) BoxShadow(color: scheme.primary.withValues(alpha: .3), blurRadius: 22)],
      ),
      child: ClipOval(child: picture),
    );
  }
}
