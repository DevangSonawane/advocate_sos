import 'dart:async';

import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/case_service.dart';
import '../../data/api/court_service.dart';
import '../../data/api/pager.dart';
import '../../data/mock.dart';
import '../courts/court_picker.dart';
import '../courts/courts_screen.dart';
import 'case_detail_screen.dart';
import 'case_form_screen.dart';
import 'cnr_lookup_screen.dart';
import 'document_vault_screen.dart';
import 'limitation_screen.dart';
import 'recently_deleted_screen.dart';
import 'saved_calculations_screen.dart';

/// Case list (`GET /v1/cases?status=&q=&courtId=&type=&sort=`), paged.
class CasesScreen extends StatefulWidget {
  const CasesScreen({super.key});
  @override
  State<CasesScreen> createState() => _CasesScreenState();
}

class _CasesScreenState extends State<CasesScreen> {
  static const statuses = ['active', 'disposed', 'all'];
  static const statusLabels = ['Active', 'Disposed', 'All'];
  int status = 0;
  String sort = '-createdAt';
  String? type;
  Court? court;
  final q = TextEditingController();
  Timer? _debounce;
  late final pager = Pager<CaseInfo>((cursor) async {
    final p = await CaseService.instance.list(status: statuses[status], q: q.text, courtId: court?.id, type: type, sort: sort, cursor: cursor);
    return (p.items, p.nextCursor);
  });
  int _seen = CaseService.instance.version;

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  /// Reload when a case changed elsewhere (detail, form, restore).
  void _syncVersion() {
    if (_seen != CaseService.instance.version) {
      _seen = CaseService.instance.version;
      pager.load(reset: true);
    }
  }

  Future<void> _open(Widget page, {bool fullscreen = false}) async {
    await push(context, page, fullscreen: fullscreen);
    if (mounted) _syncVersion();
  }

  Future<void> _filters() async {
    var t = type;
    var c = court;
    final ok = await showAppSheet<bool>(
      context,
      title: 'Filter cases',
      child: StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Type', style: AppText.label.copyWith(color: AppColors.ink2)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoiceChipX('Any', selected: t == null, onTap: () => set(() => t = null)),
              for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: t == e.key, onTap: () => set(() => t = e.key)),
            ]),
            const SizedBox(height: Space.md),
            SelectField(
              label: 'Court',
              value: c?.name ?? 'Any court',
              leading: LucideIcons.landmark,
              onTap: () async {
                final p = await push<Court>(ctx, CourtPickerScreen(title: 'Court', selectedId: c?.id, allowNone: true), fullscreen: true);
                if (p != null) set(() => c = p.id.isEmpty ? null : p);
              },
            ),
            const SizedBox(height: Space.lg),
            AppButton('Show cases', onTap: () => Navigator.of(ctx).pop(true)),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      type = t;
      court = c;
    });
    pager.load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    _syncVersion();
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: pager,
        builder: (context, _) => NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400) pager.more();
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () => pager.load(reset: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: Space.dock),
              children: [
                PageHeading(
                  'Case diary',
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
                  trailing: Row(children: [
                    CircleIconButton(LucideIcons.folderLock, onTap: () => _open(const DocumentVaultScreen())),
                    const SizedBox(width: 8),
                    Pressable(
                      onTap: () => _open(const CaseFormScreen(), fullscreen: true),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
                        child: const Icon(LucideIcons.plus, size: 19, color: Colors.white),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: Space.lg),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: Row(children: [
                    Expanded(
                      child: _SearchBox(
                        controller: q,
                        hint: 'Party, case no., CNR or client',
                        onChanged: (_) {
                          _debounce?.cancel();
                          _debounce = Timer(const Duration(milliseconds: 300), () => pager.load(reset: true));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleIconButton(LucideIcons.slidersHorizontal, size: 46, badge: type != null || court != null, onTap: _filters),
                  ]),
                ),
                const SizedBox(height: Space.md),
                ChipRow(labels: statusLabels, selected: status, onSelect: (i) {
                  setState(() => status = i);
                  pager.load(reset: true);
                }),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm),
                  child: Row(children: [
                    Expanded(child: Text([if (type != null) caseTypeLabel(type), if (court != null) court!.name].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption)),
                    Pressable(
                      onTap: () {
                        setState(() => sort = sort == 'nextHearing' ? '-createdAt' : 'nextHearing');
                        pager.load(reset: true);
                      },
                      child: Row(children: [
                        const Icon(LucideIcons.arrowUpDown, size: 14, color: AppColors.ink2),
                        const SizedBox(width: 4),
                        Text(sort == 'nextHearing' ? 'Next hearing' : 'Newest first', style: AppText.label.copyWith(color: AppColors.ink2)),
                      ]),
                    ),
                  ]),
                ),
                for (final c in pager.items)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                    child: CaseCard(c: c, onTap: () => _open(CaseDetailScreen(caseId: c.id, initial: c))),
                  ),
                if (pager.error != null)
                  ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: pager.items.isEmpty))
                else if (pager.loading)
                  const LoadingBlock()
                else if (pager.loaded && pager.items.isEmpty)
                  EmptyBlock(
                    q.text.isNotEmpty || type != null || court != null ? 'No cases match.' : (status == 1 ? 'No disposed cases.' : 'No cases yet. Tap + to add one.'),
                    icon: LucideIcons.briefcase,
                  ),
                const SectionHeader('Tools'),
                GroupedList(inset: 68, children: [
                  ListRow(
                    leading: const IconTile(LucideIcons.calculator),
                    title: 'Limitation calculator',
                    subtitle: 'Last date to file from an order date',
                    onTap: () => _open(const LimitationScreen()),
                  ),
                  ListRow(
                    leading: const IconTile(LucideIcons.bookmarkCheck),
                    title: 'Saved calculations',
                    subtitle: 'Last dates with reminders',
                    onTap: () => _open(const SavedCalculationsScreen()),
                  ),
                  ListRow(
                    leading: const IconTile(LucideIcons.folderLock),
                    title: 'Document & evidence vault',
                    subtitle: 'All your documents, by folder',
                    onTap: () => _open(const DocumentVaultScreen()),
                  ),
                  ListRow(
                    leading: const IconTile(LucideIcons.landmark),
                    title: 'Courts',
                    subtitle: 'Official links and holidays',
                    onTap: () => _open(const CourtsScreen()),
                  ),
                  ListRow(
                    leading: const IconTile(LucideIcons.fileSearch),
                    title: 'CNR lookup',
                    subtitle: 'Case status via official eCourts links',
                    onTap: () => _open(const CnrLookupScreen()),
                  ),
                  ListRow(
                    leading: const IconTile(LucideIcons.archiveRestore),
                    title: 'Recently deleted',
                    subtitle: 'Restore within 30 days',
                    onTap: () => _open(const RecentlyDeletedScreen()),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.hint, required this.onChanged});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
        child: Row(children: [
          const Icon(LucideIcons.search, size: 17, color: AppColors.ink3),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: AppText.body.copyWith(color: AppColors.ink),
              decoration: InputDecoration(isDense: true, border: InputBorder.none, hintText: hint, hintStyle: AppText.body.copyWith(color: AppColors.ink3)),
            ),
          ),
        ]),
      );
}

