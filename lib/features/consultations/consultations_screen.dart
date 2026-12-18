import '../../core/ui.dart';
import '../../data/api/consultation_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import '../diary/leads_screen.dart' show matterLabel;
import 'consultation_screen.dart';

Tone consultationTone(String s) => switch (s) {
      'pending' || 'proposed' => Tone.amber,
      'accepted' || 'completed' => Tone.green,
      'declined' || 'cancelled' || 'no_show' => Tone.red,
      _ => Tone.neutral,
    };

/// `GET /v1/consultations`, for both sides: the requests I sent (client) or
/// got (advocate).
class ConsultationsScreen extends StatefulWidget {
  const ConsultationsScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  State<ConsultationsScreen> createState() => _ConsultationsScreenState();
}

class _ConsultationsScreenState extends State<ConsultationsScreen> with LiveRefresh {
  static const _tabs = [('open', 'Open'), ('accepted', 'Accepted'), ('ended', 'Past')];
  late int tab = widget.initialTab;
  late final pager = Pager<Consultation>((c) => ConsultationService.instance.list(status: _tabs[tab].$1, cursor: c));

  bool get client => Session.instance.role == Role.client;

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'consultation:updated', 'connect'}, (_) => pager.load(reset: true));
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<Consultation>(
          pager: pager,
          empty: switch (tab) { 0 => 'No open requests', 1 => 'Nothing accepted yet', _ => 'No past consultations' },
          emptyIcon: LucideIcons.calendarClock,
          emptyDetail: client ? 'Find an advocate and request a consultation.' : 'Requests from clients who find you in Nearby or search appear here.',
          header: [
            const PageHeading('Consultations'),
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Segmented(
                items: [for (final t in _tabs) t.$2],
                index: tab,
                onChanged: (i) {
                  setState(() => tab = i);
                  pager.load(reset: true);
                },
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          builder: (context, c) => ConsultationCard(
            c: c,
            client: client,
            onTap: () async {
              final r = await push<Consultation>(context, ConsultationDetailScreen(id: c.id, initial: c));
              if (mounted && r != null && r.status != c.status) pager.load(reset: true);
            },
          ),
        ),
      );
}

class ConsultationCard extends StatelessWidget {
  const ConsultationCard({super.key, required this.c, required this.client, this.onTap});
  final Consultation c;

  /// I am the client: show the advocate.
  final bool client;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final other = client ? c.advocate : c.client;
    final at = c.startsAt;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(other.name, size: 42, photoUrl: other.photoUrl, verified: client && other.id != null),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(other.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Text('${matterLabel(c.matterType)} · ${Fmt.ago(c.createdAt)}', style: AppText.caption),
            ]),
          ),
          const SizedBox(width: 8),
          Pill(consultationStatusLabel(c.status), tone: consultationTone(c.status)),
        ]),
        if (c.description != null) ...[
          const SizedBox(height: 10),
          Text(c.description!, style: AppText.bodySm, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        if (at != null && c.open) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(LucideIcons.calendarClock, size: 14, color: AppColors.navy),
            const SizedBox(width: 6),
            Expanded(child: Text(Fmt.when(at), style: AppText.label.copyWith(color: AppColors.navy))),
            if (c.reschedule != null) const Pill('New time proposed', tone: Tone.amber),
          ]),
        ],
      ]),
    );
  }
}
