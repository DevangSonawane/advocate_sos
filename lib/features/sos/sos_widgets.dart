import 'dart:math' as math;

import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../data/models.dart' show ChatThread;
import '../chat/chat_screen.dart';

/// Opens the dialer. Works offline: never blocked by an error.
Future<void> dial(BuildContext context, String number) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: number)).catchError((_) => false);
  if (!ok && context.mounted) showToast(context, 'Call $number from your phone.', icon: LucideIcons.phone);
}

/// Opens Google Maps (or the browser) with directions to [p].
Future<void> navigateTo(BuildContext context, GeoPoint p) async {
  final nav = Uri.parse('google.navigation:q=${p.lat},${p.lng}&mode=d');
  if (await canLaunchUrl(nav).catchError((_) => false)) {
    await launchUrl(nav);
    return;
  }
  final web = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}&travelmode=driving');
  final ok = await launchUrl(web, mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) showToast(context, 'Couldn\'t open maps.', icon: LucideIcons.circleAlert);
}

/// [p] relative to [origin] in km (x east, y south), for [LiveMap].
Offset kmOffset(GeoPoint origin, GeoPoint p) {
  final dx = (p.lng - origin.lng) * 111.32 * math.cos(origin.lat * math.pi / 180);
  final dy = -(p.lat - origin.lat) * 110.57;
  return Offset(dx, dy);
}

String etaLabel(int? sec) {
  if (sec == null) return '';
  if (sec < 60) return 'under a minute';
  final m = (sec / 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

String sosKm(double? km) {
  if (km == null) return '';
  if (km <= 0) return 'here';
  return '${km == km.roundToDouble() ? km.round() : km.toStringAsFixed(1)} km';
}

String agoLabel(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${Fmt.time(t)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(t)))}';
}

/// The **Call 112** button every SOS screen shows, also offline.
class Call112Button extends StatelessWidget {
  const Call112Button({super.key, this.compact = false, this.light = false});
  final bool compact;

  /// White on dark backgrounds.
  final bool light;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<EmergencyNumbers>(
        valueListenable: SosService.instance.numbers,
        builder: (context, n, _) {
          if (!compact) return AppButton('Call ${n.police}', tone: ButtonTone.danger, icon: LucideIcons.phoneCall, onTap: () => dial(context, n.police));
          return Pressable(
            onTap: () => dial(context, n.police),
            onLongPress: () => showEmergencyNumbers(context),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: light ? Colors.white : AppColors.oxblood,
                borderRadius: BorderRadius.circular(Radii.pill),
                boxShadow: Shadows.soft,
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.phoneCall, size: 14, color: light ? AppColors.oxblood : Colors.white),
                const SizedBox(width: 6),
                Text('Call ${n.police}', style: AppText.label.copyWith(color: light ? AppColors.oxblood : Colors.white, fontWeight: FontWeight.w700)),
              ]),
            ),
          );
        },
      );
}

/// Police / women / ambulance. The nearest police station row is hidden
/// until the API sends it.
Future<void> showEmergencyNumbers(BuildContext context) {
  final n = SosService.instance.numbers.value;
  Widget row(IconData icon, String title, String number) => ListRow(
        leading: IconTile(icon, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
        title: '$title — $number',
        chevron: false,
        trailing: AppButton('Call', compact: true, expand: false, tone: ButtonTone.danger, onTap: () => dial(context, number)),
        onTap: () => dial(context, number),
      );
  return showAppSheet(
    context,
    title: 'Emergency numbers',
    subtitle: 'Advo360 does not dispatch police. Call them directly.',
    child: Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: GroupedList(inset: 68, children: [
        row(LucideIcons.shieldAlert, 'Police / emergency', n.police),
        row(LucideIcons.heartHandshake, 'Women helpline', n.women),
        row(LucideIcons.ambulance, 'Ambulance', n.ambulance),
        if (n.nearestPoliceStation != null) row(LucideIcons.building2, 'Nearest police station', n.nearestPoliceStation!),
      ]),
    ),
  );
}

/// `SOS_LIMIT_REACHED`, `SOS_COOLDOWN`, `SOS_SUSPENDED`: the message and a
/// big Call 112. Never leave the user stuck in an emergency.
Future<void> showSosBlocked(BuildContext context, ApiException e) {
  final n = EmergencyNumbers.fromJson(e.details?['emergencyNumbers'] ?? SosService.instance.numbers.value.toJson());
  final until = DateTime.tryParse('${e.details?['until']}');
  return showAppSheet(
    context,
    title: switch (e.code) { 'SOS_COOLDOWN' => 'SOS is paused', 'SOS_SUSPENDED' => 'SOS is suspended', _ => 'SOS limit reached' },
    subtitle: e.message,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (until != null) ...[
          NoteBox('Available again at ${Fmt.time(until)}, ${Fmt.date(Fmt.ymd(Fmt.toIst(until)))}.', icon: LucideIcons.clock),
          const SizedBox(height: Space.md),
        ],
        AppButton('Call ${n.police}', tone: ButtonTone.danger, icon: LucideIcons.phoneCall, onTap: () => dial(context, n.police)),
        const SizedBox(height: Space.xs),
        AppButton('Women helpline ${n.women}', tone: ButtonTone.secondary, onTap: () => dial(context, n.women)),
        const SizedBox(height: Space.xs),
        AppButton('Ambulance ${n.ambulance}', tone: ButtonTone.secondary, onTap: () => dial(context, n.ambulance)),
      ]),
    ),
  );
}

