import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart' show Mock, inr;

/// Where a prospective client is in the advocate's intake pipeline.
enum LeadStage { fresh, contacted, consultation, quoted, won, lost }

extension LeadStageX on LeadStage {
  String get label => switch (this) {
        LeadStage.fresh => 'New',
        LeadStage.contacted => 'Contacted',
        LeadStage.consultation => 'Consultation',
        LeadStage.quoted => 'Fee quoted',
        LeadStage.won => 'Retained',
        LeadStage.lost => 'Closed',
      };

  Tone get tone => switch (this) {
        LeadStage.fresh => Tone.red,
        LeadStage.contacted => Tone.amber,
        LeadStage.consultation => Tone.navy,
        LeadStage.quoted => Tone.brass,
        LeadStage.won => Tone.green,
        LeadStage.lost => Tone.neutral,
      };

  /// The open stages, in order, drawn on the pipeline bar and stepper.
  static const flow = [LeadStage.fresh, LeadStage.contacted, LeadStage.consultation, LeadStage.quoted, LeadStage.won];
}

class Lead {
  Lead({
    required this.name,
    required this.matter,
    required this.source,
    required this.enquiry,
    required this.received,
    required this.area,
    this.stage = LeadStage.fresh,
    this.fee,
    this.consultAt,
    List<(DateTime, String)>? log,
  }) : log = log ?? [(received, 'Enquiry received via $source')];

  final String name;
  final String matter;
  final String source;
  final String enquiry;
  final DateTime received;
  final String area;
  LeadStage stage;
  int? fee;
  DateTime? consultAt;
  final List<(DateTime, String)> log;

  String get nextStep => switch (stage) {
        LeadStage.fresh => 'Call back today',
        LeadStage.contacted => 'Fix a consultation time',
        LeadStage.consultation => consultAt == null ? 'Consultation pending' : 'Consultation ${DateFormat('EEE d MMM, h:mm a').format(consultAt!)}',
        LeadStage.quoted => 'Fee of ${inr(fee ?? 0)} sent. Awaiting reply',
        LeadStage.won => 'Matter opened in Cases',
        LeadStage.lost => 'Closed. No further action',
      };
}

/// Mock leads, shared so a lead's progress survives navigation.
final List<Lead> mockLeads = () {
  final t = Mock.today;
  return [
    Lead(
      name: 'Rahul Gaikwad',
      matter: 'Property dispute',
      source: 'Advo360 client app',
      area: 'Kothrud · 3.1 km',
      enquiry: 'My uncle has filed a suit claiming my late father\'s flat. I received a court summons for next week.',
      received: t.subtract(const Duration(hours: 2)),
    ),
    Lead(
      name: 'Pooja Deshmukh',
      matter: 'Cheque bounce',
      source: 'Advo360 client app',
      area: 'Baner · 5.6 km',
      enquiry: 'A cheque of ₹2.4 lakh was returned unpaid. I want to send a legal notice under Section 138.',
      received: t.subtract(const Duration(hours: 20)),
    ),
    Lead(
      name: 'Sanjay Pawar',
      matter: 'Bail application',
      source: 'Referral · Adv. Joshi',
      area: 'Shivajinagar',
      enquiry: 'Brother arrested yesterday under BNS 318. Needs bail before the Sessions Court.',
      received: t.subtract(const Duration(hours: 5)),
    ),
    Lead(
      name: 'Anita Shinde',
      matter: 'Divorce · mutual consent',
      source: 'Walk-in',
      area: 'Chamber visit',
      enquiry: 'Both parties agree. Want to file a petition under Section 13B and settle custody terms.',
      received: t.subtract(const Duration(days: 2)),
      stage: LeadStage.contacted,
      log: [
        (t.subtract(const Duration(days: 2)), 'Walked in to the chamber'),
        (t.subtract(const Duration(days: 1)), 'Called back · asked for marriage certificate'),
      ],
    ),
    Lead(
      name: 'Vikram Rao',
      matter: 'Consumer complaint',
      source: 'Network post',
      area: 'Hadapsar · 8 km',
      enquiry: 'Builder has delayed possession by 3 years. Wants to approach the consumer commission.',
      received: t.subtract(const Duration(days: 4)),
      stage: LeadStage.consultation,
      consultAt: DateTime(t.year, t.month, t.day + 1, 17, 30),
      log: [
        (t.subtract(const Duration(days: 4)), 'Enquiry from a Network post'),
        (t.subtract(const Duration(days: 3)), 'Called back'),
        (t.subtract(const Duration(days: 2)), 'Consultation booked · added to diary'),
      ],
    ),
    Lead(
      name: 'Neha Kulkarni',
      matter: 'Tenancy · eviction',
      source: 'Advo360 client app',
      area: 'Aundh · 4.2 km',
      enquiry: 'Tenant has not paid rent for 7 months and refuses to vacate.',
      received: t.subtract(const Duration(days: 6)),
      stage: LeadStage.quoted,
      fee: 35000,
      log: [
        (t.subtract(const Duration(days: 6)), 'Enquiry via Advo360'),
        (t.subtract(const Duration(days: 5)), 'Consultation held at chamber'),
        (t.subtract(const Duration(days: 3)), 'Fee quote of ₹35,000 sent'),
      ],
    ),
    Lead(
      name: 'Imran Shaikh',
      matter: 'Motor accident claim',
      source: 'Referral · client',
      area: 'Camp',
      enquiry: 'Claim for injuries in a road accident in March.',
      received: t.subtract(const Duration(days: 12)),
      stage: LeadStage.won,
      fee: 50000,
    ),
  ];
}();

