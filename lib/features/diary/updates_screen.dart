import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';

import '../../core/media/open_file.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/pager.dart';
import '../../data/api/updates_service.dart';

/// Legal updates (advocates and clients): everything newest first, the past
/// week / month / year, and what was saved. All of it from `GET /v1/updates`.
class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  static const _sections = [
    'Daily News',
    'Weekly',
    'Monthly',
    'Yearly',
    'My Saved',
  ];

  static const _states = [
    'All States',
    'National / SC',
    'Maharashtra',
    'Delhi',
    'Karnataka',
    'Gujarat',
    'Tamil Nadu',
    'Uttar Pradesh',
  ];

  static const _topics = <String?, String>{
    null: 'All Topics',
    ...updateCategories,
  };

  late int section = widget.initialTab;
  final search = TextEditingController();
  Timer? _debounce;
  String? category;
  String? query;
  String selectedState = 'All States';

  /// How far back the Weekly, Monthly and Yearly tabs go.
  int? get _days => const {1: 7, 2: 30, 3: 365}[section];
  bool _inPeriod(LegalUpdateItem u) => _days == null || u.publishedAt.isAfter(DateTime.now().subtract(Duration(days: _days!)));

  /// Newest first: past the period's start there is nothing more to fetch.
  bool get _canLoadMore => pager.hasMore && (pager.items.isEmpty || _inPeriod(pager.items.last));

  late final pager = Pager<LegalUpdateItem>(
    (c) => UpdatesService.instance.list(category: category, q: query, cursor: c),
  );
  late final savedPager = Pager<SavedUpdate>(
    (c) => UpdatesService.instance.saved(cursor: c),
  );

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    savedPager.load(reset: true);
    UpdatesService.instance.addListener(_onBookmarkChanged);
  }

  void _onBookmarkChanged() {
    if (!mounted) return;
    if (section == 4) savedPager.load(reset: true);
    pager.items.removeWhere((u) => UpdatesService.instance.isGone(u.id));
    setState(() {});
  }

  @override
  void dispose() {
    UpdatesService.instance.removeListener(_onBookmarkChanged);
    _debounce?.cancel();
    search.dispose();
    pager.dispose();
    savedPager.dispose();
    super.dispose();
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final n = v.trim().length < 2 ? null : v.trim();
      if (n == query) return;
      query = n;
      pager.load(reset: true);
    });
  }

  Future<void> _pickState() async {
    final picked = await showAppSheet<String>(
      context,
      title: 'Filter by state',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.55),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: Space.md),
          children: [
            GroupedList(children: [
              for (final st in _states)
                ListRow(
                  title: st,
                  chevron: false,
                  trailing: selectedState == st ? const Icon(LucideIcons.check, size: 18, color: AppColors.navy) : null,
                  onTap: () => Navigator.of(context).pop(st),
                ),
            ]),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => selectedState = picked);
  }

  Future<void> _pickTopic() async {
    final entries = _topics.entries.toList();
    final picked = await showAppSheet<String?>(
      context,
      title: 'Filter by topic',
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: GroupedList(children: [
          for (final e in entries)
            ListRow(
              title: e.value,
              chevron: false,
              trailing: category == e.key ? const Icon(LucideIcons.check, size: 18, color: AppColors.navy) : null,
              onTap: () => Navigator.of(context).pop(e.key ?? '__all__'),
            ),
        ]),
      ),
    );
    if (picked != null && mounted) {
      setState(() => category = picked == '__all__' ? null : picked);
      pager.load(reset: true);
    }
  }

  /// The state an update names, if any: the server doesn't send one.
  String? _stateOf(LegalUpdateItem u) {
    final text = '${u.title} ${u.source} ${u.court ?? ''} ${u.excerpt ?? ''}'.toLowerCase();
    if (text.contains('bombay') || text.contains('maharashtra') || text.contains('pune')) return 'Maharashtra';
    if (text.contains('delhi')) return 'Delhi';
    if (text.contains('karnataka') || text.contains('bengaluru')) return 'Karnataka';
    if (text.contains('gujarat') || text.contains('ahmedabad')) return 'Gujarat';
    if (text.contains('madras') || text.contains('tamil nadu')) return 'Tamil Nadu';
    if (text.contains('allahabad') || text.contains('uttar pradesh')) return 'Uttar Pradesh';
    return null;
  }

  List<LegalUpdateItem> get _shown {
    return [
      for (final u in pager.items)
        if (_inPeriod(u) && (selectedState == 'All States' || (_stateOf(u) ?? 'National / SC') == selectedState)) u,
    ];
  }

  Future<void> _toggleSave(LegalUpdateItem u) async {
    final next = !UpdatesService.instance.isSaved(u);
    try {
      await UpdatesService.instance.setSaved(u.id, next);
      if (mounted) showToast(context, next ? 'Saved to My saved news' : 'Removed from saved', icon: LucideIcons.bookmark);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        actions: [
          CircleIconButton(
            LucideIcons.bookmark,
            onTap: () => push(context, const SavedUpdatesScreen()),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: pager,
        builder: (context, _) => RefreshIndicator(
          onRefresh: () async {
            if (section == 4) {
              await savedPager.load(reset: true);
            } else {
              await pager.load(reset: true);
            }
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (section != 4 && _canLoadMore && n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400) pager.more();
              return false;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                const PageHeading('Legal updates', subtitle: 'News and judgments, newest first'),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < _sections.length; i++)
                        ChoiceChipX(
                          _sections[i],
                          selected: section == i,
                          onTap: () {
                            setState(() => section = i);
                            if (i == 4) savedPager.load(reset: true);
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
                ...section == 4 ? _buildSavedInline() : _buildNews(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildNews() {
    final items = _shown;
    // Only our own writing gets the big card.
    final featured = items.isNotEmpty && !items.first.isNews ? items.first : null;
    final rest = featured == null ? items : items.sublist(1);
    final topicLabel = _topics[category] ?? 'All Topics';

    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: SearchField(hint: 'Search news, rulings or courts', controller: search, onChanged: _query),
      ),
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Row(children: [
          Expanded(
            child: _FilterPill(
              icon: LucideIcons.mapPin,
              label: selectedState,
              active: selectedState != 'All States',
              onTap: _pickState,
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: _FilterPill(
              icon: LucideIcons.tag,
              label: topicLabel,
              active: category != null,
              onTap: _pickTopic,
            ),
          ),
        ]),
      ),
      const SizedBox(height: Space.sm),
      ChipRow(
        labels: _topics.values.toList(),
        selected: _topics.keys.toList().indexOf(category),
        onSelect: (i) {
          setState(() => category = _topics.keys.elementAt(i));
          pager.load(reset: true);
        },
      ),
      const SizedBox(height: Space.md),
      if (pager.error != null && pager.items.isEmpty)
        ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
      else if (pager.loading && pager.items.isEmpty)
        const LoadingBlock()
      else if (items.isEmpty)
        EmptyBlock(
          query != null ? 'Nothing found for \'$query\'.' : (category != null ? 'No updates in $topicLabel yet.' : (_days != null ? 'No updates in the past $_days days.' : 'No updates yet.')),
          icon: LucideIcons.newspaper,
          detail: selectedState != 'All States' ? 'Showing $selectedState only.' : null,
        )
      else ...[
        if (featured != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
            child: Pressable(
              onTap: () => push(context, ArticleScreen(updateId: featured.id, initial: featured)),
              scale: 0.985,
              child: Container(
                padding: const EdgeInsets.all(Space.md + 2),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: Radii.rLg,
                  boxShadow: Shadows.soft,
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        [updateCategoryLabel(featured.category), ?_stateOf(featured)].join(' · ').toUpperCase(),
                        style: AppText.overline.copyWith(color: AppColors.gold, fontSize: 10),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _toggleSave(featured),
                      child: Icon(
                        UpdatesService.instance.isSaved(featured) ? LucideIcons.bookmarkCheck : LucideIcons.bookmark,
                        size: 19,
                        color: Colors.white,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Text(
                    featured.title,
                    style: AppText.h3.copyWith(color: Colors.white, height: 1.3),
                  ),
                  if (featured.excerpt != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      featured.excerpt!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodySm.copyWith(color: Colors.white70),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    Text('${Fmt.ago(featured.publishedAt)} · ${featured.readMins} min read', style: AppText.caption.copyWith(color: Colors.white60)),
                    const Spacer(),
                    Text('Read story', style: AppText.label.copyWith(color: AppColors.brassSoft)),
                    const SizedBox(width: 4),
                    const Icon(LucideIcons.arrowRight, size: 14, color: AppColors.brassSoft),
                  ]),
                ]),
              ),
            ),
          ),
        for (final u in rest)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
            child: u.isNews
                ? NewsCard(u: u, saved: UpdatesService.instance.isSaved(u), onSave: () => _toggleSave(u))
                : _editorialCard(u),
          ),
        if (pager.loading) const LoadingBlock(),
        if (pager.error != null) ErrorBlock(error: pager.error!, onRetry: pager.load),
      ],
      // The state filter works on what is loaded: let the user look further back.
      if (selectedState != 'All States' && _canLoadMore && !pager.loading && pager.error == null)
        Padding(
          padding: const EdgeInsets.all(Space.gutter),
          child: AppButton('Load older updates', tone: ButtonTone.secondary, onTap: pager.more),
        ),
    ];
  }

  Widget _editorialCard(LegalUpdateItem u) => AppCard(
      onTap: () => push(context, ArticleScreen(updateId: u.id, initial: u)),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Pill(updateCategoryLabel(u.category), tone: Tone.brass),
          if (_stateOf(u) case final st?) ...[const SizedBox(width: 6), Pill(st, tone: Tone.navy)],
          const Spacer(),
          GestureDetector(
            onTap: () => _toggleSave(u),
            child: Icon(
              UpdatesService.instance.isSaved(u) ? LucideIcons.bookmarkCheck : LucideIcons.bookmark,
              size: 18,
              color: UpdatesService.instance.isSaved(u) ? AppColors.navy : AppColors.ink3,
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Text(u.title, style: AppText.titleSm.copyWith(fontSize: 15.5, height: 1.3)),
        if (u.excerpt != null) ...[
          const SizedBox(height: 6),
          Text(u.excerpt!, style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 8),
        Text(
          [if (u.source.isNotEmpty) u.source, Fmt.ago(u.publishedAt), '${u.readMins} min'].join(' · '),
          style: AppText.caption,
        ),
      ]),
    );

  List<Widget> _buildSavedInline() {
    return [
      ListenableBuilder(
        listenable: savedPager,
        builder: (context, _) {
          if (savedPager.loading && savedPager.items.isEmpty) return const LoadingBlock();
          if (savedPager.error != null && savedPager.items.isEmpty) {
            return ErrorBlock(error: savedPager.error!, onRetry: () => savedPager.load(reset: true));
          }
          if (savedPager.items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.symmetric(horizontal: Space.gutter),
              child: EmptyBlock(
                'Save updates to read them later.',
                icon: LucideIcons.bookmark,
              ),
            );
          }
          return Column(children: [
            for (final s in savedPager.items)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                child: AppCard(
                  onTap: () async {
                    await push(context, ArticleScreen(updateId: s.id));
                    if (mounted) savedPager.load(reset: true);
                  },
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const IconTile(LucideIcons.newspaper, bg: AppColors.brassSoft, fg: AppColors.brass),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.title, style: AppText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 3),
                        Text('Saved ${Fmt.ago(s.savedAt)}', style: AppText.caption),
                      ]),
                    ),
                    CircleIconButton(
                      LucideIcons.bookmarkX,
                      size: 36,
                      onTap: () async {
                        await UpdatesService.instance.setSaved(s.id, false);
                        if (mounted) savedPager.load(reset: true);
                      },
                    ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    ];
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({required this.icon, required this.label, required this.active, required this.onTap});
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? AppColors.navySoft : AppColors.surface,
          borderRadius: Radii.rMd,
          border: Border.all(color: active ? AppColors.navy : AppColors.line),
        ),
        child: Row(children: [
          Icon(icon, size: 15, color: active ? AppColors.navy : AppColors.ink3),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.label.copyWith(fontSize: 12.5, color: active ? AppColors.navy : AppColors.ink),
            ),
          ),
          Icon(LucideIcons.chevronDown, size: 15, color: active ? AppColors.navy : AppColors.ink3),
        ]),
      ),
    );
  }
}

