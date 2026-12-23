import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/feed_service.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/network_service.dart';
import '../../data/api/pager.dart';
import '../consultations/slot_form.dart' show askReport;
import 'network_lists.dart' show TagFeedScreen, PeopleScreen;
import 'person_widgets.dart';
import 'post_screen.dart';
import 'post_video.dart';

/// Photo links are short-lived: fetches the post again for fresh ones and
/// shows it everywhere. At most every 30 s per post.
final _refetched = <String, DateTime>{};
Future<void> refreshPostMedia(String postId) async {
  final last = _refetched[postId];
  if (last != null && DateTime.now().difference(last) < const Duration(seconds: 30)) return;
  _refetched[postId] = DateTime.now();
  try {
    FeedService.instance.announce(postId, await FeedService.instance.post(postId));
  } on ApiException catch (e) {
    if (e.status == 404) FeedService.instance.announce(postId, null);
  } catch (_) {}
}

Future<void> _guard(BuildContext context, Future<void> Function() f, {String? done}) async {
  if (!requireVerified(context)) return;
  try {
    await f();
    if (context.mounted && done != null) showToast(context, done);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

/// Asks why, then reports. [send] gets the reason and the note.
Future<void> reportContent(BuildContext context, String title, Future<void> Function(String reason, String note) send) async {
  if (!requireVerified(context)) return;
  final a = await askReport(context, title: title, reasons: postReportReasons);
  if (a == null || !context.mounted) return;
  await _guard(context, () => send(a.$1, a.$2), done: 'Reported. Thank you.');
}

/// Posts from [fetch], kept current with likes, deletes and new posts made
/// anywhere in the app.
class PostList extends StatefulWidget {
  const PostList({
    super.key,
    required this.fetch,
    required this.empty,
    this.emptyDetail,
    this.emptyIcon = LucideIcons.messageSquareText,
    this.header = const [],
    this.emptyAction,
    this.between,
    this.bottom,
    this.shows,
    this.savedOnly = false,
    this.onError,
  });
  final Future<(List<FeedPost>, String?)> Function(String? cursor) fetch;
  final String empty;
  final String? emptyDetail;
  final IconData emptyIcon;
  final List<Widget> header;
  final Widget? emptyAction;

  /// Shown after the second post (or the last one, when fewer).
  final Widget? between;
  final double? bottom;

  /// Whether a post I just made belongs at the top here.
  final bool Function(FeedPost p)? shows;

  /// Posts leave the list when no longer saved.
  final bool savedOnly;
  final void Function(Object error)? onError;
  @override
  State<PostList> createState() => _PostListState();
}

class _PostListState extends State<PostList> {
  late final pager = Pager<FeedPost>((c) async {
    try {
      return await widget.fetch(c);
    } catch (e) {
      widget.onError?.call(e);
      rethrow;
    }
  });
  late final StreamSubscription<PostChange> _sub;

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    _sub = FeedService.instance.changes.listen(_onChange);
  }

  void _onChange(PostChange c) {
    if (c.blocked != null) return pager.replaceWhere((p) => p.author.id == c.blocked, (_) => null);
    final p = c.post;
    final has = pager.items.any((x) => x.id == c.id);
    if (p != null && !has) {
      if (c.created && pager.loaded && (widget.shows?.call(p) ?? false)) pager.prepend(p);
      // Saved elsewhere, or an unsave that didn't go through.
      if (widget.savedOnly && p.savedByMe && pager.loaded) pager.load(reset: true);
      return;
    }
    if (has) pager.replaceWhere((x) => x.id == c.id, (_) => p == null || (widget.savedOnly && !p.savedByMe) ? null : p);
  }

  @override
  void dispose() {
    _sub.cancel();
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: pager,
        builder: (context, _) {
          final after = pager.items.length < 2 ? pager.items.lastOrNull : pager.items[1];
          final none = pager.loaded && pager.items.isEmpty;
          return PagedList<FeedPost>(
            pager: pager,
            fullWidth: true,
            bottom: widget.bottom,
            empty: widget.empty,
            emptyIcon: widget.emptyIcon,
            emptyDetail: widget.emptyDetail,
            header: widget.header,
            footer: [
              if (none && widget.emptyAction != null) ...[const SizedBox(height: Space.sm), Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: widget.emptyAction)],
              if (none && widget.between != null) ...[const SizedBox(height: Space.md), widget.between!],
            ],
            builder: (context, p) => widget.between != null && identical(p, after) ? Column(children: [PostCard(p: p, key: ValueKey(p.id)), widget.between!]) : PostCard(p: p, key: ValueKey(p.id)),
          );
        },
      );
}

