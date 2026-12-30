import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_data_service.dart';
import '../../data/bare_acts.dart';
import 'court_widgets.dart';

/// Acts and sections a linked case is under, with the section text (17-7).
class CaseProvisionsScreen extends StatelessWidget {
  const CaseProvisionsScreen({super.key, required this.caseId});
  final String caseId;
  @override
  Widget build(BuildContext context) => CourtPage<CaseProvisions>(
        title: 'Sections',
        load: () => CourtDataService.instance.provisions(caseId),
        builder: (context, p) {
          String cite(CourtProvisionRef r) => [?r.act, if (r.number != null) '${actUnitLabel(r.unit)} ${r.number}'].join(' · ');
          return [
            if (p.citations.isNotEmpty) ...[
              const SectionHeader('Cited in the court record', padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm)),
              GroupedList(children: [for (final c in p.citations) ListRow(title: cite(c), chevron: false)]),
              const SizedBox(height: Space.xs),
              courtPad(const SourceLabel(courtSourceLabel)),
              const SizedBox(height: Space.lg),
            ],
            if (p.citations.isEmpty && p.provisions.isEmpty) const EmptyBlock('No sections in the court record', icon: LucideIcons.bookOpen),
            for (final (ref, section) in p.provisions) ...[
              if (section == null) courtPad(AppCard(child: Text('${cite(ref)}\nNot found in India Code', style: AppText.bodySm))) else SectionView(section: section, compact: true),
              const SizedBox(height: Space.sm),
            ],
          ];
        },
      );
}

/// A section's text, offence details and its old ↔ new equivalents.
class SectionView extends StatelessWidget {
  const SectionView({super.key, required this.section, this.compact = false});
  final ActSection section;

  /// Long text starts folded.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = section;
    final o = s.offence;
    return courtPad(AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(s.act?.title ?? 'Act', style: AppText.caption),
        const SizedBox(height: 4),
        Text([s.name, ?s.heading].join(' · '), style: AppText.h3),
        if (s.act?.inForce == false) ...[const SizedBox(height: 8), const Pill('No longer in force', tone: Tone.amber)],
        if (s.equivalents.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          for (final e in s.equivalents)
            Pressable(
              onTap: e.key == null || e.number == null ? null : () => _open(context, e),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  const Icon(LucideIcons.arrowLeftRight, size: 14, color: AppColors.navy),
                  const SizedBox(width: 8),
                  Expanded(child: Text(equivalentText(e), style: AppText.label.copyWith(color: AppColors.navy))),
                ]),
              ),
            ),
        ],
        const SizedBox(height: Space.sm),
        if (s.text == null) Text('The text is not available.', style: AppText.bodySm) else _Folding(s.text!, folded: compact),
        if (o != null) ...[
          const Divider(height: Space.xl),
          ..._offence(o),
          for (final p in o.parts) ...[const SizedBox(height: Space.sm), if (p.offence != null) Text(p.offence!, style: AppText.titleSm), ..._offence(p)],
          if (s.offenceSource != null) Text(s.offenceSource!, style: AppText.caption),
        ],
        const SizedBox(height: Space.sm),
        SourceLabel(actsSourceLabel, detail: s.act?.year?.toString(), icon: LucideIcons.bookOpen),
        if ((s.url ?? s.act?.url) case final url?) ...[const SizedBox(height: Space.xs), TextLink('India Code', icon: LucideIcons.externalLink, onTap: () => openExternal(context, url))],
      ]),
    ));
  }

  static void _open(BuildContext context, ActEquivalent e) => push(context, ActSectionScreen(actKey: e.key!, number: e.number!, unit: e.unit));

  static List<Widget> _offence(ActOffence o) => [
        if (o.cognizable != null) KeyValue('Cognizable', o.cognizable! ? 'Yes' : 'No'),
        if (o.bailable != null) KeyValue('Bailable', o.bailable! ? 'Yes' : 'No'),
        if (o.punishment != null) KeyValue('Punishment', o.punishment!),
        if (o.triableBy != null) KeyValue('Triable by', o.triableBy!),
      ];
}

