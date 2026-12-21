import '../../core/ui.dart';
import 'case_form_screen.dart';

class _LookupCase {
  const _LookupCase({
    required this.title,
    required this.type,
    required this.caseTypeLabel,
    required this.caseNo,
    required this.cnr,
    required this.firNo,
    required this.court,
    required this.stage,
    required this.nextDate,
    required this.lastOrder,
    required this.act,
    required this.opponent,
    required this.status,
  });

  final String title;
  final String type;
  final String caseTypeLabel;
  final String caseNo;
  final String cnr;
  final String firNo;
  final String court;
  final String stage;
  final String nextDate;
  final String lastOrder;
  final String act;
  final String opponent;
  final String status;
}

/// Search & add cases by CNR, FIR No., or Party name.
class CnrLookupScreen extends StatefulWidget {
  const CnrLookupScreen({super.key});
  @override
  State<CnrLookupScreen> createState() => _CnrLookupScreenState();
}

class _CnrLookupScreenState extends State<CnrLookupScreen> {
  static const _modes = ['CNR', 'FIR No.', 'Party name'];
  int mode = 0; // 0 CNR, 1 FIR No., 2 Party name
  final query = TextEditingController(text: 'MHPU010011872025');
  bool searched = true;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void _switchMode(int i) {
    setState(() {
      mode = i;
      query.text = switch (i) {
        0 => 'MHPU010011872025',
        1 => 'FIR 142/2025',
        _ => 'Patwardhan',
      };
      searched = true;
    });
  }

  List<_LookupCase> get _results {
    final s = query.text.trim().toLowerCase();
    if (s.isEmpty) return const [];
    final hits = [
      for (final c in _sampleRegistry)
        if (switch (mode) {
          0 => c.cnr.toLowerCase().contains(s.replaceAll(RegExp(r'[\s\-]'), '')),
          1 => c.firNo.toLowerCase().contains(s) || c.caseNo.toLowerCase().contains(s),
          _ => c.title.toLowerCase().contains(s) || c.opponent.toLowerCase().contains(s),
        })
          c,
    ];
    if (hits.isNotEmpty) return hits;

    // Provide a realistic lookup entry when searching any custom CNR/FIR/party name.
    final raw = query.text.trim();
    return [
      _LookupCase(
        title: mode == 2 ? '$raw v. State of Maharashtra' : 'State / Petitioner v. $raw',
        type: mode == 1 ? 'criminal' : 'civil',
        caseTypeLabel: mode == 1 ? 'Criminal Misc. Application' : 'Regular Civil Suit',
        caseNo: mode == 1 ? raw.toUpperCase() : 'RCS 408/2025',
        cnr: mode == 0 && raw.replaceAll(RegExp(r'[\s\-]'), '').length == 16 ? raw.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase() : 'MHPU010040822025',
        firNo: mode == 1 ? raw.toUpperCase() : 'FIR 219/2025 · Shivajinagar PS',
        court: 'District & Sessions Court, Pune',
        stage: 'Notice / Arguments',
        nextDate: 'Upcoming · Arguments',
        lastOrder: 'Notice issued to opposite party',
        act: mode == 1 ? 'BNSS s.482 / BNS s.318(4)' : 'Specific Relief Act, 1963',
        opponent: mode == 2 ? 'State / Respondent' : raw,
        status: 'Pending',
      ),
    ];
  }

