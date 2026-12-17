// The client's view of a case (prototype data). Clients get 403 on the case
// routes today; their live view arrives with Module 15 (client sharing).
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../chat/chat_screen.dart';
import '../cases/cases_screen.dart' show relativeDay;
import '../cases/pdf_viewer_screen.dart';

class ClientCaseScreen extends StatefulWidget {
  const ClientCaseScreen({super.key, required this.c, this.clientView = false, this.initialTab = 0});
  final CaseRecord c;
  final bool clientView;
  final int initialTab;
  @override
  State<ClientCaseScreen> createState() => _ClientCaseScreenState();
}

class _ClientCaseScreenState extends State<ClientCaseScreen> {
  late int tab = widget.initialTab;
  late bool shared = widget.c.sharedWithClient;

  List<String> get tabs => widget.clientView ? const ['Status', 'Hearings', 'Documents'] : const ['Overview', 'Hearings', 'Notes', 'Fees', 'Documents'];

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Scaffold(
      appBar: TopBar(actions: [
        if (!widget.clientView) CircleIconButton(LucideIcons.ellipsis, onTap: () {}),
      ]),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Pill(c.type.label, tone: c.type == CaseType.criminal ? Tone.red : Tone.navy),
                const SizedBox(width: 6),
                Pill(c.stage),
              ]),
              const SizedBox(height: 14),
              Text(c.title, style: AppText.h1.copyWith(fontSize: 28)),
              const SizedBox(height: 8),
              Text('${c.caseNo} · ${c.court}', style: AppText.body),
              const SizedBox(height: 14),
              Pressable(
                onTap: () => showToast(context, 'CNR copied', icon: LucideIcons.copy),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.line)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('CNR', style: AppText.overline.copyWith(fontSize: 10)),
                    const SizedBox(width: 8),
                    Text(c.cnr, style: AppText.mono.copyWith(color: AppColors.ink)),
                    const SizedBox(width: 8),
                    const Icon(LucideIcons.copy, size: 13, color: AppColors.ink3),
                  ]),
                ),
              ),
            ]),
          ),
          const SizedBox(height: Space.lg),
          if (c.nextHearing != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Container(
                padding: const EdgeInsets.all(16),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(22),
                  image: const DecorationImage(image: AssetImage('assets/images/welcome_bg.jpg'), fit: BoxFit.cover),
                  boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 10))],
                ),
                child: Row(children: [
                  Container(
                    width: 52,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: Column(children: [
                      Text(DateFormat('MMM').format(c.nextHearing!).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.oxblood, fontSize: 9.5)),
                      const SizedBox(height: 2),
                      Text(DateFormat('d').format(c.nextHearing!), style: AppText.h2.copyWith(fontSize: 21, height: 1, color: AppColors.navyDeep)),
                    ]),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Next hearing · ${relativeDay(c.nextHearing!)}', style: AppText.caption.copyWith(color: const Color(0xFFE6CD98), fontWeight: FontWeight.w600)),
                      const SizedBox(height: 3),
                      Text(c.hearings.isNotEmpty ? c.hearings.first.purpose : 'Listed', style: AppText.titleSm.copyWith(color: Colors.white)),
                      const SizedBox(height: 2),
                      Text('${DateFormat('h:mm a').format(c.nextHearing!)} · ${c.courtroom}', style: AppText.caption.copyWith(color: Colors.white70)),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: Space.md),
          UnderlineTabs(items: tabs, index: tab, onChanged: (i) => setState(() => tab = i)),
          const SizedBox(height: Space.md),
          ..._tabBody(context),
        ],
      ),
    );
  }

  List<Widget> _tabBody(BuildContext context) {
    final name = tabs[tab];
    return switch (name) {
      'Overview' => _overview(context),
      'Status' => _clientStatus(context),
      'Hearings' => _hearings(),
      'Notes' => _notes(),
      'Fees' => _fees(),
      _ => _docs(context),
    };
  }

  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: w);

  List<Widget> _overview(BuildContext context) {
    final c = widget.c;
    return [
      _pad(Row(children: [
        _QuickAction(icon: LucideIcons.phone, label: 'Call client', onTap: () {}),
        _QuickAction(
          icon: LucideIcons.messageCircle,
          label: 'Message',
          onTap: () => push(context, ChatScreen(thread: ChatThread(c.client, '', '', subtitle: 'Client · ${c.caseNo}'))),
        ),
        _QuickAction(icon: LucideIcons.calendarPlus, label: 'Add date', onTap: () => showToast(context, 'Hearing added to diary')),
        _QuickAction(icon: LucideIcons.externalLink, label: 'eCourts', onTap: () => showToast(context, 'Opening services.ecourts.gov.in')),
      ])),
      const SizedBox(height: Space.lg),
      _pad(AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
        child: Column(children: [
          KeyValue('Client', c.client),
          KeyValue('Opposite party', c.opponent),
          KeyValue('Provisions', c.act),
          KeyValue('Court', c.courtroom),
          KeyValue('Coram', c.judge),
          KeyValue('Filed on', DateFormat('d MMM y').format(c.filed)),
        ]),
      )),
      const SizedBox(height: Space.sm),
      _pad(AppCard(
        padding: const EdgeInsets.fromLTRB(Space.md, 6, 6, 6),
        child: Row(children: [
          const Icon(LucideIcons.userCheck, size: 18, color: AppColors.ink2),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Share status with client', style: AppText.titleSm),
              Text('Hearings and chosen documents only', style: AppText.caption),
            ]),
          ),
          AppSwitch(value: shared, onChanged: (v) => setState(() => shared = v)),
        ]),
      )),
    ];
  }

  List<Widget> _clientStatus(BuildContext context) {
    final c = widget.c;
    const stages = ['Filed', 'Notice', 'Hearing', 'Order'];
    const current = 2;
    return [
      _pad(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Where things stand', style: AppText.titleSm),
          const SizedBox(height: Space.md),
          Row(children: [
            for (var i = 0; i < stages.length; i++) ...[
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(height: 4, decoration: BoxDecoration(color: i <= current ? AppColors.navy : AppColors.line, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(height: 8),
                  Text(stages[i], style: AppText.caption.copyWith(color: i <= current ? AppColors.ink : AppColors.ink3, fontWeight: FontWeight.w600)),
                ]),
              ),
              if (i < stages.length - 1) const SizedBox(width: 6),
            ],
          ]),
          const SizedBox(height: Space.md),
          Text('Arguments on your bail application will be heard on the next date. Please be present in court by 10:45 am.', style: AppText.bodySm),
        ]),
      )),
      const SizedBox(height: Space.sm),
      _pad(AppCard(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
        child: Column(children: [
          KeyValue('Advocate', Mock.me.name),
          KeyValue('Court', '${c.court} · ${c.courtroom}'),
          KeyValue('Case no.', c.caseNo),
        ]),
      )),
      const SizedBox(height: Space.md),
      _pad(const NoteBox('Shared by your advocate. Notes stay private.', icon: LucideIcons.lock)),
    ];
  }

  List<Widget> _hearings() {
    final hs = widget.c.hearings;
    if (hs.isEmpty) return [_pad(Text('No hearings recorded yet.', style: AppText.body))];
    return [
      _pad(AppCard(
        child: Column(children: [
          for (var i = 0; i < hs.length; i++)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Column(children: [
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(top: 4),
                    decoration: BoxDecoration(
                      color: hs[i].outcome == null ? AppColors.navy : AppColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: hs[i].outcome == null ? AppColors.navy : AppColors.ink4, width: 1.6),
                    ),
                  ),
                  if (i < hs.length - 1) Expanded(child: Container(width: 1, color: AppColors.line, margin: const EdgeInsets.symmetric(vertical: 4))),
                ]),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < hs.length - 1 ? Space.lg : 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(DateFormat('EEE, d MMM y').format(hs[i].date), style: AppText.label),
                        const Spacer(),
                        if (hs[i].outcome == null) const Pill('Upcoming', tone: Tone.navy),
                      ]),
                      const SizedBox(height: 4),
                      Text(hs[i].purpose, style: AppText.bodySm.copyWith(color: AppColors.ink)),
                      if (hs[i].outcome != null) ...[const SizedBox(height: 4), Text(hs[i].outcome!, style: AppText.caption)],
                    ]),
                  ),
                ),
              ]),
            ),
        ]),
      )),
    ];
  }

  List<Widget> _notes() {
    final ns = widget.c.notes;
    return [
      _pad(Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
        child: Row(children: [
          const Icon(LucideIcons.penLine, size: 16, color: AppColors.ink3),
          const SizedBox(width: 10),
          Text('Add a note…', style: AppText.body.copyWith(color: AppColors.ink4)),
        ]),
      )),
      const SizedBox(height: Space.sm),
      for (final n in ns)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(DateFormat('d MMM y').format(n.date), style: AppText.caption),
                const Spacer(),
                n.internal ? const Pill('Internal', icon: LucideIcons.lock) : const Pill('Shared with client', tone: Tone.green),
              ]),
              const SizedBox(height: 8),
              Text(n.text, style: AppText.body.copyWith(color: AppColors.ink)),
            ]),
          ),
        ),
      if (ns.isEmpty) _pad(Text('No notes yet.', style: AppText.body)),
    ];
  }

  List<Widget> _fees() {
    final c = widget.c;
    final total = c.feeTotal;
    final got = c.feeReceived;
    return [
      _pad(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(inr(got), style: AppText.numeral(30)),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(bottom: 3), child: Text('of ${inr(total)} received', style: AppText.caption)),
          ]),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: total == 0 ? 0 : got / total, minHeight: 6, color: AppColors.green, backgroundColor: AppColors.surfaceSunk),
          ),
        ]),
      )),
      const SizedBox(height: Space.sm),
      _pad(AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (var i = 0; i < c.fees.length; i++) ...[
            if (i > 0) const Hairline(indent: Space.md),
            ListRow(
              title: c.fees[i].label,
              subtitle: DateFormat('d MMM y').format(c.fees[i].date),
              trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(inr(c.fees[i].amount), style: AppText.titleSm),
                const SizedBox(height: 3),
                c.fees[i].received ? const Pill('Received', tone: Tone.green) : const Pill('Due', tone: Tone.amber),
              ]),
            ),
          ],
        ]),
      )),
      const SizedBox(height: Space.md),
      _pad(const AppButton('Add fee entry', icon: LucideIcons.plus, tone: ButtonTone.secondary)),
    ];
  }

  List<Widget> _docs(BuildContext context) {
    final docs = widget.clientView ? widget.c.docs.where((d) => d.access == DocAccess.client).toList() : widget.c.docs;
    return [
      for (final d in docs)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          child: ClientDocRow(d: d),
        ),
      if (docs.isEmpty) _pad(Text('No documents shared yet.', style: AppText.body)),
      if (!widget.clientView) ...[
        const SizedBox(height: Space.xs),
        _pad(const AppButton('Upload document', icon: LucideIcons.upload, tone: ButtonTone.secondary)),
      ],
    ];
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap,
          child: Column(children: [
            Container(
              width: 50,
              height: 50,
              decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle, boxShadow: Shadows.soft),
              child: Icon(icon, size: 19, color: AppColors.navy),
            ),
            const SizedBox(height: 8),
            Text(label, style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w500)),
          ]),
        ),
      );
}