String _ago(DateTime d) {
  final diff = Mock.today.difference(d);
  if (diff.inMinutes < 60) return '${diff.inMinutes.clamp(1, 59)}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  return '${diff.inDays}d ago';
}

/// Intake pipeline: every enquiry from the client app, referrals, walk-ins
/// and the network, carried through to a retained matter.
class LeadsScreen extends StatefulWidget {
  const LeadsScreen({super.key});
  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  int filter = 0; // 0 = open, then each stage

  static const _filters = ['Open', 'New', 'Contacted', 'Consultation', 'Fee quoted', 'Retained', 'Closed'];

  List<Lead> get _visible {
    if (filter == 0) return mockLeads.where((l) => l.stage != LeadStage.won && l.stage != LeadStage.lost).toList();
    return mockLeads.where((l) => l.stage == LeadStage.values[filter - 1]).toList();
  }

  int _count(LeadStage s) => mockLeads.where((l) => l.stage == s).length;

  @override
  Widget build(BuildContext context) {
    final open = mockLeads.where((l) => l.stage != LeadStage.won && l.stage != LeadStage.lost).length;
    final won = _count(LeadStage.won);
    final quoted = mockLeads.where((l) => l.fee != null && l.stage != LeadStage.lost).fold<int>(0, (a, l) => a + l.fee!);
    final items = _visible;

    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.plus, onTap: () => _addLead(context))]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Leads'),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _Stat('$open', 'Open'),
                  _Stat('$won', 'Retained'),
                  _Stat(inr(quoted), 'Fees quoted'),
                ]),
                const SizedBox(height: Space.md),
                _PipelineBar(counts: {for (final s in LeadStageX.flow) s: _count(s)}),
                const SizedBox(height: 10),
                Wrap(spacing: 12, runSpacing: 6, children: [
                  for (final s in LeadStageX.flow)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 7, height: 7, decoration: BoxDecoration(color: toneColors(s.tone).$2, shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text('${s.label} ${_count(s)}', style: AppText.caption),
                    ]),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: Space.lg),
          ChipRow(labels: _filters, selected: filter, onSelect: (i) => setState(() => filter = i)),
          const SizedBox(height: Space.md),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: AppCard(
                padding: const EdgeInsets.symmetric(vertical: Space.xl),
                child: Center(child: Text('No leads here', style: AppText.bodySm)),
              ),
            ),
          for (final l in items)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: _LeadCard(
                l: l,
                onTap: () async {
                  await push(context, LeadDetailScreen(lead: l));
                  if (mounted) setState(() {});
                },
              ),
            ),
          const SizedBox(height: Space.sm),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.gutter),
            child: NoteBox('Requests from the Advo360 client app land here automatically. Add walk-ins and referrals with +.'),
          ),
        ],
      ),
    );
  }

  void _addLead(BuildContext context) => showAppSheet(
        context,
        title: 'New lead',
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const AppField(label: 'Name', hint: 'Prospective client'),
            const SizedBox(height: Space.md),
            const AppField(label: 'Mobile', hint: '+91', keyboard: TextInputType.phone),
            const SizedBox(height: Space.md),
            const _SourcePicker(),
            const SizedBox(height: Space.md),
            const SelectField(label: 'Matter type', value: 'Civil', leading: LucideIcons.briefcase),
            const SizedBox(height: Space.md),
            const AppField(label: 'What do they need?', hint: 'Short note from the call or visit', maxLines: 3),
            const SizedBox(height: Space.lg),
            AppButton('Save lead', onTap: () {
              Navigator.of(context).pop();
              showToast(context, 'Lead added to New');
            }),
          ]),
        ),
      );
}

