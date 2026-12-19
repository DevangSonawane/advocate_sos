import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/feed_service.dart';
import '../../data/api/pager.dart';
import 'person_widgets.dart';
import 'post_widgets.dart';

/// One post with its comments, oldest first (`GET /v1/posts/{id}`).
class PostScreen extends StatefulWidget {
  const PostScreen({super.key, required this.postId, this.initial, this.comment = false});
  final String postId;
  final FeedPost? initial;

  /// Open with the keyboard up.
  final bool comment;
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  late FeedPost? p = widget.initial;
  Object? error;
  final input = TextEditingController();
  String? inputError;
  bool sending = false;

  /// My new comments, shown last until their page is loaded.
  final _added = <PostComment>[];
  final _deleted = <String>{};

  final svc = FeedService.instance;
  late final pager = Pager<PostComment>((c) => svc.comments(widget.postId, cursor: c));
  late final StreamSubscription<PostChange> _sub;

  @override
  void initState() {
    super.initState();
    _sub = svc.changes.listen((c) {
      if (!mounted) return;
      if (c.blocked != null) {
        pager.replaceWhere((x) => x.author.id == c.blocked, (_) => null);
        if (p?.author.id == c.blocked) _gone();
      } else if (c.id == widget.postId) {
        c.post == null ? _gone() : setState(() => p = c.post);
      }
    });
    input.addListener(() => setState(() => inputError = null));
    _load();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _sub.cancel();
    pager.dispose();
    input.dispose();
    super.dispose();
  }

  void _gone() => setState(() {
        p = null;
        error = ApiException('POST_GONE', 'This post isn\'t available any more.', status: 404);
      });

