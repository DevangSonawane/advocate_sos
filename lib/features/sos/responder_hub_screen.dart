import 'dart:async';

import '../diary/police_admin_screen.dart';
import '../../core/ui.dart';
import '../../data/api/sos_service.dart';
import '../../services/availability_tracker.dart';
import '../../services/realtime_service.dart';
import '../nearby/availability_card.dart';
import 'contact_invites_screen.dart';
import 'incident_report_screen.dart';
import 'incoming_sos_screen.dart';
import 'my_responses.dart';
import 'sos_history_screen.dart';
import 'sos_settings_screen.dart';
import 'sos_widgets.dart';

/// The Respond side of the advocate's SOS tab. The one Available switch, open alerts (`GET /v1/sos/incoming`), recent
/// responses, contact requests and emergency numbers.
class ResponderHubScreen extends StatefulWidget {
  const ResponderHubScreen({super.key, this.header, this.onAlerts});

  /// The Get help / Respond switch.
  final Widget? header;

  /// How many alerts wait for an answer.
  final ValueChanged<int>? onAlerts;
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
    // Alerts pause while my own SOS is open, and come back after it.
    SosService.instance.own.addListener(_load);
    _load();
    _events = RealtimeService.instance.events.listen((e) {
      if (const {'connect', 'me:changed', 'sos:incoming', 'sos:closed', 'sos:ended'}.contains(e.name)) _load();
    });
  }

  @override
  void dispose() {
    SosService.instance.own.removeListener(_load);
    _events?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final t = AvailabilityTracker.instance;
    if (!t.eligible) {
      if (mounted) setState(() => alerts = const []);
      return;
    }
    try {
      final (a, _) = await SosService.instance.incoming();
      final (h, _, _) = await SosService.instance.history(role: 'responded', limit: 10);
      if (!mounted) return;
      setState(() {
        // Accepted ones are under My responses.
        alerts = [for (final x in a) if (!x.accepted) x];
        recent = h.where((x) => !x.responding).take(3).toList();
        error = null;
      });
      widget.onAlerts?.call(alerts!.length);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AvailabilityTracker.instance;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
        onRefresh: () async {
          await t.load();
          await _load();
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.dock),
          children: [
            // Same places as on the Get help side, so nothing jumps.
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 6, Space.gutter, 0),
              child: Row(children: [
                const Call112Button(compact: true),
                const Spacer(),
                CircleIconButton(LucideIcons.history, size: 42, onTap: () => push(context, const SosHistoryScreen(initialTab: 1))),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.settings2, size: 42, onTap: () => push(context, const SosSettingsScreen())),
              ]),
            ),
            if (widget.header != null) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 10, Space.gutter, Space.xs), child: widget.header!),
            const PageHeading('Respond', padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0)),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
              child: Text('Help clients and fellow advocates in trouble near you. You get a loud alert when you\'re available.', style: AppText.body),
            ),
            const SizedBox(height: Space.md),
            if (t.eligible)
              const AvailabilityCard()
            else
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                child: WarningBox('Only verified advocates can respond to SOS alerts. You\'ll get the Available switch once your enrolment is verified. You can raise your own SOS any time.'),
              ),
            MyResponses(onChanged: _load),
            SectionHeader('Open alerts', action: 'Refresh', onAction: _load),
            if (SosService.instance.own.value != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: Pressable(
                  onTap: () => openOwnSos(context),
                  child: const NoteBox('Alerts are paused while your own SOS is open. They start again once it ends. Tap to open your SOS.', icon: LucideIcons.siren, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft),
                ),
              )
            else if (alerts == null)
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
                    title: switch ((a.fromAdvocate, a.category)) {
                      (true, 'A') => 'A colleague may be in danger',
                      (true, _) => 'A colleague needs legal help',
                      (_, 'A') => 'Someone may be in danger',
                      _ => 'Urgent legal help',
                    },
                    subtitle: [if (a.distanceKm != null) 'About ${sosKm(a.distanceKm)}', if (a.raisedAt != null) agoLabel(a.raisedAt), '${a.acceptedCount} accepted', if (a.hasMessage) sosMessageChip(a.messageType)].join(' · '),
                    trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      CategoryPill(a.category),
                      if (a.fromAdvocate) ...[const SizedBox(height: 4), const AdvocateBadge()],
                    ]),
                    onTap: () async {
                      await push(context, IncomingSosScreen(incidentId: a.incidentId), fullscreen: true);
                      _load();
                    },
                  ),
              ]),
            if (recent.isNotEmpty) ...[
              SectionHeader('Recent responses', action: 'All', onAction: () => push(context, const SosHistoryScreen(initialTab: 1))),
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
              ListRow(title: 'Police stations', subtitle: 'Near you, with phone and directions', leading: const Icon(LucideIcons.shield, size: 18, color: AppColors.ink2), onTap: () => push(context, const PoliceAdminScreen())),
            ]),
          ],
        ),
      ),
      ),
    );
  }
}
