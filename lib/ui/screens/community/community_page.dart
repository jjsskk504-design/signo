import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../community/region_locator.dart' show regions;
import '../../../l10n/strings.dart';
import '../../theme.dart';
import '../../widgets/section_tabs.dart';
import 'community_widgets.dart';
import 'delete_account_page.dart';
import 'login_page.dart';
import 'new_post_page.dart';
import 'post_page.dart';

export 'community_widgets.dart' show postDate, wordFromPost, PostImage;

enum _Feed { all, saved, mine }

/// The sign photo community: a banner asking people to share and help, the
/// kinds of post (all, questions, calls for help, information, chat), the
/// posts with who wrote them and when, their photo, likes, comments and
/// views, and a button to write one. Sorting, saved and own posts, regions
/// and the account are under the filter button. Anyone can browse; members
/// post, like, comment and save. As a tab, [onStudy] opens the study tab.
class CommunityPage extends ConsumerStatefulWidget {
  const CommunityPage({super.key, this.onStudy, this.active = true});

  final VoidCallback? onStudy;

  /// Whether the page is on screen: as a tab it waits to be opened before
  /// asking the server for posts (the app starts without that request).
  final bool active;

  @override
  ConsumerState<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends ConsumerState<CommunityPage> {
  PostCategory? _category;
  PostSort _sort = PostSort.latest;
  _Feed _feed = _Feed.all;
  String? _region;
  bool _searching = false;
  final _query = TextEditingController();

  List<Post>? _posts;
  Object? _error;
  bool _loading = false;
  Object? _loadedFor;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final api = ref.read(communityApiProvider);
    final key = (_category, _sort, _feed, _region, api?.base, api?.token);
    if (!force && key == _loadedFor) return;
    _loadedFor = key;
    if (api == null) return;
    if (_feed != _Feed.all && api.token == null) {
      setState(() {
        _posts = const [];
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final posts = await api.posts(sort: _sort, region: _region, category: _category, saved: _feed == _Feed.saved, mine: _feed == _Feed.mine);
      if (!mounted || key != _loadedFor) return;
      setState(() {
        _posts = posts;
        _error = null;
      });
    } catch (e) {
      if (mounted && key == _loadedFor) setState(() => _error = e);
    } finally {
      if (mounted && key == _loadedFor) setState(() => _loading = false);
    }
  }

  void _set(VoidCallback change) {
    setState(change);
    _load();
  }

  void _replace(Post p) => setState(() => _posts = [for (final x in _posts ?? const <Post>[]) x.id == p.id ? p : x]);

  void _say(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(context.t(key))));

  Future<void> _write() async {
    if (!await ensureSignedIn(context, ref) || !mounted) return;
    final posted = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => NewPostPage(category: _category)));
    if (posted == true && mounted) {
      setState(() {
        _sort = PostSort.latest;
        _feed = _Feed.all;
      });
      _load(force: true);
    }
  }

  Future<void> _open(Post p, {bool comment = false}) async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => PostPage(postId: p.id, initial: p, comment: comment)));
    // Its views, likes or comments changed, or it was deleted.
    if (mounted) _load(force: true);
  }

  Future<void> _like(Post p) async {
    if (!await ensureSignedIn(context, ref) || !mounted) return;
    try {
      _replace(await ref.read(communityApiProvider)!.setLiked(p.id, !p.liked));
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _save(Post p) async {
    if (!await ensureSignedIn(context, ref) || !mounted) return;
    try {
      final saved = await ref.read(communityApiProvider)!.setSaved(p.id, !p.saved);
      _replace(saved);
      if (mounted) _say(saved.saved ? 'Post saved' : 'Removed from saved posts');
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _delete(Post p) async {
    final ok = await confirmDeletePost(context);
    if (!ok || !mounted) return;
    try {
      await ref.read(communityApiProvider)!.deletePost(p.id);
      if (mounted) setState(() => _posts = [for (final x in _posts ?? const <Post>[]) if (x.id != p.id) x]);
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _filters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _FilterSheet(
        sort: _sort,
        feed: _feed,
        region: _region,
        onSort: (v) => _set(() => _sort = v),
        onFeed: (v) => _set(() => _feed = v),
        onRegion: (v) => _set(() => _region = v),
        onAccountChanged: () => _load(force: true),
      ),
    );
  }

  /// The posts to show: those loaded, narrowed by the search words.
  List<Post> get _shown {
    final words = _query.text.trim().toLowerCase();
    final posts = _posts ?? const <Post>[];
    if (words.isEmpty) return posts;
    return [
      for (final p in posts)
        if ([p.body, p.text, p.meaning, p.author].any((s) => s.toLowerCase().contains(words))) p,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.watch(communityApiProvider);
    ref.watch(accountProvider);
    // The first load once on screen, and again when the server or the
    // account changes.
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final scheme = Theme.of(context).colorScheme;
    final tab = widget.onStudy != null;
    final filters = _FiltersButton(on: _sort != PostSort.latest || _feed != _Feed.all || _region != null, onPressed: _filters);
    final header = tab
        ? SectionHeader(
            title: context.t('Community'),
            community: true,
            onSelect: (community) {
              if (!community) widget.onStudy!();
            },
            actions: [
              filters,
              const SizedBox(width: 6),
              HeaderButton(
                key: const ValueKey('community-search'),
                icon: _searching ? Icons.close_rounded : Icons.search_rounded,
                tooltip: context.t('Search posts'),
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _query.clear();
                }),
              ),
            ],
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
            child: Row(children: [
              const BackButton(),
              Expanded(child: Text(context.t('Community'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
              filters,
              const SizedBox(width: 6),
              HeaderButton(
                key: const ValueKey('community-search'),
                icon: _searching ? Icons.close_rounded : Icons.search_rounded,
                tooltip: context.t('Search posts'),
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _query.clear();
                }),
              ),
            ]),
          );

    return Scaffold(
      backgroundColor: tab ? Colors.transparent : scheme.surface,
      floatingActionButton: api == null
          ? null
          : Padding(
              // Above the tab bar and its camera.
              padding: EdgeInsets.only(bottom: tab ? 78 : 0),
              child: FloatingActionButton(
                key: const ValueKey('community-write'),
                tooltip: context.t('Write a post'),
                shape: const CircleBorder(),
                backgroundColor: AppTheme.lime,
                foregroundColor: AppTheme.onLime,
                onPressed: _write,
                child: const Icon(Icons.add_rounded, size: 34),
              ),
            ),
      body: DecoratedBox(
        decoration: AppTheme.page(scheme),
        child: SafeArea(
          bottom: !tab,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(children: [
                header,
                Expanded(
                  child: api == null
                      ? (ref.watch(serverSetupAllowedProvider) ? _ServerSetup(onSaved: () => _load(force: true)) : const _NotOpen())
                      : RefreshIndicator(onRefresh: () => _load(force: true), child: _feedList(context, tab)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _feedList(BuildContext context, bool tab) {
    final account = ref.read(accountProvider);
    final shown = _shown;
    final children = <Widget>[
      if (_searching)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            key: const ValueKey('community-query'),
            controller: _query,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: context.t('Search posts'),
              prefixIcon: const Icon(Icons.search_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(99)),
              isDense: true,
            ),
          ),
        ),
      _Banner(onTap: _write),
      const SizedBox(height: 16),
      _CategoryRow(selected: _category, onSelect: (c) => _set(() => _category = c)),
      if (_sort != PostSort.latest || _feed != _Feed.all || _region != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            if (_sort == PostSort.popular) _ActiveFilter(label: context.t('Popular'), onClear: () => _set(() => _sort = PostSort.latest)),
            if (_feed == _Feed.saved) _ActiveFilter(label: context.t('Saved'), onClear: () => _set(() => _feed = _Feed.all)),
            if (_feed == _Feed.mine) _ActiveFilter(label: context.t('My posts'), onClear: () => _set(() => _feed = _Feed.all)),
            if (_region != null) _ActiveFilter(label: _region!, onClear: () => _set(() => _region = null)),
          ]),
        ),
      const SizedBox(height: 14),
    ];
    if (_error != null && _posts == null) {
      final e = _error;
      children.add(_Message(
        icon: Icons.cloud_off_outlined,
        text: context.t(e is CommunityError ? e.message : const CommunityError('server_error').message),
        action: TextButton(onPressed: () => _load(force: true), child: Text(context.t('Retry'))),
      ));
    } else if (_posts == null) {
      children.add(const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())));
    } else if (shown.isEmpty) {
      final needLogin = _feed != _Feed.all && account == null;
      children.add(_Message(
        icon: Icons.photo_library_outlined,
        text: _query.text.trim().isNotEmpty
            ? context.t('No posts match your search.')
            : needLogin
                ? context.t('Sign in to see your saved posts and your own posts.')
                : _feed == _Feed.saved
                    ? context.t('Posts you bookmark appear here.')
                    : _category != null
                        ? context.t('No {category} posts yet. Be the first to write one!', {'category': context.t(_category!.label)})
                        : context.t('No posts yet. Share the first sign!'),
      ));
    } else {
      for (final p in shown) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: PostCard(
            post: p,
            onOpen: () => _open(p),
            onComment: () => _open(p, comment: true),
            onLike: () => _like(p),
            onSave: () => _save(p),
            onDelete: p.mine ? () => _delete(p) : null,
          ),
        ));
      }
    }
    if (_loading && _posts != null) children.insert(0, const LinearProgressIndicator(minHeight: 2));
    return ListView(
      key: const ValueKey('community-feed'),
      physics: const AlwaysScrollableScrollPhysics(),
      // Room under the last post for the write button and the tab bar.
      padding: EdgeInsets.fromLTRB(16, 4, 16, tab ? 170 : 96),
      children: children,
    );
  }
}

/// Asks whether to delete a post, for good.
Future<bool> confirmDeletePost(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Delete this post?')),
        content: Text(ctx.t('The photo, likes and comments are deleted for good.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Delete'))),
        ],
      ),
    ) ==
    true;

