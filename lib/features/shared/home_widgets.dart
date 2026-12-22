import '../../core/ui.dart';
import '../../state/session.dart';
import '../profile/account_widgets.dart';

/// The top of both home pages: photo, greeting and name, then [actions].
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.fallbackName, required this.onProfile, required this.actions, this.verified = true, this.hue});

  /// Shown in the signed-out demo.
  final String fallbackName;
  final VoidCallback onProfile;

  /// Built again whenever a badge count changes.
  final List<Widget> Function() actions;
  final bool verified;
  final int? hue;

  @override
  Widget build(BuildContext context) {
    final h = DateTime.now().hour;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
      child: ListenableBuilder(
        listenable: Session.instance,
        builder: (_, _) => Row(children: [
          Pressable(onTap: onProfile, child: MyAvatar(size: 44, fallbackName: fallbackName, showVerified: verified, hue: hue)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening'), style: AppText.caption),
              const SizedBox(height: 1),
              Text(Session.instance.user?.fullName ?? fallbackName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.title),
            ]),
          ),
          for (final a in actions()) ...[const SizedBox(width: 8), a],
        ]),
      ),
    );
  }
}

/// The search bar on both home pages: opens the page that searches.
class HomeSearch extends StatelessWidget {
  const HomeSearch(this.hint, {super.key, required this.onTap, this.trailing});
  final String hint;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Pressable(
          onTap: onTap,
          scale: 0.99,
          child: Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: AppColors.line)),
            child: Row(children: [
              const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
              const SizedBox(width: 10),
              Expanded(child: Text(hint, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodySm.copyWith(color: AppColors.ink3, fontSize: 14))),
              ?trailing,
            ]),
          ),
        ),
      );
}
