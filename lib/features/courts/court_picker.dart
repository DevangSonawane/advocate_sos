import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_service.dart';

/// "No court" picked in a picker that allows clearing.
const noCourt = Court(id: '', name: 'No court');

/// Searchable list of active courts (`GET /v1/courts`), A→Z, paged. Search
/// waits 300 ms after the last key; answers to older searches are dropped.
/// Pops with the chosen [Court], or [noCourt] when [allowNone] and cleared.
class CourtPickerScreen extends StatefulWidget {
  const CourtPickerScreen({super.key, this.selectedId, this.title = 'Primary court', this.kinds = const [], this.allowNone = false});
  final String? selectedId;
  final String title;

  /// Only these court kinds (e.g. `high_court`).
  final List<String> kinds;
  final bool allowNone;
  @override
  State<CourtPickerScreen> createState() => _CourtPickerScreenState();
}

class _CourtPickerScreenState extends State<CourtPickerScreen> {
  final q = TextEditingController();
  final scroll = ScrollController();
  final items = <Court>[];
  String? cursor;
  bool loading = false;
  bool more = true;
  ApiException? error;
  Timer? _debounce;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 && more && !loading) _load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _onQuery(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    final seq = ++_seq;
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        items.clear();
        cursor = null;
        more = true;
      }
    });
    try {
      final (page, next) = await CourtService.instance.courts(q: q.text, kinds: widget.kinds, cursor: reset ? null : cursor);
      if (!mounted || seq != _seq) return;
      setState(() {
        items.addAll(page);
        cursor = next;
        more = next != null;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => error = e);
    } finally {
      if (mounted && seq == _seq) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(title: widget.title),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm),
          child: AppField(label: 'Search', controller: q, hint: 'Court, city, district or state', onChanged: _onQuery, prefix: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3)),
        ),
        Expanded(
          child: ListView.separated(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
            itemCount: items.length + 1 + (widget.allowNone ? 1 : 0),
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              if (widget.allowNone) {
                if (i == 0) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('No court', style: AppText.titleSm.copyWith(color: AppColors.ink2)),
                    trailing: widget.selectedId == null ? const Icon(LucideIcons.check, color: AppColors.green, size: 18) : null,
                    onTap: () => Navigator.of(context).pop(noCourt),
                  );
                }
                i--;
              }
              if (i == items.length) {
                if (error != null) return Padding(padding: const EdgeInsets.all(Space.md), child: NoteBox(apiErrorText(error!), icon: LucideIcons.circleAlert));
                if (loading) return const LoadingBlock(padding: EdgeInsets.all(Space.lg));
                if (items.isEmpty) return Padding(padding: const EdgeInsets.all(Space.lg), child: Text(q.text.isEmpty ? 'No courts yet.' : 'No courts match "${q.text}".', textAlign: TextAlign.center, style: AppText.bodySm));
                return const SizedBox(height: Space.md);
              }
              final c = items[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.name, style: AppText.titleSm),
                subtitle: Text([c.kindLabel, if (c.place.isNotEmpty) c.place].join(' · '), style: AppText.caption),
                trailing: c.id == widget.selectedId ? const Icon(LucideIcons.check, color: AppColors.green, size: 18) : null,
                onTap: () => Navigator.of(context).pop(c),
              );
            },
          ),
        ),
      ]),
    );
  }
}
