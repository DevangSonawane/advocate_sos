import 'dart:io' show Platform;

import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/sos_service.dart';
import '../../services/location_service.dart';
import 'sos_widgets.dart';

/// No data? Compose an SMS yourself to your saved contacts with your last
/// known location. Works offline (contacts are cached on this phone). The
/// server doesn't send SMS yet, so the user sends it from their own phone.
class SmsFallbackScreen extends StatefulWidget {
  const SmsFallbackScreen({super.key});
  @override
  State<SmsFallbackScreen> createState() => _SmsFallbackScreenState();
}

class _SmsFallbackScreenState extends State<SmsFallbackScreen> {
  List<(String, String)> contacts = const [];
  final picked = <String>{};
  GeoPoint? at;
  bool loading = true;
  final msg = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    msg.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final c = await SosService.instance.cachedContacts();
    final p = await LocationService.instance.lastKnown() ?? await LocationService.instance.here(ask: false, timeout: const Duration(seconds: 5));
    if (!mounted) return;
    setState(() {
      contacts = c;
      picked.addAll(c.map((x) => x.$2));
      at = p;
      loading = false;
      msg.text = _text();
    });
  }

  String _text() {
    final where = at == null ? '' : ' I\'m here: https://maps.google.com/?q=${at!.lat.toStringAsFixed(5)},${at!.lng.toStringAsFixed(5)}';
    return 'SOS: I need help.$where Please call me or call 112.';
  }

  Future<void> _send() async {
    if (picked.isEmpty) return;
    final to = picked.join(Platform.isIOS ? ',' : ';');
    final uri = Uri(scheme: 'sms', path: to, queryParameters: {'body': msg.text});
    // Encode spaces as %20 (some SMS apps show "+" literally).
    final fixed = Uri.parse(uri.toString().replaceAll('+', '%20'));
    final ok = await launchUrl(fixed).catchError((_) => false);
    if (!ok && mounted) showToast(context, 'Couldn\'t open your SMS app.', icon: LucideIcons.circleAlert);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(title: 'Send by SMS', actions: [Padding(padding: EdgeInsets.only(right: Space.gutter), child: Call112Button(compact: true))]),
      body: loading
          ? const LoadingBlock()
          : ListView(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xxl),
              children: [
                const NoteBox('No data? Send an SMS from your phone to your contacts with your location. Standard SMS charges apply.', icon: LucideIcons.wifiOff, tone: AppColors.amber, bg: AppColors.amberSoft),
                const SizedBox(height: Space.xl),
                Text('To', style: AppText.label.copyWith(color: AppColors.ink2)),
                const SizedBox(height: 10),
                if (contacts.isEmpty)
                  Text('No contacts saved on this phone yet. Add trusted contacts while you\'re online.', style: AppText.bodySm)
                else
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in contacts)
                      ChoiceChipX(c.$1, selected: picked.contains(c.$2), onTap: () => setState(() => picked.contains(c.$2) ? picked.remove(c.$2) : picked.add(c.$2))),
                  ]),
                const SizedBox(height: Space.xl),
                AppField(label: 'Message', controller: msg, maxLines: 4),
                const SizedBox(height: Space.xs),
                Text(at == null ? 'We couldn\'t get your location. Say where you are in the message.' : 'Includes your last known location.', style: AppText.caption),
                const SizedBox(height: Space.xl),
                AppButton('Open SMS', icon: LucideIcons.messageSquareText, onTap: picked.isEmpty ? null : _send),
                const SizedBox(height: Space.sm),
                const Call112Button(),
              ],
            ),
    );
  }
}