/// "간판 사진을 공유하고 서로 도와보세요!" on lime-green glass, with a phone
/// holding a sign and a question mark; tapping it writes a post.
class _Banner extends StatelessWidget {
  const _Banner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(26);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3E9B3A), Color(0xFF1F6A2C), Color(0xFF14481F)]),
          border: Border.all(color: AppTheme.lime.withValues(alpha: .55), width: 1.4),
          boxShadow: [BoxShadow(color: AppTheme.lime.withValues(alpha: .18), blurRadius: 22)],
        ),
        child: InkWell(
          key: const ValueKey('community-banner'),
          borderRadius: radius,
          onTap: onTap,
          child: LayoutBuilder(builder: (context, box) {
            final art = box.maxWidth >= 340;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
              child: Row(children: [
                const _Bubbles(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.t('Share sign photos and help each other!'),
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900, height: 1.35)),
                    const SizedBox(height: 6),
                    Text(context.t("Post a sign you can't read, and many people will help."),
                        style: theme.textTheme.bodySmall?.copyWith(color: Colors.white.withValues(alpha: .85), height: 1.4)),
                  ]),
                ),
                if (art) ...[const SizedBox(width: 10), const _PhoneArt()],
              ]),
            );
          }),
        ),
      ),
    );
  }
}