class _SourcePicker extends StatefulWidget {
  const _SourcePicker();
  @override
  State<_SourcePicker> createState() => _SourcePickerState();
}

class _SourcePickerState extends State<_SourcePicker> {
  int i = 0;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Source', style: AppText.label.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (k, s) in ['Walk-in', 'Referral', 'Phone call', 'Network', 'Other'].indexed) ChoiceChipX(s, selected: k == i, onTap: () => setState(() => i = k)),
        ]),
      ]);
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: AppText.h2.copyWith(fontSize: 22)),
          Text(label, style: AppText.caption),
        ]),
      );
}

class _PipelineBar extends StatelessWidget {
  const _PipelineBar({required this.counts});
  final Map<LeadStage, int> counts;
  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 8,
        child: Row(children: [
          for (final e in counts.entries)
            if (e.value > 0)
              Expanded(
                flex: e.value,
                child: Container(margin: const EdgeInsets.only(right: 2), color: toneColors(e.key.tone).$2),
              ),
          if (total == 0) Expanded(child: Container(color: AppColors.surfaceSunk)),
        ]),
      ),
    );
  }
}

class _LeadCard extends StatelessWidget {
  const _LeadCard({required this.l, required this.onTap});
  final Lead l;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(l.name, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.name, style: AppText.titleSm),
                Text('${l.matter} · ${_ago(l.received)}', style: AppText.caption),
              ]),
            ),
            Pill(l.stage.label, tone: l.stage.tone, dot: l.stage == LeadStage.fresh),
          ]),
          const SizedBox(height: 10),
          Text(l.enquiry, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodySm.copyWith(color: AppColors.ink)),
          const SizedBox(height: 10),
          Row(children: [
            Icon(_sourceIcon(l.source), size: 13, color: AppColors.ink3),
            const SizedBox(width: 5),
            Flexible(child: Text(l.source, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption)),
            const SizedBox(width: 10),
            const Icon(LucideIcons.arrowRight, size: 13, color: AppColors.navy),
            const SizedBox(width: 5),
            Expanded(
              flex: 2,
              child: Text(l.nextStep, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w600)),
            ),
          ]),
        ]),
      );
}

IconData _sourceIcon(String s) {
  if (s.startsWith('Advo360')) return LucideIcons.smartphone;
  if (s.startsWith('Referral')) return LucideIcons.users;
  if (s.startsWith('Walk-in')) return LucideIcons.doorOpen;
  if (s.startsWith('Network')) return LucideIcons.rss;
  return LucideIcons.phone;
}

/// One lead: enquiry, contact actions, the stage stepper and the next move.
class LeadDetailScreen extends StatefulWidget {
  const LeadDetailScreen({super.key, required this.lead});
  final Lead lead;
  @override
  State<LeadDetailScreen> createState() => _LeadDetailScreenState();
}

class _LeadDetailScreenState extends State<LeadDetailScreen> {
  Lead get l => widget.lead;

