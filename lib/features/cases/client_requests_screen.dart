import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/client_lead_service.dart';
import '../../data/models.dart' show ChatThread;
import '../chat/chat_screen.dart';

/// Advocate's inbox of user-created client leads (Type 2 Leads).
/// Supports filters, Hide (still acceptable until dismissed), Dismiss, and
/// Accept (deducts 10 credits to unlock client contact & chat).
class ClientRequestsScreen extends StatelessWidget {
  const ClientRequestsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(actions: [
        ListenableBuilder(
          listenable: ClientLeadService.instance,
          builder: (context, _) => Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Pressable(
              onTap: () => showAddCreditsSheet(context),
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: AppColors.brassSoft, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.brass.withValues(alpha: 0.3))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.coins, size: 15, color: AppColors.brass),
                  const SizedBox(width: 6),
                  Text('${ClientLeadService.instance.credits} cr', style: AppText.label.copyWith(color: AppColors.ink)),
                  const SizedBox(width: 4),
                  const Icon(LucideIcons.plus, size: 13, color: AppColors.brass),
                ]),
              ),
            ),
          ),
        ),
      ]),
      body: const ClientRequestsView(),
    );
  }
}

Future<void> showAddCreditsSheet(BuildContext context) => showAppSheet(
      context,
      title: 'Lead credits',
      subtitle: 'Accepting a client lead uses 10 credits to unlock full case details and direct messaging.',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppCard(
            color: AppColors.navySoft,
            borderColor: AppColors.navy.withValues(alpha: 0.15),
            child: Row(children: [
              const IconTile(LucideIcons.wallet, bg: AppColors.navy, fg: Colors.white),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Available balance', style: AppText.caption),
                  Text('${ClientLeadService.instance.credits} credits', style: AppText.h3),
                ]),
              ),
              const Pill('10 cr / lead', tone: Tone.brass),
            ]),
          ),
          const SizedBox(height: Space.md),
          Row(children: [
            for (final amt in const [25, 50, 100]) ...[
              if (amt != 25) const SizedBox(width: 8),
              Expanded(
                child: AppButton(
                  '+$amt cr',
                  compact: true,
                  tone: amt == 50 ? ButtonTone.primary : ButtonTone.secondary,
                  onTap: () {
                    ClientLeadService.instance.addCredits(amt);
                    Navigator.of(context).pop();
                    showToast(context, 'Added $amt credits to your wallet');
                  },
                ),
              ),
            ],
          ]),
        ]),
      ),
    );

