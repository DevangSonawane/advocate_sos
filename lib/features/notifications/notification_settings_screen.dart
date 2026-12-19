import 'package:firebase_messaging/firebase_messaging.dart' show AuthorizationStatus;

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/network_service.dart';
import '../../data/api/notification_service.dart';
import '../../services/push_service.dart';

/// Settings → Notifications (guide M9 §4): one push switch per type, grouped;
/// "Always on" types are shown on and disabled. Turning push off never hides
/// the item from the bell list.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});
  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> with WidgetsBindingObserver {
  NotificationPrefs? prefs;
  Object? error;
  AuthorizationStatus? osStatus;
  final _saving = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _checkOs();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from the OS settings: the permission may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkOs();
  }

  Future<void> _checkOs() async {
    final s = await PushService.instance.status();
    if (mounted) setState(() => osStatus = s);
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final p = await NotificationService.instance.prefs();
      if (mounted) setState(() => prefs = p);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _save(String key, {bool? details, MapEntry<String, bool>? item}) async {
    final before = prefs!;
    // Optimistic: flip now, roll back on error.
    setState(() {
      _saving.add(key);
      prefs = NotificationPrefs(
        showDetailsOnLockScreen: details ?? before.showDetailsOnLockScreen,
        items: [for (final i in before.items) item != null && i.type == item.key ? i.withPush(item.value) : i],
      );
    });
    try {
      final p = await NotificationService.instance.updatePrefs(showDetailsOnLockScreen: details, push: item == null ? null : Map.fromEntries([item]));
      if (mounted) setState(() => prefs = p);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => prefs = before);
      showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  Future<void> _turnOnOs() async {
    await PushService.instance.requestPermission();
    await _checkOs();
    if (mounted && osStatus == AuthorizationStatus.denied) {
      showToast(context, 'Notifications are off for Advo360. Turn them on in your phone\'s Settings.', icon: LucideIcons.bellOff);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = prefs;
    // Types whose module hasn't shipped yet stay hidden until it does.
    final items = p?.items.where((i) => liveNotificationTypes.contains(i.type) && (NetworkAccess.instance.on || !isNetworkType(i.type))).toList() ?? const <NotificationPref>[];
    final groups = <String, List<NotificationPref>>{};
    for (final i in items) {
      groups.putIfAbsent(i.group, () => []).add(i);
    }
    final osOff = osStatus == AuthorizationStatus.denied || osStatus == AuthorizationStatus.notDetermined;
    return Scaffold(
      appBar: const TopBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            const PageHeading('Notifications', subtitle: 'Choose which alerts reach this phone. Everything still shows in the bell list.'),
            if (osOff) ...[
              const SizedBox(height: Space.md),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppCard(
                  child: Row(
                    children: [
                      const IconTile(LucideIcons.bellOff, bg: AppColors.amberSoft, fg: AppColors.amber),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Notifications are off on this phone', style: AppText.titleSm),
                            const SizedBox(height: 2),
                            Text('You won\'t get reminders until you allow them.', style: AppText.caption),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppButton('Turn on', compact: true, expand: false, tone: ButtonTone.secondary, onTap: _turnOnOs),
                    ],
                  ),
                ),
              ),
            ],
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.md),
                child: ErrorBlock(error: error!, onRetry: _load),
              )
            else if (p == null)
              const LoadingBlock()
            else ...[
              const SectionHeader('Privacy'),
              GroupedList(
                children: [
                  ListRow(
                    title: 'Show details on lock screen',
                    subtitle: 'When on, reminders show the case name on your lock screen.',
                    chevron: false,
                    trailing: AppSwitch(
                      value: p.showDetailsOnLockScreen,
                      onChanged: _saving.contains('details') ? (_) {} : (v) => _save('details', details: v),
                    ),
                  ),
                ],
              ),
              for (final g in groups.entries) ...[
                SectionHeader(NotificationPref.groupLabel(g.key)),
                GroupedList(
                  children: [
                    for (final i in g.value)
                      ListRow(
                        title: i.label,
                        subtitle: i.editable ? null : 'Always on',
                        chevron: false,
                        trailing: Opacity(
                          opacity: i.editable ? 1 : 0.5,
                          child: AppSwitch(
                            value: i.editable ? i.push : true,
                            onChanged: !i.editable || _saving.contains(i.type) ? (_) {} : (v) => _save(i.type, item: MapEntry(i.type, v)),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
