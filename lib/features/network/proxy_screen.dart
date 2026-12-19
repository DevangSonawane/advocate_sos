import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/pager.dart';
import '../../data/api/proxy_service.dart';
import '../../state/session.dart';
import '../cases/client_requests_screen.dart' show askChamberLocation;
import '../profile/edit_profile_screen.dart';
import 'proxy_detail_screen.dart';
import 'proxy_form_screen.dart';

export 'proxy_detail_screen.dart';
export 'proxy_form_screen.dart';

/// Proxy counsel (Diary → Proxy). Verified advocates only.
class ProxyScreen extends StatelessWidget {
  const ProxyScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: const TopBar(title: 'Proxy counsel'), body: ProxyView(bottom: pageBottom(context)));
}

/// "₹1,500" or "Mutual favour".
String proxyFee(ProxyRequest r) => r.feePaise == null ? 'Mutual favour' : Fmt.rupees(r.feePaise!).replaceFirst(RegExp(r'\.00$'), '');

Tone proxyTone(String status) => switch (status) { 'open' => Tone.navy, 'accepted' || 'completed' => Tone.green, 'no_show' => Tone.red, 'expired' => Tone.amber, _ => Tone.neutral };

/// Near me (soonest first) and Mine.
class ProxyView extends StatefulWidget {
  const ProxyView({super.key, this.bottom = Space.dock});
  final double bottom;
  @override
  State<ProxyView> createState() => _ProxyViewState();
}

class _ProxyViewState extends State<ProxyView> with LiveRefresh {
  static const _roles = <String?, String>{null: 'All', 'requested': 'Requested', 'accepted': 'Accepted by me'};
  static const _statuses = <String?, String>{null: 'Any status', ...proxyStatuses};

  int tab = 0; // 0 near me, 1 mine
  String? role;
  String? status;
  bool locationNeeded = false;
  bool? _verified;
  late final pager = Pager<ProxyRequest>(_fetch);

