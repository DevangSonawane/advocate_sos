import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_data_service.dart';
import '../../state/session.dart';
import 'court_widgets.dart';
import 'link_case.dart';

/// "Find my cases": search the court records by advocate or party (17-5).
class FindCasesForm extends StatefulWidget {
  const FindCasesForm({super.key});
  @override
  State<FindCasesForm> createState() => _FindCasesFormState();
}

class _FindCasesFormState extends State<FindCasesForm> {
  late final advocate = TextEditingController(text: Session.instance.user?.fullName);
  final party = TextEditingController(), year = TextEditingController();
  CourtFilterOption? state, district, court;
  String? status;
  Map<String, String> errors = const {};

  @override
  void dispose() {
    for (final c in [advocate, party, year]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(String field, String title, void Function(CourtFilterOption?) set) async {
    final o = await showPageSheet<CourtFilterOption>(context, _FilterPicker(field: field, title: title, stateCode: field == 'stateCode' ? null : state?.value));
    if (o != null && mounted) setState(() => set(o.value.isEmpty ? null : o));
  }

  void _search() {
    final a = trimOrNull(advocate.text), p = trimOrNull(party.text), y = trimOrNull(year.text);
    final n = y == null ? null : int.tryParse(y);
    const bad = 'Use 2 or more letters or numbers.';
    final e = {
      if (a == null && p == null) 'advocate': 'Enter an advocate or a party name.',
      if (a != null && !courtNameValid(a)) 'advocate': bad,
      if (p != null && !courtNameValid(p)) 'party': bad,
      if (y != null && (n == null || n < 1947 || n > 2100)) 'year': 'Enter a year, e.g. 2024.',
    };
    setState(() => errors = e);
    if (e.isNotEmpty) return;
    FocusScope.of(context).unfocus();
    push(context, CourtSearchResultsScreen(search: CourtSearch(advocate: a, party: p, state: state, district: district, court: court, filingYear: n, status: status)));
  }

  static String? trimOrNull(String s) => s.trim().isEmpty ? null : s.trim();

  @override
  Widget build(BuildContext context) => courtPad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppField(label: 'Advocate name', controller: advocate, hint: 'As written in the court record', error: errors['advocate']),
        const SizedBox(height: Space.md),
        AppField(label: 'Party name', controller: party, hint: 'Petitioner or respondent', error: errors['party']),
        const SizedBox(height: Space.md),
        SelectField(
          label: 'State',
          value: state?.label ?? 'Any state',
          leading: LucideIcons.mapPin,
          onTap: () => _pick('stateCode', 'State', (o) {
            state = o;
            district = court = null;
          }),
        ),
        const SizedBox(height: Space.md),
        SelectField(
          label: 'District',
          value: district?.label ?? 'Any district',
          leading: LucideIcons.mapPin,
          onTap: () => _pick('districtCode', 'District', (o) {
            district = o;
            court = null;
          }),
        ),
        const SizedBox(height: Space.md),
        SelectField(label: 'Court', value: court?.label ?? 'Any court', leading: LucideIcons.landmark, onTap: () => _pick('courtCode', 'Court', (o) => court = o)),
        const SizedBox(height: Space.md),
        AppField(label: 'Filing year', controller: year, hint: '2024', keyboard: TextInputType.number, error: errors['year']),
        const SizedBox(height: Space.md),
        Text('Status', style: AppText.label.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, l) in const [(null, 'Any'), ('PENDING', 'Pending'), ('DISPOSED', 'Disposed')]) ChoiceChipX(l, selected: status == v, onTap: () => setState(() => status = v)),
        ]),
        const SizedBox(height: Space.lg),
        AppButton('Find cases', icon: LucideIcons.search, onTap: _search),
        const SizedBox(height: Space.sm),
        const SourceLabel(courtSourceLabel),
      ]));
}

/// State, district or court: type 2+ letters (free). Pops an option with an
/// empty value for "Any".
class _FilterPicker extends StatefulWidget {
  const _FilterPicker({required this.field, required this.title, this.stateCode});
  final String field;
  final String title;
  final String? stateCode;
  @override
  State<_FilterPicker> createState() => _FilterPickerState();
}

