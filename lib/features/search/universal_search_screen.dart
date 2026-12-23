import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import 'search_sources.dart';

/// Searches everything in the app from one box. Each kind of result shows as
/// soon as it arrives, so one slow or failed list never holds up the rest.
class UniversalSearchScreen extends StatefulWidget {
  const UniversalSearchScreen({super.key, this.sources});

  /// Tests only.
  final List<SearchSource>? sources;
  @override
  State<UniversalSearchScreen> createState() => _UniversalSearchScreenState();
}

class _UniversalSearchScreenState extends State<UniversalSearchScreen> {
  static const _preview = 4;

  late final sources = widget.sources ?? searchSources();
  final q = TextEditingController();
  Timer? _debounce;
  int _seq = 0;

  /// What the results below are for; empty before the first search.
  String query = '';
  final results = <SearchSource, List<SearchHit>>{};
  final failed = <SearchSource>{};
  final expanded = <SearchSource>{};
  int pending = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _debounce?.cancel();
    final next = text.trim();
    if (next == query) return;
    // Answers still on their way are for the old text.
    _seq++;
    if (next.length < 2) {
      setState(() {
        query = '';
        pending = 0;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(next));
  }

  void _search(String text) {
    final seq = ++_seq;
    setState(() {
      query = text;
      results.clear();
      failed.clear();
      expanded.clear();
    });
    _run(sources, seq);
  }

  void _retry() {
    final again = failed.toList();
    setState(failed.clear);
    _run(again, _seq);
  }

  void _run(List<SearchSource> list, int seq) {
    setState(() => pending = list.length);
    for (final s in list) {
      _find(s, seq);
    }
  }

  Future<void> _find(SearchSource s, int seq) async {
    List<SearchHit> hits = const [];
    var bad = false;
    try {
      hits = await s.find(query);
    } on ApiException catch (e) {
      // Not open to this account (unverified, or switched off): nothing to find.
      bad = e.status != 403 && e.status != 404;
    } catch (_) {
      bad = true;
    }
    if (!mounted || seq != _seq) return;
    setState(() {
      pending--;
      results[s] = hits;
      if (bad) failed.add(s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final found = [for (final s in sources) if (results[s]?.isNotEmpty ?? false) s];
    return Scaffold(
      appBar: const TopBar(title: 'Search'),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.sm),
          child: SearchField(hint: 'Cases, people, notes, courts…', controller: q, autofocus: true, onChanged: _changed),
        ),
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.only(bottom: pageBottom(context)),
            children: [
              if (query.isEmpty)
                const EmptyBlock('Search the whole app', icon: LucideIcons.search, detail: 'Type at least 2 letters to find cases, diary entries, chats, notes, documents, advocates, courts, updates and more.')
              else ...[
                for (final s in found) ..._section(s, results[s]!),
                if (pending > 0)
                  const LoadingBlock()
                else if (found.isEmpty && failed.isEmpty)
                  EmptyBlock('Nothing found for "$query"', icon: LucideIcons.searchX, detail: 'Check the spelling or try fewer words.'),
                if (pending == 0 && failed.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
                    child: Column(children: [
                      Text('Couldn\'t search ${[for (final s in failed) s.title].join(', ')}.', textAlign: TextAlign.center, style: AppText.caption),
                      const SizedBox(height: Space.xs),
                      TextLink('Try again', onTap: _retry),
                    ]),
                  ),
              ],
            ],
          ),
        ),
      ]),
    );
  }

  List<Widget> _section(SearchSource s, List<SearchHit> hits) {
    final all = expanded.contains(s);
    return [
      SectionHeader(
        s.title,
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm),
        action: !all && hits.length > _preview ? 'Show all ${hits.length}' : null,
        onAction: () => setState(() => expanded.add(s)),
      ),
      GroupedList(inset: 68, children: [
        for (final h in all ? hits : hits.take(_preview))
          Pressable(
            onTap: () => h.open(context),
            scale: 0.99,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
              child: Row(children: [
                IconTile(s.icon, bg: AppColors.navySoft, fg: AppColors.navy),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
                    if (h.subtitle.isNotEmpty) ...[const SizedBox(height: 2), Text(h.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption)],
                  ]),
                ),
                const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
              ]),
            ),
          ),
      ]),
    ];
  }
}
