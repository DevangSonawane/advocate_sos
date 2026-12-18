import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/bar_service.dart';
import '../../data/api/pager.dart';
import '../../data/api/court_service.dart';
import '../client/advocate_profile_screen.dart';
import '../courts/courts_screen.dart';
import '../courts/holidays_screen.dart';
import '../nearby/nearby_widgets.dart';

/// Bar association in the Digital Diary: each court and the app-verified
/// advocates who practise there. My own court first.
class BarAssociationScreen extends StatefulWidget {
  const BarAssociationScreen({super.key});
  @override
  State<BarAssociationScreen> createState() => _BarAssociationScreenState();
}

class _BarAssociationScreenState extends State<BarAssociationScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  String? query, state, district;
  late final pager = Pager<BarCourt>((c) => BarService.instance.courts(q: query, state: state, district: district, cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final n = v.trim().length < 2 ? null : v.trim();
      if (n == query) return;
      query = n;
      pager.load(reset: true);
    });
  }

  Future<void> _filters() async {
    final s = TextEditingController(text: state), d = TextEditingController(text: district);
    final r = await showAppSheet<(String, String)>(
      context,
      title: 'Filter courts',
      child: Builder(
        builder: (ctx) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'State', controller: s, hint: 'e.g. Maharashtra'),
            const SizedBox(height: Space.sm),
            AppField(label: 'District', controller: d, hint: 'e.g. Pune'),
            const SizedBox(height: Space.md),
            Row(children: [
              Expanded(child: AppButton('Clear', tone: ButtonTone.secondary, onTap: () => Navigator.of(ctx).pop(('', '')))),
              const SizedBox(width: Space.sm),
              Expanded(child: AppButton('Show courts', onTap: () => Navigator.of(ctx).pop((s.text.trim(), d.text.trim())))),
            ]),
          ]),
        ),
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      state = r.$1.isEmpty ? null : r.$1;
      district = r.$2.isEmpty ? null : r.$2;
    });
    pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(actions: [
          CircleIconButton(LucideIcons.calendarX2, onTap: () => push(context, const HolidaysScreen())),
          CircleIconButton(LucideIcons.landmark, onTap: () => push(context, const CourtsScreen())),
        ]),
        body: PagedList<BarCourt>(
          pager: pager,
          empty: 'No courts match',
          emptyIcon: LucideIcons.landmark,
          header: [
            const PageHeading('Bar association'),
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Row(children: [
                Expanded(child: SearchField(hint: 'Court, city or district', controller: q, onChanged: _search)),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.slidersHorizontal, badge: state != null || district != null, onTap: _filters),
              ]),
            ),
            const SizedBox(height: Space.md),
          ],
          builder: (context, b) => AppCard(
            onTap: () => push(context, BarCourtScreen(court: b.court)),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              IconTile(LucideIcons.landmark, size: 44, bg: b.isMine ? AppColors.brassSoft : AppColors.navySoft, fg: b.isMine ? AppColors.brass : AppColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.court.name, style: AppText.titleSm),
                  const SizedBox(height: 2),
                  Text([if (b.court.place.isNotEmpty) b.court.place, b.advocateCount == 1 ? '1 advocate' : '${b.advocateCount} advocates'].join(' · '), style: AppText.caption),
                ]),
              ),
              if (b.isMine) const Pill('Your court', tone: Tone.brass) else const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
            ]),
          ),
        ),
      );
}

/// The advocates of one court. Public card only.
class BarCourtScreen extends StatefulWidget {
  const BarCourtScreen({super.key, required this.court});
  final Court court;
  @override
  State<BarCourtScreen> createState() => _BarCourtScreenState();
}

class _BarCourtScreenState extends State<BarCourtScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  String? query;
  late final pager = Pager<BarAdvocate>((c) => BarService.instance.advocates(widget.court.id, q: query, cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final n = v.trim().length < 2 ? null : v.trim();
      if (n == query) return;
      query = n;
      pager.load(reset: true);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<BarAdvocate>(
          pager: pager,
          empty: query == null ? 'No advocates here yet' : 'No advocates match',
          emptyIcon: LucideIcons.users,
          header: [
            PageHeading(widget.court.name),
            if (widget.court.place.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 4, Space.gutter, 0), child: Text(widget.court.place, style: AppText.bodySm)),
            const SizedBox(height: Space.md),
            Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: SearchField(hint: 'Advocate name', controller: q, onChanged: _search)),
            const SizedBox(height: Space.md),
          ],
          builder: (context, a) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AdvocateTile(a: a.card, onTap: () => push(context, AdvocateProfileScreen(advocateId: a.card.id, initial: a.card))),
            if (a.isMe) const Padding(padding: EdgeInsets.only(top: 4, left: 4), child: Pill('You', tone: Tone.brass)),
          ]),
        ),
      );
}
