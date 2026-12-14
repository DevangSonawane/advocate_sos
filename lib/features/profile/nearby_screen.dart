import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../client/advocate_profile_screen.dart';

/// Nearby verified advocates on a map, with a list.
class NearbyScreen extends StatelessWidget {
  const NearbyScreen({super.key, this.title = 'Advocates nearby'});
  final String title;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: Stack(children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: h * 0.48,
          child: const MapView(
            center: Offset(0.5, 0.55),
            selfLabel: 'You',
            pins: [
              MapPin(at: Offset(0.4, 0.42), label: 'RD'),
              MapPin(at: Offset(0.66, 0.36), label: 'SS'),
              MapPin(at: Offset(0.24, 0.7), label: 'VP'),
              MapPin(at: Offset(0.78, 0.7), label: 'AI', color: AppColors.ink3),
              MapPin(at: Offset(0.86, 0.18), label: 'HJ'),
            ],
          ),
        ),
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 12,
          child: CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
        ),
        Positioned.fill(
          top: h * 0.48 - 20,
          child: Container(
            decoration: const BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
              boxShadow: [BoxShadow(color: Color(0x1415181F), blurRadius: 20, offset: Offset(0, -4))],
            ),
            child: ListView(
              padding: const EdgeInsets.only(top: Space.lg, bottom: Space.xxl),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: Row(children: [
                    Expanded(child: Text(title, style: AppText.h2)),
                    Text('${Mock.advocates.length} within 6 km', style: AppText.caption),
                  ]),
                ),
                const SizedBox(height: Space.md),
                for (final a in Mock.advocates) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: AdvocateTile(a: a)),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class AdvocateTile extends StatelessWidget {
  const AdvocateTile({super.key, required this.a});
  final Advocate a;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => push(context, AdvocateProfileScreen(a: a)),
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Avatar(a.name, size: 48, verified: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
              const SizedBox(height: 2),
              Text('${a.practice} · ${a.years} yrs', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(LucideIcons.mapPin, size: 12, color: AppColors.ink3),
                const SizedBox(width: 4),
                Flexible(child: Text('${a.distanceKm} km · ${a.city}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption)),
              ]),
            ]),
          ),
          a.available ? const Pill('Available', tone: Tone.green, dot: true) : const Pill('In court'),
        ]),
      );
}