/// News goes straight to the publisher's page; our own opens in the app.
void openUpdate(BuildContext context, LegalUpdateItem u) =>
    u.isNews && u.originalUrl != null ? openInApp(context, u.originalUrl!) : push(context, ArticleScreen(updateId: u.id, initial: u));

/// Imported news in the list (guide 20c §2b): picture, title, short text and
/// a way out to the publisher. There is no body.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.u, required this.saved, required this.onSave});
  final LegalUpdateItem u;
  final bool saved;
  final VoidCallback onSave;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => openUpdate(context, u),
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.lg)),
            child: NewsImage(u.imageUrl, height: u.imageUrl == null ? 84 : 150),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(u.title, style: AppText.titleSm.copyWith(fontSize: 15.5, height: 1.3), maxLines: 2, overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 10),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onSave,
                  child: Icon(saved ? LucideIcons.bookmarkCheck : LucideIcons.bookmark, size: 18, color: saved ? AppColors.navy : AppColors.ink3),
                ),
              ]),
              if (u.excerpt != null) ...[const SizedBox(height: 6), Text(u.excerpt!, style: AppText.bodySm, maxLines: 3, overflow: TextOverflow.ellipsis)],
              const SizedBox(height: 8),
              Text(newsLine(u), style: AppText.caption),
              const SizedBox(height: 10),
              _ReadOn(u.source),
              if (u.attribution != null) ...[const SizedBox(height: 8), Attribution(u.attribution!)],
            ]),
          ),
        ]),
      );
}

