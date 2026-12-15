import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/case_service.dart';
import '../../data/api/pager.dart';

/// "No case" picked in a picker that allows clearing.
const noCase = CaseInfo(id: '', title: 'No case');

/// Pick one of my cases (`GET /v1/cases?q=`, debounced). Pops the [CaseInfo],
/// or [noCase] when [allowNone] and cleared.
class CasePickerScreen extends StatefulWidget {
  const CasePickerScreen({super.key, this.selectedId, this.allowNone = false, this.activeOnly = false, this.title = 'Choose case'});
  final String? selectedId;
  final bool allowNone;

  /// Only open cases (e.g. to add a hearing).
  final bool activeOnly;
  final String title;
  @override
  State<CasePickerScreen> createState() => _CasePickerScreenState();
}

class _CasePickerScreenState extends State<CasePickerScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  late final pager = Pager<CaseInfo>((cursor) async {
    final p = await CaseService.instance.list(status: widget.activeOnly ? 'active' : 'all', q: q.text, sort: 'nextHearing', cursor: cursor);
    return (p.items, p.nextCursor);
  });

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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(title: widget.title),
        body: ListenableBuilder(
          listenable: pager,
          builder: (context, _) => NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 300) pager.more();
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xl),
              children: [
                AppField(
                  label: 'Search',
                  controller: q,
                  hint: 'Party, case no., CNR or client',
                  prefix: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 300), () => pager.load(reset: true));
                  },
                ),
                const SizedBox(height: Space.sm),
                if (widget.allowNone)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('No case', style: AppText.titleSm.copyWith(color: AppColors.ink2)),
                    trailing: widget.selectedId == null ? const Icon(LucideIcons.check, color: AppColors.green, size: 18) : null,
                    onTap: () => Navigator.of(context).pop(noCase),
                  ),
                for (final c in pager.items) ...[
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.title, style: AppText.titleSm),
                    subtitle: Text([?c.caseNo, ?c.court?.name, if (c.disposed) 'Disposed'].join(' · '), style: AppText.caption),
                    trailing: c.id == widget.selectedId ? const Icon(LucideIcons.check, color: AppColors.green, size: 18) : null,
                    onTap: () => Navigator.of(context).pop(c),
                  ),
                ],
                if (pager.error != null) ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true)),
                if (pager.loading) const LoadingBlock(),
                if (pager.loaded && pager.items.isEmpty) Padding(padding: const EdgeInsets.all(Space.lg), child: Text('No cases match.', textAlign: TextAlign.center, style: AppText.bodySm)),
              ],
            ),
          ),
        ),
      );
}
