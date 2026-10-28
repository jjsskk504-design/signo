import 'package:flutter/material.dart';

import '../../../community/community_api.dart';
import '../../../l10n/strings.dart';
import '../../../models/word_entry.dart';
import '../../theme.dart';

/// "2024.10.08 14:05".
String postDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}.${two(d.month)}.${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// How long ago, as a feed says it: "방금 전", "5분 전", "2시간 전", "1일 전";
/// the date from a week on.
String timeAgo(BuildContext context, DateTime when, [DateTime? now]) {
  final d = (now ?? DateTime.now()).difference(when);
  if (d.inMinutes < 1) return context.t('Just now');
  if (d.inHours < 1) return context.t('{n} min ago', {'n': d.inMinutes});
  if (d.inDays < 1) return context.t('{n} h ago', {'n': d.inHours});
  if (d.inDays < 7) return context.t('{n} d ago', {'n': d.inDays});
  return postDate(when).split(' ').first;
}

/// A post as a word book entry.
WordEntry wordFromPost(Post p) => WordEntry(
      id: 'post:${p.id}',
      text: p.text.isNotEmpty ? p.text : p.body,
      meaning: p.meaning,
      savedAt: DateTime.now(),
      postId: p.id,
      imageUrl: p.imageUrl,
    );

/// A member's picture: an animal on a colour, both chosen from the name, so
/// the same name always looks the same.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.name, this.size = 44, this.imageUrl});

  final String name;
  final double size;

  /// The member's profile photo, shown round instead of the animal face.
  final String? imageUrl;

  static const _faces = ['🐶', '🐱', '🦊', '🐻', '🐼', '🐨', '🐯', '🦁', '🐸', '🐵', '🐧', '🐰', '🐹', '🦉'];
  static const _grounds = [
    Color(0xFF2E5A44), Color(0xFF4A3F7A), Color(0xFF7A4B33), Color(0xFF2C5671),
    Color(0xFF6E3550), Color(0xFF4D6B2C), Color(0xFF6B5B2A), Color(0xFF34606A),
  ];

  @override
  Widget build(BuildContext context) {
    final h = name.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0x7fffffff);
    final ground = _grounds[h % _grounds.length];
    final face = Text(_faces[(h ~/ 7) % _faces.length], style: TextStyle(fontSize: size * .5, height: 1.1));
    final photo = imageUrl;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(ground, Colors.white, .18)!, ground]),
          border: Border.all(color: Colors.white.withValues(alpha: .14)),
        ),
        child: photo == null
            ? face
            : ClipOval(
                child: Image.network(photo,
                    key: const ValueKey('member-photo'), width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => face),
              ),
      ),
    );
  }
}

/// The colour that marks each kind of post: orange questions, lime calls
/// for help, sky-blue information, violet chat.
Color categoryColor(PostCategory c) => switch (c) {
      PostCategory.question => const Color(0xFFF5A33B),
      PostCategory.help => AppTheme.lime,
      PostCategory.info => const Color(0xFF6CC7F0),
      PostCategory.free => const Color(0xFFB993F5),
    };

/// The kind of post as a small filled tag.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {super.key});

  final PostCategory category;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: categoryColor(category), borderRadius: BorderRadius.circular(99)),
        child: Text(
          context.t(category.label),
          style: const TextStyle(color: Color(0xFF14180F), fontSize: 13, fontWeight: FontWeight.w800, height: 1.3),
        ),
      );
}

/// A community photo, shown whole ([fit] contain) or filling its box.
class PostImage extends StatelessWidget {
  const PostImage({super.key, required this.url, this.fit = BoxFit.contain});

  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Image.network(
        url,
        fit: fit,
        loadingBuilder: (context, child, p) => p == null ? child : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        errorBuilder: (context, error, stack) => Center(child: Icon(Icons.image_not_supported_outlined, color: scheme.outline)),
      ),
    );
  }
}

/// A count beside its icon: likes, comments or views.
class PostCount extends StatelessWidget {
  const PostCount({super.key, required this.icon, required this.count, required this.label, this.color, this.onTap});

  final IconData icon;
  final int count;

  /// What is counted, for screen readers.
  final String label;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.onSurfaceVariant;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 22, color: c),
        const SizedBox(width: 6),
        Text('$count', style: theme.textTheme.titleSmall?.copyWith(color: c, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
    return Semantics(
      label: '$label $count',
      button: onTap != null,
      excludeSemantics: true,
      child: onTap == null ? row : InkWell(borderRadius: BorderRadius.circular(12), onTap: onTap, child: row),
    );
  }
}
