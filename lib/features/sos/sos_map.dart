import '../../core/ui.dart';
import '../../core/widgets/geo_map.dart';
import '../../data/api/sos_service.dart';
import '../../services/location_service.dart';
import '../../services/places_service.dart';

/// Where I am and the first 1 km that gets alerted, on the Google map.
/// Other advocates are never shown. [drawn] is only for builds without a
/// Maps key: with one, an unknown place says so instead of showing a
/// made-up city.
class SosMap extends StatefulWidget {
  const SosMap({super.key, this.at, required this.padding, required this.drawn});

  /// Known already (the SOS has a location). Null: read it from the phone.
  final GeoPoint? at;

  /// Space covered by other widgets.
  final EdgeInsets padding;
  final Widget drawn;

  @override
  State<SosMap> createState() => _SosMapState();
}

class _SosMapState extends State<SosMap> {
  GeoPoint? found;
  bool looking = true;
  bool visible = false;

  /// The SOS tab is built with the others at app start: no map until opened.
  bool opened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = Visibility.of(context);
    if (now && !visible) {
      opened = true;
      if (widget.at == null) _find();
    }
    visible = now;
  }

  /// Never asks by itself; [ask] when the person tapped.
  Future<void> _find({bool ask = false}) async {
    final l = LocationService.instance;
    final last = await l.lastKnown();
    if (mounted && last != null) setState(() => found = last);
    final p = await l.here(ask: ask);
    if (ask && p == null && await l.access() == LocationAccess.deniedForever) await l.openSettings();
    if (!mounted) return;
    setState(() {
      found = p ?? found;
      looking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!PlacesService.instance.configured) return widget.drawn;
    final p = widget.at ?? found;
    if (!opened) return const ColoredBox(color: AppColors.surfaceSunk);
    return GeoMap(
      center: p,
      radiusKm: 1,
      radiusColor: AppColors.oxblood,
      margin: 12,
      padding: widget.padding,
      pins: [if (p != null) GeoPin('me', p, label: 'You', title: 'You', color: AppColors.oxblood)],
      fallback: ColoredBox(
        color: AppColors.surfaceSunk,
        child: Padding(
          padding: widget.padding,
          child: Center(
            child: looking
                ? Text('Finding your location…', style: AppText.caption)
                : TextLink('Turn on location', icon: LucideIcons.mapPinOff, onTap: () => _find(ask: true)),
          ),
        ),
      ),
    );
  }
}
