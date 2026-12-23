import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../data/api/sos_service.dart' show GeoPoint;
import '../../services/places_service.dart';
import '../ui.dart';

/// A marker on a [GeoMap].
class GeoPin {
  const GeoPin(this.id, this.at, {required this.label, required this.title, this.color = AppColors.navy, this.onTap});
  final String id;
  final GeoPoint at;

  /// One or two letters in the badge.
  final String label;

  /// Shown when the marker is tapped.
  final String title;
  final Color color;
  final VoidCallback? onTap;
}

/// A Google map that frames [pins] (and the circle of [radiusKm] around
/// [center]). It frames them again only when people join or leave, or the
/// centre moves about a kilometre, so it never fights the user's own panning.
///
/// Builds [fallback] when this build has no Maps key (and in tests).
class GeoMap extends StatefulWidget {
  const GeoMap({super.key, required this.center, this.pins = const [], this.radiusKm, this.radiusColor = AppColors.navy, this.margin = 44, this.padding = EdgeInsets.zero, required this.fallback});

  final GeoPoint? center;
  final List<GeoPin> pins;
  final double? radiusKm;
  final Color radiusColor;

  /// Kept free around what is framed.
  final double margin;

  /// Space covered by other widgets.
  final EdgeInsets padding;
  final Widget fallback;

  @override
  State<GeoMap> createState() => _GeoMapState();
}

class _GeoMapState extends State<GeoMap> {
  GoogleMapController? _map;
  final _icons = <String, BitmapDescriptor>{};

  static String _iconKey(GeoPin p) => '${p.label}|${p.color.toARGB32()}';

  String get _frame {
    final c = widget.center!;
    return '${[for (final p in widget.pins) p.id]}|${widget.radiusKm}|${c.lat.toStringAsFixed(2)},${c.lng.toStringAsFixed(2)}';
  }

  String? _framed;

  @override
  void initState() {
    super.initState();
    _drawIcons();
  }

  @override
  void didUpdateWidget(GeoMap old) {
    super.didUpdateWidget(old);
    _drawIcons();
    _fit();
  }

  Future<void> _drawIcons() async {
    if (!PlacesService.instance.configured) return;
    for (final p in widget.pins) {
      final k = _iconKey(p);
      if (_icons.containsKey(k)) continue;
      _icons[k] = BitmapDescriptor.defaultMarker;
      final icon = await _badge(p.label, p.color);
      if (mounted) setState(() => _icons[k] = icon);
    }
  }

  /// The app's round badge with initials.
  static Future<BitmapDescriptor> _badge(String label, Color color) async {
    const size = 36.0, scale = 3.0;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(scale);
    const c = Offset(size / 2, size / 2);
    canvas
      ..drawCircle(c, size / 2, Paint()..color = Colors.white)
      ..drawCircle(c, size / 2 - 2.5, Paint()..color = color);
    final text = TextPainter(text: TextSpan(text: label, style: AppText.label.copyWith(color: Colors.white, fontSize: 12)), textDirection: TextDirection.ltr)..layout();
    text.paint(canvas, c - Offset(text.width / 2, text.height / 2));
    final img = await rec.endRecording().toImage((size * scale).round(), (size * scale).round());
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(png!.buffer.asUint8List(), width: size);
  }

  static LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);

  /// Everything that should be in view.
  List<GeoPoint> get _points {
    final c = widget.center!, r = widget.radiusKm;
    final dLat = (r ?? 0) / 110.57, dLng = (r ?? 0) / (111.32 * math.cos(c.lat * math.pi / 180));
    return [
      for (final p in widget.pins) p.at,
      if (r != null) ...[GeoPoint(c.lat - dLat, c.lng - dLng), GeoPoint(c.lat + dLat, c.lng + dLng)] else c,
    ];
  }

  Future<void> _fit() async {
    final m = _map;
    if (m == null || widget.center == null || _framed == _frame) return;
    _framed = _frame;
    final lats = [for (final p in _points) p.lat], lngs = [for (final p in _points) p.lng];
    final sw = LatLng(lats.reduce(math.min), lngs.reduce(math.min)), ne = LatLng(lats.reduce(math.max), lngs.reduce(math.max));
    // One spot (or two people side by side): a street view, not full zoom.
    final close = ne.latitude - sw.latitude < 0.003 && ne.longitude - sw.longitude < 0.003;
    try {
      await m.animateCamera(close ? CameraUpdate.newLatLngZoom(_ll(widget.center!), 16) : CameraUpdate.newLatLngBounds(LatLngBounds(southwest: sw, northeast: ne), widget.margin));
    } catch (_) {
      // The map isn't laid out yet or is gone: try on the next update.
      _framed = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.center;
    if (!PlacesService.instance.configured || c == null) return widget.fallback;
    return GoogleMap(
      initialCameraPosition: CameraPosition(target: _ll(c), zoom: 14),
      onMapCreated: (m) {
        _map = m;
        WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      },
      padding: widget.padding,
      markers: {
        for (final p in widget.pins)
          Marker(
            markerId: MarkerId(p.id),
            position: _ll(p.at),
            anchor: const Offset(0.5, 0.5),
            icon: _icons[_iconKey(p)] ?? BitmapDescriptor.defaultMarker,
            infoWindow: InfoWindow(title: p.title),
            onTap: p.onTap,
          ),
      },
      circles: {
        if (widget.radiusKm != null)
          Circle(
            circleId: const CircleId('radius'),
            center: _ll(c),
            radius: widget.radiusKm! * 1000,
            strokeWidth: 2,
            strokeColor: widget.radiusColor.withValues(alpha: 0.5),
            fillColor: widget.radiusColor.withValues(alpha: 0.06),
          ),
      },
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
    );
  }
}