/// "Nyaya Times · 21 Dec, 6:40 pm · High Courts".
String newsLine(LegalUpdateItem u) => [if (u.source.isNotEmpty) u.source, Fmt.stamp(u.publishedAt), updateCategoryLabel(u.category)].join(' · ');

class _ReadOn extends StatelessWidget {
  const _ReadOn(this.publisher);
  final String publisher;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text('Read on ${publisher.isEmpty ? 'the publisher\'s site' : publisher}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: AppColors.navy))),
        const SizedBox(width: 5),
        const Icon(LucideIcons.externalLink, size: 13, color: AppColors.navy),
      ]);
}

/// The small credit line the news licence asks for.
class Attribution extends StatelessWidget {
  const Attribution(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: AppText.caption.copyWith(fontSize: 10, color: AppColors.ink3));
}

/// The publisher's picture, or a placeholder when there is none (images are
/// switched off, or the publisher removed it).
class NewsImage extends StatelessWidget {
  const NewsImage(this.url, {super.key, required this.height});
  final String? url;
  final double height;

  static const _none = ColoredBox(color: AppColors.navySoft, child: Center(child: Icon(LucideIcons.newspaper, size: 26, color: AppColors.navy)));

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: url == null
            ? _none
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, _) => const ColoredBox(color: AppColors.surfaceSunk),
                errorWidget: (_, _, _) => _none,
              ),
      );
}

