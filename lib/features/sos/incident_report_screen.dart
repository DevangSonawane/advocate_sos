import '../../core/ui.dart';
import '../../data/api/sos_service.dart';
import 'sos_message_widgets.dart';
import 'sos_widgets.dart';

/// After an SOS: `GET /v1/sos/{id}/report` (guide §11.b step 5). Every
/// time is shown in IST.
class IncidentReportScreen extends StatefulWidget {
  const IncidentReportScreen({super.key, required this.incidentId});
  final String incidentId;
  @override
  State<IncidentReportScreen> createState() => _IncidentReportScreenState();
}

class _IncidentReportScreenState extends State<IncidentReportScreen> {
  SosReport? r;

  /// Stays readable for whoever raised it and the advocates who accepted.
  SosMessage? message;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _loadMessage() async {
    try {
      final m = await SosService.instance.message(widget.incidentId);
      if (mounted) setState(() => message = m);
    } catch (_) {
      // None, or not mine to see: the report does without it.
    }
  }

  Future<void> _load() async {
    _loadMessage();
    setState(() => error = null);
    try {
      final x = await SosService.instance.report(widget.incidentId);
      if (mounted) setState(() => r = x);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  String _t(DateTime? t) => t == null ? '–' : '${Fmt.time(t)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(t)))}';

  String _gap(DateTime? a, DateTime? b) {
    if (a == null || b == null) return '–';
    final s = b.difference(a).inSeconds;
    return s < 60 ? '$s s' : '${s ~/ 60} min ${s % 60} s';
  }

  @override
  Widget build(BuildContext context) {
    final x = r;
    return Scaffold(
      appBar: const TopBar(title: 'SOS report'),
      body: x == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
                PageHeading(
                  x.code,
                  eyebrow: sosCategoryLabel(x.category).toUpperCase(),
                  subtitle: x.status == 'resolved' ? sosResolutionLabel(x.resolution) : sosStatusLabel(x.status),
                  trailing: CategoryPill(x.category),
                ),
                const SizedBox(height: Space.md),
                GroupedList(children: [
                  KeyValue('Raised', _t(x.raisedAt)),
                  KeyValue('Sent', _t(x.activatedAt)),
                  KeyValue('First accept', x.firstAcceptAt == null ? '–' : '${Fmt.time(x.firstAcceptAt!)} · after ${_gap(x.activatedAt, x.firstAcceptAt)}'),
                  KeyValue('First reached', x.firstReachAt == null ? '–' : '${Fmt.time(x.firstReachAt!)} · after ${_gap(x.activatedAt, x.firstReachAt)}'),
                  KeyValue('Ended', _t(x.endedAt)),
                  if (x.maxBand != null) KeyValue('Search reached', '${x.maxBand} km'),
                ]),
                if (x.location != null) ...[
                  const SizedBox(height: Space.sm),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppButton('Open location in maps', tone: ButtonTone.secondary, icon: LucideIcons.mapPin, onTap: () => navigateTo(context, x.location!)),
                  ),
                ],
                if (message case final m? when !m.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                    child: SosMessageCard(incidentId: widget.incidentId, message: m, title: 'SOS message'),
                  ),
                if (x.responders.isNotEmpty) ...[
                  const SectionHeader('Responders'),
                  GroupedList(children: [
                    for (final p in x.responders)
                      ListRow(
                        leading: Avatar(p.name, size: 36, verified: true),
                        title: p.name,
                        subtitle: [
                          responderStatusLabel(p.status),
                          if (p.acceptedAt != null) 'accepted ${Fmt.time(p.acceptedAt!)}',
                          if (p.reachedAt != null) 'reached ${Fmt.time(p.reachedAt!)}${p.reachConfirmed ? ' (confirmed)' : ''}',
                        ].join(' · '),
                      ),
                  ]),
                ],
                if (x.calls.isNotEmpty) ...[
                  const SectionHeader('Call requests'),
                  GroupedList(children: [
                    for (final c in x.calls)
                      ListRow(
                        leading: const Icon(LucideIcons.phone, size: 18, color: AppColors.ink2),
                        title: '${c.status[0].toUpperCase()}${c.status.substring(1)}',
                        subtitle: [if (c.startedAt != null) Fmt.time(c.startedAt!), if (c.durationSec != null) '${c.durationSec} s'].join(' · '),
                      ),
                  ]),
                ],
                if (x.timeline.isNotEmpty) ...[
                  const SectionHeader('Timeline'),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: TimelineList(rows: [
                      for (final t in x.timeline)
                        (Fmt.time(t.at), t.text, null, t.kind.contains('reach') || t.kind.contains('resolve') ? AppColors.green : (t.kind.contains('raise') || t.kind.contains('activ') ? AppColors.oxblood : null)),
                    ]),
                  ),
                ],
              ]),
            ),
    );
  }
}
