import '../../core/ui.dart';
import '../../state/session.dart';
import 'premium_screen.dart';

/// Bulk WhatsApp text broadcast sharing (premium).
class BroadcastScreen extends StatefulWidget {
  const BroadcastScreen({super.key});
  @override
  State<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends State<BroadcastScreen> {
  final _message = TextEditingController(
    text: 'Dear client, courts will remain closed on 25 December. Hearings listed that day will be adjourned; we will share new dates here.',
  );
  bool _sending = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _sendBulk() async {
    if (_message.text.trim().isEmpty) {
      showToast(context, 'Enter a message to broadcast.', icon: LucideIcons.circleAlert);
      return;
    }
    setState(() => _sending = true);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    setState(() => _sending = false);
    showToast(context, 'Bulk WhatsApp text queued for 142 valid contacts', icon: LucideIcons.circleCheck);
  }

  @override
  Widget build(BuildContext context) {
    final premium = Session.instance.premium;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          PageHeading(
            'Bulk WhatsApp Broadcast',
            subtitle: 'Send bulk WhatsApp text messages, court updates or notices to all your clients at once.',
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
                  Expanded(child: Text('Bulk WhatsApp text broadcast is a Premium feature. Preview below.', style: AppText.label.copyWith(color: AppColors.ink))),
                  Text('Upgrade', style: AppText.label.copyWith(color: AppColors.brass)),
                ]),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AppField(
                label: 'Bulk WhatsApp text message',
                controller: _message,
                maxLines: 4,
              ),
              const SizedBox(height: Space.md),
              Text('Attachment (optional)', style: AppText.label.copyWith(color: AppColors.ink2)),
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
          const SectionHeader('Bulk text recipients'),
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
                      Text('Imported 2 days ago · Ready for bulk WhatsApp text', style: AppText.caption),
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
              'Sends this bulk WhatsApp text message individually to all 142 consented clients in one batch.',
              icon: LucideIcons.messageSquareText,
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton(
          _sending ? 'Sending bulk WhatsApp text…' : 'Send bulk WhatsApp text',
          icon: LucideIcons.send,
          onTap: _sending ? null : (premium ? _sendBulk : () => push(context, const PremiumScreen(), fullscreen: true)),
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
