import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/limitation_service.dart';
import '../../data/api/pager.dart';
import 'case_detail_screen.dart';
import 'case_picker.dart';
import 'limitation_screen.dart';

/// Saved calculations (`GET /v1/limitation/calculations`), newest first.
class SavedCalculationsScreen extends StatefulWidget {
  const SavedCalculationsScreen({super.key});
  @override
  State<SavedCalculationsScreen> createState() => _SavedCalculationsScreenState();
}

class _SavedCalculationsScreenState extends State<SavedCalculationsScreen> {
  late final pager = Pager<LimitationCalculation>((cursor) async {
    final p = await LimitationService.instance.saved(cursor: cursor);
    return (p.items, p.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(title: 'Saved calculations', actions: [
          CircleIconButton(LucideIcons.plus, onTap: () async {
            await push(context, const LimitationScreen());
            pager.load(reset: true);
          }),
        ]),
        body: ListenableBuilder(
          listenable: pager,
          builder: (context, _) => NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 300) pager.more();
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () => pager.load(reset: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(0, Space.sm, 0, Space.xxl),
                children: [
                  for (final c in pager.items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: CalculationCard(
                        c: c,
                        onTap: () async {
                          await push(context, CalculationDetailScreen(id: c.id, initial: c));
                          pager.load(reset: true);
                        },
                      ),
                    ),
                  if (pager.error != null) ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true)),
                  if (pager.loading) const LoadingBlock(),
                  if (pager.loaded && pager.items.isEmpty && pager.error == null) const EmptyBlock('No saved calculations yet.', icon: LucideIcons.calculator, detail: 'Calculate a last date and tap Save.'),
                ],
              ),
            ),
          ),
        ),
      );
}

class CalculationCard extends StatelessWidget {
  const CalculationCard({super.key, required this.c, this.onTap});
  final LimitationCalculation c;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final r = c.result;
    final left = r.daysRemaining;
    return AppCard(
      onTap: onTap,
      child: Row(children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(color: left < 0 ? AppColors.oxbloodSoft : AppColors.navySoft, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(DateFormat('MMM').format(Fmt.day(r.adjustedDeadline)).toUpperCase(), style: AppText.overline.copyWith(color: AppColors.oxblood, fontSize: 9.5)),
            Text(DateFormat('d').format(Fmt.day(r.adjustedDeadline)), style: AppText.h2.copyWith(fontSize: 21, height: 1.1)),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
            const SizedBox(height: 3),
            Text(
              [
                if (!r.certain && r.latestPossibleDeadline != null) 'Earliest of ${Fmt.date(r.adjustedDeadline)} – ${Fmt.date(r.latestPossibleDeadline!)}' else Fmt.dateLong(r.adjustedDeadline),
                left < 0 ? 'passed' : '$left days left',
              ].join(' · '),
              style: AppText.caption,
            ),
          ]),
        ),
        if (!r.certain) const Pill('Check', tone: Tone.amber),
      ]),
    );
  }
}

/// One saved calculation (`GET /v1/limitation/calculations/{id}`): a snapshot.
/// Only the title and case can change; to change dates, calculate again.
class CalculationDetailScreen extends StatefulWidget {
  const CalculationDetailScreen({super.key, required this.id, this.initial});
  final String id;
  final LimitationCalculation? initial;
  @override
  State<CalculationDetailScreen> createState() => _CalculationDetailScreenState();
}