/// A small coloured pill for the category.
class CategoryPill extends StatelessWidget {
  const CategoryPill(this.category, {super.key});
  final String category;
  @override
  Widget build(BuildContext context) => Pill('Cat. $category', tone: category == 'A' ? Tone.red : Tone.amber);
}

/// Three-step progress: Accepted → On the way → Reached.
class ResponderSteps extends StatelessWidget {
  const ResponderSteps({super.key, required this.step, this.labels = true});

  /// 1 accepted, 2 on the way, 3 reached.
  final int step;
  final bool labels;
  @override
  Widget build(BuildContext context) {
    const names = ['Accepted', 'On the way', 'Reached'];
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: 4,
              decoration: BoxDecoration(color: i < step ? AppColors.green : AppColors.line, borderRadius: BorderRadius.circular(2)),
            ),
            if (labels) ...[
              const SizedBox(height: 8),
              Text(names[i], style: AppText.label.copyWith(color: i < step ? AppColors.ink : AppColors.ink3)),
            ],
          ]),
        ),
      ],
    ]);
  }
}

/// One accepted responder with status, distance / ETA and a call button.
class ResponderTile extends StatelessWidget {
  const ResponderTile({super.key, required this.r, this.onCall});
  final SosResponder r;
  final VoidCallback? onCall;
  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (r.status) {
      'reached' => (r.reachConfirmed ? 'Reached you' : 'Reached', Tone.green),
      'on_the_way' => ('On the way${r.etaSec == null ? '' : ' · ${etaLabel(r.etaSec)}'}', Tone.amber),
      _ => ('Accepted', Tone.navy),
    };
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Row(children: [
        Avatar(r.name, size: 40, verified: true, photoUrl: r.photoUrl),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(r.name, style: AppText.titleSm, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 6),
              Pill(label, tone: tone),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: ResponderSteps(step: r.step, labels: false)),
              if (r.distanceKm != null) ...[const SizedBox(width: 10), Text(sosKm(r.distanceKm), style: AppText.caption)],
            ]),
          ]),
        ),
        if (onCall != null) ...[const SizedBox(width: 12), CircleIconButton(LucideIcons.phone, size: 38, onTap: onCall)],
      ]),
    );
  }
}

/// Grey "SOS screen" top pill: code + status.
class SosHeaderPill extends StatelessWidget {
  const SosHeaderPill({super.key, required this.text, this.live = true});
  final String text;
  final bool live;
  @override
  Widget build(BuildContext context) => Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: live ? AppColors.oxblood : AppColors.surface,
          borderRadius: BorderRadius.circular(Radii.pill),
          boxShadow: live ? const [BoxShadow(color: Color(0x409B1C1C), blurRadius: 14, offset: Offset(0, 6))] : Shadows.soft,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (live) const _Dot(),
          if (live) const SizedBox(width: 10),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: live ? Colors.white : AppColors.ink, fontWeight: FontWeight.w700, letterSpacing: 0.6))),
        ]),
      );
}

class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) => Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle));
}

/// Timeline row used by the report and the lead detail.
class TimelineList extends StatelessWidget {
  const TimelineList({super.key, required this.rows});

  /// (time label, title, optional subtitle, highlight)
  final List<(String, String, String?, Color?)> rows;
  @override
  Widget build(BuildContext context) => Column(children: [
        for (var k = 0; k < rows.length; k++)
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 70, child: Text(rows[k].$1, style: AppText.caption.copyWith(color: AppColors.ink2))),
              Column(children: [
                Container(width: 9, height: 9, margin: const EdgeInsets.only(top: 3), decoration: BoxDecoration(color: rows[k].$4 ?? AppColors.ink3, shape: BoxShape.circle)),
                if (k < rows.length - 1) Expanded(child: Container(width: 1, color: AppColors.line, margin: const EdgeInsets.symmetric(vertical: 3))),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(rows[k].$2, style: AppText.label),
                    if (rows[k].$3 != null && rows[k].$3!.isNotEmpty) ...[const SizedBox(height: 2), Text(rows[k].$3!, style: AppText.caption)],
                  ]),
                ),
              ),
            ]),
          ),
      ]);
}

/// Opens the SOS chat thread. Module 10 chat isn't wired to the API in this
/// app yet, so this opens the chat screen with the incident's thread name.
void openSosChat(BuildContext context, {required String code, String? threadId}) {
  if (threadId == null) {
    showToast(context, 'Chat opens once an advocate accepts.', icon: LucideIcons.messageCircle);
    return;
  }
  push(context, ChatScreen(thread: ChatThread('SOS · $code', '', '', group: true, subtitle: 'Requester and accepted advocates', sos: true)));
}
