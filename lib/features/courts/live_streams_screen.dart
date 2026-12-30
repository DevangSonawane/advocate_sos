import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/court_service.dart';
import '../../data/api/json.dart';
import '../../data/api/pager.dart';
import 'live_links.dart';

/// Every court with an official live link (`GET /v1/live-streams`), in the
/// server's order. For any signed-in user, clients included.
class LiveStreamsScreen extends StatefulWidget {
  const LiveStreamsScreen({super.key});
  @override
  State<LiveStreamsScreen> createState() => _LiveStreamsScreenState();
}

class _LiveStreamsScreenState extends State<LiveStreamsScreen> {
  static final _types = <String?>[null, ...courtLiveTypes.keys];

  final q = TextEditingController();
  Timer? _debounce;
  String? query;
  int type = 0;
  String? state;

  /// States seen so far. The first load has no filter, so it has them all.
  final states = <String>{};

  late final pager = Pager<Court>((_) async {
    final l = await CourtService.instance.liveCourts(q: query, type: _types[type], state: state);
    states.addAll([for (final c in l) ?c.state]);
    return (l, null);
  });

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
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
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final n = searchText(v);
      if (n == query) return;
      setState(() => query = n);
      pager.load(reset: true);
    });
  }

  Future<void> _pickState() async {
    // '' = all states; null = closed without choosing.
    final s = await showAppSheet<String>(
      context,
      title: 'State',
      child: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChipX('All states', selected: state == null, onTap: () => Navigator.of(ctx).pop('')),
            for (final s in states.toList()..sort()) ChoiceChipX(s, selected: s == state, onTap: () => Navigator.of(ctx).pop(s)),
          ]),
        ),
      ),
    );
    if (s == null || !mounted) return;
    setState(() => state = s.isEmpty ? null : s);
    pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<Court>(
          pager: pager,
          empty: query != null || type != 0 || state != null ? 'No courts match' : 'No live links yet',
          emptyIcon: LucideIcons.tv,
          header: [
            const PageHeading('Live Streams'),
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Expanded(child: SearchField(hint: 'Court name', controller: q, onChanged: _search)),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.slidersHorizontal, size: 46, badge: state != null, onTap: _pickState),
              ]),
            ),
            const SizedBox(height: Space.sm),
            ChipRow(
              labels: ['All', ...courtLiveTypes.values],
              selected: type,
              onSelect: (i) {
                if (i == type) return;
                setState(() => type = i);
                pager.load(reset: true);
              },
            ),
            const SizedBox(height: Space.md),
          ],
          builder: (context, c) => AppCard(
            padding: const EdgeInsets.all(Space.md),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: AppText.titleSm),
              if (c.state != null) ...[const SizedBox(height: 2), Text(c.state!, style: AppText.caption)],
              const SizedBox(height: Space.sm),
              LiveLinkSections(c),
            ]),
          ),
        ),
      );
}
