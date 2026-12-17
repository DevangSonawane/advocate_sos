import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import '../../data/models.dart' show ChatThread;
import '../../state/session.dart';
import '../chat/chat_screen.dart';
import '../nearby/nearby_widgets.dart';

/// Public profile of a verified advocate (`GET /v1/advocates/{id}`, guide
/// M14). Never phone, email or coordinates: area and rounded distance only.
/// ⋮ → Block (`POST /v1/users/{id}/block`); 404 → "This profile is not
/// available." and back.
class AdvocateProfileScreen extends StatefulWidget {
  const AdvocateProfileScreen({super.key, required this.advocateId, this.initial, this.near});
  final String advocateId;

  /// The list card, shown while the profile loads.
  final AdvocateCard? initial;

  /// Adds `distanceKm` from this point.
  final GeoPoint? near;
  @override
  State<AdvocateProfileScreen> createState() => _AdvocateProfileScreenState();
}

class _AdvocateProfileScreenState extends State<AdvocateProfileScreen> {
  AdvocatePublic? a;
  Object? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await NearbyService.instance.advocate(widget.advocateId, lat: widget.near?.lat, lng: widget.near?.lng);
      if (mounted) setState(() => a = r);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND') {
        showToast(context, 'This profile is not available.', icon: LucideIcons.circleAlert);
        Navigator.of(context).maybePop();
      } else {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  bool get mine => Session.instance.user?.id == widget.advocateId;

  Future<void> _block() async {
    final name = a?.name ?? widget.initial?.name ?? 'this user';
    final ok = await confirm(
      context,
      title: 'Block $name?',
      message: 'You won\'t see each other in Nearby, search, profiles or SOS. You can unblock from Settings → Blocked users.',
      action: 'Block',
    );
    if (!ok || !mounted) return;
    try {
      await NearbyService.instance.block(widget.advocateId);
      if (!mounted) return;
      showToast(context, '$name is blocked.');
      Navigator.of(context).maybePop();
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  void _more() => showAppSheet(
        context,
        title: 'More',
        child: Builder(
          builder: (ctx) => Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: GroupedList(inset: 52, children: [
              ListRow(
                leading: const Icon(LucideIcons.ban, size: 20, color: AppColors.oxblood),
                title: 'Block',
                chevron: false,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _block();
                },
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final AdvocateCard? c = a ?? widget.initial;
    return Scaffold(
      appBar: TopBar(actions: [
        // No Block on your own profile (CANNOT_BLOCK_SELF).
        if (!mine) CircleIconButton(LucideIcons.ellipsis, onTap: _more),
        const SizedBox(width: Space.gutter),
      ]),
      body: c == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xxl),
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Avatar(c.name, size: 76, verified: c.verified, photoUrl: c.photoUrl),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const SizedBox(height: 4),
                        Text(c.name, style: AppText.h2),
                        const SizedBox(height: 4),
                        if (c.practiceAreas.isNotEmpty) Text(c.practiceAreas.map(practiceLabel).join(', '), style: AppText.bodySm),
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          if (c.verified) const Pill('Bar Council verified', tone: Tone.brass, icon: LucideIcons.badgeCheck),
                          if (c.available) const Pill('Available', tone: Tone.green, dot: true),
                        ]),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: Space.lg),
                  AppCard(
                    padding: const EdgeInsets.symmetric(vertical: Space.md),
                    child: Row(children: [
                      _Stat(c.yearsAtBar == null ? '–' : '${c.yearsAtBar}', 'Years at Bar'),
                      Container(width: 1, height: 30, color: AppColors.line),
                      _Stat(a == null ? '–' : '${a!.sosResponded}', 'SOS responded'),
                      Container(width: 1, height: 30, color: AppColors.line),
                      _Stat(c.distanceKm == null ? '–' : kmLabel(c.distanceKm!), 'From you'),
                    ]),
                  ),
                  if (a?.bio != null && a!.bio!.isNotEmpty) ...[
                    const SectionHeader('About', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                    Text(a!.bio!, style: AppText.body.copyWith(color: AppColors.ink)),
                  ],
                  const SectionHeader('Details', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                    child: Column(children: [
                      if (c.primaryCourt != null) KeyValue('Practises at', c.primaryCourt!.name),
                      if (c.area != null) KeyValue('Area', c.area!),
                      if (a?.barAssociation != null) KeyValue('Bar Association', a!.barAssociation!),
                      if (a != null && a!.languages.isNotEmpty) KeyValue('Languages', a!.languages.join(', ')),
                    ]),
                  ),
                  const SizedBox(height: Space.md),
                  const NoteBox('Fees and engagement terms are agreed directly with the advocate.', icon: LucideIcons.info),
                ],
              ),
            ),
      bottomNavigationBar: c == null || mine
          ? null
          : BottomActionBar(
              child: Row(children: [
                CircleIconButton(
                  LucideIcons.messageCircle,
                  size: 54,
                  onTap: () => push(context, ChatScreen(thread: ChatThread(c.name, '', '', subtitle: c.practiceAreas.map(practiceLabel).join(', ')))),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: AppButton('Request consultation', onTap: () => showAppSheet(
                        context,
                        title: 'Request a consultation',
                        subtitle: '${c.name} will be notified and can accept or decline.',
                        child: _RequestForm(name: c.name),
                      )),
                ),
              ]),
            ),
    );
  }
}

class _RequestForm extends StatefulWidget {
  const _RequestForm({required this.name});
  final String name;
  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  int mode = 0;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SelectField(label: 'Type of matter', value: 'Property dispute'),
          const SizedBox(height: Space.md),
          const AppField(label: 'Briefly describe your issue', maxLines: 3, hint: 'What happened, and what help do you need?'),
          const SizedBox(height: Space.md),
          Align(alignment: Alignment.centerLeft, child: Text('Preferred', style: AppText.label.copyWith(color: AppColors.ink2))),
          const SizedBox(height: 8),
          Segmented(items: const ['In person', 'Phone call', 'Chat'], index: mode, onChanged: (i) => setState(() => mode = i)),
          const SizedBox(height: Space.lg),
          AppButton('Send request', onTap: () {
            Navigator.of(context).pop();
            showToast(context, 'Request sent to ${widget.name}');
          }),
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.v, this.l);
  final String v;
  final String l;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(v, style: AppText.numeral(22)),
          const SizedBox(height: 4),
          Text(l, style: AppText.caption),
        ]),
      );
}