class ClientDocRow extends StatelessWidget {
  const ClientDocRow({super.key, required this.d});
  final CaseDoc d;
  @override
  Widget build(BuildContext context) {
    final (icon, tint) = switch (d.kind) {
      'img' => (LucideIcons.image, AppColors.green),
      'docx' => (LucideIcons.fileType, AppColors.navy),
      'audio' => (LucideIcons.audioLines, AppColors.brass),
      _ => (LucideIcons.fileText, AppColors.oxblood),
    };
    final (label, tone, aIcon) = switch (d.access) {
      DocAccess.client => ('Client can view', Tone.green, LucideIcons.eye),
      DocAccess.evidence => ('Evidence', Tone.brass, LucideIcons.shieldCheck),
      DocAccess.private => ('Private', Tone.neutral, LucideIcons.lock),
    };
    return AppCard(
      onTap: d.kind == 'pdf' ? () => push(context, PdfViewerScreen(doc: d)) : () {},
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(
          width: 40,
          height: 48,
          decoration: BoxDecoration(color: tint.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8), border: Border.all(color: tint.withValues(alpha: 0.18))),
          child: Icon(icon, size: 18, color: tint),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Text('${d.size}${d.kind == 'pdf' ? ' · ${d.pages} pages' : ''} · ${DateFormat('d MMM').format(d.date)}', style: AppText.caption),
            const SizedBox(height: 8),
            Pill(label, tone: tone, icon: aIcon),
          ]),
        ),
        const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
      ]),
    );
  }
}

