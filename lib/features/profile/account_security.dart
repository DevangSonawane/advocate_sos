import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/auth_models.dart';
import '../../data/api/auth_service.dart';
import '../../state/session.dart';
import '../onboarding/welcome_screen.dart';

/// "Logged-in devices": every session on this account, from
/// `GET /v1/auth/sessions`. Other devices can be signed out.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, this.load});

  /// Override for screenshots; defaults to the API.
  final Future<List<DeviceSession>> Function()? load;
  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  late Future<List<DeviceSession>> _future = _fetch();
  bool syncing = false;

  bool get signedIn => widget.load != null || Session.instance.user != null;

  Future<List<DeviceSession>> _fetch() async {
    if (!signedIn) return const [];
    final list = await (widget.load ?? AuthService.instance.sessions)();
    // This device first, then most recently active.
    return [...list]..sort((a, b) {
        if (a.current != b.current) return a.current ? -1 : 1;
        return (b.lastSeenAt ?? DateTime(2000)).compareTo(a.lastSeenAt ?? DateTime(2000));
      });
  }

  Future<void> _reload() async {
    final f = _fetch();
    setState(() => _future = f);
    await f.catchError((_) => <DeviceSession>[]);
  }

  Future<void> _signOutDevice(DeviceSession d) async {
    final ok = await showAppSheet<bool>(
      context,
      title: 'Sign out ${_name(d)}?',
      subtitle: 'It will need to log in again. SOS alerts stop reaching that device.',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton('Sign out device', tone: ButtonTone.danger, onTap: () => Navigator.of(context).pop(true)),
          const SizedBox(height: 6),
          AppButton('Cancel', tone: ButtonTone.ghost, onTap: () => Navigator.of(context).pop(false)),
        ]),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AuthService.instance.endSession(d.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showToast(context, '${_name(d)} signed out', icon: LucideIcons.circleCheck);
      _reload();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    }
  }

  /// `PUT /v1/me/devices/{deviceId}`: app version, model and platform.
  Future<void> _syncThisDevice() async {
    setState(() => syncing = true);
    try {
      if (widget.load == null) await AuthService.instance.updateDevice();
      if (!mounted) return;
      showToast(context, 'This device is up to date', icon: LucideIcons.circleCheck);
      _reload();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  static String _name(DeviceSession d) {
    final m = d.model?.trim();
    if (m != null && m.isNotEmpty) return _friendlyModel(m);
    return d.platform == 'ios' ? 'iPhone' : 'Android phone';
  }

  /// iOS reports machine ids like `iPhone16,2`; show them as plain "iPhone".
  static String _friendlyModel(String m) => RegExp(r'^iPhone\d+,\d+$').hasMatch(m) ? 'iPhone' : m;

  static String _seen(DeviceSession d) {
    if (d.current) return 'Active now';
    final t = d.lastSeenAt?.toLocal();
    if (t == null) return 'Last active: unknown';
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 2) return 'Active now';
    if (diff.inHours < 1) return 'Active ${diff.inMinutes} min ago';
    if (diff.inDays < 1) return 'Active ${diff.inHours} h ago';
    return 'Last active ${DateFormat('d MMM y').format(t)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: const TopBar(title: 'Logged-in devices'),
      body: !signedIn
          ? const Padding(
              padding: EdgeInsets.all(Space.gutter),
              child: NoteBox('Log in to see the devices signed in to your account.', icon: LucideIcons.info),
            )
          : FutureBuilder<List<DeviceSession>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
                }
                if (snap.hasError) {
                  final msg = snap.error is ApiException ? (snap.error as ApiException).message : 'Couldn\'t load your devices.';
                  return ListView(padding: const EdgeInsets.all(Space.gutter), children: [
                    NoteBox(msg, icon: LucideIcons.circleAlert, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft),
                    const SizedBox(height: Space.md),
                    AppButton('Try again', tone: ButtonTone.secondary, onTap: _reload),
                  ]);
                }
                final items = snap.data ?? const [];
                final current = items.where((d) => d.current).toList();
                final others = items.where((d) => !d.current).toList();
                return RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    padding: EdgeInsets.only(bottom: pageBottom(context)),
                    children: [
                      const SectionHeader('This device'),
                      if (current.isEmpty)
                        const Padding(padding: EdgeInsets.symmetric(horizontal: Space.gutter), child: NoteBox('This device wasn\'t found in the list.'))
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                          child: AppCard(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              _DeviceTile(device: current.first, name: _name(current.first), seen: _seen(current.first)),
                              const SizedBox(height: Space.md),
                              AppButton(syncing ? 'Updating…' : 'Update device info', icon: LucideIcons.refreshCw, tone: ButtonTone.secondary, onTap: syncing ? null : _syncThisDevice),
                            ]),
                          ),
                        ),
                      SectionHeader(others.isEmpty ? 'Other devices' : 'Other devices · ${others.length}'),
                      if (others.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                          child: NoteBox('You\'re not signed in anywhere else.', icon: LucideIcons.shieldCheck),
                        )
                      else
                        GroupedList(inset: 68, children: [
                          for (final d in others)
                            ListRow(
                              leading: _PlatformIcon(d.platform),
                              title: _name(d),
                              subtitle: '${_seen(d)}${d.appVersion == null ? '' : ' · v${d.appVersion}'}',
                              trailing: Text('Sign out', style: AppText.label.copyWith(color: AppColors.oxblood)),
                              chevron: false,
                              onTap: () => _signOutDevice(d),
                            ),
                        ]),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
                        child: NoteBox('Don\'t recognise a device? Sign it out, then change your password.', icon: LucideIcons.lock),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.device, required this.name, required this.seen});
  final DeviceSession device;
  final String name;
  final String seen;
  @override
  Widget build(BuildContext context) => Row(children: [
        _PlatformIcon(device.platform),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: AppText.title),
            const SizedBox(height: 2),
            Text('${device.platform == 'ios' ? 'iOS' : 'Android'}${device.appVersion == null ? '' : ' · App v${device.appVersion}'}', style: AppText.caption),
          ]),
        ),
        Pill(seen, tone: Tone.green),
      ]);
}