  void _addToCases(_LookupCase c) {
    push(
      context,
      CaseFormScreen(
        initialTitle: c.title,
        initialCaseNo: c.caseNo,
        initialCnr: c.cnr,
        initialType: c.type,
        initialAct: c.act,
        initialStage: c.stage,
        initialOpponent: c.opponent,
      ),
      fullscreen: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final (label, hint, helper, mono) = switch (mode) {
      0 => ('CNR number', 'MHPU010011872025', 'Format: state · district · establishment · number · year', true),
      1 => ('FIR number', 'FIR 142/2025 or Police Station', 'Search by FIR no., year or police station name', false),
      _ => ('Party name', 'e.g. Bhosale, Patwardhan, Joshi', 'Search petitioner, respondent or appellant name', false),
    };
    final matches = searched ? _results : const <_LookupCase>[];

    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          const PageHeading('Search & add cases', subtitle: 'Look up by CNR, FIR No. or Party name and save directly to your diary.'),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Segmented(items: _modes, index: mode, onChanged: _switchMode),
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppField(
              label: label,
              controller: query,
              hint: hint,
              mono: mono,
              suffix: const Icon(LucideIcons.scanLine, size: 18, color: AppColors.ink3),
              helper: helper,
            ),
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Row(children: [
              Expanded(child: AppButton('Look up', icon: LucideIcons.search, onTap: () => setState(() => searched = true))),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppButton(
                  'Add manually',
                  icon: LucideIcons.plus,
                  tone: ButtonTone.secondary,
                  onTap: () => push(context, const CaseFormScreen(), fullscreen: true),
                ),
              ),
            ]),
          ),
          if (searched) ...[
            SectionHeader(matches.isEmpty ? 'Result' : 'Results (${matches.length})'),
            if (matches.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: Space.gutter),
                child: EmptyBlock('Enter a CNR, FIR No. or party name', icon: LucideIcons.search),
              )
            else
              for (final c in matches) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: AppCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Pill(c.status, tone: Tone.amber, dot: true),
                        const Spacer(),
                        Text('Fetched 2 min ago', style: AppText.caption),
                      ]),
                      const SizedBox(height: 12),
                      Text(c.title, style: AppText.h3),
                      const SizedBox(height: Space.sm),
                      KeyValue('Case type', c.caseTypeLabel),
                      KeyValue('Case / Filing no.', c.caseNo),
                      KeyValue('CNR', c.cnr, mono: true),
                      if (c.firNo.isNotEmpty) KeyValue('FIR No.', c.firNo),
                      KeyValue('Court', c.court),
                      KeyValue('Stage', c.stage),
                      KeyValue('Next date', c.nextDate),
                      KeyValue('Last order', c.lastOrder),
                    ]),
                  ),
                ),
                const SizedBox(height: Space.sm),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                  child: Row(children: [
                    Expanded(child: AppButton('Add to cases', icon: LucideIcons.bookmarkPlus, onTap: () => _addToCases(c))),
                    const SizedBox(width: Space.sm),
                    Expanded(child: AppButton('eCourts', icon: LucideIcons.externalLink, tone: ButtonTone.secondary, onTap: () => showToast(context, 'Opening official eCourts page'))),
                  ]),
                ),
              ],
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Space.gutter),
              child: NoteBox('Sourced from eCourts / CCTNS records. Confirm on the official portal.'),
            ),
          ],
          const SectionHeader('Saved CNRs'),
          const GroupedList(children: [
            ListRow(title: 'MHPU020004122024', subtitle: 'Patwardhan v. Patwardhan', trailing: Pill('Updated', tone: Tone.green)),
            ListRow(title: 'MHPU030022912025', subtitle: 'Joshi Traders v. Sahil Enterprises', trailing: Pill('No change')),
          ]),
        ],
      ),
    );
  }
}

const _sampleRegistry = <_LookupCase>[
  _LookupCase(
    title: 'State of Maharashtra v. Kunal Bhosale',
    type: 'criminal',
    caseTypeLabel: 'Bail Application',
    caseNo: 'BA 1187/2025',
    cnr: 'MHPU010011872025',
    firNo: 'FIR 142/2025 · Shivajinagar PS',
    court: 'Addl. Sessions Judge, Pune',
    stage: 'Arguments',
    nextDate: 'Today · Arguments',
    lastOrder: 'Notice issued to APP',
    act: 'BNSS s.483 / BNS s.318(4)',
    opponent: 'State of Maharashtra',
    status: 'Pending',
  ),
  _LookupCase(
    title: 'Patwardhan v. Patwardhan',
    type: 'family',
    caseTypeLabel: 'Matrimonial Petition',
    caseNo: 'PA 412/2024',
    cnr: 'MHPU020004122024',
    firNo: '',
    court: 'Family Court, Pune',
    stage: 'Mediation',
    nextDate: 'Next week · Counselling',
    lastOrder: 'Parties referred to mediation',
    act: 'Hindu Marriage Act, 1955',
    opponent: 'S. Patwardhan',
    status: 'Pending',
  ),
  _LookupCase(
    title: 'Joshi Traders v. Sahil Enterprises',
    type: 'criminal',
    caseTypeLabel: 'Summary Criminal Case',
    caseNo: 'SCC 2291/2025',
    cnr: 'MHPU030022912025',
    firNo: 'FIR 88/2025 · Deccan PS',
    court: 'JMFC, Pune',
    stage: 'Evidence',
    nextDate: '12 Jan 2027 · Cross-examination',
    lastOrder: 'Plea recorded; posted for complainant evidence',
    act: 'Negotiable Instruments Act s.138',
    opponent: 'Sahil Enterprises',
    status: 'Pending',
  ),
];