/// One update in the home carousel, news and our own alike.
class _UpdateSlide extends StatelessWidget {
  const _UpdateSlide(this.u);
  final LegalUpdateItem u;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => openUpdate(context, u),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Pill(updateCategoryLabel(u.category), tone: Tone.brass)),
            const SizedBox(width: 8),
            Text(u.isNews ? Fmt.stamp(u.publishedAt) : '${Fmt.ago(u.publishedAt)} · ${u.readMins} min', style: AppText.caption),
          ]),
          const SizedBox(height: 10),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.titleSm.copyWith(fontSize: 15.5, height: 1.3)),
                  if (u.excerpt != null) ...[const SizedBox(height: 5), Flexible(child: Text(u.excerpt!, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodySm))],
                ]),
              ),
              if (u.imageUrl != null) ...[
                const SizedBox(width: 12),
                ClipRRect(borderRadius: Radii.rMd, child: SizedBox(width: 72, child: NewsImage(u.imageUrl, height: 72))),
              ],
            ]),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: u.isNews ? _ReadOn(u.source) : Text('Read story', style: AppText.label.copyWith(color: AppColors.navy)))),
            if (u.attribution != null) Attribution(u.attribution!),
          ]),
        ]),
      );
}

/// The newest three on a home page (`GET /v1/updates/home`), shared by
/// Advocate Home and User (Client) Home.
class LegalUpdatesSection extends StatefulWidget {
  const LegalUpdatesSection({super.key});
  @override
  State<LegalUpdatesSection> createState() => _LegalUpdatesSectionState();
}

