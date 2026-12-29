import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/case_service.dart';
import '../../data/api/court_data_service.dart';
import '../../data/api/notification_service.dart';
import '../../data/api/pager.dart';
import 'acts_screens.dart';
import 'court_order_screen.dart';
import 'court_widgets.dart';
import 'fir_screen.dart';
import 'judges_screens.dart';
import 'link_case.dart';

/// Case Detail → "From court": the court's own data, always apart from what
/// the advocate typed, or the form to link the case by its CNR.
class CourtTab extends StatelessWidget {
  const CourtTab({super.key, required this.caseInfo, required this.onChanged});
  final CaseInfo caseInfo;

  /// The case, its hearings or its link changed.
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) => CourtDataGate(child: _CourtTabBody(caseInfo: caseInfo, onChanged: onChanged));
}

class _CourtTabBody extends StatefulWidget {
  const _CourtTabBody({required this.caseInfo, required this.onChanged});
  final CaseInfo caseInfo;
  final Future<void> Function() onChanged;
  @override
  State<_CourtTabBody> createState() => _CourtTabBodyState();
}

class _CourtTabBodyState extends State<_CourtTabBody> {
  CourtData? data;
  bool loaded = false;
  bool refreshing = false;
  Object? error;

  /// The server said this case has no FIR (422 `FIR_NOT_IN_CASE`).
  bool _noFir = false;

  /// Asked the court: look again after about a minute.
  Timer? _again;
  StreamSubscription<void>? _push;
  late final orders = Pager<CourtOrder>((c) async {
    final p = await CourtDataService.instance.orders(id, cursor: c);
    return (p.items, p.nextCursor);
  });

  String get id => widget.caseInfo.id;

  @override
  void initState() {
    super.initState();
    _load();
    // A court push: the shared copy may be newer (reading it is free).
    _push = NotificationService.instance.incoming.listen((_) {
      if (data != null) _load();
    });
  }