/// A post. [full]: on its own screen (whole text, no tap).
class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.p, this.full = false, this.onComment});
  final FeedPost p;
  final bool full;
  final VoidCallback? onComment;

  void _open(BuildContext context, {bool comment = false}) => push(context, PostScreen(postId: p.id, initial: p, comment: comment));

  @override
  Widget build(BuildContext context) {
    final long = !full && p.body != null && (p.body!.length > 420 || '\n'.allMatches(p.body!).length > 8);
    final card = Container(
      margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 6),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rLg, border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openPerson(context, p.author.id),
              child: Row(children: [
                Avatar(p.author.name, size: 40, photoUrl: p.author.photoUrl, verified: p.author.verified),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.author.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                    if (p.author.primaryCourt != null) Text(p.author.primaryCourt!.name, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                    Text([if (p.author.enrolmentYear != null) 'Enrolled ${p.author.enrolmentYear}', Fmt.ago(p.createdAt)].join(' · '), style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ]),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _more(context),
            child: const Padding(padding: EdgeInsets.fromLTRB(12, 8, 0, 8), child: Icon(LucideIcons.ellipsis, size: 18, color: AppColors.ink3, semanticLabel: 'Post options')),
          ),
        ]),
        if (p.underReview) ...[const SizedBox(height: 10), const Pill('Under review', tone: Tone.amber, icon: LucideIcons.hourglass)],
        if (p.body != null) ...[
          const SizedBox(height: 12),
          if (full)
            SelectableText(p.body!, style: AppText.body.copyWith(color: AppColors.ink, height: 1.5))
          else
            Text(p.body!, maxLines: long ? 8 : null, overflow: long ? TextOverflow.ellipsis : null, style: AppText.body.copyWith(color: AppColors.ink, height: 1.5)),
          if (long) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Read more', style: AppText.label.copyWith(color: AppColors.navy))),
        ],
        if (p.media.isNotEmpty) ...[const SizedBox(height: 12), PostPhotos(p: p)],
        if (p.video != null) ...[const SizedBox(height: 12), PostVideoCover(p: p)],
        if (p.tags.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in p.tags) GestureDetector(onTap: () => push(context, TagFeedScreen(tag: t)), child: Pill('#$t')),
          ]),
        ],
        const SizedBox(height: 6),
        const Divider(),
        Row(children: [
          // Only published posts can be liked.
          p.underReview
              ? Opacity(opacity: 0.4, child: _Act(icon: LucideIcons.heart, label: '${p.likeCount}', hint: 'Like', onTap: null))
              : VerifiedGate(
                  child: _Act(
                    icon: LucideIcons.heart,
                    label: '${p.likeCount}',
                    hint: p.likedByMe ? 'Unlike' : 'Like',
                    active: p.likedByMe,
                    onTap: () => _guard(context, () => FeedService.instance.setLike(p, !p.likedByMe)),
                  ),
                ),
          _Act(icon: LucideIcons.messageCircle, label: '${p.commentCount}', hint: 'Comments', onTap: onComment ?? () => _open(context, comment: true)),
          const Spacer(),
          VerifiedGate(
            child: _Act(
              icon: p.savedByMe ? LucideIcons.bookmarkCheck : LucideIcons.bookmark,
              label: '',
              hint: p.savedByMe ? 'Remove from saved' : 'Save',
              active: p.savedByMe,
              activeColor: AppColors.navy,
              onTap: () => _guard(context, () => FeedService.instance.setSaved(p, !p.savedByMe)),
            ),
          ),
        ]),
        if (full && p.likeCount > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextLink('Liked by ${p.likeCount}', onTap: () => push(context, PeopleScreen(title: 'Likes', empty: 'No likes yet', fetch: (c) => FeedService.instance.likes(p.id, cursor: c)))),
          ),
      ]),
    );
    return full ? card : GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _open(context), child: card);
  }

  Future<void> _more(BuildContext context) async {
    final net = NetworkService.instance;
    final follows = net.follows(p.author.id);
    const red = AppColors.oxblood;
    final a = await showAppSheet<String>(
      context,
      title: 'Post options',
      child: Builder(builder: (ctx) {
        // Greyed out until verified, except for blocking.
        Widget row(String id, IconData icon, String title, {Color? color, bool gated = true}) {
          final r = ListRow(leading: Icon(icon, size: 20, color: color), title: title, chevron: false, onTap: () => Navigator.of(ctx).pop(id));
          return gated ? VerifiedGate(child: r) : r;
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: GroupedList(inset: 52, children: [
            row('save', p.savedByMe ? LucideIcons.bookmarkX : LucideIcons.bookmark, p.savedByMe ? 'Remove from saved' : 'Save post'),
            if (p.mine)
              row('delete', LucideIcons.trash2, 'Delete post', color: red)
            else ...[
              row('follow', follows ? LucideIcons.userMinus : LucideIcons.userPlus, follows ? 'Unfollow' : 'Follow'),
              row('report', LucideIcons.flag, 'Report to moderators', color: red),
              row('block', LucideIcons.ban, 'Block this member', color: red, gated: false),
            ],
          ]),
        );
      }),
    );
    if (a == null || !context.mounted) return;
    switch (a) {
      case 'save':
        await _guard(context, () => FeedService.instance.setSaved(p, !p.savedByMe), done: p.savedByMe ? 'Removed from saved.' : 'Saved.');
      case 'delete':
        if (!await confirm(context, title: 'Delete this post?', message: 'Its likes and comments go too. Posts can\'t be edited, so post again to change something.') || !context.mounted) return;
        await _guard(context, () => FeedService.instance.delete(p.id), done: 'Post deleted.');
      case 'follow':
        await _guard(context, () => follows ? net.unfollow(p.author.id) : net.follow(p.author.id), done: follows ? 'Unfollowed.' : 'Following.');
      case 'report':
        await reportContent(context, 'Report this post', (r, n) => FeedService.instance.reportPost(p.id, r, note: n));
      case 'block':
        if (!await confirm(context, title: 'Block ${p.author.name}?', message: 'You won\'t see each other\'s posts or profiles. You can unblock from Settings → Blocked users.', action: 'Block') || !context.mounted) return;
        try {
          await NearbyService.instance.block(p.author.id);
          if (context.mounted) showToast(context, '${p.author.name} is blocked.');
        } catch (e) {
          if (context.mounted) showApiError(context, e);
        }
    }
  }
}