class _LegalUpdatesSectionState extends State<LegalUpdatesSection> with LiveRefresh {
  List<LegalUpdateItem>? items;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
    // Back online: fill in what couldn't load.
    listenLive(const {'connect'}, (_) {
      if (items == null || items!.isEmpty) _load();
    });
  }

  Future<void> _load() async {
    if (error != null) setState(() => error = null);
    try {
      final r = await UpdatesService.instance.home();
      if (mounted) setState(() => items = r);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        SectionHeader('Legal updates', action: 'See all', onAction: () => push(context, const UpdatesScreen())),
        ListenableBuilder(listenable: UpdatesService.instance, builder: (context, _) => _body()),
      ]);

  Widget _body() {
    final all = items;
    if (all == null) return error == null ? const LoadingBlock() : ErrorBlock(error: error!, onRetry: _load);
    final live = [for (final u in all) if (!UpdatesService.instance.isGone(u.id)) u];
    if (live.isEmpty) return const EmptyBlock('No updates yet.', icon: LucideIcons.newspaper);
    return AutoCarousel(count: live.length, height: 178, builder: (context, i) => _UpdateSlide(live[i]));
  }
}

/// Bookmarks (`GET /v1/bookmarks`).
class SavedUpdatesScreen extends StatefulWidget {
  const SavedUpdatesScreen({super.key});
  @override
  State<SavedUpdatesScreen> createState() => _SavedUpdatesScreenState();
}