class _CalculationDetailScreenState extends State<CalculationDetailScreen> {
  late LimitationCalculation? c = widget.initial;
  Object? error;
  String? caseTitle;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final x = await LimitationService.instance.get(widget.id);
      if (mounted) setState(() => c = x);
      _caseName();
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.code == 'NOT_FOUND') return showApiError(context, e, popOnNotFound: true);
      setState(() => error = e);
    }
  }

  Future<void> _caseName() async {
    final id = c?.caseId;
    if (id == null) return setState(() => caseTitle = null);
    try {
      final d = await CaseService.instance.detail(id);
      if (mounted) setState(() => caseTitle = d.info.title);
    } catch (_) {}
  }

  Future<void> _patch(Map<String, Object?> body) async {
    try {
      final x = await LimitationService.instance.update(widget.id, body);
      if (!mounted) return;
      setState(() => c = x);
      _caseName();
      showToast(context, 'Saved. The diary entry follows.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _rename() async {
    final t = TextEditingController(text: c!.title);
    final ok = await showAppSheet<bool>(
      context,
      title: 'Rename',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'Title', controller: t),
            const SizedBox(height: Space.md),
            AppButton('Save', onTap: () => Navigator.of(ctx).pop(true)),
          ]),
        ),
      ),
    );
    if (ok == true && t.text.trim().isNotEmpty) _patch({'title': t.text.trim()});
  }

  Future<void> _link() async {
    final picked = await push<CaseInfo>(context, CasePickerScreen(selectedId: c!.caseId, allowNone: true, title: 'Link to case'), fullscreen: true);
    if (picked != null) _patch({'caseId': picked.id.isEmpty ? null : picked.id});
  }

  Future<void> _delete() async {
    if (!await confirm(context, title: 'Delete calculation?', message: 'Its "Last date" diary entry and reminders are removed too.')) return;
    try {
      await LimitationService.instance.delete(widget.id);
      if (!mounted) return;
      showToast(context, 'Calculation deleted', icon: LucideIcons.trash2);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = c;
    return Scaffold(
      appBar: TopBar(actions: [
        if (x != null)
          CircleIconButton(LucideIcons.copy, onTap: () {
            Clipboard.setData(ClipboardData(text: LimitationResultView.shareText(x.result, title: x.title)));
            showToast(context, 'Summary copied (with the disclaimer)', icon: LucideIcons.copy);
          }),
      ]),
      body: x == null
          ? (error == null ? const LoadingBlock() : ErrorBlock(error: error!, onRetry: _load))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: Space.xxl),
                children: [
                  PageHeading(x.title),
                  if (x.createdAt != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 6, Space.gutter, 0),
                      child: Text('Saved ${DateFormat('d MMM y').format(Fmt.toIst(x.createdAt!))} · a snapshot; calculate again to refresh it', style: AppText.caption),
                    ),
                  const SizedBox(height: Space.lg),
                  LimitationResultView(r: x.result),
                  const SectionHeader('Reminders and diary'),
                  GroupedList(inset: 56, children: [
                    ListRow(
                      leading: const Icon(LucideIcons.bellDot, size: 18, color: AppColors.ink2),
                      title: x.remindersAt.isEmpty ? 'No reminders left' : x.remindersAt.map(Fmt.date).join(' · '),
                      subtitle: '9:00 AM, 15, 7 and 2 days before. Saved; notifications start in a later update.',
                    ),
                    ListRow(
                      leading: const Icon(LucideIcons.calendarCheck, size: 18, color: AppColors.ink2),
                      title: x.diaryEventId == null ? 'Not in the diary' : 'In the diary at 10:00 AM on ${Fmt.date(x.result.adjustedDeadline)}',
                    ),
                  ]),
                  const SectionHeader('Manage'),
                  GroupedList(inset: 56, children: [
                    ListRow(leading: const Icon(LucideIcons.pencil, size: 18, color: AppColors.ink2), title: 'Rename', onTap: _rename),
                    ListRow(
                      leading: const Icon(LucideIcons.briefcase, size: 18, color: AppColors.ink2),
                      title: x.caseId == null ? 'Link to a case' : 'Case: ${caseTitle ?? '…'}',
                      subtitle: x.caseId == null ? null : 'Tap to change or unlink',
                      onTap: _link,
                    ),
                    if (x.caseId != null)
                      ListRow(
                        leading: const Icon(LucideIcons.externalLink, size: 18, color: AppColors.ink2),
                        title: 'Open case',
                        onTap: () => push(context, CaseDetailScreen(caseId: x.caseId!)),
                      ),
                    ListRow(leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), title: 'Delete', onTap: _delete),
                  ]),
                ],
              ),
            ),
    );
  }
}
