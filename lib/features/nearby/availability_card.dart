import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../services/availability_tracker.dart';
import '../../services/location_service.dart';

/// The verified advocate's one **Available** switch (Nearby and SOS alerts),
/// with "Location fresh until …" (IST), the location-sharing toggle and the
/// background permission explainer (guide M14 §14.b, §14.h). Hidden for
/// clients and unverified advocates.
class AvailabilityCard extends StatefulWidget {
  const AvailabilityCard({super.key, this.margin = const EdgeInsets.symmetric(horizontal: Space.gutter)});
  final EdgeInsets margin;
  @override
  State<AvailabilityCard> createState() => _AvailabilityCardState();
}

class _AvailabilityCardState extends State<AvailabilityCard> {
  final t = AvailabilityTracker.instance;
  LocationAccess? access;

  @override
  void initState() {
    super.initState();
    // start, not load: once Available is known, the location must be sent too.
    // Not during this build: others on screen listen to the tracker too.
    if (t.eligible && t.state == null && !t.loading) Future.microtask(t.start);
    _access();
  }

  Future<void> _access() async {
    final a = await LocationService.instance.access();
    if (mounted) setState(() => access = a);
  }

  Future<void> _toggle(bool v) async {
    try {
      await t.setAvailable(v);
      await _access();
      if (v && mounted && access == LocationAccess.whileInUse) _explainBackground();
      if (v && mounted && (access == LocationAccess.denied || access == LocationAccess.deniedForever || access == LocationAccess.off)) {
        showToast(context, 'Turn on location so clients near you can find you. Your chamber location is used meanwhile.', icon: LucideIcons.mapPinOff);
      }
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _sharing(bool v) async {
    try {
      await t.setSharing(v);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// Ask for "Allow all the time" only after saying why.
  Future<void> _explainBackground() => showAppSheet(
        context,
        title: 'Get SOS alerts while the app is closed',
        subtitle: 'So SOS alerts can reach you while the app is closed, allow location "All the time". We only send an approximate point (about 1 km), never your exact position.',
        child: Builder(
          builder: (ctx) => Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AppButton('Allow all the time', icon: LucideIcons.mapPin, onTap: () async {
                Navigator.of(ctx).pop();
                final a = await LocationService.instance.askBackground();
                if (a != LocationAccess.always) await LocationService.instance.openSettings();
                _access();
              }),
              const SizedBox(height: Space.xs),
              AppButton('Not now', tone: ButtonTone.ghost, onTap: () => Navigator.of(ctx).pop()),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: t,
        builder: (context, _) {
          if (!t.eligible || t.locked) return const SizedBox.shrink();
          final s = t.state;
          final fresh = s?.liveLocationFreshUntil;
          final on = s?.available ?? false;
          String sub;
          if (s == null) {
            sub = t.loading ? 'Loading…' : 'Couldn\'t load. Tap to retry.';
          } else if (!on) {
            sub = 'Off. You don\'t show in Nearby and get no SOS alerts.';
          } else if (!s.locationSharing) {
            sub = 'On · using your chamber location';
          } else if (fresh != null && fresh.isAfter(DateTime.now())) {
            sub = 'On · location fresh until ${Fmt.time(fresh)}';
          } else if (t.unreachable) {
            sub = 'On, but location is off: SOS alerts may not reach you';
          } else {
            sub = 'On · waiting for your location';
          }
          return Padding(
            padding: widget.margin,
            child: AppCard(
              onTap: s == null && !t.loading ? t.start : null,
              padding: EdgeInsets.zero,
              child: Column(children: [
                ListRow(
                  leading: IconTile(LucideIcons.radio, bg: on ? AppColors.greenSoft : AppColors.surfaceSunk, fg: on ? AppColors.green : AppColors.ink3),
                  title: 'Available',
                  subtitle: sub,
                  trailing: AppSwitch(value: on, onChanged: s == null || t.saving ? (_) {} : _toggle),
                ),
                if (on) ...[
                  const Hairline(indent: Space.md),
                  ListRow(
                    title: 'Share my live location',
                    subtitle: 'Approximate (about 1 km). Off uses your chamber location.',
                    trailing: AppSwitch(value: s?.locationSharing ?? true, onChanged: t.saving ? (_) {} : _sharing),
                  ),
                  if (access != null && access != LocationAccess.always) ...[
                    const Hairline(indent: Space.md),
                    ListRow(
                      title: access == LocationAccess.whileInUse ? 'Allow location all the time' : 'Location is off',
                      subtitle: access == LocationAccess.whileInUse ? 'So SOS alerts can reach you while the app is closed' : 'Turn it on so clients near you can find you',
                      leading: const Icon(LucideIcons.mapPin, size: 18, color: AppColors.amber),
                      onTap: access == LocationAccess.whileInUse ? _explainBackground : () async {
                        await t.fixLocation();
                        _access();
                      },
                    ),
                  ],
                ],
              ]),
            ),
          );
        },
      );
}

/// On Home while an Available advocate's location can't be read: SOS alerts
/// go to whoever is near, so they may be missed without anyone noticing.
class SosReachNotice extends StatelessWidget {
  const SosReachNotice({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AvailabilityTracker.instance,
        builder: (context, _) => !AvailabilityTracker.instance.unreachable
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                child: AppCard(
                  color: AppColors.oxbloodSoft,
                  shadow: false,
                  onTap: AvailabilityTracker.instance.fixLocation,
                  child: Row(children: [
                    const Icon(LucideIcons.mapPinOff, size: 20, color: AppColors.oxblood),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('SOS alerts may not reach you', style: AppText.titleSm.copyWith(color: AppColors.oxblood)),
                        const SizedBox(height: 3),
                        Text('Location is off. Tap to turn it on and choose "While using the app".', style: AppText.caption.copyWith(color: AppColors.ink2)),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.oxblood),
                  ]),
                ),
              ),
      );
}
