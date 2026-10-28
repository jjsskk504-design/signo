import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../l10n/strings.dart';
import '../../theme.dart';
import '../../widgets/word_widgets.dart';
import '../wordbook_review_page.dart';
import 'community_page.dart' show confirmDeletePost;
import 'community_widgets.dart';
import 'login_page.dart';

/// One post: who wrote it and when, the kind of post, the poster's words,
/// the photo, the sign's text and meaning (to save to the word book or
/// study with), likes, saving, views, and the comments with a box to add
/// one. Opening it counts a view. Pops with true when something changed,
/// so the feed reloads. [comment] puts the cursor in the comment box.
class PostPage extends ConsumerStatefulWidget {
  const PostPage({super.key, required this.postId, this.initial, this.comment = false});

  final int postId;
  final Post? initial;
  final bool comment;

  @override
  ConsumerState<PostPage> createState() => _PostPageState();
}

class _PostPageState extends ConsumerState<PostPage> {
  Post? _post;
  List<Comment>? _comments;
  Object? _error;
  bool _changed = false;
  bool _sending = false;
  final _comment = TextEditingController();
  final _commentFocus = FocusNode();

  CommunityApi get _api => ref.read(communityApiProvider)!;

  @override
  void initState() {
    super.initState();
    _post = widget.initial;
    _load(count: true);
    if (widget.comment) WidgetsBinding.instance.addPostFrameCallback((_) => _commentFocus.requestFocus());
  }

