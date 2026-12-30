import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/court_service.dart';
import 'court_detail_screen.dart';
import 'court_picker.dart';
import 'holidays_screen.dart';
import 'live_links.dart';

/// Courts list with filters (`GET /v1/courts?q=&state=&district=&kind=&highCourtId=`).
class CourtsScreen extends StatefulWidget {
  const CourtsScreen({super.key});
  @override
  State<CourtsScreen> createState() => _CourtsScreenState();
}

class _CourtsScreenState extends State<CourtsScreen> {
  final q = TextEditingController();
  final scroll = ScrollController();
  final items = <Court>[];
  String? cursor;
  bool loading = false;
  Object? error;
  Timer? _debounce;
  int _seq = 0;

  String? state;
  String? district;
  final kinds = <String>{};
  Court? highCourt;
  bool liveOnly = false;

  int get filterCount => [state, district, highCourt].where((x) => x != null).length + (kinds.isEmpty ? 0 : 1) + (liveOnly ? 1 : 0);

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 && cursor != null && !loading) _load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    final seq = ++_seq;
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        items.clear();
        cursor = null;
      }
    });
    try {
      final (page, next) = await CourtService.instance.courts(
        q: q.text,
        state: state,
        district: district,
        kinds: kinds.toList(),
        highCourtId: highCourt?.id,
        liveOnly: liveOnly,
        cursor: reset ? null : cursor,
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        items.addAll(page);
        cursor = next;
      });
    } catch (e) {
      if (mounted && seq == _seq) setState(() => error = e);
    } finally {
      if (mounted && seq == _seq) setState(() => loading = false);
    }
  }

  Future<void> _filters() async {
    final stateC = TextEditingController(text: state);
    final districtC = TextEditingController(text: district);
    final picked = {...kinds};
    var hc = highCourt;
    var live = liveOnly;
    final apply = await showAppSheet<bool>(
      context,
      title: 'Filter courts',
      child: StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'State', controller: stateC, hint: 'e.g. Maharashtra'),
            const SizedBox(height: Space.md),
            AppField(label: 'District', controller: districtC, hint: 'e.g. Pune'),
            const SizedBox(height: Space.md),
            Text('Kind', style: AppText.label.copyWith(color: AppColors.ink2)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in courtKinds.entries)
                ChoiceChipX(e.value, selected: picked.contains(e.key), onTap: () => set(() => picked.contains(e.key) ? picked.remove(e.key) : picked.add(e.key))),
            ]),
            const SizedBox(height: Space.md),
            SelectField(
              label: 'Under High Court',
              value: hc?.name ?? 'Any',
              leading: LucideIcons.landmark,
              onTap: () async {
                final c = await showPageSheet<Court>(ctx, const CourtPickerScreen(title: 'High Court', kinds: ['high_court'], allowNone: true));
                if (c != null) set(() => hc = c.id.isEmpty ? null : c);
              },
            ),
            const SizedBox(height: Space.sm),
            CheckRow(value: live, label: 'Only courts with live links', onChanged: (v) => set(() => live = v)),
            const SizedBox(height: Space.lg),
            AppButton('Show courts', onTap: () => Navigator.of(ctx).pop(true)),
            const SizedBox(height: Space.xs),
            AppButton('Clear filters', tone: ButtonTone.ghost, onTap: () {
              stateC.clear();
              districtC.clear();
              picked.clear();
              hc = null;
              live = false;
              Navigator.of(ctx).pop(true);
            }),
          ]),
        ),
      ),
    );
    if (apply != true || !mounted) return;
    setState(() {
      state = stateC.text.trim().isEmpty ? null : stateC.text.trim();
      district = districtC.text.trim().isEmpty ? null : districtC.text.trim();
      kinds
        ..clear()
        ..addAll(picked);
      highCourt = hc;
      liveOnly = live;
    });
    _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(title: 'Courts', actions: [
        CircleIconButton(LucideIcons.calendarX2, onTap: () => push(context, const HolidaysScreen())),
        CircleIconButton(LucideIcons.slidersHorizontal, badge: filterCount > 0, onTap: _filters),
      ]),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView.separated(
          controller: scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(0, Space.sm, 0, pageBottom(context)),
          itemCount: items.length + 2,
          separatorBuilder: (_, i) => i == 0 ? const SizedBox(height: Space.sm) : const Padding(padding: EdgeInsets.symmetric(horizontal: Space.gutter), child: Divider(height: 1)),
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: AppField(
                  label: 'Search',
                  controller: q,
                  hint: 'Court, city, district or state',
                  prefix: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 300), () => _load(reset: true));
                  },
                ),
              );
            }
            if (i == items.length + 1) {
              if (error != null) return ErrorBlock(error: error!, onRetry: () => _load(reset: items.isEmpty));
              if (loading) return const LoadingBlock();
              if (items.isEmpty) return const Padding(padding: EdgeInsets.only(top: Space.md), child: EmptyBlock('No courts match these filters.', icon: LucideIcons.landmark));
              return const SizedBox(height: Space.md);
            }
            final c = items[i - 1];
            return ListRow(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: 12),
              leading: const IconTile(LucideIcons.landmark),
              title: c.name,
              subtitle: [c.kindLabel, if (c.place.isNotEmpty) c.place, if (c.highCourt != null) c.highCourt!.name].join(' · '),
              trailing: c.isLive ? LiveButton(c) : null,
              onTap: () => push(context, CourtDetailScreen(courtId: c.id, initialName: c.name, hasJudgeData: c.hasJudgeData)),
            );
          },
        ),
      ),
    );
  }
}