/// "Now: Bharatiya Nyaya Sanhita, 2023 · Section 318".
String equivalentText(ActEquivalent e) => '${e.directionLabel}: ${[?e.title, if (e.number != null) '${actUnitLabel(e.unit)} ${e.number}'].join(' · ')}';

class _Folding extends StatefulWidget {
  const _Folding(this.text, {required this.folded});
  final String text;
  final bool folded;
  @override
  State<_Folding> createState() => _FoldingState();
}

class _FoldingState extends State<_Folding> {
  late bool folded = widget.folded && widget.text.length > 400;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.text, maxLines: folded ? 6 : null, overflow: folded ? TextOverflow.ellipsis : null, style: AppText.body.copyWith(color: AppColors.ink)),
        if (folded) ...[const SizedBox(height: 6), TextLink('Read all', onTap: () => setState(() => folded = false))],
      ]);
}

class ActSectionScreen extends StatelessWidget {
  const ActSectionScreen({super.key, required String this.actKey, required this.number, this.unit}) : act = null;

  /// A section of an act we know only by name: India Code is asked for its key.
  const ActSectionScreen.of(BareAct this.act, this.number, {super.key, this.unit}) : actKey = null;

  final String? actKey;
  final BareAct? act;
  final String number;
  final String? unit;
  @override
  Widget build(BuildContext context) => CourtPage<ActSection>(
        title: '${act == null ? '' : '${act!.short} · '}${actUnitLabel(unit)} $number',
        load: () async {
          final key = actKey ?? (await indiaCodeAct(act!)).key!;
          try {
            return await CourtDataService.instance.section(key, number, unit: unit);
          } on ApiException catch (e) {
            if (e.code == 'NOT_FOUND') throw ApiException('NOT_IN_INDIA_CODE', 'This section isn\'t in India Code. Check the act and the number.', status: 404);
            rethrow;
          }
        },
        builder: (_, s) => [SectionView(section: s)],
      );
}

final _known = <String, ActRef>{};

/// [a] in India Code. Remembered while the app is open: lookups are counted.
Future<ActRef> indiaCodeAct(BareAct a) async {
  if (_known[a.short] case final r?) return r;
  final (match, others) = await CourtDataService.instance.resolveAct(a.name, year: a.year);
  // Never a guess: the clear match or the same name, of the same year.
  bool fits(ActRef r) => r.key != null && (r.year == null || r.year == a.year);
  final r = match != null && fits(match) ? match : others.where((r) => fits(r) && (r.title ?? '').toLowerCase().contains(a.name.toLowerCase())).firstOrNull;
  if (r == null) throw ApiException('NOT_IN_INDIA_CODE', 'This act couldn\'t be found in India Code. Try the search.', status: 404);
  return _known[a.short] = r;
}

/// One act: open any section by its number, or one that is often used.
class ActScreen extends StatefulWidget {
  const ActScreen({super.key, required this.act});
  final BareAct act;
  @override
  State<ActScreen> createState() => _ActScreenState();
}

class _ActScreenState extends State<ActScreen> {
  final number = TextEditingController();
  String unit = 's';
  String? error;
  bool busy = false;

  @override
  void dispose() {
    number.dispose();
    super.dispose();
  }

  void _open() {
    final n = number.text.trim();
    final ok = _number.hasMatch(n);
    setState(() => error = ok ? null : 'Enter the number, e.g. 5 or 13B.');
    if (!ok) return;
    FocusScope.of(context).unfocus();
    push(context, ActSectionScreen.of(widget.act, n, unit: unit));
  }

