import '../../core/ui.dart';
import '../../data/api/court_data_service.dart' show actsSourceLabel;
import '../../data/mock.dart';
import '../../data/models.dart';
import '../courtdata/acts_screens.dart';

/// Bare Acts reference: New Criminal Laws, IPC/CrPC/IEA -> BNS/BNSS/BSA finder,
/// and searchable Act sections.
class BareActsScreen extends StatelessWidget {
  const BareActsScreen({super.key, this.initialQuery = ''});
  final String initialQuery;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: BareActsView(initialQuery: initialQuery),
    );
  }
}

class BareActsView extends StatefulWidget {
  const BareActsView({super.key, this.initialQuery = ''});
  final String initialQuery;
  @override
  State<BareActsView> createState() => _BareActsViewState();
}

class _BareActsViewState extends State<BareActsView> {
  late final q = TextEditingController(text: widget.initialQuery);
  late String query = widget.initialQuery;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  List<BareAct> get _filtered {
    final s = query.trim().toLowerCase();
    if (s.isEmpty) return Mock.bareActs;
    return [
      for (final a in Mock.bareActs)
        if (a.name.toLowerCase().contains(s) || a.short.toLowerCase().contains(s) || (a.replaces?.toLowerCase().contains(s) ?? false)) a,
    ];
  }

  void _openAct(BareAct a) {
    final sections = _actSections[a.short] ?? const [
      ('Section 1', 'Short title, extent and commencement'),
      ('Section 2', 'Definitions and interpretation'),
      ('Section 3', 'General application and savings'),
    ];
    showAppSheet<void>(
      context,
      title: '${a.name}, ${a.year}',
      subtitle: a.replaces == null ? '${a.short} · ${a.sections} sections' : '${a.short} · Replaces ${a.replaces} · ${a.sections} sections',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          itemCount: sections.length,
          separatorBuilder: (_, _) => const SizedBox(height: Space.xs),
          itemBuilder: (_, i) {
            final sec = sections[i];
            return AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(sec.$1, style: AppText.label.copyWith(color: AppColors.navy)),
                const SizedBox(height: 4),
                Text(sec.$2, style: AppText.bodySm.copyWith(color: AppColors.ink)),
              ]),
            );
          },
        ),
      ),
    );
  }

  void _openFinder() {
    showAppSheet<void>(
      context,
      title: 'Section finder',
      subtitle: 'Old criminal codes → New Sanhitas',
      child: const _SectionFinderSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _filtered;
    final newLaws = all.where((a) => a.isNew).toList();
    final others = all.where((a) => !a.isNew).toList();

    final content = [
      const PageHeading('Bare Acts', subtitle: 'Central statutes, new criminal codes & section lookup'),
      const SizedBox(height: Space.md),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: SearchField(
          hint: 'Search Acts, BNS, BNSS, CPC, NI Act…',
          controller: q,
          onChanged: (v) => setState(() => query = v),
        ),
      ),
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: VerifiedGate(
          child: AppCard(
            onTap: () => push(context, IndiaCodeScreen(initialQuery: query.trim())),
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const IconTile(LucideIcons.search, bg: AppColors.navySoft, fg: AppColors.navy),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Search all acts and sections', style: AppText.titleSm),
                  Text(actsSourceLabel, style: AppText.caption),
                ]),
              ),
              const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
            ]),
          ),
        ),
      ),
      if (newLaws.isNotEmpty) ...[
        const SectionHeader('New criminal laws · in force from 1 July 2024'),
        SizedBox(
          height: 160,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            itemCount: newLaws.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
            itemBuilder: (_, i) {
              final a = newLaws[i];
              return Pressable(
                onTap: () => _openAct(a),
                child: Container(
                  width: 204,
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(color: AppColors.navy, borderRadius: Radii.rLg),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.short, style: AppText.numeral(28, color: AppColors.brassSoft)),
                    const Spacer(),
                    Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.titleSm.copyWith(color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('Replaces ${a.replaces} · ${a.sections} s.', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: Colors.white60)),
                  ]),
                ),
              );
            },
          ),
        ),
      ],
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          onTap: _openFinder,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const IconTile(LucideIcons.arrowLeftRight, bg: AppColors.brassSoft, fg: AppColors.brass),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('IPC → BNS & CrPC → BNSS finder', style: AppText.titleSm),
                Text('e.g. IPC 420 → BNS 318(4), CrPC 438 → BNSS 482', style: AppText.caption),
              ]),
            ),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
          ]),
        ),
      ),
      if (others.isNotEmpty) ...[
        const SectionHeader('All Acts'),
        GroupedList(children: [
          for (final a in others)
            ListRow(
              leading: const IconTile(LucideIcons.bookOpen, bg: AppColors.navySoft, fg: AppColors.navy),
              title: '${a.name}, ${a.year}',
              subtitle: '${a.short} · ${a.sections} sections',
              onTap: () => _openAct(a),
            ),
        ]),
      ],
      if (all.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: Space.lg),
          child: EmptyBlock('No matching Acts', icon: LucideIcons.bookOpen, detail: 'Try BNS, BNSS, CPC, NI Act or Limitation.'),
        ),
    ];

    return ListView(
      padding: EdgeInsets.only(bottom: pageBottom(context)),
      children: content,
    );
  }
}