  void _move(LeadStage s, String note, {String? toast}) {
    setState(() {
      l.stage = s;
      l.log.add((DateTime.now(), note));
    });
    if (toast != null) showToast(context, toast);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(title: 'Lead', actions: [
        CircleIconButton(LucideIcons.ellipsis, onTap: () => _more(context)),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          Row(children: [
            Avatar(l.name, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.name, style: AppText.h2),
                const SizedBox(height: 2),
                Text('${l.matter} · ${l.area}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                const SizedBox(height: 6),
                Pill(l.stage.label, tone: l.stage.tone, dot: true),
              ]),
            ),
          ]),
          const SizedBox(height: Space.lg),
          Row(children: [
            Expanded(child: _ContactButton(LucideIcons.phone, 'Call', () => _log('Called ${l.name.split(' ').first}'))),
            const SizedBox(width: 10),
            Expanded(child: _ContactButton(LucideIcons.messageCircle, 'WhatsApp', () => _log('Messaged on WhatsApp'))),
            const SizedBox(width: 10),
            Expanded(child: _ContactButton(LucideIcons.messagesSquare, 'Chat', () => _log('Opened in-app chat'))),
          ]),
          const SizedBox(height: Space.lg),
          if (l.stage != LeadStage.lost) ...[
            AppCard(padding: const EdgeInsets.fromLTRB(12, 16, 12, 14), child: _Stepper(stage: l.stage)),
            const SizedBox(height: Space.sm),
          ],
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Overline('Enquiry'),
              const SizedBox(height: 8),
              Text(l.enquiry, style: AppText.body.copyWith(color: AppColors.ink)),
              const SizedBox(height: Space.sm),
              const Divider(),
              KeyValue('Source', l.source),
              KeyValue('Received', DateFormat('d MMM, h:mm a').format(l.received)),
              if (l.consultAt != null) KeyValue('Consultation', DateFormat('EEE d MMM, h:mm a').format(l.consultAt!)),
              if (l.fee != null) KeyValue('Fee quoted', inr(l.fee!)),
            ]),
          ),
          const SectionHeader('Activity', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          AppCard(
            child: Column(children: [
              for (final (i, e) in l.log.reversed.indexed)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Column(children: [
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(color: i == 0 ? AppColors.navy : AppColors.lineStrong, shape: BoxShape.circle),
                    ),
                    if (i < l.log.length - 1) Container(width: 1.5, height: 34, color: AppColors.line),
                  ]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.$2, style: AppText.bodySm.copyWith(color: AppColors.ink, fontWeight: FontWeight.w500)),
                        Text(DateFormat('d MMM, h:mm a').format(e.$1), style: AppText.caption),
                      ]),
                    ),
                  ),
                ]),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(border: true, child: _actions(context)),
    );
  }

  void _log(String note) {
    setState(() => l.log.add((DateTime.now(), note)));
    showToast(context, note);
  }

  Widget _actions(BuildContext context) {
    Widget pair(String secondary, VoidCallback onSecondary, String primary, IconData icon, VoidCallback onPrimary) => Row(children: [
          Expanded(child: AppButton(secondary, tone: ButtonTone.secondary, onTap: onSecondary)),
          const SizedBox(width: Space.sm),
          Expanded(flex: 2, child: AppButton(primary, icon: icon, onTap: onPrimary)),
        ]);
    void lose() => _move(LeadStage.lost, 'Closed: not taken up', toast: 'Lead closed');

    return switch (l.stage) {
      LeadStage.fresh => pair('Not a fit', lose, 'Mark contacted', LucideIcons.phoneCall, () => _move(LeadStage.contacted, 'Called back')),
      LeadStage.contacted => pair('Close', lose, 'Book consultation', LucideIcons.calendarPlus, () => _book(context)),
      LeadStage.consultation => pair('Close', lose, 'Send fee quote', LucideIcons.indianRupee, () => _quote(context)),
      LeadStage.quoted => pair('Close', lose, 'Convert to case', LucideIcons.briefcase, () {
          _move(LeadStage.won, 'Retained · matter opened in Cases', toast: 'Matter created in Cases');
        }),
      LeadStage.won => AppButton('Retained · matter in Cases', icon: LucideIcons.circleCheck, tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop()),
      LeadStage.lost => AppButton('Reopen lead', icon: LucideIcons.rotateCcw, tone: ButtonTone.secondary, onTap: () => _move(LeadStage.contacted, 'Reopened')),
    };
  }

  void _book(BuildContext context) => showAppSheet(
        context,
        title: 'Book consultation',
        subtitle: 'Added to your diary and sent to ${l.name.split(' ').first}.',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Row(children: [
              Expanded(child: SelectField(label: 'Date', value: 'Tomorrow', icon: LucideIcons.calendar)),
              SizedBox(width: Space.sm),
              Expanded(child: SelectField(label: 'Time', value: '5:30 PM', icon: LucideIcons.clock)),
            ]),
            const SizedBox(height: Space.md),
            const SelectField(label: 'Where', value: 'Chamber · Shivajinagar', leading: LucideIcons.mapPin),
            const SizedBox(height: Space.md),
            const SelectField(label: 'Consultation fee', value: '₹1,000 · collect at meeting', leading: LucideIcons.indianRupee),
            const SizedBox(height: Space.lg),
            AppButton('Book & add to diary', onTap: () {
              Navigator.of(context).pop();
              final t = Mock.today;
              l.consultAt = DateTime(t.year, t.month, t.day + 1, 17, 30);
              _move(LeadStage.consultation, 'Consultation booked · added to diary', toast: 'Consultation added to diary');
            }),
          ]),
        ),
      );

  void _quote(BuildContext context) => showAppSheet(
        context,
        title: 'Fee quote',
        subtitle: 'Shared with the client. Payment is settled directly with you.',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const AppField(label: 'Professional fee', initial: '25,000', prefix: Text('₹'), keyboard: TextInputType.number),
            const SizedBox(height: Space.md),
            const SelectField(label: 'Terms', value: '50% on filing, balance at final hearing'),
            const SizedBox(height: Space.md),
            const AppField(label: 'Scope', hint: 'e.g. Drafting, filing and appearances till judgment', maxLines: 2),
            const SizedBox(height: Space.lg),
            AppButton('Send quote', onTap: () {
              Navigator.of(context).pop();
              l.fee = 25000;
              _move(LeadStage.quoted, 'Fee quote of ₹25,000 sent', toast: 'Quote sent');
            }),
          ]),
        ),
      );

  void _more(BuildContext context) => showAppSheet(
        context,
        title: l.name,
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListRow(leading: const Icon(LucideIcons.bellPlus, size: 20), title: 'Remind me to follow up', chevron: false, onTap: () {
              Navigator.of(context).pop();
              _log('Follow-up reminder set for tomorrow 10 AM');
            }),
            ListRow(leading: const Icon(LucideIcons.notebookPen, size: 20), title: 'Add a note', chevron: false, onTap: () => Navigator.of(context).pop()),
            ListRow(leading: const Icon(LucideIcons.share2, size: 20), title: 'Refer to another advocate', chevron: false, onTap: () => Navigator.of(context).pop()),
          ]),
        ),
      );
}

