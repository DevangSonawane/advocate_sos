import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_service.dart';
import 'court_requests_screen.dart';
import 'live_links.dart';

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
  bool liveOnly = false;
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
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _load(reset: true));
  }

  Future<void> _notListed() async {
    final r = await push<CourtRequest>(context, CourtRequestScreen(name: q.text.trim().isEmpty ? null : q.text.trim()));
    if (r != null && mounted) _mine();
  }

  Future<void> _mine() async {
    final c = await push<Court>(context, const MyCourtRequestsScreen(pick: true));
    if (c != null && mounted) Navigator.of(context).pop(c);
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
      final (page, next) = await CourtService.instance.courts(q: q.text, kinds: widget.kinds, liveOnly: liveOnly, cursor: reset ? null : cursor);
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
          child: AppField(label: 'Search', controller: q, hint: 'Court, city, district or state', helper: q.text.trim().length == 1 ? 'Type at least 2 letters.' : null, onChanged: _onQuery, prefix: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xs),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ChoiceChipX('Live only', icon: LucideIcons.tv, selected: liveOnly, onTap: () {
              liveOnly = !liveOnly;
              _load(reset: true);
            }),
          ),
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
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.lg),
                  child: Column(children: [
                    if (items.isEmpty) ...[Text(q.text.isEmpty ? (liveOnly ? 'No courts with live links.' : 'No courts yet.') : 'No courts match "${q.text}".', textAlign: TextAlign.center, style: AppText.bodySm), const SizedBox(height: Space.md)],
                    AppButton('Court not listed?', compact: true, expand: false, tone: ButtonTone.secondary, onTap: _notListed),
                    const SizedBox(height: Space.sm),
                    TextLink('My court requests', onTap: _mine),
                  ]),
                );
              }
              final c = items[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.name, style: AppText.titleSm),
                subtitle: Text([c.kindLabel, if (c.place.isNotEmpty) c.place].join(' · '), style: AppText.caption),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (c.isLive) LiveButton(c),
                  if (c.id == widget.selectedId) const Padding(padding: EdgeInsets.only(left: 8), child: Icon(LucideIcons.check, color: AppColors.green, size: 18)),
                ]),
                onTap: () => Navigator.of(context).pop(c),
              );
            },
          ),
        ),
      ]),
    );
  }
}
