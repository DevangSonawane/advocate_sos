import '../../core/ui.dart';
import '../../state/session.dart';

/// App Store–style premium paywall (StoreKit in production).
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});
  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  int plan = 1;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    const features = [
      (LucideIcons.video, 'Video posts', 'Publish explainers and court updates to the network'),
      (LucideIcons.megaphone, 'WhatsApp broadcasts', 'Share messages, PDFs and photos to approved lists'),
      (LucideIcons.fileSpreadsheet, 'Recipient list import', 'Validated spreadsheet import for client lists'),
      (LucideIcons.hardDrive, '50 GB document vault', 'Up from 5 GB'),
    ];
    return Scaffold(
      backgroundColor: AppColors.navyDeep,
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + 8, Space.gutter, Space.xl),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: CircleIconButton(LucideIcons.x, filled: false, color: Colors.white, onTap: () => Navigator.of(context).pop()),
          ),
          const SizedBox(height: Space.sm),
          const Icon(LucideIcons.crown, size: 30, color: AppColors.brass),
          const SizedBox(height: Space.md),
          Text('AdvocateSOS\nPremium', style: AppText.display.copyWith(color: Colors.white)),
          const SizedBox(height: 10),
          Text('For advocates who publish, broadcast and run a busy chamber.', style: AppText.body.copyWith(color: Colors.white70)),
          const SizedBox(height: Space.xl),
          for (final f in features)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.md),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(10)),
                  child: Icon(f.$1, size: 17, color: AppColors.brassSoft),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.$2, style: AppText.titleSm.copyWith(color: Colors.white)),
                    const SizedBox(height: 2),
                    Text(f.$3, style: AppText.caption.copyWith(color: Colors.white54)),
                  ]),
                ),
              ]),
            ),
          const SizedBox(height: Space.md),
          _Plan(title: 'Monthly', price: '₹299', per: '/ month', on: plan == 0, onTap: () => setState(() => plan = 0)),
          const SizedBox(height: 10),
          _Plan(title: 'Yearly', price: '₹2,499', per: '/ year', note: 'Save 30%', on: plan == 1, onTap: () => setState(() => plan = 1)),
          const SizedBox(height: Space.xl),
          Pressable(
            onTap: () {
              Session.instance.setPremium(true);
              Navigator.of(context).pop();
              showToast(context, 'Premium is active', icon: LucideIcons.crown);
            },
            child: Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.brass, borderRadius: BorderRadius.circular(14)),
              child: Text('Continue', style: AppText.button.copyWith(color: AppColors.navyDeep)),
            ),
          ),
          const SizedBox(height: Space.md),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Restore purchase', style: AppText.caption.copyWith(color: Colors.white70, fontWeight: FontWeight.w600)),
            Text('   ·   ', style: AppText.caption.copyWith(color: Colors.white30)),
            Text('Terms', style: AppText.caption.copyWith(color: Colors.white70)),
            Text('   ·   ', style: AppText.caption.copyWith(color: Colors.white30)),
            Text('Privacy', style: AppText.caption.copyWith(color: Colors.white70)),
          ]),
          const SizedBox(height: 10),
          Text('Billed through your Apple ID. Renews automatically unless cancelled at least 24 hours before the period ends. Prices are placeholders until confirmed.',
              textAlign: TextAlign.center, style: AppText.caption.copyWith(color: Colors.white38, fontSize: 11)),
        ],
      ),
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan({required this.title, required this.price, required this.per, required this.on, required this.onTap, this.note});
  final String title;
  final String price;
  final String per;
  final String? note;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            color: on ? Colors.white.withValues(alpha: 0.08) : Colors.transparent,
            borderRadius: Radii.rLg,
            border: Border.all(color: on ? AppColors.brass : Colors.white.withValues(alpha: 0.15), width: on ? 1.5 : 1),
          ),
          child: Row(children: [
            Icon(on ? LucideIcons.circleCheck : LucideIcons.circle, size: 20, color: on ? AppColors.brass : Colors.white38),
            const SizedBox(width: 12),
            Text(title, style: AppText.titleSm.copyWith(color: Colors.white)),
            if (note != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: AppColors.brass, borderRadius: BorderRadius.circular(Radii.pill)),
                child: Text(note!, style: AppText.caption.copyWith(color: AppColors.navyDeep, fontWeight: FontWeight.w700, fontSize: 10.5)),
              ),
            ],
            const Spacer(),
            Text(price, style: AppText.titleSm.copyWith(color: Colors.white)),
            Text(' $per', style: AppText.caption.copyWith(color: Colors.white54)),
          ]),
        ),
      );
}
