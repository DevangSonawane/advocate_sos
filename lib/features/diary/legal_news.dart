import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/legal_news_service.dart';
import '../../data/api/updates_service.dart';
import 'updates_screen.dart' show Attribution;

String _publisher(LegalNewsItem n) => n.sourceName.isEmpty ? 'the publisher\'s site' : n.sourceName;

Future<void> toggleNewsSaved(BuildContext context, String id) async {
  final next = !LegalNewsService.isSaved(id);
  try {
    await UpdatesService.instance.setSaved(id, next);
    if (context.mounted) showToast(context, next ? 'Saved to My saved news' : 'Removed from saved', icon: LucideIcons.bookmark);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

/// The publisher's picture, loaded from their link. Nothing at all when
/// there is none or it doesn't load.
class NewsPicture extends StatefulWidget {
  const NewsPicture({super.key, required this.url, required this.height, this.radius = BorderRadius.zero, this.caption});
  final String? url;
  final double height;
  final BorderRadius radius;
  final String? caption;
  @override
  State<NewsPicture> createState() => _NewsPictureState();
}

class _NewsPictureState extends State<NewsPicture> {
  bool failed = false;

  @override
  void didUpdateWidget(NewsPicture old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) failed = false;
  }

  Widget _fail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !failed) setState(() => failed = true);
    });
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    if (url == null || failed) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: widget.radius,
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CachedNetworkImage(
            key: ValueKey(url),
            imageUrl: url,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 150),
            placeholder: (_, _) => const ColoredBox(color: AppColors.surfaceSunk),
            errorWidget: (_, _, _) => _fail(),
          ),
        ),
      ),
      if (widget.caption != null) ...[const SizedBox(height: 6), Text(widget.caption!, style: AppText.caption)],
    ]);
  }
}

/// One article in the list.
class LegalNewsCard extends StatelessWidget {
  const LegalNewsCard({super.key, required this.n});
  final LegalNewsItem n;
  @override
  Widget build(BuildContext context) {
    final saved = LegalNewsService.isSaved(n.id);
    return AppCard(
      onTap: () => push(context, LegalNewsScreen(newsId: n.id, initial: n)),
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        NewsPicture(url: n.imageUrl, height: 150, radius: const BorderRadius.vertical(top: Radius.circular(Radii.lg))),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(n.title, style: AppText.titleSm.copyWith(fontSize: 15.5, height: 1.3), maxLines: 3, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                label: saved ? 'Remove from saved' : 'Save',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => toggleNewsSaved(context, n.id),
                  child: Icon(saved ? LucideIcons.bookmarkCheck : LucideIcons.bookmark, size: 18, color: saved ? AppColors.navy : AppColors.ink3),
                ),
              ),
            ]),
            const SizedBox(height: 6),
            Text([if (n.sourceName.isNotEmpty) n.sourceName, Fmt.ago(n.publishedAt)].join(' · '), style: AppText.caption),
            const SizedBox(height: 8),
            Pill(legalNewsCategoryLabel(n.category), tone: Tone.brass),
            if (n.summary != null) ...[const SizedBox(height: 8), Text(n.summary!, style: AppText.bodySm, maxLines: 3, overflow: TextOverflow.ellipsis)],
            if (n.creditText.isNotEmpty) ...[const SizedBox(height: 8), Text(n.creditText, style: AppText.caption)],
            if (n.originalUrl != null) ...[const SizedBox(height: 8), TextLink('Read original', icon: LucideIcons.externalLink, onTap: () => openExternal(context, n.originalUrl!))],
            if (n.attribution != null) ...[const SizedBox(height: 8), Attribution(n.attribution!)],
          ]),
        ),
      ]),
    );
  }
}

/// One article (`GET /v1/legal-news/{id}`): what the list had at once, then
/// the latest answer.
class LegalNewsScreen extends StatefulWidget {
  const LegalNewsScreen({super.key, required this.newsId, this.initial});
  final String newsId;
  final LegalNewsItem? initial;
  @override
  State<LegalNewsScreen> createState() => _LegalNewsScreenState();
}

