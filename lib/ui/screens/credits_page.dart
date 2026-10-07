import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/providers.dart';

/// Settings → Photo credits: every bundled sign photo with its author,
/// licence and source, as the Creative Commons licences require.
class PhotoCreditsPage extends ConsumerWidget {
  const PhotoCreditsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(photosProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Photo credits')),
      body: photos.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (photos) {
          final list = photos.values.toList()..sort((a, b) => a.credit.title.compareTo(b.credit.title));
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            itemCount: list.length + 1,
            separatorBuilder: (_, i) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Text(
                  'Real sign photos from Wikimedia Commons, used under the licences below. '
                  'Photos are always shown whole.',
                  style: theme.textTheme.bodyMedium,
                );
              }
              final p = list[i - 1];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 72,
                        height: 72,
                        color: theme.colorScheme.surfaceContainerHigh,
                        child: Image.asset(p.asset, fit: BoxFit.contain, cacheWidth: 200),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SelectionArea(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.credit.title, style: theme.textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text('${p.credit.artist} · ${p.credit.license}', style: theme.textTheme.bodySmall),
                          if (p.credit.page != null)
                            Text(p.credit.page!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary)),
                          if (p.credit.licenseUrl != null)
                            Text(p.credit.licenseUrl!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