class _ContactButton extends StatelessWidget {
  const _ContactButton(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(children: [
          Icon(icon, size: 19, color: AppColors.navy),
          const SizedBox(height: 5),
          Text(label, style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.stage});
  final LeadStage stage;
  @override
  Widget build(BuildContext context) {
    final at = LeadStageX.flow.indexOf(stage);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, s) in LeadStageX.flow.indexed)
        Expanded(
          child: Column(children: [
            Row(children: [
              Expanded(child: Container(height: 2, color: i == 0 ? Colors.transparent : (i <= at ? AppColors.navy : AppColors.line))),
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < at || (i == at && s == LeadStage.won) ? AppColors.navy : (i == at ? AppColors.surface : AppColors.surfaceSunk),
                  border: Border.all(color: i <= at ? AppColors.navy : AppColors.line, width: i == at ? 2 : 1),
                ),
                child: i < at || (i == at && s == LeadStage.won)
                    ? const Icon(LucideIcons.check, size: 12, color: Colors.white)
                    : Text('${i + 1}', style: AppText.caption.copyWith(fontSize: 10.5, color: i == at ? AppColors.navy : AppColors.ink3, fontWeight: FontWeight.w700)),
              ),
              Expanded(child: Container(height: 2, color: i == LeadStageX.flow.length - 1 ? Colors.transparent : (i < at ? AppColors.navy : AppColors.line))),
            ]),
            const SizedBox(height: 6),
            Text(s.label, textAlign: TextAlign.center, style: AppText.caption.copyWith(fontSize: 10.5, color: i <= at ? AppColors.ink : AppColors.ink3, fontWeight: i == at ? FontWeight.w700 : FontWeight.w500)),
          ]),
        ),
    ]);
  }
}