class _Act extends StatelessWidget {
  const _Act({required this.icon, required this.label, required this.hint, required this.onTap, this.active = false, this.activeColor = AppColors.oxblood});
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback? onTap;
  final bool active;
  final Color activeColor;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 10, 18, 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: active ? activeColor : AppColors.ink2, semanticLabel: hint),
            if (label.isNotEmpty) ...[const SizedBox(width: 6), Text(label, style: AppText.caption.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w600))],
          ]),
        ),
      );
}

/// Up to four photos in a grid; a tap opens them full screen.
class PostPhotos extends StatelessWidget {
  const PostPhotos({super.key, required this.p});
  final FeedPost p;

  @override
  Widget build(BuildContext context) {
    final m = p.media;
    Widget photo(int i) => GestureDetector(onTap: () => push(context, PhotoViewer(post: p, index: i), fullscreen: true), child: PostPhoto(p: p, m: m[i]));
    Widget row(List<int> l) => Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (k, i) in l.indexed) ...[if (k > 0) const SizedBox(width: 3), Expanded(child: photo(i))],
          ]),
        );
    return ClipRRect(
      borderRadius: Radii.rMd,
      child: AspectRatio(
        aspectRatio: m.length == 2 ? 2 : 4 / 3,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (m.length <= 2) row([for (var i = 0; i < m.length; i++) i]) else ...[row(m.length == 3 ? const [0] : const [0, 1]), const SizedBox(height: 3), row(m.length == 3 ? const [1, 2] : const [2, 3])],
        ]),
      ),
    );
  }
}

/// One photo. Cached by file, so an expired link only matters when the
/// picture was never loaded.
class PostPhoto extends StatelessWidget {
  const PostPhoto({super.key, required this.p, required this.m, this.fit = BoxFit.cover});
  final FeedPost p;
  final PostMedia m;
  final BoxFit fit;

  Widget _missing() {
    WidgetsBinding.instance.addPostFrameCallback((_) => refreshPostMedia(p.id));
    return const ColoredBox(color: AppColors.surfaceSunk, child: Center(child: Icon(LucideIcons.image, size: 24, color: AppColors.ink4)));
  }

  @override
  Widget build(BuildContext context) => m.url == null || m.expired
      ? _missing()
      : CachedNetworkImage(
          imageUrl: m.url!,
          cacheKey: 'post-${m.fileId}',
          fit: fit,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, _) => const ColoredBox(color: AppColors.surfaceSunk),
          errorWidget: (_, _, _) => _missing(),
        );
}

class PhotoViewer extends StatefulWidget {
  const PhotoViewer({super.key, required this.post, this.index = 0});
  final FeedPost post;
  final int index;
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late FeedPost p = widget.post;
  late int at = widget.index;
  late final pages = PageController(initialPage: widget.index);
  late final _sub = FeedService.instance.changes.listen((c) {
    if (c.id == p.id && c.post != null && mounted) setState(() => p = c.post!);
  });

  @override
  void initState() {
    super.initState();
    _sub;
  }

  @override
  void dispose() {
    _sub.cancel();
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: TopBar(title: p.media.length > 1 ? '${at + 1} of ${p.media.length}' : null, background: Colors.black, foreground: Colors.white),
        body: PageView(
          controller: pages,
          onPageChanged: (i) => setState(() => at = i),
          children: [for (final m in p.media) InteractiveViewer(maxScale: 5, child: PostPhoto(p: p, m: m, fit: BoxFit.contain))],
        ),
      );
}