  @override
  void dispose() {
    _again?.cancel();
    _push?.cancel();
    orders.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await CourtDataService.instance.caseData(id);
      if (!mounted) return;
      setState(() {
        data = d;
        loaded = true;
        error = null;
      });
      if (d != null) orders.load(reset: true);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _refresh() async {
    setState(() => refreshing = true);
    try {
      final (r, d) = await CourtDataService.instance.refresh(id);
      if (!mounted) return;
      setState(() => data = d);
      switch (r) {
        case 'queued' || 'pending':
          showToast(context, r == 'queued' ? 'Asked the court. New data shows here in about a minute.' : 'A refresh is already running. New data shows here soon.', icon: LucideIcons.rotateCw);
          _again?.cancel();
          _again = Timer(const Duration(seconds: 60), _load);
        case 'cooldown':
          showToast(context, d.nextRefreshAt == null ? 'This was refreshed a short while ago.' : 'Refreshed a short while ago. You can refresh again ${Fmt.when(d.nextRefreshAt!)}.', icon: LucideIcons.clock);
        default:
          showToast(context, 'A refresh isn\'t possible right now. Saved data still shows.', icon: LucideIcons.circleAlert);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => refreshing = false);
    }
  }

  Future<void> _unlink() async {
    if (!await confirm(context, title: 'Unlink from court?', message: 'Court data stops updating for this case. The case, its notes and its hearings stay.', action: 'Unlink')) return;
    try {
      await CourtDataService.instance.unlink(id);
      if (!mounted) return;
      showToast(context, 'Case unlinked from court data');
      await widget.onChanged();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d == null && error != null) return ErrorBlock(error: error!, onRetry: _load);
    if (!loaded) return const LoadingBlock();
    if (d == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        courtPad(const NoteBox('Link this case by its CNR to get the next date, orders, judges and sections from the court.', icon: LucideIcons.link)),
        const SizedBox(height: Space.md),
        CnrForm(initial: widget.caseInfo.cnr, caseId: id, caseHasCourt: widget.caseInfo.court != null, onLinked: (_) => widget.onChanged()),
      ]);
    }
    final next = d.nextRefreshAt;
    final cooling = next != null && next.isAfter(DateTime.now());
    final r = d.record;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (error != null) ErrorBlock(error: error!, onRetry: _load),
      CourtRecordView(record: r, data: d),
      const SizedBox(height: Space.sm),
      courtPad(AppButton(
        refreshing ? 'Asking the court…' : 'Refresh now',
        icon: LucideIcons.rotateCw,
        tone: ButtonTone.secondary,
        onTap: refreshing || cooling ? null : _refresh,
      )),
      const SizedBox(height: Space.xs),
      courtPad(Text(
        [
          if (d.lastSyncedAt != null) 'Last updated ${Fmt.stamp(d.lastSyncedAt!)}',
          if (d.nextSyncAt != null) 'Next check ${Fmt.stamp(d.nextSyncAt!)}',
          if (d.refreshStatus == 'pending') 'Refresh running',
          if (cooling) 'You can refresh again ${Fmt.when(next)}',
        ].join(' · '),
        style: AppText.caption,
      )),
      const SectionHeader('Orders'),
      ListenableBuilder(
        listenable: orders,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (orders.items.isNotEmpty) GroupedList(inset: 68, children: [for (final o in orders.items) CourtOrderRow(o: o)]),
          if (orders.error != null) ErrorBlock(error: orders.error!, onRetry: () => orders.load(reset: orders.items.isEmpty)),
          if (orders.loading) const LoadingBlock(padding: EdgeInsets.all(Space.md)),
          if (orders.loaded && orders.items.isEmpty && orders.error == null) courtPad(Text('No orders in the court record yet.', style: AppText.bodySm)),
          if (orders.hasMore && !orders.loading) courtPad(AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: orders.more)),
        ]),
      ),
      const SectionHeader('More from court'),
      GroupedList(inset: 68, children: [
        ListRow(leading: const IconTile(LucideIcons.gavel), title: 'Judges', subtitle: 'On this case and in its courtroom', onTap: () => push(context, CaseJudgesScreen(caseId: id))),
        ListRow(leading: const IconTile(LucideIcons.bookOpen), title: 'Sections', subtitle: 'Acts and sections, with their text', onTap: () => push(context, CaseProvisionsScreen(caseId: id))),
        if (r.fir != null && !_noFir && !CourtDataService.instance.isOff(CourtFeature.fir))
          ListRow(
            leading: const IconTile(LucideIcons.fileText),
            title: 'FIR copy',
            subtitle: [if (r.fir!.caseNumber != null) 'FIR ${[r.fir!.caseNumber!, ?r.fir!.year].join('/')}', ?r.fir!.policeStation].join(' · '),
            onTap: () async {
              // Back from the screen: hidden if there turned out to be no FIR.
              final gone = await push<bool>(context, FirScreen(caseId: id, fir: r.fir!));
              if (gone == true && mounted) setState(() => _noFir = true);
            },
          ),
      ]),
      if (r.hearings.isNotEmpty) ...[
        const SectionHeader('Hearings in the court record'),
        GroupedList(children: [
          for (final h in r.hearings)
            ListRow(
              title: h.date == null ? 'Date not given' : courtDate(h.date!),
              subtitle: [if (h.purpose != null) courtWords(h.purpose!), ?h.judge, if (h.nextDate != null) 'next ${courtDate(h.nextDate!)}'].join(' · '),
              chevron: false,
            ),
        ]),
      ],
      const SizedBox(height: Space.md),
      courtPad(SourceLabel(d.source)),
      const SizedBox(height: Space.sm),
      courtPad(AppButton('Unlink from court', tone: ButtonTone.ghost, icon: LucideIcons.unlink, onTap: _unlink)),
    ]);
  }
}

/// One order: opens its text, certified copy and AI summary.
class CourtOrderRow extends StatelessWidget {
  const CourtOrderRow({super.key, required this.o});
  final CourtOrder o;
  @override
  Widget build(BuildContext context) => ListRow(
        leading: IconTile(o.kind == 'judgment' ? LucideIcons.gavel : LucideIcons.fileText),
        title: o.title ?? o.kindLabel,
        subtitle: [if (o.date != null) courtDate(o.date!), if (o.title != null) o.kindLabel, if (o.hasText) 'Text', if (o.pdfStored) o.pdfSizeBytes == null ? 'PDF' : 'PDF ${Fmt.bytes(o.pdfSizeBytes!)}'].join(' · '),
        onTap: () => push(context, CourtOrderScreen(orderId: o.id, initial: o)),
      );
}