/// Two speech bubbles, one with dots: people talking.
class _Bubbles extends StatelessWidget {
  const _Bubbles();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 54,
        height: 58,
        child: Stack(children: [
          Container(
            width: 44,
            height: 38,
            decoration: BoxDecoration(color: AppTheme.lime, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: const Text('• •', style: TextStyle(color: Color(0xFF1F4A16), fontWeight: FontWeight.w900, fontSize: 16, height: 1)),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 26,
              height: 24,
              decoration: BoxDecoration(color: const Color(0xFF7DD44E), borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: const Text('••', style: TextStyle(color: Color(0xFF1F4A16), fontSize: 10, height: 1)),
            ),
          ),
        ]),
      );
}

/// A phone showing a sign photo, a little tilted, with a question bubble.
class _PhoneArt extends StatelessWidget {
  const _PhoneArt();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 92,
        height: 96,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 4,
            top: 6,
            child: Transform.rotate(
              angle: .12,
              child: Container(
                width: 66,
                height: 88,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2421),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF9AA39D), width: 1.5),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 10, offset: Offset(2, 4))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset('assets/cards/notices/notice-geumyeon.jpg', fit: BoxFit.cover, excludeFromSemantics: true),
                ),
              ),
            ),
          ),
          Positioned(
            right: -2,
            top: -4,
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: const Text('?', style: TextStyle(color: Color(0xFF14180F), fontWeight: FontWeight.w900, fontSize: 18, height: 1.1)),
            ),
          ),
        ]),
      );
}

