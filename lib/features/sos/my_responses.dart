import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_runtime.dart';
import 'incoming_sos_screen.dart';
import 'sos_incident_screen.dart';
import 'sos_widgets.dart';

/// Opens my own SOS, or goes back to it when it is already open underneath.
void openOwnSos(BuildContext context) {
  final own = SosService.instance.own.value;
  if (own == null) return;
  if (!SosRuntime.instance.reveal(own.id)) push(context, SosIncidentScreen(incidentId: own.id), fullscreen: true);
}

/// Asks, then `POST /v1/sos/{id}/withdraw`. True when I'm off that SOS.
Future<bool> withdrawFrom(BuildContext context, String id) async {
  final ok = await confirm(context, title: 'Withdraw from this SOS?', message: 'They\'ll see that you can\'t come, and another advocate can take your place.', action: 'Withdraw');
  if (!ok) return false;
  try {
    await SosService.instance.withdraw(id);
    if (context.mounted) showToast(context, 'You\'ve withdrawn from this SOS.');
    return true;
  } on ApiException catch (e) {
    if (e.code == 'NOT_FOUND') return true;
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// "You raised your own SOS", on an SOS I had already accepted (11a §d).
class OwnSosBanner extends StatelessWidget {
  const OwnSosBanner({super.key, required this.onWithdraw, this.onOpen});

  /// Null while something is being sent.
  final VoidCallback? onWithdraw;

  /// Leads back to my own SOS; hidden when this is already on it.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(color: AppColors.oxbloodSoft, borderRadius: Radii.rMd, border: Border.all(color: AppColors.oxblood.withValues(alpha: 0.25))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(padding: EdgeInsets.only(top: 1), child: Icon(LucideIcons.siren, size: 18, color: AppColors.oxblood)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('You raised your own SOS', style: AppText.titleSm.copyWith(color: AppColors.oxblood)),
                const SizedBox(height: 2),
                Text('They still expect you. Withdraw if you can\'t go.', style: AppText.caption.copyWith(color: AppColors.ink2)),
              ]),
            ),
          ]),
          const SizedBox(height: Space.sm),
          Row(children: [
            Expanded(child: AppButton('Withdraw', tone: ButtonTone.danger, onTap: onWithdraw)),
            if (onOpen != null) ...[
              const SizedBox(width: Space.xs),
              Expanded(child: AppButton('My SOS', tone: ButtonTone.secondary, onTap: onOpen)),
            ],
          ]),
        ]),
      );
}

/// "My responses": SOS I accepted that are still open. Nothing when there
/// are none. While my own SOS is open each one carries the banner.
class MyResponses extends StatefulWidget {
  const MyResponses({super.key, this.onOwnSos = false, this.onChanged});

  /// Shown on my own SOS screen, so there is no way "back" to it.
  final bool onOwnSos;
  final VoidCallback? onChanged;
  @override
  State<MyResponses> createState() => _MyResponsesState();
}

class _MyResponsesState extends State<MyResponses> {
  List<SosHistoryItem> items = const [];
  StreamSubscription<SocketEvent>? _events;
  String? busy;

  @override
  void initState() {
    super.initState();
    SosService.instance.own.addListener(_load);
    _events = RealtimeService.instance.events.listen((e) {
      if (const {'connect', 'sos:ended'}.contains(e.name)) _load();
    });
    _load();
  }

  @override
  void dispose() {
    SosService.instance.own.removeListener(_load);
    _events?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!SosRuntime.instance.isVerifiedAdvocate) return;
    try {
      final r = await SosService.instance.openResponses();
      if (mounted) setState(() => items = r);
    } catch (_) {
      // Keep what is shown; the next event or visit tries again.
    }
  }

  Future<void> _open(SosHistoryItem h) async {
    if (!SosRuntime.instance.reveal(h.id)) await push(context, IncomingSosScreen(incidentId: h.id), fullscreen: true);
    _load();
    widget.onChanged?.call();
  }

  Future<void> _withdraw(SosHistoryItem h) async {
    setState(() => busy = h.id);
    final off = await withdrawFrom(context, h.id);
    if (off) SosRuntime.instance.close(h.id);
    if (!mounted) return;
    setState(() {
      busy = null;
      if (off) items = [for (final i in items) if (i.id != h.id) i];
    });
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: SosService.instance.own,
      builder: (context, own, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader('My responses'),
        for (final h in items)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                ListRow(
                  leading: IconTile(LucideIcons.handHelping, bg: AppColors.greenSoft, fg: AppColors.green),
                  title: 'You\'re responding',
                  subtitle: '${h.code} · ${responderStatusLabel(h.myStatus!)}',
                  trailing: CategoryPill(h.category),
                  onTap: () => _open(h),
                ),
                if (own != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.sm),
                    child: OwnSosBanner(onWithdraw: busy == null ? () => _withdraw(h) : null, onOpen: widget.onOwnSos ? null : () => openOwnSos(context)),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}