  @override
  void dispose() {
    _comment.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  /// The post and its comments; the first time, counting this view.
  Future<void> _load({bool count = false}) async {
    try {
      final results = await Future.wait([count ? _api.viewPost(widget.postId) : _api.post(widget.postId), _api.comments(widget.postId)]);
      if (!mounted) return;
      setState(() {
        _post = results[0] as Post;
        _comments = results[1] as List<Comment>;
        _error = null;
        if (count) _changed = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String key) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(context.t(key))));

  Future<void> _guard(Future<void> Function() action) async {
    if (!await ensureSignedIn(context, ref) || !mounted) return;
    try {
      await action();
      _changed = true;
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _toggleLike() => _guard(() async {
        final p = await _api.setLiked(widget.postId, !_post!.liked);
        if (mounted) setState(() => _post = p.copyWith(views: _post?.views));
      });

  Future<void> _toggleSave() => _guard(() async {
        final p = await _api.setSaved(widget.postId, !_post!.saved);
        if (mounted) {
          setState(() => _post = p.copyWith(views: _post?.views));
          _say(p.saved ? 'Post saved' : 'Removed from saved posts');
        }
      });

  Future<void> _send() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    await _guard(() async {
      final c = await _api.addComment(widget.postId, text);
      _comment.clear();
      if (mounted) {
        setState(() {
          _comments = [...?_comments, c];
          _post = _post?.copyWith(comments: _comments!.length);
        });
      }
    });
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _deleteComment(Comment c) => _guard(() async {
        await _api.deleteComment(c.id);
        if (mounted) {
          setState(() {
            _comments = [for (final x in _comments!) if (x.id != c.id) x];
            _post = _post?.copyWith(comments: _comments!.length);
          });
        }
      });

  Future<void> _deletePost() async {
    if (!await confirmDeletePost(context) || !mounted) return;
    try {
      await _api.deletePost(widget.postId);
      if (mounted) Navigator.of(context).pop(true);
    } on CommunityError catch (e) {
      if (mounted) _say(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _post;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final signedIn = ref.watch(accountProvider) != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.t('Post')),
          actions: [
            if (p != null)
              PopupMenuButton<String>(
                key: const ValueKey('post-page-menu'),
                tooltip: context.t('More'),
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (v) => v == 'delete' ? _deletePost() : _toggleSave(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'save', child: Text(context.t(p.saved ? 'Remove from saved posts' : 'Save post'))),
                  if (p.mine) PopupMenuItem(value: 'delete', child: Text(context.t('Delete'))),
                ],
              ),
          ],
        ),
        body: p == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator()
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(context.t(_error is CommunityError ? (_error as CommunityError).message : 'Something went wrong. Try again.')),
                        TextButton(onPressed: () => _load(), child: Text(context.t('Retry'))),
                      ]),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(children: [
                    Expanded(
                      child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), children: [
                        // Who, when, what kind.
                        Row(children: [
                          MemberAvatar(name: p.author, size: 48, imageUrl: p.authorAvatar),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(isGoneAuthor(p.author) ? context.t('Deleted account') : p.author, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                              Text([timeAgo(context, p.created), if (p.region != null) p.region!].join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ]),
                          ),
                          CategoryBadge(p.category),
                        ]),
                        const SizedBox(height: 14),
                        if (p.body.isNotEmpty) ...[
                          Text(p.body, key: const ValueKey('post-words'), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, height: 1.45)),
                          const SizedBox(height: 14),
                        ],
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: AspectRatio(aspectRatio: 4 / 3, child: PostImage(url: p.imageUrl)),
                        ),
                        if (p.text.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _SignNote(post: p),
                        ],
                        const SizedBox(height: 8),
                        // Likes, comments, views; saving.
                        Row(children: [
                          PostCount(
                            key: const ValueKey('like'),
                            icon: p.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: p.liked ? const Color(0xFFFF5C6C) : null,
                            count: p.likes,
                            label: context.t('Likes'),
                            onTap: _toggleLike,
                          ),
                          const SizedBox(width: 10),
                          PostCount(
                            icon: Icons.chat_bubble_outline_rounded,
                            count: p.comments,
                            label: context.t('Comments'),
                            onTap: () => _commentFocus.requestFocus(),
                          ),
                          const SizedBox(width: 10),
                          PostCount(key: const ValueKey('views'), icon: Icons.visibility_outlined, count: p.views, label: context.t('Views')),
                          const Spacer(),
                          IconButton(
                            key: const ValueKey('save'),
                            tooltip: context.t(p.saved ? 'Remove from saved posts' : 'Save post'),
                            onPressed: _toggleSave,
                            icon: Icon(p.saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, color: p.saved ? scheme.primary : null),
                          ),
                        ]),
                        Divider(color: scheme.onSurface.withValues(alpha: .1)),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(context.t('Comments · {n}', {'n': p.comments}), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                        ),
                        if (_comments == null)
                          const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
                        else if (_comments!.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(context.t('No comments yet.'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                          )
                        else
                          for (final c in _comments!)
                            Padding(
                              key: ValueKey('comment-${c.id}'),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                MemberAvatar(name: c.author, size: 36, imageUrl: c.authorAvatar),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text.rich(TextSpan(children: [
                                      TextSpan(text: c.author, style: const TextStyle(fontWeight: FontWeight.w800)),
                                      TextSpan(text: '  ${timeAgo(context, c.created)}', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
                                    ])),
                                    const SizedBox(height: 2),
                                    Text(c.body, style: theme.textTheme.bodyLarge),
                                  ]),
                                ),
                                if (c.mine)
                                  IconButton(
                                    tooltip: context.t('Delete'),
                                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                                    onPressed: () => _deleteComment(c),
                                  ),
                              ]),
                            ),
                      ]),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                        child: Row(children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('comment-field'),
                              controller: _comment,
                              focusNode: _commentFocus,
                              maxLength: 500,
                              minLines: 1,
                              maxLines: 3,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _send(),
                              decoration: InputDecoration(
                                hintText: context.t(signedIn ? 'Write a comment' : 'Sign in to comment'),
                                counterText: '',
                                isDense: true,
                                filled: true,
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            key: const ValueKey('comment-send'),
                            tooltip: context.t('Send'),
                            style: IconButton.styleFrom(backgroundColor: AppTheme.lime, foregroundColor: AppTheme.onLime, minimumSize: const Size.square(48)),
                            onPressed: _sending ? null : _send,
                            icon: const Icon(Icons.send_rounded),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
      ),
    );
  }
}

/// The text on the sign and its meaning, with the word book star and a way
/// to study with this photo.
class _SignNote extends StatelessWidget {
  const _SignNote({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 8),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.onSurface.withValues(alpha: .1)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.t('On the sign'), style: theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
              Text(post.text, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              if (post.meaning.isNotEmpty) Text(post.meaning, style: theme.textTheme.titleMedium),
            ]),
          ),
          WordStarButton(id: 'post:${post.id}', entry: () => wordFromPost(post)),
        ]),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WordbookReviewPage(words: [wordFromPost(post)]))),
          icon: const Icon(Icons.school_outlined),
          label: Text(context.t('Study with this photo')),
        ),
      ]),
    );
  }
}
