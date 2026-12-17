import '../../core/ui.dart';
import '../../data/api/nearby_service.dart';
import '../../services/location_service.dart';
import '../../services/places_service.dart';
import 'place_search_screen.dart';

/// Chamber location for Nearby (guide M14 §14.b "chamber location"):
/// Google Places (India only) → `PATCH /v1/advocates/me { chamberLocation }`.
/// Others only ever see the area text; Nearby uses this point when there is
/// no fresh live location. Saved on its own, at once.
class ChamberLocationField extends StatefulWidget {
  const ChamberLocationField({super.key});
  @override
  State<ChamberLocationField> createState() => _ChamberLocationFieldState();
}

class _ChamberLocationFieldState extends State<ChamberLocationField> {
  ChamberLocation? loc;
  bool loading = true;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await NearbyService.instance.chamberLocation();
      if (mounted) setState(() => loc = l);
    } catch (_) {
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _save(ChamberLocation? l) async {
    setState(() => saving = true);
    try {
      final r = await NearbyService.instance.setChamberLocation(l);
      if (!mounted) return;
      setState(() => loc = r);
      showToast(context, r == null ? 'Chamber location removed.' : 'Chamber location saved.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _pick() async {
    await showAppSheet(
      context,
      title: 'Chamber location',
      subtitle: 'Used for Nearby when you\'re not sharing a live location. Others see only the area name.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: GroupedList(margin: EdgeInsets.zero, children: [
            if (PlacesService.instance.configured)
              ListRow(title: 'Search a place', subtitle: 'Your chamber\'s building or area', leading: const Icon(LucideIcons.search, size: 18, color: AppColors.navy), onTap: () async {
                Navigator.of(ctx).pop();
                final r = await push<Object>(context, const PlaceSearchScreen(title: 'Chamber location', allowAreaText: false));
                if (r is PlaceDetails) _save(ChamberLocation(lat: r.lat, lng: r.lng, area: r.area.isNotEmpty ? r.area : r.name, city: r.city, placeId: r.placeId));
              }),
            ListRow(title: 'I\'m at my chamber now', subtitle: 'Use this phone\'s location', leading: const Icon(LucideIcons.locateFixed, size: 18, color: AppColors.navy), onTap: () {
              Navigator.of(ctx).pop();
              _here();
            }),
            if (loc != null)
              ListRow(title: 'Remove', titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood), leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), onTap: () {
                Navigator.of(ctx).pop();
                _save(null);
              }),
          ]),
        ),
      ),
    );
  }

  /// GPS point plus an area name the advocate types (no reverse geocoding).
  Future<void> _here() async {
    final p = await LocationService.instance.here();
    if (!mounted) return;
    if (p == null) {
      showToast(context, 'Couldn\'t get your location. Turn on location and try again.', icon: LucideIcons.mapPinOff);
      return;
    }
    final area = TextEditingController(text: loc?.area);
    final city = TextEditingController(text: loc?.city);
    final ok = await showAppSheet<bool>(
      context,
      title: 'Name the area',
      subtitle: 'This is what others see, e.g. "Shivajinagar".',
      child: Builder(
        builder: (ctx) => Padding(
          padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'Area', controller: area, hint: 'e.g. Shivajinagar'),
            const SizedBox(height: Space.sm),
            AppField(label: 'City (optional)', controller: city, hint: 'e.g. Pune'),
            const SizedBox(height: Space.md),
            AppButton('Save', onTap: () {
              if (area.text.trim().length < 2) return;
              Navigator.of(ctx).pop(true);
            }),
          ]),
        ),
      ),
    );
    if (ok == true) _save(ChamberLocation(lat: p.lat, lng: p.lng, area: area.text.trim(), city: city.text.trim().isEmpty ? null : city.text.trim()));
    area.dispose();
    city.dispose();
  }

  @override
  Widget build(BuildContext context) => SelectField(
        label: 'Chamber location (for Nearby)',
        value: loading ? 'Loading…' : (saving ? 'Saving…' : (loc?.label ?? 'Not set')),
        icon: LucideIcons.mapPin,
        onTap: loading || saving ? null : _pick,
      );
}