/// 전체, 질문, 도와주세요, 정보, 자유 as pills (scrolling sideways on the
/// narrowest phones).
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.selected, required this.onSelect});

  final PostCategory? selected;
  final ValueChanged<PostCategory?> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    Widget pill(PostCategory? c, String label) {
      final on = selected == c;
      return Padding(
        padding: EdgeInsets.only(right: c == PostCategory.values.last ? 0 : 6),
        child: Semantics(
          selected: on,
          button: true,
          child: Material(
            color: on ? (dark ? AppTheme.lime : scheme.primary) : (dark ? const Color(0xFF181F1A) : scheme.surfaceContainerHigh),
            shape: StadiumBorder(side: BorderSide(color: on ? Colors.transparent : scheme.onSurface.withValues(alpha: .12))),
            child: InkWell(
              key: ValueKey('category-${c?.name ?? 'all'}'),
              customBorder: const StadiumBorder(),
              onTap: () => onSelect(c),
              // All five side by side on a phone; sideways scrolling only on
              // the narrowest.
              child: Container(
                height: 42,
                constraints: const BoxConstraints(minWidth: 54),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                child: Text(context.t(label),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                      color: on ? (dark ? AppTheme.onLime : scheme.onPrimary) : scheme.onSurface,
                    )),
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        pill(null, 'All'),
        for (final c in PostCategory.values) pill(c, c.label),
      ]),
    );
  }
}

/// The feed's filters (sort, saved or own posts, region, account), with a
/// dot while any is on.
class _FiltersButton extends StatelessWidget {
  const _FiltersButton({required this.on, required this.onPressed});

  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Badge(
        isLabelVisible: on,
        smallSize: 10,
        backgroundColor: AppTheme.lime,
        child: HeaderButton(key: const ValueKey('community-filters'), icon: Icons.tune_rounded, tooltip: context.t('Filters'), onPressed: onPressed),
      );
}

/// A filter that is on, with a cross to turn it off.
class _ActiveFilter extends StatelessWidget {
  const _ActiveFilter({required this.label, required this.onClear});

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => InputChip(label: Text(label), onDeleted: onClear, deleteIcon: const Icon(Icons.close_rounded, size: 18));
}

/// Sorting, saved and own posts, the region, and the community account.
class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({
    required this.sort,
    required this.feed,
    required this.region,
    required this.onSort,
    required this.onFeed,
    required this.onRegion,
    required this.onAccountChanged,
  });

  final PostSort sort;
  final _Feed feed;
  final String? region;
  final ValueChanged<PostSort> onSort;
  final ValueChanged<_Feed> onFeed;
  final ValueChanged<String?> onRegion;
  final VoidCallback onAccountChanged;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late PostSort _sort = widget.sort;
  late _Feed _feed = widget.feed;
  late String? _region = widget.region;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final account = ref.watch(accountProvider);
    Widget head(String key) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(context.t(key), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.t('Filters'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          head('Sort'),
          SegmentedButton<PostSort>(
            key: const ValueKey('filter-sort'),
            segments: [
              ButtonSegment(value: PostSort.latest, label: Text(context.t('Latest'))),
              ButtonSegment(value: PostSort.popular, label: Text(context.t('Popular'))),
            ],
            selected: {_sort},
            onSelectionChanged: (s) {
              setState(() => _sort = s.first);
              widget.onSort(s.first);
            },
          ),
          head('Show'),
          SegmentedButton<_Feed>(
            key: const ValueKey('filter-feed'),
            segments: [
              ButtonSegment(value: _Feed.all, label: Text(context.t('All posts'))),
              ButtonSegment(value: _Feed.saved, label: Text(context.t('Saved'))),
              ButtonSegment(value: _Feed.mine, label: Text(context.t('My posts'))),
            ],
            selected: {_feed},
            onSelectionChanged: (s) {
              setState(() => _feed = s.first);
              widget.onFeed(s.first);
            },
          ),
          head('Region'),
          DropdownButtonFormField<String?>(
            key: const ValueKey('filter-region'),
            initialValue: _region,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
            items: [
              DropdownMenuItem(value: null, child: Text(context.t('All regions'))),
              for (final r in regions) DropdownMenuItem(value: r, child: Text(r)),
            ],
            onChanged: (r) {
              setState(() => _region = r);
              widget.onRegion(r);
            },
          ),
          head('Account'),
          if (account == null)
            FilledButton.tonal(
              key: const ValueKey('filter-sign-in'),
              onPressed: () async {
                await ensureSignedIn(context, ref);
                widget.onAccountChanged();
              },
              child: Text(context.t('Sign in')),
            )
          else ...[
            Row(children: [
              MemberAvatar(name: account.name, size: 36),
              const SizedBox(width: 10),
              Expanded(child: Text(context.t('Signed in as {name}', {'name': account.name}), style: theme.textTheme.bodyLarge)),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton(onPressed: () => makeNewRecoveryCode(context, ref), child: Text(context.t('New recovery code'))),
              OutlinedButton(
                key: const ValueKey('reset-email'),
                onPressed: () => manageResetEmail(context, ref),
                child: Text(context.t('Email for password reset')),
              ),
              if (!kIsWeb && ref.watch(serverSetupAllowedProvider))
                OutlinedButton(onPressed: () => _askServer(context, ref), child: Text(context.t('Server address'))),
              OutlinedButton(
                key: const ValueKey('filter-sign-out'),
                onPressed: () async {
                  await ref.read(accountProvider.notifier).signOut();
                  widget.onAccountChanged();
                },
                child: Text(context.t('Sign out')),
              ),
            ]),
            // Last, apart and in the warning colour: leaving the community.
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('filter-delete-account'),
                style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                icon: const Icon(Icons.person_remove_outlined, size: 18),
                label: Text(context.t('Delete account')),
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DeleteAccountPage()));
                  widget.onAccountChanged();
                },
              ),
            ),
          ],
        ]),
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 16),
      child: Column(children: [
        Icon(icon, size: 48, color: theme.colorScheme.outline),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        if (action != null) ...[const SizedBox(height: 8), action!],
      ]),
    );
  }
}

