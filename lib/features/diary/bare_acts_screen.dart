import '../../core/ui.dart';
import '../../data/bare_acts.dart';
import '../courtdata/acts_screens.dart';

/// Bare Acts: search India Code, open an act's sections, or find where an
/// old IPC / CrPC / Evidence Act section went.
class BareActsScreen extends StatelessWidget {
  const BareActsScreen({super.key, this.initialQuery = ''});
  final String initialQuery;

  @override
  Widget build(BuildContext context) => Scaffold(appBar: const TopBar(), body: BareActsView(initialQuery: initialQuery));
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
    return [
      for (final a in bareActs)
        if (s.isEmpty || a.title.toLowerCase().contains(s) || a.short.toLowerCase().contains(s) || (a.replaces?.toLowerCase().contains(s) ?? false)) a,
    ];
  }

  void _open(BareAct a) => push(context, ActScreen(act: a));

  void _searchAll() {
    FocusScope.of(context).unfocus();
    if (requireVerified(context)) push(context, IndiaCodeScreen(initialQuery: query.trim()));
  }

  void _openFinder() => showAppSheet<void>(context, title: 'Section finder', subtitle: 'Old criminal codes → new Sanhitas', child: _SectionFinderSheet(onAct: _openSection, onAll: _findAny));

  void _openSection(BareAct a, String number) {
    if (requireVerified(context)) push(context, ActSectionScreen.of(a, number));
  }

  void _findAny() {
    if (requireVerified(context)) push(context, const IndiaCodeScreen(initialTab: 2));
  }

  Widget _link(Widget icon, String title, String sub, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            icon,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppText.titleSm, maxLines: 2, overflow: TextOverflow.ellipsis),
                Text(sub, style: AppText.caption),
              ]),
            ),
            const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final all = _filtered;
    final newLaws = all.where((a) => a.isNew).toList();
    final others = all.where((a) => !a.isNew).toList();
    final typed = query.trim();
    return ListView(
      padding: EdgeInsets.only(bottom: pageBottom(context)),
      children: [
        const PageHeading('Bare Acts', subtitle: 'Read any section from India Code'),
        const SizedBox(height: Space.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: SearchField(
            hint: 'Search acts and sections, e.g. cheating',
            controller: q,
            onChanged: (v) => setState(() => query = v),
            onSubmitted: (_) => typed.length < 2 ? null : _searchAll(),
          ),
        ),
        const SizedBox(height: Space.sm),
        _link(
          const IconTile(LucideIcons.search, bg: AppColors.navySoft, fg: AppColors.navy),
          typed.length < 2 ? 'Search all acts and sections' : 'Search “$typed” in all acts',
          'Every central and state act on India Code',
          _searchAll,
        ),
        if (typed.isEmpty) ...[
          const SizedBox(height: Space.sm),
          _link(
            const IconTile(LucideIcons.arrowLeftRight, bg: AppColors.brassSoft, fg: AppColors.brass),
            'Old → new section finder',
            'e.g. IPC 420 → BNS 318(4)',
            _openFinder,
          ),
        ],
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
                  onTap: () => _open(a),
                  child: Container(
                    width: 204,
                    padding: const EdgeInsets.all(Space.md),
                    decoration: BoxDecoration(color: AppColors.navy, borderRadius: Radii.rLg),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.short, style: AppText.numeral(28, color: const Color(0xFFF3E9D8))),
                      const Spacer(),
                      Text(a.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.titleSm.copyWith(color: Colors.white)),
                      const SizedBox(height: 4),
                      Text('Replaces ${a.replaces}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: Colors.white60)),
                    ]),
                  ),
                );
              },
            ),
          ),
        ],
        if (others.isNotEmpty) ...[
          const SectionHeader('Often used acts'),
          GroupedList(children: [
            for (final a in others)
              ListRow(
                leading: const IconTile(LucideIcons.bookOpen, bg: AppColors.navySoft, fg: AppColors.navy),
                title: a.title,
                subtitle: a.short,
                onTap: () => _open(a),
              ),
          ]),
        ],
      ],
    );
  }
}

class _SectionFinderSheet extends StatefulWidget {
  const _SectionFinderSheet({required this.onAct, required this.onAll});
  final void Function(BareAct act, String number) onAct;
  final VoidCallback onAll;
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
      for (final m in oldToNew)
        if (s.isEmpty || '${m.$1} ${m.$2} s.${m.$3} ${m.$4}'.toLowerCase().contains(s)) m,
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          child: SearchField(hint: 'e.g. 420, 438, 65B, bail', controller: q, onChanged: (v) => setState(() => query = v)),
        ),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
            itemCount: rows.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: Space.xs),
            itemBuilder: (_, i) {
              final more = i == rows.length;
              return AppCard(
                padding: const EdgeInsets.all(14),
                onTap: () {
                  Navigator.of(context).pop();
                  if (more) return widget.onAll();
                  final (_, short, number, _) = rows[i];
                  // India Code has whole sections: 318(4) is inside 318.
                  widget.onAct(bareActs.firstWhere((a) => a.short == short), number.split('(').first);
                },
                child: Row(children: [
                  Expanded(
                    child: more
                        ? Text('Another section: look it up in India Code', style: AppText.titleSm)
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(rows[i].$1, style: AppText.caption.copyWith(color: AppColors.ink3)),
                            const SizedBox(height: 2),
                            Text('${rows[i].$2} s.${rows[i].$3}', style: AppText.titleSm.copyWith(color: AppColors.navy)),
                            const SizedBox(height: 2),
                            Text(rows[i].$4, style: AppText.bodySm),
                          ]),
                  ),
                  const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }
}
