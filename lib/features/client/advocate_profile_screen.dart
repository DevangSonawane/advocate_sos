import '../../core/ui.dart';
import '../../data/models.dart';
import '../chat/chat_screen.dart';

/// Public profile of a verified advocate, as seen by clients and peers.
class AdvocateProfileScreen extends StatelessWidget {
  const AdvocateProfileScreen({super.key, required this.a});
  final Advocate a;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.share, onTap: () {}), CircleIconButton(LucideIcons.ellipsis, onTap: () => _more(context))]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xxl),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Avatar(a.name, size: 76, verified: true),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 4),
                Text(a.name, style: AppText.h2),
                const SizedBox(height: 4),
                Text(a.practice, style: AppText.bodySm),
                const SizedBox(height: 8),
                Row(children: [
                  const Pill('Bar Council verified', tone: Tone.brass, icon: LucideIcons.badgeCheck),
                  const SizedBox(width: 6),
                  if (a.available) const Pill('Available', tone: Tone.green, dot: true),
                ]),
              ]),
            ),
          ]),
          const SizedBox(height: Space.lg),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Row(children: [
              _Stat('${a.years}', 'Years at Bar'),
              Container(width: 1, height: 30, color: AppColors.line),
              _Stat('${a.cases}+', 'Matters'),
              Container(width: 1, height: 30, color: AppColors.line),
              _Stat('${a.distanceKm} km', 'From you'),
            ]),
          ),
          const SectionHeader('About', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          Text(a.bio, style: AppText.body.copyWith(color: AppColors.ink)),
          const SizedBox(height: Space.md),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final x in a.areas) Pill(x)]),
          const SectionHeader('Details', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
            child: Column(children: [
              KeyValue('Practises at', a.court),
              KeyValue('Chamber', a.city),
              KeyValue('Bar Association', a.barAssociation),
              KeyValue('Enrolment', a.enrolment, mono: true),
              KeyValue('Languages', a.languages.join(', ')),
            ]),
          ),
          const SizedBox(height: Space.md),
          const NoteBox('Fees and engagement terms are agreed directly with the advocate.', icon: LucideIcons.info),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: Row(children: [
          CircleIconButton(
            LucideIcons.messageCircle,
            size: 54,
            onTap: () => push(context, ChatScreen(thread: ChatThread(a.name, '', '', subtitle: a.practice))),
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: AppButton('Request consultation', onTap: () => _request(context))),
        ]),
      ),
    );
  }

  void _more(BuildContext context) => showAppSheet(
        context,
        title: 'More',
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: GroupedList(inset: 52, children: const [
            ListRow(leading: Icon(LucideIcons.flag, size: 20, color: AppColors.oxblood), title: 'Report profile', chevron: false),
            ListRow(leading: Icon(LucideIcons.ban, size: 20, color: AppColors.oxblood), title: 'Block', chevron: false),
          ]),
        ),
      );

  void _request(BuildContext context) => showAppSheet(
        context,
        title: 'Request a consultation',
        subtitle: '${a.name} will be notified and can accept or decline.',
        child: _RequestForm(a: a),
      );
}

class _RequestForm extends StatefulWidget {
  const _RequestForm({required this.a});
  final Advocate a;
  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  int mode = 0;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SelectField(label: 'Type of matter', value: 'Property dispute'),
          const SizedBox(height: Space.md),
          const AppField(label: 'Briefly describe your issue', maxLines: 3, hint: 'What happened, and what help do you need?'),
          const SizedBox(height: Space.md),
          Align(alignment: Alignment.centerLeft, child: Text('Preferred', style: AppText.label.copyWith(color: AppColors.ink2))),
          const SizedBox(height: 8),
          Segmented(items: const ['In person', 'Phone call', 'Chat'], index: mode, onChanged: (i) => setState(() => mode = i)),
          const SizedBox(height: Space.lg),
          AppButton('Send request', onTap: () {
            Navigator.of(context).pop();
            showToast(context, 'Request sent to ${widget.a.name}');
          }),
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.v, this.l);
  final String v;
  final String l;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(v, style: AppText.numeral(22)),
          const SizedBox(height: 4),
          Text(l, style: AppText.caption),
        ]),
      );
}
