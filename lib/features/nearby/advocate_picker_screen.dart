import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import 'nearby_widgets.dart';

/// Pick a verified advocate (`GET /v1/advocates/search`), e.g. to refer a
/// lead. Never lists yourself. Pops the [AdvocateCard].
class AdvocatePickerScreen extends StatefulWidget {
  const AdvocatePickerScreen({super.key, this.title = 'Pick an advocate'});
  final String title;
  @override
  State<AdvocatePickerScreen> createState() => _AdvocatePickerScreenState();
}

class _AdvocatePickerScreenState extends State<AdvocatePickerScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  String? query;
  late final pager = Pager<AdvocateCard>((c) async {
    final (items, next) = await NearbyService.instance.search(filters: AdvocateFilters(q: query), cursor: c);
    final me = Session.instance.user?.id;
    return ([for (final a in items) if (a.id != me) a], next);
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

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final t = v.trim();
      final next = t.length >= 2 ? t : null;
      if (next == query) return;
      query = next;
      pager.load(reset: true);
    });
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
            child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.md),
                child: SearchField(hint: 'Advocate name', controller: q, onChanged: _changed, autofocus: true),
              ),
              if (pager.items.isEmpty && pager.error != null)
                ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
              else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                const LoadingBlock()
              else if (pager.items.isEmpty)
                const EmptyBlock('No verified advocates found', icon: LucideIcons.userSearch)
              else
                for (final a in pager.items)
                  Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: AdvocateTile(a: a, onTap: () => Navigator.of(context).pop(a))),
              if (pager.loading && pager.items.isNotEmpty) const LoadingBlock(),
            ]),
          ),
        ),
      );
}
