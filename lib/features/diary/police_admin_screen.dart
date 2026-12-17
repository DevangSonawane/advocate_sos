import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/police_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import '../../services/location_service.dart';
import '../sos/sos_widgets.dart';

/// Police Administrations section in Digital Diary: locates the nearest police
/// stations with direct call, SHO/control room numbers, and map directions.
class PoliceAdminScreen extends StatefulWidget {
  const PoliceAdminScreen({super.key});
  @override
  State<PoliceAdminScreen> createState() => _PoliceAdminScreenState();
}

class _PoliceAdminScreenState extends State<PoliceAdminScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  GeoPoint? _here;
  bool _locating = false;
  late Future<List<PoliceStation>> _future = _fetch();

  @override
  void initState() {
    super.initState();
    _locateAndFetch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  Future<List<PoliceStation>> _fetch() => PoliceService.instance.nearby(location: _here, query: q.text);

  Future<void> _locateAndFetch() async {
    setState(() => _locating = true);
    final p = await LocationService.instance.lastKnown() ?? await LocationService.instance.here(ask: false);
    if (!mounted) return;
    setState(() {
      _here = p;
      _locating = false;
      _future = _fetch();
    });
  }

  Future<void> _reload() async {
    setState(() => _future = _fetch());
    await _future.catchError((_) => const <PoliceStation>[]);
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: FutureBuilder<List<PoliceStation>>(
        future: _future,
        builder: (context, snap) {
          final stations = snap.data;
          final nearest = stations != null && stations.isNotEmpty ? stations.first : null;
          return RefreshIndicator(
            onRefresh: _locateAndFetch,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                PageHeading(
                  'Police Administrations',
                  subtitle: 'Connect directly to the nearest police station, duty officer or emergency helpline.',
                  trailing: CircleIconButton(LucideIcons.locateFixed, onTap: _locateAndFetch),
                ),
                const SizedBox(height: Space.md),
                // Emergency direct dial strip
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: Row(children: [
                    Expanded(
                      child: AppButton('Call 112', compact: true, tone: ButtonTone.danger, icon: LucideIcons.phoneCall, onTap: () => dial(context, '112')),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: AppButton('Women 1091', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.shieldAlert, onTap: () => dial(context, '1091')),
                    ),
                  ]),
                ),
                const SizedBox(height: Space.md),
                if (nearest != null) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: _NearestStationBanner(station: nearest, locating: _locating),
                  ),
                  const SizedBox(height: Space.md),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: SearchField(hint: 'Search station, division or area', controller: q, onChanged: _onSearch),
                ),
                const SectionHeader('Nearby police stations'),
                if (snap.connectionState != ConnectionState.done && stations == null)
                  const LoadingBlock()
                else if (stations == null || stations.isEmpty)
                  const EmptyBlock('No matching police stations', icon: LucideIcons.shield)
                else
                  for (final s in stations)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: _StationCard(s: s),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NearestStationBanner extends StatelessWidget {
  const _NearestStationBanner({required this.station, required this.locating});
  final PoliceStation station;
  final bool locating;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.22), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.navigation, size: 12, color: Color(0xFFE6CD98)),
              const SizedBox(width: 6),
              Text(
                locating ? 'Locating…' : 'Nearest · ${station.distanceKm?.toStringAsFixed(1) ?? '0.5'} km away',
                style: AppText.caption.copyWith(color: const Color(0xFFE6CD98), fontWeight: FontWeight.w600),
              ),
            ]),
          ),
          const Spacer(),
          const Pill('24x7', tone: Tone.green),
        ]),
        const SizedBox(height: 12),
        Text(station.name, style: AppText.h3.copyWith(color: Colors.white)),
        const SizedBox(height: 4),
        Text(station.address, style: AppText.caption.copyWith(color: Colors.white70)),
        const SizedBox(height: 6),
        Text('SHO: ${station.shoName}', style: AppText.caption.copyWith(color: Colors.white70)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: AppButton(
              'Call station',
              compact: true,
              tone: ButtonTone.danger,
              icon: LucideIcons.phone,
              onTap: () => dial(context, station.phone),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppButton(
              'Directions',
              compact: true,
              tone: ButtonTone.secondary,
              icon: LucideIcons.mapPin,
              onTap: () => navigateTo(context, GeoPoint(station.lat, station.lng)),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _StationCard extends StatelessWidget {
  const _StationCard({required this.s});
  final PoliceStation s;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const IconTile(LucideIcons.shield, bg: AppColors.navySoft, fg: AppColors.navy),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, style: AppText.titleSm),
              const SizedBox(height: 2),
              Text(s.division, style: AppText.caption),
            ]),
          ),
          if (s.distanceKm != null) Pill('${s.distanceKm!.toStringAsFixed(1)} km', tone: Tone.navy),
        ]),
        const SizedBox(height: 10),
        Text(s.address, style: AppText.bodySm),
        const SizedBox(height: 4),
        Text('Jurisdiction: ${s.jurisdiction}', style: AppText.caption),
        const SizedBox(height: 4),
        Text('Officer in charge: ${s.shoName} · ${s.phone}', style: AppText.caption.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: AppButton('Call ${s.phone}', compact: true, icon: LucideIcons.phone, onTap: () => dial(context, s.phone)),
          ),
          const SizedBox(width: Space.sm),
          CircleIconButton(LucideIcons.navigation, onTap: () => navigateTo(context, GeoPoint(s.lat, s.lng))),
        ]),
      ]),
    );
  }
}
