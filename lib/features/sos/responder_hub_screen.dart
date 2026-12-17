import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/sos_service.dart';
import '../../services/availability_tracker.dart';
import '../../services/realtime_service.dart';
import '../nearby/availability_card.dart';
import 'contact_invites_screen.dart';
import 'incident_report_screen.dart';
import 'incoming_sos_screen.dart';
import 'sos_history_screen.dart';
import 'sos_settings_screen.dart';
import 'sos_widgets.dart';

/// The advocate's SOS tab. Advocates don't raise SOS (403): they respond.
/// The one Available switch, open alerts (`GET /v1/sos/incoming`), recent
/// responses, contact requests and emergency numbers.
class ResponderHubScreen extends StatefulWidget {
  const ResponderHubScreen({super.key});
  @override
  State<ResponderHubScreen> createState() => _ResponderHubScreenState();
}

class _ResponderHubScreenState extends State<ResponderHubScreen> {
  List<SosBrief>? alerts;
  List<SosHistoryItem> recent = const [];
  Object? error;
  StreamSubscription<SocketEvent>? _events;

  @override
  void initState() {
    super.initState();
    _load();
    _events = RealtimeService.instance.events.listen((e) {
      if (const {'connect', 'sos:incoming', 'sos:closed', 'sos:ended'}.contains(e.name)) _load();
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    SosService.instance.emergencyNumbers();
    final t = AvailabilityTracker.instance;
    if (!t.eligible) {
      if (mounted) setState(() => alerts = const []);
      return;
    }
    try {
      final (a, _) = await SosService.instance.incoming();
      final (h, _, _) = await SosService.instance.history(role: 'responded', limit: 3);
      if (!mounted) return;
      setState(() {
        alerts = a;
        recent = h;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final t = AvailabilityTracker.instance;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          await t.load();
          await _load();
        },
        child: ListView(
          padding: EdgeInsets.only(top: pad.top + Space.xs, bottom: Space.dock),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Text('SOS', style: AppText.h1),
                const Spacer(),
                const Call112Button(compact: true),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.history, onTap: () => push(context, const SosHistoryScreen())),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.settings2, onTap: () => push(context, const SosSettingsScreen())),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
              child: Text('Respond to people in trouble near you. Clients raise SOS; you get a loud alert when you\'re available.', style: AppText.body),
            ),
            const SizedBox(height: Space.md),
            if (t.eligible)
              const AvailabilityCard()
            else
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                child: WarningBox('Only verified advocates can respond to SOS alerts. You\'ll get the Available switch once your enrolment is verified.'),
              ),
            SectionHeader('Open alerts', action: 'Refresh', onAction: _load),
            if (alerts == null)
              error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock()
            else if (alerts!.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                child: NoteBox('No open alerts near you right now.', icon: LucideIcons.radar),
              )
            else
              GroupedList(children: [
                for (final a in alerts!)
                  ListRow(
                    leading: IconTile(LucideIcons.siren, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                    title: a.accepted ? 'You\'re responding' : (a.category == 'A' ? 'Someone may be in danger' : 'Urgent legal help'),
                    subtitle: [if (a.distanceKm != null) 'About ${sosKm(a.distanceKm)}', if (a.raisedAt != null) agoLabel(a.raisedAt), '${a.acceptedCount} accepted'].join(' · '),
                    trailing: CategoryPill(a.category),
                    onTap: () async {
                      await push(context, IncomingSosScreen(incidentId: a.incidentId), fullscreen: true);
                      _load();
                    },
                  ),
              ]),
            if (recent.isNotEmpty) ...[
              SectionHeader('Recent responses', action: 'All', onAction: () => push(context, const SosHistoryScreen())),
              GroupedList(children: [
                for (final h in recent)
                  ListRow(
                    title: h.code,
                    subtitle: '${Fmt.time(h.createdAt)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(h.createdAt)))}${h.myStatus == null ? '' : ' · You: ${responderStatusLabel(h.myStatus!)}'}',
                    trailing: CategoryPill(h.category),
                    onTap: () => push(context, IncidentReportScreen(incidentId: h.id)),
                  ),
              ]),
            ],
            const SectionHeader('Safety'),
            GroupedList(children: [
              ListRow(title: 'Contact requests', subtitle: 'Be someone\'s trusted contact', leading: const Icon(LucideIcons.heartHandshake, size: 18, color: AppColors.ink2), onTap: () => push(context, const ContactInvitesScreen())),
              ListRow(title: 'Emergency numbers', leading: const Icon(LucideIcons.shieldAlert, size: 18, color: AppColors.oxblood), onTap: () => showEmergencyNumbers(context)),
            ]),
          ],
        ),
      ),
    );
  }
}