  Future<void> _whole() async {
    setState(() => busy = true);
    try {
      final r = await indiaCodeAct(widget.act);
      if (!mounted) return;
      r.url == null ? showToast(context, 'India Code has no link for this act.', icon: LucideIcons.circleAlert) : await openExternal(context, r.url!);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.act;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
        PageHeading(a.title),
        const SizedBox(height: 4),
        courtPad(Text(a.replaces == null ? a.short : '${a.short} · replaces ${a.replaces}', style: AppText.caption)),
        const SizedBox(height: Space.md),
        CourtDataGate(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            courtPad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [for (final u in ['s', if (a.short == 'CPC') ...['o', 'r'], 'sch']) ChoiceChipX(actUnitLabel(u), selected: unit == u, onTap: () => setState(() => unit = u))]),
              const SizedBox(height: Space.md),
              AppField(label: '${actUnitLabel(unit)} number', controller: number, hint: a.often.first.$1, error: error, textInputAction: TextInputAction.go, onSubmitted: (_) => _open()),
              const SizedBox(height: Space.md),
              AppButton('Open', icon: LucideIcons.bookOpen, onTap: _open),
              const SizedBox(height: Space.sm),
              const SourceLabel(actsSourceLabel, icon: LucideIcons.bookOpen),
              const SizedBox(height: Space.xs),
              TextLink(busy ? 'Opening…' : 'Whole act on India Code', icon: LucideIcons.externalLink, onTap: busy ? () {} : _whole),
            ])),
            const SectionHeader('Often opened'),
            GroupedList(children: [
              for (final (n, about) in a.often) ListRow(title: 'Section $n', subtitle: about, onTap: () => push(context, ActSectionScreen.of(a, n))),
            ]),
          ]),
        ),
      ]),
    );
  }
}

final _number = RegExp(r'^[A-Za-z0-9._-]{1,40}$');

/// India Code: search the bare acts, open a section by its number, or find
/// its old ↔ new equivalent. Asks only on a tap (or for the words already
/// typed on the screen before): lookups are counted.
class IndiaCodeScreen extends StatefulWidget {
  const IndiaCodeScreen({super.key, this.initialTab = 0, this.initialQuery = ''});

  /// 0 search, 1 open a section, 2 old ↔ new law
  final int initialTab;
  final String initialQuery;
  @override
  State<IndiaCodeScreen> createState() => _IndiaCodeScreenState();
}

class _IndiaCodeScreenState extends State<IndiaCodeScreen> {
  late int tab = widget.initialTab;
  late final q = TextEditingController(text: widget.initialQuery);
  final act = TextEditingController(), number = TextEditingController(), state = TextEditingController();
  String unit = 's';
  bool busy = false;
  Map<String, String> errors = const {};
  Object? error;
  (List<ActHit>, int?)? hits;
  List<ActRef> choices = const [];

  /// The act that was asked about and its equivalents.
  (String, List<ActEquivalent>)? equivalents;

  /// The state field is asked for: most searches are for central acts.
  bool byState = false;

