import 'dart:async';

import '../../core/media/open_file.dart';
import '../../core/ui.dart';
import '../../data/api/pager.dart';
import '../../data/api/updates_service.dart';

/// Legal updates written by the Advo360 desk (module 20a). Everyone signed
/// in can read them.
class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key});
  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  static const _cats = <String?, String>{null: 'All', ...updateCategories};
  final search = TextEditingController();
  Timer? _debounce;
  String? category, query;
  late final pager = Pager<LegalUpdateItem>((c) => UpdatesService.instance.list(category: category, q: query, cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    search.dispose();
    pager.dispose();
    super.dispose();
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final n = v.trim().length < 2 ? null : v.trim();
      if (n == query) return;
      query = n;
      pager.load(reset: true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(actions: [CircleIconButton(LucideIcons.bookmark, onTap: () => push(context, const SavedUpdatesScreen()))]),
        body: PagedList<LegalUpdateItem>(
          pager: pager,
          fullWidth: true,
          empty: query != null || category != null ? 'No updates match' : 'No updates yet',
          emptyIcon: LucideIcons.newspaper,
          header: [
            const PageHeading('Legal updates'),
            const SizedBox(height: Space.md),
            Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: SearchField(hint: 'Search updates', controller: search, onChanged: _query)),
            const SizedBox(height: Space.md),
            ChipRow(
              labels: _cats.values.toList(),
              selected: _cats.keys.toList().indexOf(category),
              onSelect: (i) {
                setState(() => category = _cats.keys.elementAt(i));
                pager.load(reset: true);
              },
            ),
            const SizedBox(height: Space.xs),
          ],
          builder: (context, u) => Column(children: [UpdateRow(u: u), const Hairline(indent: Space.gutter)]),
        ),
      );
}

/// One update in a list.
class UpdateRow extends StatelessWidget {
  const UpdateRow({super.key, required this.u});
  final LegalUpdateItem u;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => push(context, ArticleScreen(updateId: u.id, initial: u)),
        scale: 0.99,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.md),
          child: SizedBox(
            width: double.infinity,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(updateCategoryLabel(u.category).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text('  ·  ${Fmt.ago(u.publishedAt)} · ${u.readMins} min', style: AppText.caption),
              ]),
              const SizedBox(height: 6),
              Text(u.title, style: AppText.h3),
              if (u.excerpt != null) ...[const SizedBox(height: 6), Text(u.excerpt!, style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis)],
            ]),
          ),
        ),
      );
}

/// The newest three on a home page (`GET /v1/updates/home`). Hidden while
/// empty or when it can't load.
class LegalUpdatesSection extends StatefulWidget {
  const LegalUpdatesSection({super.key});
  @override
  State<LegalUpdatesSection> createState() => _LegalUpdatesSectionState();
}

class _LegalUpdatesSectionState extends State<LegalUpdatesSection> {
  List<LegalUpdateItem> items = const [];

  @override
  void initState() {
    super.initState();
    UpdatesService.instance.home().then((r) {
      if (mounted) setState(() => items = r);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      SectionHeader('Legal updates', action: 'See all', onAction: () => push(context, const UpdatesScreen())),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final (i, u) in items.indexed) ...[if (i > 0) const Hairline(indent: Space.md), UpdateRow(u: u)],
          ]),
        ),
      ),
    ]);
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
          empty: 'Nothing saved yet',
          emptyIcon: LucideIcons.bookmark,
          emptyDetail: 'Tap the bookmark on an update to keep it here.',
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

/// One update (`GET /v1/updates/{id}`): Markdown body, source, PDF.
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await UpdatesService.instance.get(widget.updateId);
      if (mounted) setState(() => u = r);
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
        if (x != null) ListenableBuilder(listenable: UpdatesService.instance, builder: (context, _) => CircleIconButton(UpdatesService.instance.isSaved(x) ? LucideIcons.bookmarkCheck : LucideIcons.bookmark, onTap: _save)),
      ]),
      body: x == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : ListView(
              padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)),
              children: [
                Text(updateCategoryLabel(x.category).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
                const SizedBox(height: 12),
                Text(x.title, style: AppText.serifTitle.copyWith(fontSize: 30)),
                const SizedBox(height: Space.md),
                Text([if (x.source.isNotEmpty) x.source, ?x.court, Fmt.date(Fmt.ymd(Fmt.toIst(x.publishedAt))), '${x.readMins} min read'].join(' · '), style: AppText.caption),
                const SizedBox(height: Space.lg),
                const Divider(),
                const SizedBox(height: Space.lg),
                if (x.bodyMd != null) MarkdownText(x.bodyMd!) else if (error != null) ErrorBlock(error: error!, onRetry: _load) else const LoadingBlock(),
                if (x.fileId != null || x.sourceUrl != null) const SizedBox(height: Space.md),
                if (x.fileId != null) _Link(icon: LucideIcons.fileText, title: 'Open the PDF', sub: x.fileBytes > 0 ? Fmt.bytes(x.fileBytes) : null, onTap: () => openStoredFile(context, x.fileId!)),
                if (x.sourceUrl != null) _Link(icon: LucideIcons.externalLink, title: 'Read the source', sub: Uri.tryParse(x.sourceUrl!)?.host, onTap: () => openExternal(context, x.sourceUrl!)),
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