class ClientCaseCard extends StatelessWidget {
  const ClientCaseCard({super.key, required this.c, this.clientView = false});
  final CaseRecord c;
  final bool clientView;

  @override
  Widget build(BuildContext context) {
    final next = c.nextHearing;
    return AppCard(
      onTap: () => push(context, ClientCaseScreen(c: c, clientView: clientView)),
      padding: EdgeInsets.zero,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Row(children: [
                  Pill(c.type.label, tone: c.type == CaseType.criminal ? Tone.red : Tone.navy),
                  const SizedBox(width: 6),
                  Flexible(child: Pill(c.stage)),
                ]),
              ),
              const SizedBox(width: 8),
              Text(c.caseNo, style: AppText.caption),
            ]),
            const SizedBox(height: 12),
            Text(c.title, style: AppText.h3.copyWith(fontSize: 19)),
            const SizedBox(height: 4),
            Text(c.court, style: AppText.bodySm),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
          decoration: const BoxDecoration(
            color: AdaptiveColor(0xFFFBFAF7, 0xFF1C1F27),
            border: Border(top: BorderSide(color: AppColors.line)),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(Radii.lg)),
          ),
          child: Row(children: [
            Icon(next == null ? LucideIcons.archive : LucideIcons.calendarClock, size: 15, color: AppColors.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                next == null ? 'Disposed' : 'Next: ${relativeDay(next)} · ${DateFormat('h:mm a').format(next)}',
                style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
              ),
            ),
            Text(c.cnr, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.ink3)),
          ]),
        ),
      ]),
    );
  }
}

