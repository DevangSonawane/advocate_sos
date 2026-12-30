import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/court_service.dart';
import '../../data/api/json.dart';
import '../../data/api/pager.dart';
import '../courtdata/court_widgets.dart';
import '../courtdata/judges_screens.dart';
import '../courts/live_links.dart';

/// Bar association in the Digital Diary: the courts whose judges are known
/// (17-6), A → Z. A court opens its benches, courtrooms and judges. Verified
/// advocates only.
class BarAssociationScreen extends StatefulWidget {
  const BarAssociationScreen({super.key});
  @override
  State<BarAssociationScreen> createState() => _BarAssociationScreenState();
}

class _BarAssociationScreenState extends State<BarAssociationScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  String? query, state, district;
  late final pager = Pager<Court>(_fetch);

  /// The server can't filter by `hasJudgeData`: read on until there are
  /// enough courts to fill the screen, or no more pages.
  Future<(List<Court>, String?)> _fetch(String? cursor) async {
    final out = <Court>[];
    final (q, s, d) = (query, state, district);
    do {
      final (page, next) = await CourtService.instance.courts(q: q, state: s, district: d, cursor: cursor, limit: 100);
      out.addAll(page.where((c) => c.hasJudgeData == true));
      cursor = next;
      // Closed, or asked for something else meanwhile.
      if (!mounted || (q, s, d) != (query, state, district)) break;
    } while (cursor != null && out.length < 12);
    return (out, cursor);
  }

  @override
  void initState() {
    super.initState();
    if (courtDataAllowed) pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final n = searchText(v);
      if (n == query) return;
      setState(() => query = n);
      pager.load(reset: true);
    });
  }

  Future<void> _filters() async {
    final s = TextEditingController(text: state), d = TextEditingController(text: district);
    final r = await showAppSheet<(String, String)>(
      context,
      title: 'Filter courts',
      child: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'State', controller: s, hint: 'e.g. Maharashtra'),
            const SizedBox(height: Space.sm),
            AppField(label: 'District', controller: d, hint: 'e.g. Pune'),
            const SizedBox(height: Space.md),
            Row(children: [
              Expanded(child: AppButton('Clear', tone: ButtonTone.secondary, onTap: () => Navigator.of(ctx).pop(('', '')))),
              const SizedBox(width: Space.sm),
              Expanded(child: AppButton('Show courts', onTap: () => Navigator.of(ctx).pop((s.text.trim(), d.text.trim())))),
            ]),
          ]),
        ),
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      state = r.$1.isEmpty ? null : r.$1;
      district = r.$2.isEmpty ? null : r.$2;
    });
    pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    const heading = PageHeading('Bar association');
    if (!courtDataAllowed) {
      return Scaffold(
        appBar: const TopBar(),
        body: ListView(children: const [heading, SizedBox(height: Space.md), CourtDataGate(child: SizedBox.shrink())]),
      );
    }
    return Scaffold(
      appBar: const TopBar(),
      body: PagedList<Court>(
        pager: pager,
        empty: query == null && state == null && district == null ? 'No judges listed yet' : 'No courts match',
        emptyIcon: LucideIcons.gavel,
        header: [
          heading,
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Row(children: [
              Expanded(child: SearchField(hint: 'Court, city or district', controller: q, onChanged: _search)),
              const SizedBox(width: 8),
              CircleIconButton(LucideIcons.slidersHorizontal, badge: state != null || district != null, onTap: _filters),
            ]),
          ),
          const SizedBox(height: Space.md),
        ],
        builder: (context, c) => AppCard(
          onTap: () => push(context, CourtJudgesScreen(courtId: c.id, courtName: c.name)),
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const IconTile(LucideIcons.gavel, size: 44, bg: AppColors.navySoft, fg: AppColors.navy),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: AppText.titleSm),
                if (c.place.isNotEmpty) ...[const SizedBox(height: 2), Text(c.place, style: AppText.caption)],
              ]),
            ),
            const SizedBox(width: 8),
            if (c.isLive) LiveButton(c),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
          ]),
        ),
      ),
    );
  }
}