class _SavedUpdatesScreenState extends State<SavedUpdatesScreen> {
  late final pager = Pager<SavedUpdate>((c) => UpdatesService.instance.saved(cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> _remove(SavedUpdate s) async {
    try {
      await UpdatesService.instance.setSaved(s.id, false);
      if (mounted) pager.replaceWhere((x) => x.id == s.id, (_) => null);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<SavedUpdate>(
          pager: pager,
          fullWidth: true,
          empty: 'Save updates to read them later.',
          emptyIcon: LucideIcons.bookmark,
          header: const [PageHeading('Saved'), SizedBox(height: Space.sm)],
          builder: (context, s) => ListRow(
            leading: const IconTile(LucideIcons.newspaper, bg: AppColors.brassSoft, fg: AppColors.brass),
            title: s.title,
            subtitle: 'Saved ${Fmt.ago(s.savedAt)}',
            trailing: CircleIconButton(LucideIcons.bookmarkX, size: 36, onTap: () => _remove(s)),
            onTap: () async {
              await push(context, ArticleScreen(updateId: s.id));
              if (mounted) pager.load(reset: true);
            },
          ),
        ),
      );
}

/// One update (`GET /v1/updates/{id}`): Markdown body, source, PDF. News
/// (from a bookmark or a link) shows its card and a way to the publisher.
class ArticleScreen extends StatefulWidget {
  const ArticleScreen({super.key, required this.updateId, this.initial});
  final String updateId;
  final LegalUpdateItem? initial;
  @override
  State<ArticleScreen> createState() => _ArticleScreenState();
}

class _ArticleScreenState extends State<ArticleScreen> {
  late LegalUpdateItem? u = widget.initial;
  Object? error;
  bool loaded = false;

  bool get gone => error is ApiException && (error as ApiException).code == 'NOT_FOUND';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await UpdatesService.instance.get(widget.updateId);
      if (mounted) {
        setState(() {
          u = r;
          loaded = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _save() async {
    final v = !UpdatesService.instance.isSaved(u!);
    try {
      await UpdatesService.instance.setSaved(widget.updateId, v);
      if (mounted) showToast(context, v ? 'Saved' : 'Removed from saved', icon: LucideIcons.bookmark);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = u;
    return Scaffold(
      appBar: TopBar(actions: [
        if (x != null && !gone) ListenableBuilder(listenable: UpdatesService.instance, builder: (context, _) => CircleIconButton(UpdatesService.instance.isSaved(x) ? LucideIcons.bookmarkCheck : LucideIcons.bookmark, onTap: _save)),
      ]),
      body: gone
          ? ListView(padding: const EdgeInsets.only(top: Space.md), children: const [EmptyBlock('This update is no longer available', icon: LucideIcons.fileX, detail: 'It was removed or unpublished.')])
          : x == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : ListView(
              padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)),
              children: [
                Text(updateCategoryLabel(x.category).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
                const SizedBox(height: 12),
                if (x.isNews) ...[ClipRRect(borderRadius: Radii.rLg, child: NewsImage(x.imageUrl, height: 180)), const SizedBox(height: Space.md)],
                Text(x.title, style: AppText.serifTitle.copyWith(fontSize: 30)),
                const SizedBox(height: Space.md),
                Text(x.isNews ? newsLine(x) : [if (x.source.isNotEmpty) x.source, ?x.court, Fmt.date(Fmt.ymd(Fmt.toIst(x.publishedAt))), '${x.readMins} min read'].join(' · '), style: AppText.caption),
                const SizedBox(height: Space.lg),
                const Divider(),
                const SizedBox(height: Space.lg),
                if (x.isNews) ...[
                  if (x.excerpt != null) Text(x.excerpt!, style: AppText.body.copyWith(color: AppColors.ink, fontSize: 16)),
                  const SizedBox(height: Space.lg),
                  if (x.originalUrl != null) AppButton('Read on ${x.source.isEmpty ? 'the publisher\'s site' : x.source}', icon: LucideIcons.externalLink, onTap: () => openInApp(context, x.originalUrl!)),
                  if (x.attribution != null) ...[const SizedBox(height: Space.md), Center(child: Attribution(x.attribution!))],
                ] else if (x.bodyMd != null)
                  MarkdownText(x.bodyMd!)
                else if (error != null)
                  ErrorBlock(error: error!, onRetry: _load)
                else if (!loaded)
                  const LoadingBlock()
                else if (x.excerpt != null)
                  Text(x.excerpt!, style: AppText.body.copyWith(color: AppColors.ink)),
                if (x.fileId != null || (x.sourceUrl != null && !x.isNews)) const SizedBox(height: Space.md),
                if (x.fileId != null) _Link(icon: LucideIcons.fileText, title: 'Open the PDF', sub: x.fileBytes > 0 ? Fmt.bytes(x.fileBytes) : null, onTap: () => openStoredFile(context, x.fileId!)),
                if (x.sourceUrl != null && !x.isNews) _Link(icon: LucideIcons.externalLink, title: 'Read the source', sub: Uri.tryParse(x.sourceUrl!)?.host, onTap: () => openExternal(context, x.sourceUrl!)),
              ],
            ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.icon, required this.title, this.sub, required this.onTap});
  final IconData icon;
  final String title;
  final String? sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: AppCard(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            IconTile(icon),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: AppText.label), if (sub != null && sub!.isNotEmpty) Text(sub!, style: AppText.caption)])),
          ]),
        ),
      );
}