class _FilterPickerState extends State<_FilterPicker> {
  final q = TextEditingController();
  Timer? _debounce;
  List<CourtFilterOption>? items;
  Object? error;
  bool loading = false;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    final short = q.text.trim().length < 2;
    setState(() {
      error = null;
      loading = !short;
      if (short) items = null;
    });
    if (short) return;
    try {
      final r = await CourtDataService.instance.searchFilters(q.text, field: widget.field, stateCode: widget.stateCode);
      if (mounted && seq == _seq) setState(() => items = r);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => error = e);
    } finally {
      if (mounted && seq == _seq) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(title: widget.title),
        body: ListView(padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)), children: [
          SearchField(
            hint: 'Type at least 2 letters',
            controller: q,
            autofocus: true,
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), _load);
            },
          ),
          const SizedBox(height: Space.sm),
          ListRow(padding: const EdgeInsets.symmetric(vertical: 12), title: 'Any ${widget.title.toLowerCase()}', chevron: false, onTap: () => Navigator.of(context).pop(const CourtFilterOption(value: '', label: ''))),
          if (error != null) ErrorBlock(error: error!, onRetry: _load) else if (loading) const LoadingBlock(),
          if (!loading && error == null && items != null && items!.isEmpty) const EmptyBlock('Nothing found', icon: LucideIcons.search),
          for (final o in items ?? const <CourtFilterOption>[]) ...[
            const Divider(height: 1),
            ListRow(padding: const EdgeInsets.symmetric(vertical: 12), title: o.label, chevron: false, onTap: () => Navigator.of(context).pop(o)),
          ],
        ]),
      );
}

/// Results, 20 at a time. More pages load on a tap only: each new page can
/// count towards the monthly searches.
class CourtSearchResultsScreen extends StatefulWidget {
  const CourtSearchResultsScreen({super.key, required this.search});
  final CourtSearch search;
  @override
  State<CourtSearchResultsScreen> createState() => _CourtSearchResultsScreenState();
}

class _CourtSearchResultsScreenState extends State<CourtSearchResultsScreen> {
  final items = <CourtSearchHit>[];
  String? cursor;
  int? total;
  bool loading = false;
  Object? error;
  String? adding;

  @override
  void initState() {
    super.initState();
    if (courtDataAllowed) _load();
  }

  Future<void> _load() async {
    if (loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final p = await CourtDataService.instance.search(widget.search, cursor: cursor);
      if (!mounted) return;
      setState(() {
        items.addAll(p.items);
        cursor = p.nextCursor;
        total ??= p.totalHits;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e);
      if (e is ApiException && e.code == 'PLAN_LIMIT_REACHED') showApiError(context, e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _add(CourtSearchHit h) async {
    setState(() => adding = h.cnr);
    try {
      final id = await lookupAndLink(context, h.cnr);
      if (id == null || !mounted) return;
      setState(() {
        final i = items.indexWhere((x) => x.cnr == h.cnr);
        if (i >= 0) items[i] = h.added(id);
      });
      await openLinkedCase(context, id);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => adding = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Cases found'),
        body: ListView(padding: EdgeInsets.only(top: Space.sm, bottom: pageBottom(context)), children: [
          CourtDataGate(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (items.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: SourceLabel(courtSourceLabel, detail: total == null ? null : '$total found')),
              for (final h in items) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: _HitCard(h: h, busy: adding == h.cnr, onAdd: adding == null ? () => _add(h) : null)),
              if (error != null) ErrorBlock(error: error!, onRetry: _load),
              if (loading) const LoadingBlock(),
              if (!loading && error == null && items.isEmpty) const EmptyBlock('No cases found', icon: LucideIcons.search, detail: 'Try another spelling, or fewer filters.'),
              if (!loading && error == null && cursor != null) courtPad(AppButton('Show more', tone: ButtonTone.secondary, onTap: _load)),
            ]),
          ),
        ]),
      );
}

class _HitCard extends StatelessWidget {
  const _HitCard({required this.h, required this.busy, this.onAdd});
  final CourtSearchHit h;
  final bool busy;
  final VoidCallback? onAdd;
  @override
  Widget build(BuildContext context) {
    final mine = h.existingCaseId;
    final advocates = [...h.petitionerAdvocates, ...h.respondentAdvocates];
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (h.status != null) Pill(courtWords(h.status!), tone: h.status == 'DISPOSED' ? Tone.neutral : Tone.amber, dot: true),
          if (h.caseType != null) Pill(h.caseType!),
        ]),
        const SizedBox(height: 10),
        Text(h.title, style: AppText.titleSm),
        const SizedBox(height: 4),
        Text([?h.registrationNumber, ?h.courtName].join(' · '), style: AppText.bodySm),
        Text(h.cnr, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.ink3)),
        if (h.nextHearingDate != null) Text('Next date ${courtDate(h.nextHearingDate!)}', style: AppText.caption) else if (h.decisionDate != null) Text('Decided ${courtDate(h.decisionDate!)}', style: AppText.caption),
        if (h.judges.isNotEmpty) Text('Before ${h.judges.join(', ')}', style: AppText.caption),
        if (advocates.isNotEmpty) Text('Advocates: ${advocates.join(', ')}', maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
        const SizedBox(height: Space.sm),
        if (mine != null)
          Row(children: [
            const Expanded(child: Text('Already in your cases')),
            AppButton('Open', compact: true, expand: false, tone: ButtonTone.secondary, onTap: () => openLinkedCase(context, mine)),
          ])
        else
          AppButton(busy ? 'Looking up…' : 'Add', compact: true, icon: LucideIcons.plus, onTap: onAdd),
      ]),
    );
  }
}