  @override
  void initState() {
    super.initState();
    if (tab == 0 && q.text.trim().length > 1 && courtDataAllowed) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _search() : null);
  }

  @override
  void dispose() {
    for (final c in [q, act, number, state]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _state => state.text.trim().isEmpty ? null : state.text.trim();
  Map<String, String> get _stateError => {if (_state != null && !RegExp(r'^[A-Za-z]{2}$').hasMatch(_state!)) 'state': 'Use the 2-letter code, e.g. MH.'};

  Future<void> _run(Map<String, String> bad, Future<void> Function() ask) async {
    setState(() {
      errors = bad;
      if (bad.isEmpty) {
        error = null;
        hits = null;
        choices = const [];
        equivalents = null;
        busy = true;
      }
    });
    if (bad.isNotEmpty) return;
    FocusScope.of(context).unfocus();
    try {
      await ask();
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e);
      if (e is ApiException && e.code == 'PLAN_LIMIT_REACHED') showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _search() => _run({if (q.text.trim().length < 2) 'q': 'Type at least 2 letters.', ..._stateError}, () async {
        final r = await CourtDataService.instance.searchActs(q.text, state: _state);
        if (mounted) setState(() => hits = r);
      });

  void _resolve() => _run({
        if (act.text.trim().length < 2) 'act': 'Enter the act, e.g. IPC.',
        if (!_number.hasMatch(number.text.trim())) 'number': 'Enter the number, e.g. 420 or 498A.',
        ..._stateError,
      }, () async {
        final (match, others) = await CourtDataService.instance.resolveAct(act.text, state: _state);
        if (!mounted) return;
        if (match?.key != null) return _use(match!);
        final usable = [for (final a in others) if (a.key != null) a];
        if (usable.isEmpty) throw ApiException('NOT_IN_INDIA_CODE', 'No act with this name in India Code. Try its full name.', status: 404);
        setState(() => choices = usable);
      });

  /// Opens the section of [a], or asks for its equivalents.
  Future<void> _use(ActRef a) async {
    if (tab == 1) {
      push(context, ActSectionScreen(actKey: a.key!, number: number.text.trim(), unit: unit));
      return;
    }
    final r = await CourtDataService.instance.equivalents(a.key!, number.text, unit: unit);
    if (mounted) setState(() => equivalents = ('${a.title ?? act.text.trim()} · ${actUnitLabel(unit)} ${number.text.trim()}', r));
  }

  void _tab(int i) => setState(() {
        tab = i;
        errors = const {};
        error = null;
        hits = null;
        choices = const [];
        equivalents = null;
      });

  @override
  Widget build(BuildContext context) {
    final e = equivalents;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
        const PageHeading('India Code'),
        const SizedBox(height: Space.md),
        CourtDataGate(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            courtPad(Segmented(items: const ['Search', 'Section', 'Old ↔ new'], index: tab, onChanged: _tab)),
            const SizedBox(height: Space.md),
            courtPad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (tab == 0)
                AppField(label: 'Search all bare acts', controller: q, hint: 'e.g. cheating, dishonour of cheque', error: errors['q'], textInputAction: TextInputAction.search, onSubmitted: (_) => _search())
              else ...[
                AppField(label: 'Act', controller: act, hint: 'e.g. IPC, BNSS, Negotiable Instruments Act', error: errors['act']),
                const SizedBox(height: Space.md),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final u in actUnits.entries) ChoiceChipX(u.value, selected: unit == u.key, onTap: () => setState(() => unit = u.key))]),
                const SizedBox(height: Space.md),
                AppField(label: 'Number', controller: number, hint: '420', error: errors['number']),
              ],
              const SizedBox(height: Space.md),
              if (byState)
                AppField(label: 'State code', controller: state, hint: 'MH', error: errors['state'])
              else
                TextLink('State acts', icon: LucideIcons.mapPin, onTap: () => setState(() => byState = true)),
              const SizedBox(height: Space.md),
              AppButton(busy ? 'Looking…' : const ['Search', 'Open section', 'Find equivalent'][tab], icon: LucideIcons.search, onTap: busy ? null : (tab == 0 ? _search : _resolve)),
              const SizedBox(height: Space.sm),
              const SourceLabel(actsSourceLabel, icon: LucideIcons.bookOpen),
            ])),
            if (error != null) ErrorBlock(error: error!),
            if (busy) const LoadingBlock(),
            if (choices.isNotEmpty) ...[
              const SectionHeader('Which act?'),
              GroupedList(children: [
                for (final a in choices) ListRow(title: a.title ?? a.key!, subtitle: [?a.state, if (a.year != null) '${a.year}'].join(' · '), onTap: busy ? null : () => _run(const {}, () => _use(a))),
              ]),
            ],
            if (hits != null) ...[
              SectionHeader(hits!.$2 == null ? 'Results' : 'Results (${hits!.$2})'),
              if (hits!.$1.isEmpty) const EmptyBlock('Nothing found in India Code', icon: LucideIcons.search),
              if (hits!.$1.isNotEmpty)
                GroupedList(children: [
                  for (final h in hits!.$1)
                    ListRow(
                      title: h.heading ?? h.title ?? 'Section',
                      subtitle: [?h.title, if (h.number != null) '${actUnitLabel(h.unit)} ${h.number}'].join(' · '),
                      chevron: h.canOpen,
                      onTap: h.canOpen ? () => push(context, ActSectionScreen(actKey: h.key!, number: h.number!, unit: h.unit)) : null,
                    ),
                ]),
            ],
            if (e != null) ...[
              SectionHeader(e.$1),
              if (e.$2.isEmpty) const EmptyBlock('No old or new equivalent for this section', icon: LucideIcons.arrowLeftRight),
              if (e.$2.isNotEmpty)
                GroupedList(children: [
                  for (final x in e.$2)
                    ListRow(
                      title: equivalentText(x),
                      subtitle: x.relation == null ? null : courtWords(x.relation!),
                      chevron: x.key != null && x.number != null,
                      onTap: x.key == null || x.number == null ? null : () => SectionView._open(context, x),
                    ),
                ]),
            ],
          ]),
        ),
      ]),
    );
  }
}
