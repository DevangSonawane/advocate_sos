import '../../core/ui.dart';
import '../../state/session.dart';
import 'premium_screen.dart';

/// WhatsApp broadcast sharing (premium).
class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});
  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  @override
  Widget build(BuildContext context) {
    final premium = Session.instance.premium;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          PageHeading(
            'Broadcast',
            subtitle: 'Share a message, PDF or photo with your clients on WhatsApp.',
            trailing: premium ? const Pill('Premium', tone: Tone.brass, icon: LucideIcons.crown) : null,
          ),
          const SizedBox(height: Space.lg),
          if (!premium)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
              child: AppCard(
                color: AppColors.brassSoft,
                borderColor: AppColors.brass.withValues(alpha: 0.25),
                onTap: () async {
                  await push(context, const PremiumScreen(), fullscreen: true);
                  setState(() {});
                },
                child: Row(children: [
                  const Icon(LucideIcons.crown, size: 20, color: AppColors.brass),
                  const SizedBox(width: 12),
                  Expanded(child: Text('Broadcasts are a Premium feature. Preview below.', style: AppText.label.copyWith(color: AppColors.ink))),
                  Text('Upgrade', style: AppText.label.copyWith(color: AppColors.brass)),
                ]),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const AppField(
                label: 'Message',
                maxLines: 4,
                initial: 'Dear client, courts will remain closed on 25 December. Hearings listed that day will be adjourned; we will share new dates here.',
              ),
              const SizedBox(height: Space.md),
              Text('Attachment', style: AppText.label.copyWith(color: AppColors.ink2)),
              const SizedBox(height: 8),
              AppCard(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  const IconTile(LucideIcons.fileText, size: 36, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Holiday notice — Dec 2026.pdf', style: AppText.label)),
                  const Icon(LucideIcons.x, size: 16, color: AppColors.ink3),
                ]),
              ),
            ]),
          ),
          const SectionHeader('Recipients'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const IconTile(LucideIcons.fileSpreadsheet, bg: AppColors.greenSoft, fg: AppColors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('clients_dec.xlsx', style: AppText.titleSm),
                      Text('Imported 2 days ago', style: AppText.caption),
                    ]),
                  ),
                  const TextLink('Replace'),
                ]),
                const SizedBox(height: Space.md),
                Row(children: const [
                  _Count('142', 'Valid', AppColors.green),
                  _Count('6', 'Duplicates', AppColors.amber),
                  _Count('3', 'Invalid', AppColors.oxblood),
                  _Count('9', 'No consent', AppColors.ink3),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: Space.md),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox(
              'Opens in WhatsApp for you to send.',
              icon: LucideIcons.info,
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton(
          'Share via WhatsApp',
          icon: LucideIcons.send,
          onTap: premium ? () => showToast(context, 'Opening WhatsApp share sheet') : null,
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.v, this.l, this.c);
  final String v;
  final String l;
  final Color c;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: AppText.numeral(22, color: c)),
          const SizedBox(height: 4),
          Text(l, style: AppText.caption),
        ]),
      );
}
