import 'dart:async';

import '../../core/ui.dart';
import '../../core/widgets/geo_map.dart';
import '../../data/api/api_error.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import '../../services/location_service.dart';
import '../../services/places_service.dart';
import '../client/advocate_profile_screen.dart';
import 'nearby_widgets.dart';
import 'place_search_screen.dart';

/// Where the search is centred.
enum NearbyMode { gps, place, area }

/// "Advocates near me / near a place / in an area" (guide M14 §14.b).
/// Radius only 2 / 5 / 10 / 25 km. The map shows you and the radius, never
/// other advocates' positions (no pins): the list has area + distance only.
/// Permission denied → the area search box.
class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key, this.title = 'Advocates nearby'});
  final String title;
  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  NearbyMode mode = NearbyMode.gps;
  GeoPoint? point;
  String? placeName;
  String? area;
  int radius = 10;
  AdvocateFilters filters = const AdvocateFilters();
  final q = TextEditingController();
  Timer? _debounce;

  LocationAccess? access;
  bool locating = false;

  final items = <AdvocateCard>[];
  String? cursor;
  int? total;
  bool loading = false;
  bool loaded = false;
  Object? error;
  int _seq = 0;
  int _version = NearbyService.instance.version;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      locating = true;
      mode = NearbyMode.gps;
    });
    final a = await LocationService.instance.ask();
    GeoPoint? p;
    if (a == LocationAccess.whileInUse || a == LocationAccess.always) {
      p = await LocationService.instance.lastKnown() ?? await LocationService.instance.here(ask: false);
    }
    if (!mounted) return;
    setState(() {
      access = a;
      locating = false;
      point = p;
    });
    if (p != null) _load(reset: true);
  }

  Future<void> _pickPlace() async {
    final r = await push<Object>(context, const PlaceSearchScreen(title: 'Near a place'));
    if (r == null || !mounted) return;
    if (r is PlaceDetails) {
      setState(() {
        mode = NearbyMode.place;
        point = GeoPoint(r.lat, r.lng);
        placeName = r.area.isNotEmpty ? r.area : r.name;
      });
    } else if (r is String) {
      setState(() {
        mode = NearbyMode.area;
        area = r;
        point = null;
      });
    }
    _load(reset: true);
  }

  void _query(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final t = v.trim();
      final next = filters.copyWith(q: t.length >= 2 ? t : null);
      if (next.q == filters.q) return;
      filters = next;
      _load(reset: true);
    });
  }

  bool get ready => mode == NearbyMode.area ? (area?.length ?? 0) >= 2 : point != null;

  Future<void> _load({bool reset = false}) async {
    if (!ready) return;
    final seq = ++_seq;
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        items.clear();
        cursor = null;
        loaded = false;
      }
    });
    try {
      final page = await NearbyService.instance.nearby(
        lat: mode == NearbyMode.area ? null : point!.lat,
        lng: mode == NearbyMode.area ? null : point!.lng,
        area: mode == NearbyMode.area ? area : null,
        radiusKm: radius,
        origin: mode == NearbyMode.gps ? 'gps' : (mode == NearbyMode.place ? 'place' : null),
        filters: filters,
        cursor: reset ? null : cursor,
      );
      if (seq != _seq || !mounted) return;
      setState(() {
        items.addAll(page.items);
        cursor = page.nextCursor;
        total = page.total ?? total;
        loaded = true;
      });
    } on ApiException catch (e) {
      if (seq != _seq || !mounted) return;
      if (e.code == 'RATE_LIMITED') {
        showToast(context, 'Too many searches. Wait a moment.', icon: LucideIcons.circleAlert);
      }
      setState(() => error = e);
    } catch (e) {
      if (seq == _seq && mounted) setState(() => error = e);
    } finally {
      if (seq == _seq && mounted) setState(() => loading = false);
    }
  }

  Future<void> _filters() async {
    final f = await editAdvocateFilters(context, filters);
    if (f == null) return;
    setState(() => filters = f);
    _load(reset: true);
  }

  Future<void> _open(AdvocateCard a) async {
    await push(context, AdvocateProfileScreen(advocateId: a.id, initial: a, near: mode == NearbyMode.area ? null : point));
    if (NearbyService.instance.version != _version) {
      _version = NearbyService.instance.version;
      _load(reset: true);
    }
  }

  String get where => switch (mode) {
        NearbyMode.gps => 'Near you',
        NearbyMode.place => 'Near ${placeName ?? 'the place'}',
        NearbyMode.area => 'In "$area"',
      };

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    final denied = access == LocationAccess.denied || access == LocationAccess.deniedForever || access == LocationAccess.off;
    final mapH = mode == NearbyMode.area ? 0.0 : h * 0.3;
    return Scaffold(
      body: Stack(children: [
        if (mapH > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: mapH + 30,
            child: GeoMap(
              center: point,
              radiusKm: radius.toDouble(),
              pins: [if (point != null) GeoPin('me', point!, label: mode == NearbyMode.gps ? 'You' : '•', title: mode == NearbyMode.gps ? 'You' : placeName ?? 'Your place')],
              padding: EdgeInsets.only(top: pad.top, bottom: 30),
              fallback: LiveMap(
              zoom: switch (radius) { 2 => 70.0, 5 => 34.0, 10 => 18.0, _ => 8.0 },
              anchor: const Offset(0.5, 0.58),
              rings: [radius.toDouble()],
              activeRing: 0,
              selfLabel: mode == NearbyMode.gps ? 'You' : placeName,
              showSelf: point != null,
              ),
            ),
          ),
        Positioned.fill(
          top: mapH,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: mapH > 0 ? const BorderRadius.vertical(top: Radius.circular(28)) : null,
              boxShadow: mapH > 0 ? const [BoxShadow(color: Color(0x1415181F), blurRadius: 20, offset: Offset(0, -4))] : null,
            ),
            child: RefreshIndicator(
              onRefresh: () => ready ? _load(reset: true) : _locate(),
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.metrics.extentAfter < 300 && cursor != null && !loading && error == null) _load();
                  return false;
                },
                child: ListView(
                  padding: EdgeInsets.fromLTRB(0, mapH > 0 ? Space.lg : pad.top + 60, 0, pad.bottom + Space.xxl),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: Row(children: [
                        Expanded(child: Text(widget.title, style: AppText.h2)),
                        if (loaded && total != null) Text('$total found', style: AppText.caption),
                      ]),
                    ),
                    const SizedBox(height: Space.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: Row(children: [
                        Expanded(
                          child: Pressable(
                            onTap: _pickPlace,
                            child: Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(Radii.pill)),
                              child: Row(children: [
                                Icon(mode == NearbyMode.gps ? LucideIcons.locateFixed : LucideIcons.mapPin, size: 15, color: AppColors.navy),
                                const SizedBox(width: 8),
                                Expanded(child: Text(where, style: AppText.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                                const Icon(LucideIcons.chevronDown, size: 15, color: AppColors.ink3),
                              ]),
                            ),
                          ),
                        ),
                        if (mode != NearbyMode.gps) ...[
                          const SizedBox(width: 8),
                          CircleIconButton(LucideIcons.locateFixed, onTap: _locate),
                        ],
                        const SizedBox(width: 8),
                        CircleIconButton(LucideIcons.slidersHorizontal, badge: filters.practiceAreas.isNotEmpty || filters.courtId != null || filters.language != null, onTap: _filters),
                      ]),
                    ),
                    const SizedBox(height: Space.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                      child: SearchField(hint: 'Advocate name', controller: q, onChanged: _query),
                    ),
                    if (mode != NearbyMode.area) ...[
                      const SizedBox(height: Space.sm),
                      SizedBox(
                        height: 36,
                        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: Space.gutter), children: [
                          for (final r in nearbyRadii)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChipX('$r km', selected: r == radius, onTap: () {
                                if (r == radius) return;
                                setState(() => radius = r);
                                _load(reset: true);
                              }),
                            ),
                        ]),
                      ),
                    ],
                    const SizedBox(height: Space.md),
                    ..._results(denied),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: pad.top + 8,
          left: 12,
          child: CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
        ),
      ]),
    );
  }

  List<Widget> _results(bool denied) {
    if (mode == NearbyMode.gps && point == null) {
      if (locating) return const [LoadingBlock()];
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(denied ? 'Location is off' : 'We couldn\'t find you', style: AppText.titleSm),
              const SizedBox(height: 4),
              Text('Search by area name or pick a place instead.', style: AppText.bodySm),
              const SizedBox(height: Space.md),
              AppButton('Search an area or place', icon: LucideIcons.search, onTap: _pickPlace),
              const SizedBox(height: Space.xs),
              AppButton(access == LocationAccess.deniedForever || access == LocationAccess.off ? 'Open settings' : 'Use my location', tone: ButtonTone.ghost, onTap: () async {
                if (access == LocationAccess.deniedForever) {
                  await LocationService.instance.openSettings();
                } else if (access == LocationAccess.off) {
                  await LocationService.instance.openLocationSettings();
                }
                _locate();
              }),
            ]),
          ),
        ),
      ];
    }
    if (items.isEmpty && error != null) return [ErrorBlock(error: error!, onRetry: () => _load(reset: true))];
    if (items.isEmpty && (loading || !loaded)) return const [LoadingBlock()];
    if (items.isEmpty) {
      return [
        const EmptyBlock('No available advocates here', icon: LucideIcons.userSearch, detail: 'Try a bigger radius or remove filters.'),
        if (mode != NearbyMode.area && radius < 25)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 60),
            child: AppButton('Search ${nearbyRadii[nearbyRadii.indexOf(radius) + 1]} km', tone: ButtonTone.secondary, onTap: () {
              setState(() => radius = nearbyRadii[nearbyRadii.indexOf(radius) + 1]);
              _load(reset: true);
            }),
          ),
      ];
    }
    return [
      for (final a in items) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: AdvocateTile(a: a, onTap: () => _open(a))),
      if (loading) const LoadingBlock(),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
        child: Text('Distances are approximate. Exact locations are never shown.', style: AppText.caption, textAlign: TextAlign.center),
      ),
    ];
  }
}