  Future<void> _load() async {
    if (error != null) setState(() => error = null);
    try {
      svc.announce(widget.postId, await svc.post(widget.postId));
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 404) {
        svc.announce(widget.postId, null);
      } else if (p == null) {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted && p == null) setState(() => error = e);
    }
  }

  void _count(int by) {
    if (p case final FeedPost x) svc.announce(x.id, x.copyWith(commentCount: (x.commentCount + by).clamp(0, 1 << 31)));
  }

  Future<void> _send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending || !requireVerified(context)) return;
    setState(() => sending = true);
    try {
      final c = await svc.comment(widget.postId, text);
      if (!mounted) return;
      _added.add(c);
      input.clear();
      _count(1);
    } on ApiException catch (e) {
      if (!mounted) return;
      // What the server won't accept is said as it is, next to the text.
      e.status == 422 || e.status == 400 ? setState(() => inputError = e.fields['body'] ?? e.message) : showApiError(context, e);
      if (e.status == 404) _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _delete(PostComment c) async {
    if (!requireVerified(context)) return;
    if (!await confirm(context, title: 'Delete this comment?', message: c.mine ? 'It is removed for everyone.' : '${c.author.name}\'s comment is removed for everyone.') || !mounted) return;
    try {
      await svc.deleteComment(c.id);
    } on ApiException catch (e) {
      if (e.status != 404) {
        if (mounted) showApiError(context, e);
        return;
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    if (!mounted || !_deleted.add(c.id)) return;
    _added.removeWhere((x) => x.id == c.id);
    pager.replaceWhere((x) => x.id == c.id, (_) => null);
    _count(-1);
  }

  Future<void> _more(PostComment c) async {
    final a = await showAppSheet<String>(
      context,
      title: 'Comment',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: GroupedList(inset: 52, children: [
            if (c.canDelete) VerifiedGate(child: ListRow(leading: const Icon(LucideIcons.trash2, size: 20, color: AppColors.oxblood), title: 'Delete', chevron: false, onTap: () => Navigator.of(ctx).pop('delete'))),
            if (!c.mine) VerifiedGate(child: ListRow(leading: const Icon(LucideIcons.flag, size: 20, color: AppColors.oxblood), title: 'Report to moderators', chevron: false, onTap: () => Navigator.of(ctx).pop('report'))),
          ]),
        ),
      ),
    );
    if (!mounted) return;
    if (a == 'delete') await _delete(c);
    if (a == 'report' && mounted) await reportContent(context, 'Report this comment', (r, n) => svc.reportComment(c.id, r, note: n));
  }

  Widget _comment(PostComment c) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(onTap: () => openPerson(context, c.author.id), child: Avatar(c.author.name, size: 32, photoUrl: c.author.photoUrl, verified: c.author.verified)),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              onLongPress: () => _more(c),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 6, 12),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(c.author.name, style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    Text(Fmt.ago(c.createdAt), style: AppText.caption),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _more(c),
                      child: const Padding(padding: EdgeInsets.fromLTRB(10, 4, 6, 4), child: Icon(LucideIcons.ellipsis, size: 16, color: AppColors.ink3, semanticLabel: 'Comment options')),
                    ),
                  ]),
                  const SizedBox(height: 3),
                  Padding(padding: const EdgeInsets.only(right: 6), child: Text(c.body, style: AppText.bodySm.copyWith(color: AppColors.ink))),
                  if (c.underReview) ...[const SizedBox(height: 8), const Pill('Under review', tone: Tone.amber, icon: LucideIcons.hourglass)],
                ]),
              ),
            ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final x = p;
    return Scaffold(
      appBar: const TopBar(title: 'Post'),
      body: x == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : Column(children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: pager,
                  builder: (context, _) {
                    final extra = [for (final c in _added) if (!pager.items.any((i) => i.id == c.id)) c];
                    return PagedList<PostComment>(
                      pager: pager,
                      fullWidth: true,
                      bottom: Space.md,
                      onRefresh: _load,
                      header: [
                        const SizedBox(height: Space.xs),
                        PostCard(p: x, full: true, onComment: () {}),
                        const SectionHeader('Comments', padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm)),
                      ],
                      empty: extra.isEmpty ? 'No comments yet' : 'Just yours so far',
                      emptyIcon: LucideIcons.messageCircle,
                      builder: (context, c) => _comment(c),
                      footer: [if (pager.hasMore && !pager.loading) Center(child: TextLink('Show more comments', onTap: pager.more)), const SizedBox(height: Space.sm), for (final c in extra) _comment(c)],
                    );
                  },
                ),
              ),
              if (!x.underReview) VerifiedGate(child: _composer()),
            ]),
    );
  }

  Widget _composer() {
    final left = commentMaxChars - input.text.length;
    final can = input.text.trim().isNotEmpty && left >= 0 && !sending;
    return Container(
      decoration: const BoxDecoration(color: AppColors.paper, border: Border(top: BorderSide(color: AppColors.line))),
      padding: EdgeInsets.fromLTRB(Space.gutter, 10, Space.gutter, 10 + MediaQuery.paddingOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (inputError != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(inputError!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 42),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(21), border: Border.all(color: inputError == null ? AppColors.line : AppColors.oxblood)),
              child: TextField(
                controller: input,
                autofocus: widget.comment,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                style: AppText.body.copyWith(color: AppColors.ink, height: 1.35),
                decoration: InputDecoration(isDense: true, border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 10), hintText: 'Add a comment', hintStyle: AppText.body.copyWith(color: AppColors.ink4)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Opacity(
            opacity: can ? 1 : 0.4,
            child: Pressable(
              onTap: can ? _send : null,
              child: Container(width: 42, height: 42, decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle), child: const Icon(LucideIcons.arrowUp, size: 18, color: Colors.white, semanticLabel: 'Send')),
            ),
          ),
        ]),
        if (left < 100) Padding(padding: const EdgeInsets.only(top: 6), child: Text(left >= 0 ? '$left left' : '${-left} over the limit', style: AppText.caption.copyWith(color: left < 0 ? AppColors.oxblood : AppColors.ink3))),
      ]),
    );
  }
}
