import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/court_data_service.dart';
import '../courts/live_links.dart';
import 'court_widgets.dart';

/// Judges on a linked case, and of its courtroom (17-6).
class CaseJudgesScreen extends StatelessWidget {
  const CaseJudgesScreen({super.key, required this.caseId});
  final String caseId;
  @override
  Widget build(BuildContext context) => CourtPage<CaseJudges>(
        title: 'Judges',
        load: () => CourtDataService.instance.caseJudges(caseId),
        builder: (context, j) => [
          const SectionHeader('On this case', padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm)),
          GroupedList(children: [
            if (j.caseJudges.isEmpty) const ListRow(title: judgeNotListed, chevron: false),
            for (final n in j.caseJudges) ListRow(leading: const IconTile(LucideIcons.gavel), title: n, chevron: false),
          ]),
          if (j.courtroom != null) ...[const SectionHeader('Courtroom now'), GroupedList(children: [_RoomRow(j.courtroom!)])],
          if (j.hearingJudges.isNotEmpty) ...[
            const SectionHeader('Who heard it'),
            GroupedList(children: [for (final (date, judge) in j.hearingJudges) ListRow(title: judge, subtitle: date == null ? null : courtDate(date), chevron: false)]),
          ],
          const SizedBox(height: Space.md),
          courtPad(SourceLabel(courtSourceLabel, detail: j.lastSyncedAt == null ? null : 'Updated ${Fmt.ago(j.lastSyncedAt!)}')),
        ],
      );
}

class _RoomRow extends StatelessWidget {
  const _RoomRow(this.r);
  final Courtroom r;
  @override
  Widget build(BuildContext context) => ListRow(
        leading: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(11)),
          child: FittedBox(child: Text(r.courtNo ?? '–', style: AppText.titleSm)),
        ),
        title: r.judgeLabel,
        subtitle: [r.courtName ?? (r.courtNo == null ? 'Courtroom' : 'Court no. ${r.courtNo}'), ?r.division].join(' · '),
        chevron: false,
      );
}

/// Courtrooms and judges of a court, with a search by name.
class CourtJudgesScreen extends StatefulWidget {
  const CourtJudgesScreen({super.key, required this.courtId, required this.courtName});
  final String courtId;
  final String courtName;
  @override
  State<CourtJudgesScreen> createState() => _CourtJudgesScreenState();
}

class _CourtJudgesScreenState extends State<CourtJudgesScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  CourtJudges? data;
  Object? error;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    if (courtDataAllowed) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    if (error != null) setState(() => error = null);
    try {
      final d = await CourtDataService.instance.courtJudges(widget.courtId, judge: q.text);
      if (mounted && seq == _seq) setState(() => data = d);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    final benches = [for (final b in d?.benches ?? const <CourtBench>[]) if (b.courtrooms.isNotEmpty) b];
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
        const PageHeading('Judges'),
        const SizedBox(height: Space.xs),
        courtPad(Row(children: [
          Expanded(child: Text(widget.courtName, style: AppText.body)),
          if (d != null && d.court.isLive) LiveButton(d.court),
        ])),
        const SizedBox(height: Space.md),
        CourtDataGate(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            courtPad(SearchField(
              hint: 'Judge\'s name',
              controller: q,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), _load);
              },
            )),
            if (error != null) ErrorBlock(error: error!, onRetry: _load) else if (d == null) const LoadingBlock(),
            if (d != null && error == null && benches.isEmpty) ...[
              const SizedBox(height: Space.md),
              EmptyBlock(q.text.trim().length >= 2 ? 'No judge with this name' : 'No judges listed for this court', icon: LucideIcons.gavel),
            ],
            for (final b in benches) ...[
              SectionHeader(b.name ?? 'Courtrooms'),
              GroupedList(inset: 68, children: [for (final r in b.courtrooms) _RoomRow(r)]),
            ],
            const SizedBox(height: Space.md),
            courtPad(SourceLabel(courtSourceLabel, detail: d?.lastSyncedAt == null ? null : 'Updated ${Fmt.ago(d!.lastSyncedAt!)}')),
          ]),
        ),
      ]),
    );
  }
}

/// On a court's page: its judges (17-6). Hidden when there are none, and for
/// clients.
class CourtExtras extends StatefulWidget {
  const CourtExtras({super.key, required this.courtId, required this.courtName, this.hasJudgeData});
  final String courtId;
  final String courtName;

  /// From the courts list; null (opened from elsewhere) = ask.
  final bool? hasJudgeData;
  @override
  State<CourtExtras> createState() => _CourtExtrasState();
}

class _CourtExtrasState extends State<CourtExtras> {
  late bool judges = widget.hasJudgeData ?? false;

  @override
  void initState() {
    super.initState();
    if (!courtDataAllowed) return;
    if (widget.hasJudgeData == null) {
      // An extra: a failure only leaves it out.
      CourtDataService.instance.courtJudges(widget.courtId).then((x) {
        if (mounted) setState(() => judges = x.hasJudgeData);
      }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CourtDataService.instance,
        builder: (context, _) {
          if (!courtDataAllowed || CourtDataService.instance.isOff(CourtFeature.data)) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (judges) ...[
              const SectionHeader('Courtrooms'),
              GroupedList(children: [
                ListRow(
                  leading: const IconTile(LucideIcons.gavel),
                  title: 'Judges',
                  subtitle: courtSourceLabel,
                  onTap: () => push(context, CourtJudgesScreen(courtId: widget.courtId, courtName: widget.courtName)),
                ),
              ]),
            ],
          ]);
        },
      );
}
