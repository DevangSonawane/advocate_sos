import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/court_service.dart';
import '../courtdata/judges_screens.dart';
import 'live_links.dart';

/// Court detail (`GET /v1/courts/{id}`): official links in three groups, and
/// the court's holidays for a year (`GET /v1/courts/{id}/holidays?year=`).
class CourtDetailScreen extends StatefulWidget {
  const CourtDetailScreen({super.key, required this.courtId, this.initialName, this.hasJudgeData});
  final String courtId;
  final String? initialName;

  /// From the courts list; null when opened from elsewhere.
  final bool? hasJudgeData;
  @override
  State<CourtDetailScreen> createState() => _CourtDetailScreenState();
}

class _CourtDetailScreenState extends State<CourtDetailScreen> {
  late Future<CourtDetail> _court = CourtService.instance.court(widget.courtId);
  int year = Fmt.todayIst().year;
  late Future<List<Holiday>> _holidays = _loadHolidays();

  Future<List<Holiday>> _loadHolidays() => CourtService.instance.courtHolidays(widget.courtId, year: year);

  void _year(int d) => setState(() {
        year += d;
        _holidays = _loadHolidays();
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: FutureBuilder<CourtDetail>(
        future: _court,
        builder: (context, snap) {
          if (snap.hasError) {
            return ListView(children: [
              PageHeading(widget.initialName ?? 'Court'),
              ErrorBlock(error: snap.error!, onRetry: () => setState(() => _court = CourtService.instance.court(widget.courtId))),
            ]);
          }
          final c = snap.data;
          return ListView(
            padding: EdgeInsets.only(bottom: pageBottom(context)),
            children: [
              PageHeading(c?.name ?? widget.initialName ?? 'Court'),
              if (c == null) const LoadingBlock() else ..._body(c),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _body(CourtDetail c) {
    final l = c.links;
    return [
      const SizedBox(height: Space.sm),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          Pill(c.kindLabel, tone: Tone.navy),
          if (c.place.isNotEmpty) Pill(c.place, icon: LucideIcons.mapPin),
        ]),
      ),
      const SizedBox(height: Space.md),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
          child: Column(children: [
            if (c.district != null) KeyValue('District', c.district!),
            KeyValue('State', c.state ?? '—'),
            if (c.highCourt != null) KeyValue('High Court', c.highCourt!.name),
            if (c.address != null) KeyValue('Address', [c.address!, ?c.pincode].join(' ')),
            if (c.phone != null) KeyValue('Phone', c.phone!),
          ]),
        ),
      ),
      if (c.hasLocation) ...[
        const SizedBox(height: Space.sm),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: AppButton('Open in maps', icon: LucideIcons.map, tone: ButtonTone.secondary, onTap: () => openExternal(context, 'https://www.google.com/maps/search/?api=1&query=${c.lat},${c.lng}')),
        ),
      ],
      CourtExtras(courtId: c.id, courtName: c.name, hasJudgeData: widget.hasJudgeData),
      ..._group('This court', l.court, live: c.isLive ? c : null),
      ..._group('High Court · ${l.highCourt?.name}', l.highCourt),
      ..._group('Supreme Court', l.supremeCourt),
      if (c.linksVerifiedAt != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
          child: Text('Links checked ${DateFormat('d MMM y').format(Fmt.toIst(c.linksVerifiedAt!))}', style: AppText.caption),
        ),
      SectionHeader('Holidays $year'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Row(children: [
          CircleIconButton(LucideIcons.chevronLeft, size: 36, onTap: () => _year(-1)),
          Expanded(child: Center(child: Text('$year', style: AppText.titleSm))),
          CircleIconButton(LucideIcons.chevronRight, size: 36, onTap: () => _year(1)),
        ]),
      ),
      const SizedBox(height: Space.sm),
      FutureBuilder<List<Holiday>>(
        future: _holidays,
        builder: (context, snap) {
          if (snap.hasError) return ErrorBlock(error: snap.error!, onRetry: () => setState(() => _holidays = _loadHolidays()));
          if (!snap.hasData) return const LoadingBlock();
          final hs = snap.data!;
          if (hs.isEmpty) return const EmptyBlock('Holiday list not available yet for this court.', icon: LucideIcons.calendarX2);
          return GroupedList(children: [for (final h in hs) HolidayRow(h: h)]);
        },
      ),
      const SizedBox(height: Space.md),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: Space.gutter),
        child: NoteBox('Official pages only. Court data is checked by our team before it appears here.', icon: LucideIcons.shieldCheck),
      ),
    ];
  }

  /// A link group; every null link is left out, a group with none is hidden.
  /// [live]: the court whose live links open from this group.
  List<Widget> _group(String title, CourtLinkGroup? g, {Court? live}) {
    final links = g?.links ?? const [];
    if (links.isEmpty && live == null) return const [];
    return [
      SectionHeader(title),
      GroupedList(inset: 68, children: [
        if (live != null)
          ListRow(
            leading: const IconTile(LucideIcons.tv, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
            title: 'Live',
            subtitle: [for (final (t, _) in live.liveStreams.sections) courtLiveTypes[t]!].join(' · '),
            onTap: () => showLiveLinks(context, live),
          ),
        for (final (label, url) in links)
          ListRow(
            leading: IconTile(switch (label) { 'eCourts' => LucideIcons.fileSearch, 'Cause list' => LucideIcons.listOrdered, 'Display board' => LucideIcons.monitor, _ => LucideIcons.globe }),
            title: label,
            subtitle: Uri.tryParse(url)?.host ?? url,
            trailing: const Icon(LucideIcons.externalLink, size: 16, color: AppColors.ink3),
            onTap: () => openExternal(context, url),
          ),
      ]),
    ];
  }
}

/// One holiday or vacation: "10 May – 6 Jun", scope and filing status.
class HolidayRow extends StatelessWidget {
  const HolidayRow({super.key, required this.h});
  final Holiday h;
  @override
  Widget build(BuildContext context) => ListRow(
        title: h.name,
        subtitle: [Fmt.range(h.date, h.endDate), h.scope == 'state' && h.state != null ? h.state! : h.scopeLabel, if (h.appliesTo != 'all') h.appliesToLabel].join(' · '),
        chevron: false,
        trailing: h.isVacation
            ? Pill(Holiday.filingLabel(h.filingOpen), tone: h.filingOpen == null ? Tone.amber : (h.filingOpen! ? Tone.green : Tone.red))
            : const Pill('Holiday', tone: Tone.green),
      );
}
