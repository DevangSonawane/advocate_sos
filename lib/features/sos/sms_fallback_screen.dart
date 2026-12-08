import '../../core/ui.dart';

/// User-confirmed SMS composer for when mobile data is unavailable.
class SmsFallbackScreen extends StatelessWidget {
  const SmsFallbackScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(title: 'SMS fallback'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xxl),
        children: [
          const NoteBox('No data. Your alert goes out as SMS.',
              icon: LucideIcons.wifiOff, tone: AppColors.amber, bg: AppColors.amberSoft),
          const SizedBox(height: Space.xl),
          Text('To', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: const [
            _Recipient('Aditya Kulkarni'),
            _Recipient('Sunanda Kulkarni'),
            _Recipient('Adv. Rohan Deshpande'),
            _Recipient('PBA Secretary'),
          ]),
          const SizedBox(height: Space.xl),
          Text('Message', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rLg, border: Border.all(color: AppColors.line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'SOS (Cat. A) from Adv. Meera Kulkarni, MAH/2318/2014. I need immediate help. Last known location: Shivajinagar PS, Pune.',
                style: AppText.body.copyWith(color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              Text('maps.google.com/?q=18.5308,73.8475', style: AppText.mono.copyWith(color: AppColors.navy)),
              const SizedBox(height: Space.md),
              const Divider(),
              const SizedBox(height: 10),
              Row(children: [
                Text('160 characters · 1 SMS per recipient', style: AppText.caption),
                const Spacer(),
                const TextLink('Edit'),
              ]),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton('Open in Messages', tone: ButtonTone.danger, icon: LucideIcons.send, onTap: () => showToast(context, 'Opening Messages with 4 recipients')),
      ),
    );
  }
}

class _Recipient extends StatelessWidget {
  const _Recipient(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Avatar(name, size: 26),
          const SizedBox(width: 8),
          Text(name, style: AppText.label.copyWith(fontWeight: FontWeight.w500)),
        ]),
      );
}