class _LegalNewsScreenState extends State<LegalNewsScreen> {
  late LegalNewsItem? n = widget.initial;
  Object? error;

  bool get gone => error is ApiException && (error as ApiException).code == 'NOT_FOUND';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (error != null) setState(() => error = null);
    try {
      final r = await LegalNewsService.instance.get(widget.newsId);
      if (mounted) setState(() => n = r);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _share(BuildContext context, String url) async {
    // iPad and Mac place the share sheet at the button.
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(ShareParams(text: url, sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size));
    } catch (_) {
      if (context.mounted) showToast(context, 'Couldn\'t open sharing.', icon: LucideIcons.circleAlert);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = n;
    return Scaffold(
      appBar: TopBar(actions: [
        if (x != null && !gone) ...[
          if (x.originalUrl != null) ...[
            Builder(builder: (context) => Semantics(label: 'Share', button: true, child: CircleIconButton(LucideIcons.share2, onTap: () => _share(context, x.originalUrl!)))),
            const SizedBox(width: 8),
          ],
          ListenableBuilder(
            listenable: UpdatesService.instance,
            builder: (context, _) => Semantics(
              label: LegalNewsService.isSaved(x.id) ? 'Remove from saved' : 'Save',
              button: true,
              child: CircleIconButton(LegalNewsService.isSaved(x.id) ? LucideIcons.bookmarkCheck : LucideIcons.bookmark, onTap: () => toggleNewsSaved(context, x.id)),
            ),
          ),
        ],
      ]),
      body: gone
          ? ListView(padding: const EdgeInsets.only(top: Space.md), children: const [EmptyBlock('This article is no longer available', icon: LucideIcons.fileX)])
          : x == null
              ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
              : _article(context, x),
    );
  }

  Widget _article(BuildContext context, LegalNewsItem x) {
    final paragraphs = x.paragraphs;
    final body = AppText.body.copyWith(color: AppColors.ink, fontSize: 16, height: 1.55);
    return ListView(
      padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)),
      children: [
        Text(x.title, style: AppText.serifTitle.copyWith(fontSize: 30)),
        const SizedBox(height: Space.sm),
        Text([if (x.creditText.isNotEmpty) x.creditText, Fmt.date(Fmt.ymd(Fmt.toIst(x.creditAt ?? x.publishedAt)))].join(' · '), style: AppText.bodySm),
        const SizedBox(height: 4),
        Text([legalNewsCategoryLabel(x.category), if (x.readMins != null && x.readMins! > 0) '${x.readMins} min read'].join(' · '), style: AppText.caption),
        const SizedBox(height: Space.md),
        NewsPicture(url: x.imageUrl, height: 200, radius: Radii.rLg, caption: x.sourceName.isEmpty ? null : 'Image: ${x.sourceName}'),
        const SizedBox(height: Space.md),
        if (paragraphs.isNotEmpty)
          for (final p in paragraphs) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: Text(p, style: body))
        else ...[
          if (x.summary != null) Text(x.summary!, style: body),
          const SizedBox(height: Space.sm),
          Text('Full article available on ${_publisher(x)}', style: AppText.bodySm),
          const SizedBox(height: Space.md),
        ],
        if (x.originalUrl != null) _OriginalButton('Read the original article on ${_publisher(x)}', onTap: () => openExternal(context, x.originalUrl!)),
        if (x.attribution != null) ...[const SizedBox(height: Space.md), Center(child: Attribution(x.attribution!))],
      ],
    );
  }
}

/// Like [AppButton], but wraps: a publisher's name is never cut.
class _OriginalButton extends StatelessWidget {
  const _OriginalButton(this.label, {required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Pressable(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(28)),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(label, textAlign: TextAlign.center, style: AppText.button.copyWith(color: Colors.white))),
              const SizedBox(width: 10),
              const Icon(LucideIcons.externalLink, size: 18, color: Colors.white),
            ]),
          ),
        ),
      );
}