class _SectionFinderSheet extends StatefulWidget {
  const _SectionFinderSheet();
  @override
  State<_SectionFinderSheet> createState() => _SectionFinderSheetState();
}

class _SectionFinderSheetState extends State<_SectionFinderSheet> {
  final q = TextEditingController();
  String query = '';

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = query.trim().toLowerCase();
    final rows = [
      for (final m in _mappings)
        if (s.isEmpty || m.$1.toLowerCase().contains(s) || m.$2.toLowerCase().contains(s) || m.$3.toLowerCase().contains(s)) m,
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          child: SearchField(hint: 'Search e.g. 420, 438, 65B, bail, cheating', controller: q, onChanged: (v) => setState(() => query = v)),
        ),
        Flexible(
          child: rows.isEmpty
              ? const Padding(padding: EdgeInsets.all(Space.lg), child: EmptyBlock('No matching section', icon: LucideIcons.search))
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const SizedBox(height: Space.xs),
                  itemBuilder: (_, i) {
                    final m = rows[i];
                    return AppCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(m.$1, style: AppText.caption.copyWith(color: AppColors.ink3)),
                            const SizedBox(height: 2),
                            Text(m.$2, style: AppText.titleSm.copyWith(color: AppColors.navy)),
                            const SizedBox(height: 2),
                            Text(m.$3, style: AppText.bodySm),
                          ]),
                        ),
                      ]),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

const _mappings = [
  ('IPC s.302', 'BNS s.103', 'Punishment for murder'),
  ('IPC s.304A', 'BNS s.106', 'Causing death by negligence'),
  ('IPC s.307', 'BNS s.109', 'Attempt to murder'),
  ('IPC s.376', 'BNS s.64', 'Punishment for rape'),
  ('IPC s.420', 'BNS s.318(4)', 'Cheating and dishonestly inducing delivery of property'),
  ('IPC s.498A', 'BNS s.85', 'Cruelty by husband or his relatives'),
  ('IPC s.506', 'BNS s.351(2)', 'Criminal intimidation'),
  ('CrPC s.125', 'BNSS s.144', 'Order for maintenance of wives, children and parents'),
  ('CrPC s.154', 'BNSS s.173', 'Information in cognizable cases (FIR / Zero FIR / e-FIR)'),
  ('CrPC s.167(2)', 'BNSS s.187', 'Default bail / detention beyond 60 or 90 days'),
  ('CrPC s.205', 'BNSS s.228', 'Magistrate may dispense with personal attendance of accused'),
  ('CrPC s.438', 'BNSS s.482', 'Anticipatory bail direction for person apprehending arrest'),
  ('CrPC s.439', 'BNSS s.483', 'Special powers of High Court or Court of Session regarding bail'),
  ('CrPC s.482', 'BNSS s.528', 'Saving of inherent powers of High Court'),
  ('Evidence Act s.65B', 'BSA s.63', 'Admissibility of electronic records'),
];

const _actSections = <String, List<(String, String)>>{
  'BNS': [
    ('Section 64', 'Punishment for rape (formerly IPC 376)'),
    ('Section 85', 'Husband or relative of husband subjecting woman to cruelty (formerly IPC 498A)'),
    ('Section 103', 'Punishment for murder (formerly IPC 302)'),
    ('Section 106', 'Causing death by negligence (formerly IPC 304A)'),
    ('Section 111', 'Organised crime (new provision)'),
    ('Section 318', 'Cheating and dishonestly inducing delivery of property (formerly IPC 415–420)'),
  ],
  'BNSS': [
    ('Section 173', 'Information in cognizable cases — supports Zero FIR & e-FIR'),
    ('Section 187', 'Procedure when investigation cannot be completed in 24 hours (default bail)'),
    ('Section 228', 'Exemption from personal attendance of accused'),
    ('Section 480', 'When bail may be taken in case of non-bailable offence'),
    ('Section 482', 'Direction for grant of bail to person apprehending arrest (Anticipatory bail)'),
    ('Section 483', 'Special powers of High Court or Court of Session regarding bail'),
    ('Section 528', 'Saving of inherent powers of High Court'),
  ],
  'BSA': [
    ('Section 57', 'Primary evidence — includes electronic/digital records stored simultaneously'),
    ('Section 61', 'Electronic or digital record admissibility'),
    ('Section 63', 'Admissibility of electronic records (certificate requirement, formerly s.65B IEA)'),
  ],
  'CPC': [
    ('Section 9', 'Courts to try all civil suits unless barred'),
    ('Section 10 & 11', 'Stay of suit (res sub judice) and Res judicata'),
    ('Order VII Rule 11', 'Rejection of plaint'),
    ('Order XXXIX Rules 1 & 2', 'Temporary injunctions and interlocutory orders'),
  ],
  'NI Act': [
    ('Section 138', 'Dishonour of cheque for insufficiency of funds (cognizable complaint within 30 days of cause)'),
    ('Section 139', 'Presumption in favour of holder'),
    ('Section 143A', 'Power to direct interim compensation up to 20%'),
  ],
  'LA': [
    ('Section 5', 'Extension of prescribed period in certain cases (condonation of delay)'),
    ('Section 12', 'Exclusion of time in legal proceedings (time for obtaining certified copy)'),
    ('Section 14', 'Exclusion of time of proceeding bona fide in court without jurisdiction'),
    ('Article 116 / 137', 'Appeals (90/30 days) and applications where no period is provided (3 years)'),
  ],
};
