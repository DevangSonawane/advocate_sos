import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/court_data_service.dart';
import '../../state/session.dart';
import 'court_widgets.dart';
import 'link_case.dart';

/// Home: my linked cases in today's cause list (17-3). Left out while court
/// data can't be used or didn't load.
class TodayInCourtSection extends StatefulWidget {
  const TodayInCourtSection({super.key});
  @override
  State<TodayInCourtSection> createState() => _TodayInCourtSectionState();
}

class _TodayInCourtSectionState extends State<TodayInCourtSection> {
  List<CourtListing>? items;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Session.instance.removeListener(_load);
    super.dispose();
  }

  /// Once, as soon as I'm a verified advocate.
  Future<void> _load() async {
    if (_asked || !courtDataAllowed) return;
    _asked = true;
    try {
      final x = await CourtDataService.instance.today();
      if (mounted) setState(() => items = x);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final x = items;
    if (x == null || !courtDataAllowed) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader('Today in court', action: 'See week', onAction: () => push(context, const TodayInCourtScreen())),
      if (x.isEmpty)
        courtPad(Text('None of your linked cases are listed today', style: AppText.bodySm))
      else ...[
        GroupedList(inset: 68, children: [for (final l in x.take(3)) _ListingRow(l)]),
        const SizedBox(height: Space.xs),
        courtPad(SourceLabel(courtSourceLabel, detail: x.length > 3 ? '${x.length - 3} more' : null)),
      ],
    ]);
  }
}

/// The cause list for one day, today to 7 days ahead.
class TodayInCourtScreen extends StatefulWidget {
  const TodayInCourtScreen({super.key});
  @override
  State<TodayInCourtScreen> createState() => _TodayInCourtScreenState();
}

class _TodayInCourtScreenState extends State<TodayInCourtScreen> {
  int day = 0;
  List<CourtListing>? items;
  Object? error;
  int _seq = 0;

  DateTime _date(int i) {
    final t = Fmt.todayIst();
    return DateTime(t.year, t.month, t.day + i);
  }

  @override
  void initState() {
    super.initState();
    if (courtDataAllowed) _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      items = null;
      error = null;
    });
    try {
      final x = await CourtDataService.instance.today(date: Fmt.ymd(_date(day)));
      if (mounted && seq == _seq) setState(() => items = x);
    } catch (e) {
      if (mounted && seq == _seq) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = items;
    final checked = x?.firstOrNull?.checkedAt;
    return Scaffold(
      appBar: const TopBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
          const PageHeading('My cases in court'),
          const SizedBox(height: Space.md),
          ChipRow(
            labels: [for (var i = 0; i <= 7; i++) i == 0 ? 'Today' : (i == 1 ? 'Tomorrow' : DateFormat('EEE d MMM').format(_date(i)))],
            selected: day,
            onSelect: (i) {
              day = i;
              _load();
            },
          ),
          const SizedBox(height: Space.md),
          CourtDataGate(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (error != null) ErrorBlock(error: error!, onRetry: _load) else if (x == null) const LoadingBlock(),
              if (x != null && x.isEmpty) const EmptyBlock('None of your linked cases are listed', icon: LucideIcons.landmark, detail: 'Lists are checked every morning at 6:30.'),
              if (x != null && x.isNotEmpty) GroupedList(inset: 68, children: [for (final l in x) _ListingRow(l)]),
              const SizedBox(height: Space.sm),
              courtPad(SourceLabel(courtSourceLabel, detail: checked == null ? null : 'Checked ${Fmt.ago(checked)}')),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ListingRow extends StatelessWidget {
  const _ListingRow(this.l);
  final CourtListing l;
  @override
  Widget build(BuildContext context) => ListRow(
        leading: const IconTile(LucideIcons.gavel, bg: AppColors.navySoft, fg: AppColors.navy),
        title: l.title,
        subtitle: [
          [if (l.courtNo != null) 'Court ${l.courtNo}', if (l.itemNo != null) 'Item ${l.itemNo}', if (l.listingFor != null) courtWords(l.listingFor!), if (l.listType != null) '${courtWords(l.listType!)} list'].join(' · '),
          l.judges.isEmpty ? judgeNotListed : l.judges.join(', '),
          [?l.bench, ?l.courtName].join(' · '),
        ].where((s) => s.isNotEmpty).join('\n'),
        onTap: () => openLinkedCase(context, l.caseId),
      );
}
