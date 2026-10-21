import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../community/region_locator.dart' show regions;
import '../../../l10n/strings.dart';
import '../../../models/word_entry.dart';
import '../../widgets/chip_label.dart';
import '../../widgets/word_widgets.dart';
import 'login_page.dart';
import 'new_post_page.dart';
import 'post_page.dart';

/// "2024.10.08 14:05".
String postDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}.${two(d.month)}.${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// A post as a word book entry.
WordEntry wordFromPost(Post p) => WordEntry(
      id: 'post:${p.id}',
      text: p.text,
      meaning: p.meaning,
      savedAt: DateTime.now(),
      postId: p.id,
      imageUrl: p.imageUrl,
    );

enum _Feed { latest, popular, saved, mine }

/// The sign photo community: latest, popular, saved and own posts, by
/// region; anyone can browse, members can post, like, comment and save.
class CommunityPage extends ConsumerStatefulWidget {
  const CommunityPage({super.key});

  @override
  ConsumerState<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends ConsumerState<CommunityPage> {
  _Feed _feed = _Feed.latest;
  String? _region;
  Future<List<Post>>? _posts;
  Object? _loadedFor;

  void _load({bool force = false}) {
    final api = ref.read(communityApiProvider);
    final key = (_feed, _region, api?.base, api?.token);
    if (!force && key == _loadedFor) return;
    _loadedFor = key;
    if (api == null) {
      _posts = null;
      return;
    }
    if ((_feed == _Feed.saved || _feed == _Feed.mine) && api.token == null) {
      _posts = Future.value(const []);
      return;
    }
    _posts = api.posts(
      sort: _feed == _Feed.popular ? PostSort.popular : PostSort.latest,
      region: _region,
      saved: _feed == _Feed.saved,
      mine: _feed == _Feed.mine,
    );
  }

  Future<void> _refresh() async {
    setState(() => _load(force: true));
    await _posts?.catchError((_) => const <Post>[]);
  }

  Future<void> _write() async {
    if (!await ensureSignedIn(context, ref) || !mounted) return;
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const NewPostPage()));
    if (posted == true && mounted) {
      setState(() {
        _feed = _Feed.latest;
        _load(force: true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    final api = ref.watch(communityApiProvider);
    _load();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Sign community')),
        actions: [
          if (account == null)
            TextButton(
              onPressed: () async {
                await ensureSignedIn(context, ref);
                if (mounted) setState(() => _load(force: true));
              },
              child: Text(context.t('Sign in')),
            )
          else
            PopupMenuButton<String>(
              tooltip: account.name,
              icon: const Icon(Icons.account_circle_outlined),
              onSelected: (v) async {
                if (v == 'out') {
                  await ref.read(accountProvider.notifier).signOut();
                  if (mounted) setState(() => _load(force: true));
                } else if (v == 'server') {
                  await _askServer(context, ref);
                } else if (v == 'recovery') {
                  await makeNewRecoveryCode(context, ref);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(enabled: false, child: Text(context.t('Signed in as {name}', {'name': account.name}))),
                PopupMenuItem(value: 'recovery', child: Text(context.t('New recovery code'))),
                if (!kIsWeb && ref.watch(serverSetupAllowedProvider)) PopupMenuItem(value: 'server', child: Text(context.t('Server address'))),
                PopupMenuItem(value: 'out', child: Text(context.t('Sign out'))),
              ],
            ),
        ],
      ),
      floatingActionButton: api == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _write,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(context.t('Share a sign')),
            ),
      body: api == null
          ? (ref.watch(serverSetupAllowedProvider) ? _ServerSetup(onSaved: () => setState(() => _load(force: true))) : const _NotOpen())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        for (final f in _Feed.values) ...[
                          ChoiceChip(
                            label: ChipLabel(context.t(switch (f) {
                              _Feed.latest => 'Latest',
                              _Feed.popular => 'Popular',
                              _Feed.saved => 'Saved',
                              _Feed.mine => 'My posts',
                            })),
                            selected: _feed == f,
                            onSelected: (_) => setState(() => _feed = f),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ]),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                    child: Row(children: [
                      Icon(Icons.place_outlined, size: 18, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      DropdownButton<String?>(
                        value: _region,
                        underline: const SizedBox.shrink(),
                        hint: Text(context.t('All regions')),
                        items: [
                          DropdownMenuItem(value: null, child: Text(context.t('All regions'))),
                          for (final r in regions) DropdownMenuItem(value: r, child: Text(r)),
                        ],
                        onChanged: (r) => setState(() => _region = r),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _refresh,
                      child: FutureBuilder<List<Post>>(
                        future: _posts,
                        builder: (context, snap) {
                          if (snap.connectionState != ConnectionState.done) {
                            return const Center(child: CircularProgressIndicator());
                          }
                          if (snap.hasError) {
                            final e = snap.error;
                            return _Message(
                              icon: Icons.cloud_off_outlined,
                              text: context.t(e is CommunityError ? e.message : const CommunityError('server_error').message),
                              action: TextButton(onPressed: _refresh, child: Text(context.t('Retry'))),
                            );
                          }
                          final posts = snap.data ?? const [];
                          if (posts.isEmpty) {
                            final needLogin = (_feed == _Feed.saved || _feed == _Feed.mine) && account == null;
                            return _Message(
                              icon: Icons.photo_library_outlined,
                              text: needLogin
                                  ? context.t('Sign in to see your saved posts and your own posts.')
                                  : _feed == _Feed.saved
                                      ? context.t('Posts you bookmark appear here.')
                                      : context.t('No posts yet. Share the first sign!'),
                            );
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                            itemCount: posts.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => PostCard(
                              post: posts[i],
                              onChanged: () => setState(() => _load(force: true)),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }
}

/// Asks for the server address (phone app only).
Future<void> _askServer(BuildContext context, WidgetRef ref) async {
  final c = TextEditingController(text: ref.read(communityServerProvider) ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.t('Server address')),
      content: TextField(controller: c, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: '192.168.0.10:8080')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Save'))),
      ],
    ),
  );
  if (ok == true) ref.read(communityServerProvider.notifier).set(c.text);
  c.dispose();
}

/// No community server comes with this build: say so, without asking the
/// learner for an address.
class _NotOpen extends StatelessWidget {
  const _NotOpen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.forum_outlined, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: 12),
          Text(context.t("The community isn't open yet"), textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(context.t('Sharing signs with other learners is coming soon.'), textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        ]),
      ),
    );
  }
}

class _ServerSetup extends ConsumerStatefulWidget {
  const _ServerSetup({required this.onSaved});

  final VoidCallback onSaved;

  @override
  ConsumerState<_ServerSetup> createState() => _ServerSetupState();
}

class _ServerSetupState extends ConsumerState<_ServerSetup> {
  final _c = TextEditingController();
  bool _bad = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
          Icon(Icons.dns_outlined, size: 48, color: theme.colorScheme.primary),
          const SizedBox(height: 12),
          Text(context.t('Connect to the community server'), textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(context.t('Enter the address shown when the server starts, for example 192.168.0.10:8080.'),
              textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _c,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: context.t('Server address'),
              errorText: _bad ? context.t('Enter an address like 192.168.0.10:8080.') : null,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              final ok = ref.read(communityServerProvider.notifier).set(_c.text);
              setState(() => _bad = !ok);
              if (ok) widget.onSaved();
            },
            child: Text(context.t('Connect')),
          ),
        ]),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Scrollable so pull-to-refresh works on empty and error states too.
    return ListView(padding: const EdgeInsets.all(32), children: [
      const SizedBox(height: 40),
      Icon(icon, size: 48, color: theme.colorScheme.outline),
      const SizedBox(height: 12),
      Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
      if (action != null) ...[const SizedBox(height: 8), Center(child: action!)],
    ]);
  }
}

/// A post in the feed: photo, the text and meaning, author, date, region,
/// likes, comments, bookmark and the word book star.
class PostCard extends ConsumerWidget {
  const PostCard({super.key, required this.post, required this.onChanged});

  final Post post;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PostPage(postId: post.id, initial: post)));
          if (changed == true) onChanged();
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(aspectRatio: 4 / 3, child: PostImage(url: post.imageUrl)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 4, 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(post.text, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  if (post.meaning.isNotEmpty) Text(post.meaning, style: theme.textTheme.bodyLarge),
                ]),
              ),
              WordStarButton(id: 'post:${post.id}', entry: () => wordFromPost(post)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(children: [
              Expanded(
                child: Text(
                  [post.author, postDate(post.created), if (post.region != null) post.region!].join(' · '),
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(post.liked ? Icons.favorite : Icons.favorite_border, size: 16, color: post.liked ? Colors.red : theme.colorScheme.outline),
              const SizedBox(width: 3),
              Text('${post.likes}', style: theme.textTheme.labelMedium),
              const SizedBox(width: 10),
              Icon(Icons.mode_comment_outlined, size: 16, color: theme.colorScheme.outline),
              const SizedBox(width: 3),
              Text('${post.comments}', style: theme.textTheme.labelMedium),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A community photo, shown whole.
class PostImage extends StatelessWidget {
  const PostImage({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerHigh,
      child: Image.network(
        url,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, p) => p == null ? child : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        errorBuilder: (context, error, stack) => Center(child: Icon(Icons.image_not_supported_outlined, color: scheme.outline)),
      ),
    );
  }
}
