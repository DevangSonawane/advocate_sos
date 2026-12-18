import 'dart:async';

import '../../core/ui.dart';
import '../../services/places_service.dart';

/// Google Places Autocomplete (India only) → Place Details. Pops a
/// [PlaceDetails]. Without a Maps key it pops
/// the typed text as a [String] for an area-name search.
class PlaceSearchScreen extends StatefulWidget {
  const PlaceSearchScreen({super.key, this.title = 'Search a place', this.allowAreaText = true});
  final String title;

  /// Offer "Search by area name" with the typed text.
  final bool allowAreaText;
  @override
  State<PlaceSearchScreen> createState() => _PlaceSearchScreenState();
}

class _PlaceSearchScreenState extends State<PlaceSearchScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  List<PlaceSuggestion> items = const [];
  bool loading = false;
  Object? error;
  int _seq = 0;

  bool get google => PlacesService.instance.configured;

  @override
  void initState() {
    super.initState();
    PlacesService.instance.newSession();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  void _changed(String v) {
    setState(() {});
    if (!google) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(v));
  }

  Future<void> _search(String v) async {
    final seq = ++_seq;
    if (v.trim().length < 3) {
      setState(() {
        items = const [];
        error = null;
        loading = false;
      });
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await PlacesService.instance.autocomplete(v.trim());
      if (seq == _seq && mounted) setState(() => items = r);
    } catch (e) {
      if (seq == _seq && mounted) setState(() => error = e);
    } finally {
      if (seq == _seq && mounted) setState(() => loading = false);
    }
  }

  Future<void> _pick(PlaceSuggestion s) async {
    setState(() => loading = true);
    try {
      final d = await PlacesService.instance.details(s);
      if (!mounted) return;
      if (d == null) {
        showToast(context, 'Couldn\'t load that place. Try another.', icon: LucideIcons.circleAlert);
      } else {
        Navigator.of(context).pop(d);
      }
    } catch (_) {
      if (mounted) showToast(context, 'Couldn\'t load that place. Try another.', icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = q.text.trim();
    return Scaffold(
      appBar: TopBar(title: widget.title),
      body: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.md),
          child: SearchField(hint: google ? 'Area, landmark or address' : 'Area or city, e.g. Kothrud', controller: q, onChanged: _changed, autofocus: true),
        ),
        if (!google)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox('Place search isn\'t set up in this build. You can still search by area name.'),
          ),
        if (widget.allowAreaText && text.length >= 2) ...[
          const SizedBox(height: Space.sm),
          GroupedList(children: [
            ListRow(
              leading: const Icon(LucideIcons.textSearch, size: 18, color: AppColors.navy),
              title: 'Search by area name "$text"',
              subtitle: 'Chamber area or city, A → Z, no distances',
              onTap: () => Navigator.of(context).pop(text),
            ),
          ]),
        ],
        if (loading) const LoadingBlock(),
        if (error != null && items.isEmpty) Padding(padding: const EdgeInsets.all(Space.gutter), child: Text(widget.allowAreaText ? 'Place search failed. Try again or search by area name.' : 'Place search failed. Try again.', style: AppText.bodySm)),
        if (items.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          GroupedList(children: [
            for (final s in items)
              ListRow(
                leading: const Icon(LucideIcons.mapPin, size: 18, color: AppColors.ink2),
                title: s.primary,
                subtitle: s.secondary.isEmpty ? null : s.secondary,
                onTap: () => _pick(s),
              ),
          ]),
          Padding(padding: const EdgeInsets.all(Space.gutter), child: Text('Powered by Google', style: AppText.caption, textAlign: TextAlign.end)),
        ],
      ]),
    );
  }
}
