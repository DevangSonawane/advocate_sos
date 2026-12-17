import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/advocate_service.dart' show practiceAreas;
import '../../data/api/nearby_service.dart';
import '../../data/api/pager.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import '../../services/location_service.dart';
import '../client/advocate_profile_screen.dart';
import 'nearby_screen.dart';
import 'nearby_widgets.dart';

/// The client's Find tab: every verified advocate, A → Z
/// (`GET /v1/advocates/search`), with name search (400 ms, 2+ letters),
/// practice-area chips, filters and an "Available now" toggle. "Near me"
/// opens [NearbyScreen]. Distances only if location is already allowed.
class FindAdvocatesView extends StatefulWidget {
  const FindAdvocatesView({super.key});
  @override
  State<FindAdvocatesView> createState() => _FindAdvocatesViewState();
}

class _FindAdvocatesViewState extends State<FindAdvocatesView> {
  static final _areas = ['all', ...practiceAreas.keys];
  int area = 0;
  bool onlyAvailable = false;
  AdvocateFilters filters = const AdvocateFilters();
  GeoPoint? here;
  final q = TextEditingController();
  Timer? _debounce;
  int _version = NearbyService.instance.version;

  late final pager = Pager<AdvocateCard>((c) => NearbyService.instance.search(
        filters: filters,
        lat: here?.lat,
        lng: here?.lng,
        available: onlyAvailable ? true : null,
        cursor: c,
      ));

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final a = await LocationService.instance.access();
    if (a == LocationAccess.whileInUse || a == LocationAccess.always) here = await LocationService.instance.lastKnown();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final t = v.trim();
      final next = filters.copyWith(q: t.length >= 2 ? t : null);
      if (next.q == filters.q) return;
      filters = next;
      pager.load(reset: true);
    });
  }

  void _area(int i) {
    setState(() {
      area = i;
      filters = filters.copyWith(practiceAreas: i == 0 ? const [] : [_areas[i]]);
    });
    pager.load(reset: true);
  }

  Future<void> _filters() async {
    final f = await editAdvocateFilters(context, filters);
    if (f == null) return;
    setState(() {
      filters = f;
      area = f.practiceAreas.length == 1 ? _areas.indexOf(f.practiceAreas.first) : 0;
    });
    pager.load(reset: true);
  }

  Future<void> _open(AdvocateCard a) async {
    await push(context, AdvocateProfileScreen(advocateId: a.id, initial: a, near: here));
    if (NearbyService.instance.version != _version) {
      _version = NearbyService.instance.version;
      pager.load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: pager,
        builder: (context, _) => RefreshIndicator(
          onRefresh: () => pager.load(reset: true),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 400) pager.more();
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.only(bottom: Space.dock),
              children: [
                PageHeading(
                  'Find an advocate',
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
                  trailing: CircleIconButton(LucideIcons.slidersHorizontal, badge: filters.courtId != null || filters.language != null || filters.practiceAreas.length > 1, onTap: _filters),
                ),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: SearchField(hint: 'Advocate name', controller: q, onChanged: _query),
                ),
                const SizedBox(height: Space.md),
                ChipRow(labels: [for (final a in _areas) a == 'all' ? 'All' : practiceLabel(a)], selected: area, onSelect: _area),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppCard(
                    onTap: () => push(context, const NearbyScreen(title: 'Advocates near you')),
                    child: Row(children: [
                      const IconTile(LucideIcons.locateFixed, bg: AppColors.navySoft, fg: AppColors.navy, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Available near me', style: AppText.titleSm),
                          Text('Within 2, 5, 10 or 25 km, or near a place', style: AppText.caption),
                        ]),
                      ),
                      const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                    ]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm),
                  child: Row(children: [
                    Expanded(child: Text('All verified advocates, A → Z', style: AppText.caption)),
                    Text('Available now', style: AppText.label),
                    const SizedBox(width: 8),
                    AppSwitch(value: onlyAvailable, onChanged: (v) {
                      setState(() => onlyAvailable = v);
                      pager.load(reset: true);
                    }),
                  ]),
                ),
                if (pager.items.isEmpty && pager.error != null)
                  ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                  const LoadingBlock()
                else if (pager.items.isEmpty)
                  const EmptyBlock('No advocates found', icon: LucideIcons.userSearch, detail: 'Try another name or remove filters.')
                else
                  for (final a in pager.items) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: AdvocateTile(a: a, onTap: () => _open(a))),
                if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
