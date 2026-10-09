import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../community/community_api.dart';
import '../../../community/community_state.dart';
import '../../../l10n/strings.dart';
import '../../widgets/word_widgets.dart';
import '../wordbook_review_page.dart';
import 'community_page.dart';
import 'login_page.dart';

/// One post with its comments: like, bookmark, save the word, study with
/// this photo, comment, and delete your own post or comments. Pops with
/// true when something changed, so the feed reloads.
class PostPage extends ConsumerStatefulWidget {
  const PostPage({super.key, required this.postId, this.initial});

  final int postId;
  final Post? initial;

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

  CommunityApi get _api => ref.read(communityApiProvider)!;

  @override
  void initState() {
    super.initState();
    _post = widget.initial;
    _load();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([_api.post(widget.postId), _api.comments(widget.postId)]);
      if (!mounted) return;
      setState(() {
        _post = results[0] as Post;
        _comments = results[1] as List<Comment>;
        _error = null;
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
        if (mounted) setState(() => _post = p);
      });

  Future<void> _toggleSave() => _guard(() async {
        final p = await _api.setSaved(widget.postId, !_post!.saved);
        if (mounted) {
          setState(() => _post = p);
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
          _post = _post == null ? null : _withComments(_post!, _comments!.length);
        });
      }
    });
    if (mounted) setState(() => _sending = false);
  }

  Post _withComments(Post p, int n) => Post(
        id: p.id, text: p.text, meaning: p.meaning, region: p.region, imageUrl: p.imageUrl, created: p.created,
        author: p.author, likes: p.likes, comments: n, liked: p.liked, saved: p.saved, mine: p.mine,
      );

  Future<void> _deleteComment(Comment c) => _guard(() async {
        await _api.deleteComment(c.id);
        if (mounted) {
          setState(() {
            _comments = [for (final x in _comments!) if (x.id != c.id) x];
            _post = _post == null ? null : _withComments(_post!, _comments!.length);
          });
        }
      });

  Future<void> _deletePost() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('Delete this post?')),
        content: Text(ctx.t('The photo, likes and comments are deleted for good.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.t('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.t('Delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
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
    final signedIn = ref.watch(accountProvider) != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(p?.text ?? ''),
          actions: [
            if (p != null && p.mine)
              IconButton(tooltip: context.t('Delete'), icon: const Icon(Icons.delete_outline), onPressed: _deletePost),
          ],
        ),
        body: p == null
            ? Center(
                child: _error == null
                    ? const CircularProgressIndicator()
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(context.t(_error is CommunityError ? (_error as CommunityError).message : 'Something went wrong. Try again.')),
                        TextButton(onPressed: _load, child: Text(context.t('Retry'))),
                      ]),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(children: [
                    Expanded(
                      child: ListView(padding: const EdgeInsets.only(bottom: 16), children: [
                        AspectRatio(aspectRatio: 4 / 3, child: PostImage(url: p.imageUrl)),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(p.text, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                                if (p.meaning.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(p.meaning, style: theme.textTheme.titleMedium),
                                ],
                                const SizedBox(height: 6),
                                Text([p.author, postDate(p.created), if (p.region != null) p.region!].join(' · '), style: theme.textTheme.bodySmall),
                              ]),
                            ),
                            WordStarButton(id: 'post:${p.id}', entry: () => wordFromPost(p)),
                          ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Wrap(spacing: 4, children: [
                            TextButton.icon(
                              key: const ValueKey('like'),
                              onPressed: _toggleLike,
                              icon: Icon(p.liked ? Icons.favorite : Icons.favorite_border, color: p.liked ? Colors.red : null),
                              label: Text(context.t('Like · {n}', {'n': p.likes})),
                            ),
                            TextButton.icon(
                              onPressed: _toggleSave,
                              icon: Icon(p.saved ? Icons.bookmark : Icons.bookmark_border),
                              label: Text(context.t(p.saved ? 'Saved' : 'Save post')),
                            ),
                            TextButton.icon(
                              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                builder: (_) => WordbookReviewPage(words: [wordFromPost(p)]),
                              )),
                              icon: const Icon(Icons.school_outlined),
                              label: Text(context.t('Study with this photo')),
                            ),
                          ]),
                        ),
                        const Divider(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Text(context.t('Comments · {n}', {'n': p.comments}), style: theme.textTheme.titleMedium),
                        ),
                        if (_comments == null)
                          const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
                        else if (_comments!.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(context.t('No comments yet.'), style: theme.textTheme.bodyMedium),
                          )
                        else
                          for (final c in _comments!)
                            ListTile(
                              title: Text(c.body),
                              subtitle: Text('${c.author} · ${postDate(c.created)}'),
                              trailing: c.mine
                                  ? IconButton(tooltip: context.t('Delete'), icon: const Icon(Icons.delete_outline), onPressed: () => _deleteComment(c))
                                  : null,
                            ),
                      ]),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                        child: Row(children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('comment-field'),
                              controller: _comment,
                              maxLength: 500,
                              minLines: 1,
                              maxLines: 3,
                              decoration: InputDecoration(
                                hintText: context.t(signedIn ? 'Write a comment' : 'Sign in to comment'),
                                counterText: '',
                                isDense: true,
                                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: context.t('Send'),
                            onPressed: _sending ? null : _send,
                            icon: const Icon(Icons.send),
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
