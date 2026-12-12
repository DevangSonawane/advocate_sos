import '../../core/ui.dart';
import '../../state/session.dart';

/// "Appearance" block for settings: a light/dark switch that applies at once.
class AppearanceSetting extends StatelessWidget {
  const AppearanceSetting({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) {
          final dark = Session.instance.dark;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.all(6),
              child: Row(children: [
                Expanded(child: _ThemeOption(icon: LucideIcons.sun, label: 'Light', selected: !dark, onTap: () => Session.instance.setDark(false))),
                const SizedBox(width: 6),
                Expanded(child: _ThemeOption(icon: LucideIcons.moon, label: 'Dark', selected: dark, onTap: () => Session.instance.setDark(true))),
              ]),
            ),
          );
        },
      );
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 48,
          decoration: BoxDecoration(color: selected ? AppColors.navy : Colors.transparent, borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: selected ? Colors.white : AppColors.ink2),
            const SizedBox(width: 8),
            Text(label, style: AppText.label.copyWith(color: selected ? Colors.white : AppColors.ink2)),
          ]),
        ),
      );
}