/// Reusable view for user-created nearby client leads (used in [ClientRequestsScreen]
/// and inside [LeadsScreen] under the "Client leads" tab).
class ClientRequestsView extends StatefulWidget {
  const ClientRequestsView({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<ClientRequestsView> createState() => _ClientRequestsViewState();
}

class _ClientRequestsViewState extends State<ClientRequestsView> {
  static const _statusLabels = ['Open', 'Hidden', 'Accepted', 'All'];
  static const _matters = ['Property', 'Criminal', 'Family', 'Consumer', 'Civil', 'Labour'];
  static const _modes = ['In person', 'Phone call', 'Video'];

  int _statusTab = 0; // 0 open, 1 hidden, 2 accepted, 3 all
  String? _matter;
  String? _mode;
  double? _maxDistanceKm;
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool get _hasFilters => _matter != null || _mode != null || _maxDistanceKm != null;

  List<ClientLead> _filtered(ClientLeadService svc) {
    final base = switch (_statusTab) {
      0 => svc.open,
      1 => svc.hidden,
      2 => svc.accepted,
      _ => svc.all,
    };
    final query = _q.text.trim().toLowerCase();
    return [
      for (final l in base)
        if ((_matter == null || l.matterType == _matter) &&
            (_mode == null || l.mode == _mode) &&
            (_maxDistanceKm == null || l.distanceKm <= _maxDistanceKm!) &&
            (query.isEmpty ||
                l.clientName.toLowerCase().contains(query) ||
                l.title.toLowerCase().contains(query) ||
                l.description.toLowerCase().contains(query) ||
                l.area.toLowerCase().contains(query) ||
                l.matterType.toLowerCase().contains(query)))
          l,
    ];
  }

  Future<void> _openFilters() async {
    String? m = _matter;
    String? mode = _mode;
    double? dist = _maxDistanceKm;
    await showAppSheet(
      context,
      title: 'Filter client requests',
      child: StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Matter type', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChipX('All', selected: m == null, onTap: () => set(() => m = null)),
              for (final x in _matters) ChoiceChipX(x, selected: m == x, onTap: () => set(() => m = x)),
            ]),
            const SizedBox(height: Space.md),
            Text('Maximum distance', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChipX('Any', selected: dist == null, onTap: () => set(() => dist = null)),
              for (final d in const [3.0, 5.0, 10.0]) ChoiceChipX('Within ${d.toInt()} km', selected: dist == d, onTap: () => set(() => dist = d)),
            ]),
            const SizedBox(height: Space.md),
            Text('Consultation mode', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChipX('Any', selected: mode == null, onTap: () => set(() => mode = null)),
              for (final x in _modes) ChoiceChipX(x, selected: mode == x, onTap: () => set(() => mode = x)),
            ]),
            const SizedBox(height: Space.lg),
            AppButton('Apply filters', onTap: () => Navigator.of(ctx).pop()),
            if (m != null || dist != null || mode != null) ...[
              const SizedBox(height: Space.xs),
              AppButton('Clear all', tone: ButtonTone.ghost, onTap: () {
                m = null;
                dist = null;
                mode = null;
                Navigator.of(ctx).pop();
              }),
            ],
          ]),
        ),
      ),
    );
    setState(() {
      _matter = m;
      _mode = mode;
      _maxDistanceKm = dist;
    });
  }

  Future<void> _acceptWithCredits(ClientLead l) async {
    final svc = ClientLeadService.instance;
    if (svc.credits < l.creditCost) {
      await showAddCreditsSheet(context);
      return;
    }
    final ok = await confirm(
      context,
      title: 'Accept request for ${l.creditCost} credits?',
      message: 'This deducts ${l.creditCost} credits from your ${svc.credits}-credit balance to unlock ${l.clientName}\'s contact details and open direct chat.',
      action: 'Pay ${l.creditCost} credits & Accept',
    );
    if (!ok || !mounted) return;
    final success = svc.accept(l.id);
    if (!success) {
      await showAddCreditsSheet(context);
      return;
    }
    showToast(context, 'Accepted · ${l.creditCost} credits used. Chat unlocked!');
  }

  Future<void> _dismissLead(ClientLead l) async {
    final ok = await confirm(
      context,
      title: 'Dismiss this request permanently?',
      message: 'Once dismissed, you will no longer be able to accept or view ${l.clientName}\'s request.',
      action: 'Dismiss',
    );
    if (!ok || !mounted) return;
    ClientLeadService.instance.dismiss(l.id);
    showToast(context, 'Request dismissed', icon: LucideIcons.trash2);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ClientLeadService.instance,
      builder: (context, _) {
        final svc = ClientLeadService.instance;
        final items = _filtered(svc);
        return ListView(
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            if (!widget.embedded) ...[
              const PageHeading(
                'Client requests',
                subtitle: 'User-created leads near you. Pay credits to accept, unlock contact details & message.',
              ),
              const SizedBox(height: Space.md),
            ],
            // Credit summary strip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                onTap: () => showAddCreditsSheet(context),
                color: AppColors.brassSoft,
                borderColor: AppColors.brass.withValues(alpha: 0.25),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  const Icon(LucideIcons.coins, size: 18, color: AppColors.brass),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${svc.credits} credits available · 10 credits per accepted lead',
                      style: AppText.label.copyWith(color: AppColors.ink),
                    ),
                  ),
                  Text('Add credits', style: AppText.label.copyWith(color: AppColors.brass)),
                ]),
              ),
            ),
            const SizedBox(height: Space.md),
            // Search + Filter button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Expanded(
                  child: SearchField(
                    hint: 'Search matter, area or client',
                    controller: _q,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.slidersHorizontal, badge: _hasFilters, onTap: _openFilters),
              ]),
            ),
            const SizedBox(height: Space.md),
            ChipRow(
              labels: _statusLabels,
              counts: [svc.open.length, svc.hidden.length, svc.accepted.length, svc.all.length],
              selected: _statusTab,
              onSelect: (i) => setState(() => _statusTab = i),
            ),
            const SizedBox(height: Space.md),
            if (items.isEmpty)
              EmptyBlock(
                _statusTab == 1 ? 'No hidden requests' : 'No matching client requests',
                icon: LucideIcons.inbox,
                detail: _hasFilters ? 'Try clearing some filters.' : 'Requests created by users near you appear here.',
              )
            else
              for (final r in items)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                  child: _ClientRequestCard(
                    lead: r,
                    onAccept: () => _acceptWithCredits(r),
                    onHide: () {
                      svc.hide(r.id);
                      showToast(context, 'Hidden · still available to accept under Hidden');
                    },
                    onDismiss: () => _dismissLead(r),
                    onMessage: () => push(context, ChatScreen(thread: ChatThread(r.clientName, '', '', subtitle: '${r.matterType} · ${r.area}'))),
                    onCall: () => launchUrl(Uri(scheme: 'tel', path: r.clientPhone)).catchError((_) => false),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _ClientRequestCard extends StatelessWidget {
  const _ClientRequestCard({
    required this.lead,
    required this.onAccept,
    required this.onHide,
    required this.onDismiss,
    required this.onMessage,
    required this.onCall,
  });

  final ClientLead lead;
  final VoidCallback onAccept;
  final VoidCallback onHide;
  final VoidCallback onDismiss;
  final VoidCallback onMessage;
  final VoidCallback onCall;

  @override
  Widget build(BuildContext context) {
    final l = lead;
    final hidden = l.state == ClientLeadState.hidden;
    final accepted = l.state == ClientLeadState.accepted;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(l.clientName, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.clientName, style: AppText.titleSm),
              Text('${l.area} · ${l.distanceKm} km away', style: AppText.caption),
            ]),
          ),
          Pill(l.matterType, tone: Tone.navy),
        ]),
        const SizedBox(height: 10),
        Text(l.title, style: AppText.titleSm),
        const SizedBox(height: 4),
        Text(l.description, style: AppText.bodySm.copyWith(color: AppColors.ink)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          Pill(l.mode, tone: Tone.neutral, icon: LucideIcons.calendarClock),
          Pill(l.urgency, tone: Tone.amber),
          if (l.budgetLabel != null) Pill(l.budgetLabel!, tone: Tone.brass),
          if (hidden) const Pill('Hidden', tone: Tone.neutral, icon: LucideIcons.eyeOff),
          if (accepted) const Pill('Unlocked', tone: Tone.green, icon: LucideIcons.circleCheck),
        ]),
        const SizedBox(height: Space.md),
        if (accepted) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(LucideIcons.phone, size: 15, color: AppColors.green),
              const SizedBox(width: 8),
              Expanded(child: Text('Contact unlocked: ${l.clientPhone}', style: AppText.label.copyWith(color: AppColors.green))),
            ]),
          ),
          const SizedBox(height: Space.sm),
          Row(children: [
            Expanded(child: AppButton('Message client', compact: true, icon: LucideIcons.messageCircle, onTap: onMessage)),
            const SizedBox(width: Space.sm),
            CircleIconButton(LucideIcons.phone, onTap: onCall),
          ]),
        ] else ...[
          Row(children: [
            if (!hidden) ...[
              Expanded(child: AppButton('Hide', compact: true, tone: ButtonTone.secondary, onTap: onHide)),
              const SizedBox(width: Space.sm),
            ] else ...[
              Expanded(child: AppButton('Dismiss', compact: true, tone: ButtonTone.danger, onTap: onDismiss)),
              const SizedBox(width: Space.sm),
            ],
            Expanded(
              flex: 2,
              child: AppButton('Accept (${l.creditCost} cr)', compact: true, icon: LucideIcons.coins, onTap: onAccept),
            ),
            if (!hidden) ...[
              const SizedBox(width: 6),
              CircleIconButton(LucideIcons.x, size: 40, onTap: onDismiss),
            ],
          ]),
        ],
      ]),
    );
  }
}