  Future<(List<ProxyRequest>, String?)> _fetch(String? c) async {
    if (tab == 1) return ProxyService.instance.mine(role: role, status: status, cursor: c);
    final r = await ProxyService.instance.near(cursor: c);
    locationNeeded = r.locationNeeded;
    return (r.items, r.next);
  }

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_onSession);
    _onSession();
    listenLive(const {'proxy:updated', 'connect'}, (e) {
      if (_verified != true) return;
      if (e.name == 'connect') {
        if (pager.error != null) pager.load(reset: true);
      } else {
        _refresh('${e.data['id']}');
      }
    });
  }

  @override
  void dispose() {
    Session.instance.removeListener(_onSession);
    pager.dispose();
    super.dispose();
  }

  /// Loads once I'm verified; until then the server answers 403.
  void _onSession() {
    final v = Session.instance.verifiedAdvocate;
    if (v == _verified) return;
    _verified = v;
    if (v) pager.load(reset: true);
    if (mounted) setState(() {});
  }

  bool _belongs(ProxyRequest r) => tab == 0 ? r.open && r.myRole == 'viewer' : r.myRole != 'viewer' && (status == null || r.status == status);

  /// One item changed: refetch just that one.
  Future<void> _refresh(String id) async {
    if (!pager.items.any((r) => r.id == id)) {
      // A new one for this list (e.g. mine was just accepted, or back to open).
      if (pager.loaded && !pager.loading) pager.load(reset: true);
      return;
    }
    try {
      final r = await ProxyService.instance.get(id);
      if (mounted) _put(r);
    } on ApiException catch (e) {
      if (mounted && e.status == 404) pager.replaceWhere((x) => x.id == id, (_) => null);
    } catch (_) {}
  }

  void _put(ProxyRequest r) => pager.replaceWhere((x) => x.id == r.id, (_) => _belongs(r) ? r : null);

  Future<void> _open(ProxyRequest r) async {
    await push(context, ProxyDetailScreen(id: r.id, initial: r));
    if (mounted) _refresh(r.id);
  }

  Future<void> _accept(ProxyRequest r) async {
    final x = await acceptProxy(context, r, onStale: () => _refresh(r.id));
    if (x == null || !mounted) return;
    _put(x);
    _open(x);
  }

  Future<void> _new() async {
    final r = await push<ProxyRequest>(context, const ProxyFormScreen(), fullscreen: true);
    if (r == null || !mounted) return;
    setState(() {
      tab = 1;
      role = null;
      status = null;
    });
    pager.load(reset: true);
    push(context, ProxyDetailScreen(id: r.id, initial: r));
  }

  void _reload(void Function() change) {
    setState(change);
    pager.load(reset: true);
  }

  static Widget _gutter(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: child);

  @override
  Widget build(BuildContext context) {
    final banner = _gutter(VerifiedGate(
      child: AppCard(
        color: AppColors.navy,
        borderColor: null,
        onTap: _new,
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Can\'t make it to court?', style: AppText.title.copyWith(color: Colors.white)),
              const SizedBox(height: 4),
              Text('Ask a verified advocate nearby to take a pass-over, appearance or mention.', style: AppText.caption.copyWith(color: Colors.white70)),
            ]),
          ),
          const SizedBox(width: 12),
          Container(width: 40, height: 40, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: const Icon(LucideIcons.plus, size: 18, color: Color(0xFF0B1F44))),
        ]),
      ),
    ));
    if (_verified != true) {
      return ListView(padding: EdgeInsets.only(top: Space.xs, bottom: widget.bottom), children: [
        banner,
        const SizedBox(height: Space.md),
        const EmptyBlock(verifiedOnly, icon: LucideIcons.badgeCheck, detail: 'Proxy counsel opens when your enrolment is verified.'),
      ]);
    }
    return ListenableBuilder(
      listenable: pager,
      builder: (context, _) {
        final ask = tab == 0 && pager.loaded && locationNeeded;
        return PagedList<ProxyRequest>(
          pager: pager,
          bottom: widget.bottom,
          empty: ask ? 'Where do you practise?' : (tab == 0 ? 'No requests near you' : 'Nothing here yet'),
          emptyIcon: ask ? LucideIcons.mapPin : LucideIcons.gavel,
          emptyDetail: ask ? 'Set your primary court or chamber location to see requests near you.' : (tab == 0 ? 'New requests at courts near you appear here.' : 'Requests you send or accept appear here.'),
          header: [
            const SizedBox(height: Space.xs),
            banner,
            const SizedBox(height: Space.md),
            _gutter(Segmented(items: const ['Near me', 'Mine'], index: tab, onChanged: (i) => i == tab ? null : _reload(() => tab = i))),
            if (tab == 1) ...[
              const SizedBox(height: Space.sm),
              ChipRow(labels: _roles.values.toList(), selected: _roles.keys.toList().indexOf(role), onSelect: (i) => _reload(() => role = _roles.keys.elementAt(i))),
              const SizedBox(height: Space.xs),
              ChipRow(labels: _statuses.values.toList(), selected: _statuses.keys.toList().indexOf(status), onSelect: (i) => _reload(() => status = _statuses.keys.elementAt(i))),
            ],
            const SizedBox(height: Space.md),
          ],
          footer: [
            if (ask) ...[
              const SizedBox(height: Space.sm),
              _gutter(AppButton('Set primary court', icon: LucideIcons.landmark, onTap: () async {
                await push(context, const EditProfileScreen());
                if (mounted) pager.load(reset: true);
              })),
              const SizedBox(height: Space.xs),
              _gutter(AppButton('Set chamber location', icon: LucideIcons.mapPin, tone: ButtonTone.secondary, onTap: () async {
                await askChamberLocation(context, subtitle: 'Proxy requests are matched to courts near you. Others never see your exact location.');
                if (mounted) pager.load(reset: true);
              })),
            ] else ...[
              const SizedBox(height: Space.sm),
              _gutter(const NoteBox('Fees are settled directly between advocates.')),
            ],
          ],
          builder: (context, r) => ProxyCard(r: r, onTap: () => _open(r), onAccept: r.canAccept ? () => _accept(r) : null),
        );
      },
    );
  }
}

class ProxyCard extends StatelessWidget {
  const ProxyCard({super.key, required this.r, this.onTap, this.onAccept});
  final ProxyRequest r;
  final VoidCallback? onTap;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    // Mine: who took it. Otherwise: who asks.
    final who = r.isRequester ? r.responder : r.requester;
    Widget line(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Icon(icon, size: 13, color: AppColors.ink3),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        );
    return AppCard(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (who == null) const IconTile(LucideIcons.userSearch, size: 32, radius: 16) else Avatar(who.name, size: 32, photoUrl: who.photoUrl, verified: who.id != null),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(who?.name ?? 'Your request', style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                r.isRequester ? (who == null ? (r.open ? 'Waiting for an advocate' : 'Nobody accepted') : 'Appearing for you') : (r.isResponder ? 'You appear for them' : (r.distanceKm == null ? 'Near you' : 'Court ${r.distanceKm} km away')),
                style: AppText.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Pill(proxyFee(r), tone: r.feePaise == null ? Tone.navy : Tone.brass),
        ]),
        const SizedBox(height: 12),
        Text('${r.kindLabel} · ${r.matter}', style: AppText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        line(LucideIcons.landmark, r.courtName),
        line(LucideIcons.clock, Fmt.when(r.neededAt)),
        if (r.myRole != 'viewer') ...[const SizedBox(height: 10), Pill(r.statusLabel, tone: proxyTone(r.status))],
        if (onAccept != null) ...[
          const SizedBox(height: 12),
          AppButton('Accept', compact: true, icon: LucideIcons.check, onTap: onAccept),
        ],
      ]),
    );
  }
}