/// Pill for the server's `hearingStatus` (never worked out in the app).
Widget hearingStatusPill(String status) => switch (status) {
      'overdue' => const Pill('Update outcome', tone: Tone.red, icon: LucideIcons.circleAlert),
      'today' => const Pill('Today', tone: Tone.amber, dot: true),
      'upcoming' => const Pill('Upcoming', tone: Tone.navy),
      _ => const Pill('No hearing'),
    };

class CaseCard extends StatelessWidget {
  const CaseCard({super.key, required this.c, this.onTap});
  final CaseInfo c;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final nh = c.nextHearing;
    final String footer;
    if (c.deletedAt != null) {
      footer = 'Deleted on ${DateFormat('d MMM y').format(Fmt.toIst(c.deletedAt!))} · restore until ${DateFormat('d MMM y').format(Fmt.toIst(c.restoreUntil!))}';
    } else if (c.disposed) {
      footer = 'Disposed';
    } else if (nh == null) {
      footer = 'No hearing listed';
    } else if (c.overdue) {
      footer = 'Record outcome · ${Fmt.date(nh.date)}';
    } else {
      footer = 'Next: ${Fmt.relative(nh.date)}${nh.purpose == null ? '' : ' · ${nh.purpose}'}';
    }
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  Pill(c.typeLabel, tone: c.type == 'criminal' ? Tone.red : Tone.navy),
                  if (c.stage != null) Pill(c.stage!),
                ]),
              ),
              if (c.caseNo != null) ...[const SizedBox(width: 8), Flexible(child: Text(c.caseNo!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption))],
            ]),
            const SizedBox(height: 12),
            Text(c.title, style: AppText.h3.copyWith(fontSize: 19)),
            if (c.court != null) ...[const SizedBox(height: 4), Text(c.court!.name, style: AppText.bodySm)],
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 12),
          decoration: BoxDecoration(
            color: c.overdue ? AppColors.oxbloodSoft : const AdaptiveColor(0xFFFBFAF7, 0xFF1C1F27),
            border: const Border(top: BorderSide(color: AppColors.line)),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(Radii.lg)),
          ),
          child: Row(children: [
            Icon(c.disposed || c.deletedAt != null ? LucideIcons.archive : (c.overdue ? LucideIcons.circleAlert : LucideIcons.calendarClock), size: 15, color: c.overdue ? AppColors.oxblood : AppColors.ink3),
            const SizedBox(width: 8),
            Expanded(
              child: Text(footer, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: c.overdue ? AppColors.oxblood : AppColors.ink, fontWeight: FontWeight.w600)),
            ),
            if (c.cnr != null) Text(c.cnr!, style: AppText.mono.copyWith(fontSize: 11, color: AppColors.ink3)),
          ]),
        ),
      ]),
    );
  }
}

/// Prototype helper (proxy requests and the client's demo case).
String relativeDay(DateTime d) {
  final days = DateUtils.dateOnly(d).difference(Mock.today).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days > 1 && days < 7) return DateFormat('EEEE').format(d);
  return DateFormat('d MMM').format(d);
}
