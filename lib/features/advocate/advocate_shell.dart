import '../../core/ui.dart';
import '../../data/api/network_service.dart';
import '../../services/availability_tracker.dart';
import '../../services/live_updates.dart';
import '../../services/sos_runtime.dart';
import '../../state/session.dart';
import '../chat/chat_screen.dart';
import '../diary/diary_screen.dart';
import '../network/network_screen.dart';
import '../sos/responder_hub_screen.dart';
import 'home_screen.dart';

class AdvocateShell extends StatefulWidget {
  const AdvocateShell({super.key, this.initial = 0});
  final int initial;
  @override
  State<AdvocateShell> createState() => _AdvocateShellState();
}

class _AdvocateShellState extends State<AdvocateShell> {
  late int index = widget.initial;

  @override
  void initState() {
    super.initState();
    _access.addListener(_onAccess);
    Session.instance.addListener(_onSession);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      startLiveUpdates(context);
      _access.check().then((_) => NetworkService.instance.sync());
    });
  }

  @override
  void dispose() {
    _access.removeListener(_onAccess);
    Session.instance.removeListener(_onSession);
    _chatRefresh.dispose();
    super.dispose();
  }

  final _access = NetworkAccess.instance;
  late bool _on = _access.on;
  late bool _verified = Session.instance.verifiedAdvocate;
  final _chatRefresh = ValueNotifier<int>(0);

  /// The server switched the feed on or off: the Network tab comes or goes.
  void _onAccess() {
    if (!mounted || _on == _access.on) return;
    setState(() {
      if (_on && index == _network) index = 0;
      _on = _access.on;
    });
  }

  /// Just verified: connections can be read from now on.
  void _onSession() {
    final v = Session.instance.verifiedAdvocate;
    if (v == _verified) return;
    _verified = v;
    if (v) {
      _access.check().then((_) => NetworkService.instance.sync(force: true));
      // And SOS alerts can come: send the location, fetch what is open.
      if (Session.instance.user != null) {
        AvailabilityTracker.instance.start();
        SosRuntime.instance.catchUp();
      }
    }
  }

  static const _chat = 3;
  static const _network = 4;

  void go(int i) {
    if (i == _chat) _chatRefresh.value++;
    setState(() => index = i);
  }

  @override
  Widget build(BuildContext context) {
    final at = !_on && index == _network ? 0 : index;
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: at,
        children: [
          HomeScreen(onNavigate: go),
          const DiaryScreen(),
          const ResponderHubScreen(),
          MessagesScreen(showBack: false, refreshTrigger: _chatRefresh),
          if (_on) const NetworkScreen(),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: Session.instance,
        builder: (_, _) => AppTabBar(
          index: at,
          onTap: go,
          items: [
            (LucideIcons.house, 'Home'),
            (LucideIcons.notebook, 'Diary'),
            (LucideIcons.siren, 'SOS'),
            (LucideIcons.messageCircle, 'Chat'),
            if (_on) (LucideIcons.users, 'Network'),
          ],
          sosIndex: 2,
          badges: {if (Session.instance.counts.unreadChat > 0) _chat},
        ),
      ),
    );
  }
}

/// Floating light capsule. Inactive tabs are icons only; the active tab grows
/// into a navy pill with its label. When [sosIndex] is set, that slot is a red
/// SOS disc with a soft pulse.
class AppTabBar extends StatelessWidget {
  const AppTabBar({super.key, required this.index, required this.onTap, required this.items, this.sosIndex, this.badges = const {}});
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, String)> items;
  final int? sosIndex;
  final Set<int> badges;

  @override
  Widget build(BuildContext context) => _CapsuleBar(index: index, onTap: onTap, items: items, sosIndex: sosIndex, badges: badges);
}

/// Space under the floating capsule. Gesture bars (iOS home indicator,
/// Android gesture pill) are thin, so the capsule may sit a little into
/// them; Android's 3-button bar (~48dp) must be cleared completely.
double navBarGap(double inset) {
  if (inset >= 40) return inset + 8;
  if (inset >= 16) return inset - 8;
  return 14;
}

/// Light floating capsule. Inactive tabs are icons only; the active tab grows
/// into a navy pill with its label. SOS sits inside the bar as a red disc.
class _CapsuleBar extends StatelessWidget {
  const _CapsuleBar({required this.index, required this.onTap, required this.items, this.sosIndex, this.badges = const {}});
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, String)> items;
  final int? sosIndex;
  final Set<int> badges;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    // Small phones (≈320 dp) don't fit the full padding: tighten the tabs.
    final compact = MediaQuery.sizeOf(context).width < 375;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.paper.withValues(alpha: 0), AppColors.paper.withValues(alpha: 0.96), AppColors.paper],
          stops: const [0, 0.3, 0.55],
        ),
      ),
      padding: EdgeInsets.fromLTRB(16, 20, 16, navBarGap(bottom)),
      child: Container(
        height: 66,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.line.withValues(alpha: 0.8)),
          boxShadow: const [
            BoxShadow(color: Color(0x1A0B1F44), blurRadius: 30, offset: Offset(0, 12)),
            BoxShadow(color: Color(0x0A15181F), blurRadius: 4, offset: Offset(0, 1)),
          ],
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i < items.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: i == sosIndex
                  ? _SosDisc(active: index == i)
                  : AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      height: 48,
                      padding: EdgeInsets.symmetric(horizontal: index == i ? (compact ? 11 : 16) : (compact ? 8 : 13)),
                      decoration: BoxDecoration(color: index == i ? AppColors.navy : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Stack(clipBehavior: Clip.none, children: [
                          Icon(items[i].$1, size: 21, color: index == i ? Colors.white : AppColors.ink3),
                          if (badges.contains(i))
                            Positioned(
                              right: -3,
                              top: -2,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: AppColors.oxblood,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: index == i ? AppColors.navy : AppColors.surface, width: 1.5),
                                ),
                              ),
                            ),
                        ]),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          child: index == i
                              ? Padding(
                                  padding: EdgeInsets.only(left: compact ? 6 : 8),
                                  child: Text(items[i].$2, maxLines: 1, textScaler: TextScaler.noScaling, style: AppText.label.copyWith(color: Colors.white)),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ]),
                    ),
            ),
        ]),
      ),
    );
  }
}

class _SosDisc extends StatefulWidget {
  const _SosDisc({required this.active});
  final bool active;
  @override
  State<_SosDisc> createState() => _SosDiscState();
}

class _SosDiscState extends State<_SosDisc> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 52,
        height: 52,
        child: Stack(alignment: Alignment.center, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) {
              final t = Curves.easeOut.transform(_c.value);
              return Container(
                width: 44 + 10 * t,
                height: 44 + 10 * t,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.oxblood.withValues(alpha: 0.18 * (1 - t))),
              );
            },
          ),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFC0302A), AppColors.oxblood]),
              border: widget.active ? Border.all(color: AppColors.oxbloodSoft, width: 3) : null,
              boxShadow: [BoxShadow(color: AppColors.oxblood.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            alignment: Alignment.center,
            child: Text('SOS', style: AppText.label.copyWith(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 0.8, fontSize: 12)),
          ),
        ]),
      );
}
