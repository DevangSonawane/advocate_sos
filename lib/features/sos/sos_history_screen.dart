import '../../core/ui.dart';
import '../../data/api/pager.dart';
import '../../data/api/sos_service.dart';
import '../../state/session.dart';
import 'incident_report_screen.dart';
import 'sos_incident_screen.dart';
import 'sos_widgets.dart';

/// `GET /v1/sos/history?role=raised|responded`, with stats. Tap → report
/// (or the live screen if it's still open).
class SosHistoryScreen extends StatefulWidget {
  const SosHistoryScreen({super.key, this.initialTab});

  /// 0 raised, 1 responded. Without it: what this role does most.
  final int? initialTab;
  @override
  State<SosHistoryScreen> createState() => _SosHistoryScreenState();
}

class _SosHistoryScreenState extends State<SosHistoryScreen> {
  late int tab = widget.initialTab ?? (Session.instance.role == Role.advocate ? 1 : 0);
  SosHistoryStats stats = const SosHistoryStats();
  late final pager = Pager<SosHistoryItem>((c) async {
    final (items, next, s) = await SosService.instance.history(role: tab == 0 ? 'raised' : 'responded', cursor: c);
    if (mounted) setState(() => stats = s);
    return (items, next);
  });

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

  void _open(SosHistoryItem h) {
    final open = h.status == 'countdown' || h.status == 'active' || h.status == 'responding';
    push(context, open ? SosIncidentScreen(incidentId: h.id) : IncidentReportScreen(incidentId: h.id), fullscreen: open);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(title: 'SOS history'),
      body: ListenableBuilder(
        listenable: pager,
        builder: (context, _) => RefreshIndicator(
          onRefresh: () => pager.load(reset: true),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 300) pager.more();
              return false;
            },
            child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
                child: Segmented(items: const ['Raised', 'Responded'], index: tab, onChanged: (i) {
                  setState(() => tab = i);
                  pager.load(reset: true);
                }),
              ),
              const SizedBox(height: Space.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  child: Row(children: [
                    _Stat('${stats.raised}', 'Raised'),
                    _Stat('${stats.responded}', 'Responded'),
                    _Stat(stats.avgArrivalMin == null ? '–' : '${stats.avgArrivalMin!.toStringAsFixed(stats.avgArrivalMin! < 10 ? 1 : 0)} min', 'Avg. arrival'),
                  ]),
                ),
              ),
              const SizedBox(height: Space.md),
              if (pager.items.isEmpty && pager.error != null)
                ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
              else if (pager.items.isEmpty && pager.loading)
                const LoadingBlock()
              else if (pager.items.isEmpty)
                EmptyBlock(tab == 0 ? 'No SOS raised' : 'No SOS responded to', icon: LucideIcons.siren)
              else
                GroupedList(children: [
                  for (final h in pager.items)
                    ListRow(
                      title: h.code,
                      subtitle: [
                        '${Fmt.time(h.createdAt)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(h.createdAt)))}',
                        h.status == 'resolved' ? sosResolutionLabel(h.resolution) : sosStatusLabel(h.status),
                        if (h.myStatus != null) 'You: ${responderStatusLabel(h.myStatus!)}',
                      ].join(' · '),
                      trailing: CategoryPill(h.category),
                      onTap: () => _open(h),
                    ),
                ]),
              if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(value, style: AppText.h3),
          const SizedBox(height: 2),
          Text(label, style: AppText.caption),
        ]),
      );
}
