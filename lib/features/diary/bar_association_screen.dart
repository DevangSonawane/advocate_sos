import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/bar_service.dart';
import '../../data/models.dart' show ChatThread;
import '../chat/chat_screen.dart';
import '../courts/courts_screen.dart';
import '../courts/holidays_screen.dart';

/// Bar Association section in Digital Diary: lists all courts and their
/// respective Bar Associations, office-bearers, and enrolled advocates' details.
class BarAssociationScreen extends StatefulWidget {
  const BarAssociationScreen({super.key});
  @override
  State<BarAssociationScreen> createState() => _BarAssociationScreenState();
}

class _BarAssociationScreenState extends State<BarAssociationScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  int _selectedCourt = 0; // 0 = All courts
  late Future<List<CourtBarAssociation>> _future = BarService.instance.list();

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() => _future = BarService.instance.list(query: q.text));
    await _future.catchError((_) => const <CourtBarAssociation>[]);
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(actions: [
        CircleIconButton(LucideIcons.calendarX2, onTap: () => push(context, const HolidaysScreen())),
        CircleIconButton(LucideIcons.landmark, onTap: () => push(context, const CourtsScreen())),
      ]),
      body: FutureBuilder<List<CourtBarAssociation>>(
        future: _future,
        builder: (context, snap) {
          final list = snap.data ?? const <CourtBarAssociation>[];
          final labels = ['All courts', for (final b in list) b.courtName.split(',').first];
          final safeIdx = _selectedCourt < labels.length ? _selectedCourt : 0;
          final visible = safeIdx == 0 ? list : [list[safeIdx - 1]];

          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                const PageHeading(
                  'Bar Association',
                  subtitle: 'Courts, Bar office-bearers and enrolled advocates practising at each bench.',
                ),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: SearchField(hint: 'Search court, Bar association or advocate', controller: q, onChanged: _onSearch),
                ),
                if (list.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  ChipRow(
                    labels: labels,
                    selected: safeIdx,
                    onSelect: (i) => setState(() => _selectedCourt = i),
                  ),
                ],
                const SizedBox(height: Space.md),
                if (snap.connectionState != ConnectionState.done && snap.data == null)
                  const LoadingBlock()
                else if (visible.isEmpty)
                  const EmptyBlock('No Bar associations match', icon: LucideIcons.landmark)
                else
                  for (final bar in visible) ...[
                    _CourtBarSection(bar: bar),
                    const SizedBox(height: Space.md),
                  ],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: GroupedList(margin: EdgeInsets.zero, inset: 64, children: [
                    ListRow(
                      leading: const IconTile(LucideIcons.landmark),
                      title: 'All Courts directory',
                      subtitle: 'Official links, cause lists & court details',
                      onTap: () => push(context, const CourtsScreen()),
                    ),
                    ListRow(
                      leading: const IconTile(LucideIcons.calendarX2),
                      title: 'Court holidays',
                      subtitle: 'National, state & court vacation dates',
                      onTap: () => push(context, const HolidaysScreen()),
                    ),
                  ]),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CourtBarSection extends StatelessWidget {
  const _CourtBarSection({required this.bar});
  final CourtBarAssociation bar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppCard(
          color: AppColors.navy,
          borderColor: null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconTile(LucideIcons.landmark, size: 42, bg: Color(0x26FFFFFF), fg: Color(0xFFE6CD98)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(bar.courtName, style: AppText.titleSm.copyWith(color: Colors.white)),
                  const SizedBox(height: 2),
                  Text('${bar.associationName} · ${bar.city}', style: AppText.caption.copyWith(color: Colors.white70)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 6, children: [
              Pill('${bar.memberCount} members', tone: Tone.brass),
              Pill('${bar.onAdvo360Count} on Advo360', tone: Tone.green),
              Pill('${bar.advocates.length} featured advocates', tone: Tone.neutral),
            ]),
            if (bar.officeBearers.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('OFFICE-BEARERS', style: AppText.overline.copyWith(color: const Color(0xFFE6CD98), fontSize: 10)),
                  const SizedBox(height: 6),
                  for (final ob in bar.officeBearers)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text('${ob.name} · ${ob.role}', style: AppText.caption.copyWith(color: Colors.white))),
                        if (ob.phone != null)
                          GestureDetector(
                            onTap: () => launchUrl(Uri(scheme: 'tel', path: ob.phone)).catchError((_) => false),
                            child: const Icon(LucideIcons.phone, size: 14, color: Color(0xFFE6CD98)),
                          ),
                      ]),
                    ),
                ]),
              ),
            ],
          ]),
        ),
        const SizedBox(height: Space.sm),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final (i, adv) in bar.advocates.indexed) ...[
              if (i > 0) const Hairline(indent: 72),
              _AdvocateMemberRow(adv: adv, courtName: bar.courtName),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _AdvocateMemberRow extends StatelessWidget {
  const _AdvocateMemberRow({required this.adv, required this.courtName});
  final BarAdvocateMember adv;
  final String courtName;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => _showDetails(context),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(adv.name.replaceFirst('Adv. ', ''), size: 44, verified: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(adv.name, style: AppText.titleSm)),
                if (adv.designation != null) Pill(adv.designation!, tone: Tone.brass),
              ]),
              const SizedBox(height: 2),
              Text('${adv.enrolmentNo} · ${adv.yearsAtBar} yrs at Bar', style: AppText.mono.copyWith(fontSize: 11.5, color: AppColors.ink3)),
              const SizedBox(height: 4),
              Text(adv.practiceAreas.join(' · '), style: AppText.caption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(adv.chamber, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(width: 8),
          Column(children: [
            if (adv.phone != null)
              CircleIconButton(
                LucideIcons.phone,
                size: 36,
                onTap: () => launchUrl(Uri(scheme: 'tel', path: adv.phone)).catchError((_) => false),
              ),
          ]),
        ]),
      ),
    );
  }

  void _showDetails(BuildContext context) => showAppSheet(
        context,
        title: adv.name,
        subtitle: '$courtName · ${adv.enrolmentNo}',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
              child: Column(children: [
                KeyValue('Enrolment No.', adv.enrolmentNo),
                KeyValue('Experience', '${adv.yearsAtBar} years at the Bar'),
                KeyValue('Practice areas', adv.practiceAreas.join(', ')),
                KeyValue('Chamber', adv.chamber),
                if (adv.phone != null) KeyValue('Phone', adv.phone!),
              ]),
            ),
            const SizedBox(height: Space.md),
            Row(children: [
              if (adv.phone != null)
                Expanded(
                  child: AppButton(
                    'Call',
                    tone: ButtonTone.secondary,
                    icon: LucideIcons.phone,
                    onTap: () => launchUrl(Uri(scheme: 'tel', path: adv.phone)).catchError((_) => false),
                  ),
                ),
              if (adv.phone != null) const SizedBox(width: Space.sm),
              Expanded(
                child: AppButton(
                  'Message',
                  icon: LucideIcons.messageCircle,
                  onTap: () {
                    Navigator.of(context).pop();
                    push(context, ChatScreen(thread: ChatThread(adv.name, '', '', subtitle: courtName)));
                  },
                ),
              ),
            ]),
          ]),
        ),
      );
}
