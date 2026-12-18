import '../../core/ui.dart';
import '../../core/widgets/geo_map.dart';
import '../../data/api/nearby_service.dart' show kmLabel;
import '../../data/api/police_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import '../../services/location_service.dart';
import '../../services/places_service.dart';
import '../sos/sos_widgets.dart';

/// Police stations near me, from Google Places. Searched only when this
/// screen opens (5 km, then 15 km) and kept for 10 minutes. A phone number is
/// looked up only when the user taps Call.
class PoliceAdminScreen extends StatefulWidget {
  const PoliceAdminScreen({super.key});
  @override
  State<PoliceAdminScreen> createState() => _PoliceAdminScreenState();
}

class _PoliceAdminScreenState extends State<PoliceAdminScreen> {
  List<PoliceStation>? items;
  GeoPoint? me;
  Object? error;
  bool noLocation = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool fresh = false}) async {
    setState(() {
      error = null;
      noLocation = false;
    });
    try {
      final at = await LocationService.instance.here(ask: true) ?? await LocationService.instance.lastKnown();
      if (!mounted) return;
      if (at == null) return setState(() => noLocation = true);
      final r = await PoliceService.instance.nearby(at, fresh: fresh);
      if (mounted) {
        setState(() {
          items = r;
          me = at;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  /// A marker was tapped: that station's card in a sheet.
  void _show(PoliceStation s) => showAppSheet(
        context,
        title: 'Police station',
        child: Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md), child: PoliceCard(s: s)),
      );

  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0), child: w);

  @override
  Widget build(BuildContext context) {
    final list = items;
    final map = PlacesService.instance.configured && me != null && list != null && list.isNotEmpty && !noLocation;
    return Scaffold(
      appBar: const TopBar(),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Above the list, not in it, so dragging the map doesn't scroll.
        if (map)
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.3,
            child: GeoMap(
              center: me,
              pins: [
                GeoPin('me', me!, label: 'You', title: 'You', color: AppColors.oxblood),
                for (final s in list) GeoPin(s.id, GeoPoint(s.lat, s.lng), label: 'P', title: s.name, onTap: () => _show(s)),
              ],
              fallback: const SizedBox.shrink(),
            ),
          ),
        Expanded(child: RefreshIndicator(
        onRefresh: () => _load(fresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            const PageHeading('Police stations'),
            const SizedBox(height: Space.md),
            if (noLocation) ...[
              const EmptyBlock('Turn on location', icon: LucideIcons.mapPinOff, detail: 'We need it to find police stations near you.'),
              _pad(AppButton('Allow location', onTap: () async {
                await LocationService.instance.openSettings();
                if (mounted) _load();
              })),
              _pad(const Call112Button()),
            ] else if (error != null && list == null) ...[
              ErrorBlock(error: error!, onRetry: _load),
              _pad(const Call112Button()),
            ] else if (list == null)
              const LoadingBlock()
            else if (list.isEmpty) ...[
              const EmptyBlock('No police station found nearby. Call 112.', icon: LucideIcons.shield),
              _pad(const Call112Button()),
            ] else
              for (final s in list) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: PoliceCard(s: s)),
          ],
        ),
      )),
      ]),
    );
  }
}

class PoliceCard extends StatefulWidget {
  const PoliceCard({super.key, required this.s});
  final PoliceStation s;
  @override
  State<PoliceCard> createState() => _PoliceCardState();
}

class _PoliceCardState extends State<PoliceCard> {
  PoliceStation get s => widget.s;
  bool finding = false;

  /// Google has no number for this station.
  bool noPhone = false;

  Future<void> _call() async {
    setState(() => finding = true);
    try {
      final n = await PoliceService.instance.phone(s);
      if (!mounted) return;
      if (n == null) {
        setState(() => noPhone = true);
        showToast(context, 'Google has no number for this station. Call 112.', icon: LucideIcons.phoneOff);
      } else {
        await dial(context, n);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => finding = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const IconTile(LucideIcons.shield, bg: AppColors.navySoft, fg: AppColors.navy),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, style: AppText.titleSm),
                const SizedBox(height: 2),
                Text(s.address, style: AppText.caption),
              ]),
            ),
            if (s.distanceKm != null) ...[const SizedBox(width: 8), Pill(kmLabel(s.distanceKm!))],
          ]),
          const SizedBox(height: 12),
          Row(children: [
            if (!noPhone) ...[Expanded(child: AppButton(finding ? 'Finding…' : 'Call', compact: true, icon: LucideIcons.phone, onTap: finding ? null : _call)), const SizedBox(width: Space.sm)],
            Expanded(
              child: AppButton('Navigate', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.navigation, onTap: () => navigateTo(context, GeoPoint(s.lat, s.lng))),
            ),
          ]),
        ]),
      );
}