/// A post in the feed: the author's picture and name, how long ago, the
/// kind of post, its words, the photo on the right, and likes (a tap likes
/// it), comments and views; the ⋯ menu saves it, or deletes your own.
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, required this.onOpen, this.onComment, this.onLike, this.onSave, this.onDelete});

  final Post post;
  final VoidCallback onOpen;
  final VoidCallback? onComment;
  final VoidCallback? onLike;
  final VoidCallback? onSave;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(24);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: dark ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF161D18), Color(0xFF111713)]) : null,
          color: dark ? null : scheme.surfaceContainerLowest,
          borderRadius: radius,
          border: Border.all(color: scheme.onSurface.withValues(alpha: .09)),
        ),
        child: InkWell(
          key: ValueKey('post-${post.id}'),
          borderRadius: radius,
          onTap: onOpen,
          child: LayoutBuilder(builder: (context, box) {
            final thumb = box.maxWidth < 360 ? 92.0 : 128.0;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MemberAvatar(name: post.author, imageUrl: post.authorAvatar),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text(isGoneAuthor(post.author) ? context.t('Deleted account') : post.author,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      Container(width: 1, height: 12, margin: const EdgeInsets.symmetric(horizontal: 8), color: scheme.onSurface.withValues(alpha: .2)),
                      Flexible(
                        child: Text(timeAgo(context, post.created),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    CategoryBadge(post.category),
                    const SizedBox(height: 8),
                    Text(post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.4)),
                    if (post.body.isNotEmpty && post.text.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text([post.text, if (post.meaning.isNotEmpty) post.meaning].join(' · '),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 10, children: [
                      PostCount(
                        key: const ValueKey('post-like'),
                        icon: post.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: post.liked ? const Color(0xFFFF5C6C) : null,
                        count: post.likes,
                        label: context.t('Likes'),
                        onTap: onLike,
                      ),
                      PostCount(key: const ValueKey('post-comments'), icon: Icons.chat_bubble_outline_rounded, count: post.comments, label: context.t('Comments'), onTap: onComment),
                      PostCount(key: const ValueKey('post-views'), icon: Icons.visibility_outlined, count: post.views, label: context.t('Views')),
                    ]),
                  ]),
                ),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  SizedBox(
                    height: 32,
                    child: PopupMenuButton<String>(
                      key: const ValueKey('post-menu'),
                      tooltip: context.t('More'),
                      padding: EdgeInsets.zero,
                      icon: Icon(Icons.more_horiz_rounded, color: scheme.onSurfaceVariant),
                      onSelected: (v) => switch (v) {
                        'save' => onSave?.call(),
                        'delete' => onDelete?.call(),
                        _ => null,
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'save', child: Text(context.t(post.saved ? 'Remove from saved posts' : 'Save post'))),
                        if (onDelete != null) PopupMenuItem(value: 'delete', child: Text(context.t('Delete'))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(width: thumb, height: thumb * .82, child: PostImage(url: post.imageUrl, fit: BoxFit.cover)),
                    ),
                  ),
                ]),
              ]),
            );
          }),
        ),
      ),
    );
  }
}
