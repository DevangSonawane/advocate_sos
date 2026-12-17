import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/roster_service.dart';

/// Court Roaster (fetched from `GET /v1/roster` with mock fallback).
class DisplayBoardScreen extends StatefulWidget {
  const DisplayBoardScreen({super.key});
  @override
  State<DisplayBoardScreen> createState() => _DisplayBoardScreenState();
}

class _DisplayBoardScreenState extends State<DisplayBoardScreen> {
  static const _sessions = ['All', 'Morning', 'Afternoon'];
  int _session = 0;
  late Future<RosterResponse> _future = RosterService.instance.fetch();

  Future<void> _reload() async {
    final s = _session == 0 ? null : _sessions[_session];
    setState(() {
      _future = RosterService.instance.fetch(session: s);
    });
    await _future.catchError((_) => const RosterResponse(courtTitle: '', updatedAt: '', items: [], officialLinks: []));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: FutureBuilder<RosterResponse>(
        future: _future,
        builder: (context, snap) {
          final data = snap.data;
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                PageHeading(
                  'Roaster',
                  eyebrow: data?.courtTitle ?? 'District & Sessions Court, Pune',
                  subtitle: 'Live bench roaster and item numbers fetched from court display feeds.',
                  trailing: CircleIconButton(LucideIcons.refreshCw, onTap: _reload),
                ),
                const SizedBox(height: Space.md),
                ChipRow(
                  labels: _sessions,
                  selected: _session,
                  onSelect: (i) {
                    setState(() => _session = i);
                    _reload();
                  },
                ),
                const SizedBox(height: Space.lg),
                if (snap.connectionState != ConnectionState.done && data == null)
                  const LoadingBlock()
                else if (snap.hasError && data == null)
                  ErrorBlock(error: snap.error!, onRetry: _reload)
                else if (data == null || data.items.isEmpty)
                  const EmptyBlock('No active benches in this session', icon: LucideIcons.landmark)
                else ...[
                  for (final b in data.items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: _RosterCard(item: b),
                    ),
                  const SizedBox(height: Space.xs),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: NoteBox('${data.updatedAt} · Roaster updates automatically from court API feeds.'),
                  ),
                  const SectionHeader('Official court roasters'),
                  GroupedList(children: [
                    for (final link in data.officialLinks)
                      ListRow(
                        title: link.title,
                        subtitle: link.subtitle,
                        trailing: const Icon(LucideIcons.externalLink, size: 16, color: AppColors.ink3),
                        onTap: () => launchUrl(Uri.parse(link.url), mode: LaunchMode.externalApplication).catchError((_) => false),
                      ),
                  ]),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RosterCard extends StatelessWidget {
  const _RosterCard({required this.item});
  final RosterItem item;

  @override
  Widget build(BuildContext context) {
    final live = item.status == 'Live';
    final ratio = item.yourItem > 0 ? (item.currentItem / item.yourItem).clamp(0.0, 1.0) : 0.0;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${item.courtRoom} · ${item.courtName}', style: AppText.titleSm),
              const SizedBox(height: 2),
              Text('${item.judgeName} · ${item.benchType}', style: AppText.caption),
            ]),
          ),
          const SizedBox(width: 8),
          Pill(item.status, tone: live ? Tone.red : Tone.amber, dot: live),
        ]),
        const SizedBox(height: Space.md),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _Num(label: 'Now', value: item.currentItem),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Icon(LucideIcons.arrowRight, size: 16, color: AppColors.ink4.withValues(alpha: 0.8)),
          ),
          _Num(label: 'Your item', value: item.yourItem, highlight: true),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${item.itemsAhead}', style: AppText.numeral(28, color: item.isSoon ? AppColors.oxblood : AppColors.ink)),
            Text('items ahead', style: AppText.caption),
          ]),
        ]),
        const SizedBox(height: Space.md),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 4,
            color: item.isSoon ? AppColors.oxblood : AppColors.navy,
            backgroundColor: AppColors.surfaceSunk,
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: Text('${item.caseNo} · ${item.matterTitle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: AppColors.ink2)),
          ),
          const SizedBox(width: 8),
          Text(
            item.isSoon ? 'Head to court' : item.session,
            style: AppText.caption.copyWith(color: item.isSoon ? AppColors.oxblood : AppColors.ink3, fontWeight: FontWeight.w600),
          ),
        ]),
      ]),
    );
  }
}

class _Num extends StatelessWidget {
  const _Num({required this.label, required this.value, this.highlight = false});
  final String label;
  final int value;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: AppText.overline.copyWith(fontSize: 9.5)),
        const SizedBox(height: 4),
        Text('$value', style: AppText.numeral(34, color: highlight ? AppColors.navy : AppColors.ink)),
      ]);
}