class _PlatformIcon extends StatelessWidget {
  const _PlatformIcon(this.platform);
  final String platform;
  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(color: AppColors.surfaceSunk, shape: BoxShape.circle),
        child: Icon(platform == 'ios' ? LucideIcons.smartphone : LucideIcons.tabletSmartphone, size: 19, color: AppColors.ink),
      );
}

/// "Delete account": `DELETE /v1/me`. 30-day grace; logging in again cancels.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  static const reasons = ['I don\'t need it any more', 'I have another account', 'Privacy concerns', 'Too many notifications', 'Something else'];
  String? reason;
  final other = TextEditingController();
  bool understood = false;
  bool busy = false;

  @override
  void dispose() {
    other.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (Session.instance.user == null) {
      showToast(context, 'Log in to delete your account.', icon: LucideIcons.info);
      return;
    }
    setState(() => busy = true);
    final text = [?reason, if (other.text.trim().isNotEmpty) other.text.trim()].join(': ');
    try {
      await AuthService.instance.deleteAccount(reason: text.isEmpty ? null : (text.length > 500 ? text.substring(0, 500) : text));
      if (!mounted) return;
      final nav = Navigator.of(context);
      showToast(context, 'Your account will be deleted in 30 days', icon: LucideIcons.circleCheck);
      nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final advocate = Session.instance.role == Role.advocate;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xl),
        children: [
          Text('Delete your\naccount', style: AppText.serifTitle),
          const SizedBox(height: 8),
          Text('You have 30 days to change your mind.', style: AppText.body.copyWith(color: AppColors.ink3)),
          const SizedBox(height: Space.lg),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _Point(LucideIcons.logOut, 'You\'ll be signed out on every device straight away.'),
              const _Point(LucideIcons.calendarClock, 'After 30 days your account and data are deleted for good.'),
              const _Point(LucideIcons.rotateCcw, 'Log in again within 30 days and the deletion is cancelled.'),
              _Point(LucideIcons.siren, advocate ? 'You stop receiving SOS alerts and leave client search.' : 'SOS and your trusted contacts stop working.'),
              if (advocate) const _Point(LucideIcons.briefcase, 'Export case files and documents you need first.'),
            ]),
          ),
          const SectionHeader('Why are you leaving? (optional)', padding: EdgeInsets.fromLTRB(0, Space.lg, 0, Space.sm)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in reasons) ChoiceChipX(r, selected: reason == r, onTap: () => setState(() => reason = reason == r ? null : r)),
          ]),
          const SizedBox(height: Space.md),
          AppField(label: 'Anything else?', hint: 'Tell us what we could do better', controller: other, maxLines: 3),
          const SizedBox(height: Space.lg),
          Pressable(
            onTap: () => setState(() => understood = !understood),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(understood ? LucideIcons.squareCheck : LucideIcons.square, size: 20, color: understood ? AppColors.oxblood : AppColors.ink3),
              const SizedBox(width: 10),
              Expanded(child: Text('I understand my account will be deleted after 30 days.', style: AppText.body.copyWith(color: AppColors.ink))),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm + (pad.bottom < 8 ? 8 : pad.bottom) + MediaQuery.viewInsetsOf(context).bottom),
        child: AppButton(busy ? 'Deleting…' : 'Delete account', tone: ButtonTone.danger, onTap: understood && !busy ? _delete : null),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 17, color: AppColors.ink2),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppText.bodySm.copyWith(color: AppColors.ink))),
        ]),
      );
}
