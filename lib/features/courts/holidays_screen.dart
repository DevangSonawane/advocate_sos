import '../../core/ui.dart';
import '../../data/api/court_service.dart';
import 'court_detail_screen.dart' show HolidayRow;
import 'court_picker.dart';

/// Holidays calendar (`GET /v1/holidays?from=&to=&state=` or `courtId=`).
/// Without a state or court only national holidays come back.
class HolidaysScreen extends StatefulWidget {
  const HolidaysScreen({super.key, this.initialState = 'Maharashtra'});
  final String? initialState;
  @override
  State<HolidaysScreen> createState() => _HolidaysScreenState();
}

class _HolidaysScreenState extends State<HolidaysScreen> {
  late String? state = widget.initialState;
  Court? court;
  int year = Fmt.todayIst().year;

  /// Quarters keep each request well inside the 366-day limit.
  int quarter = (Fmt.todayIst().month - 1) ~/ 3;
  late Future<List<Holiday>> _future = _load();

  (String, String) get range {
    final from = DateTime(year, quarter * 3 + 1);
    final to = DateTime(year, quarter * 3 + 4, 0);
    return (Fmt.ymd(from), Fmt.ymd(to));
  }

  Future<List<Holiday>> _load() {
    final (from, to) = range;
    return CourtService.instance.holidays(from: from, to: to, state: court == null ? state : null, courtId: court?.id);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    const quarters = ['Jan–Mar', 'Apr–Jun', 'Jul–Sep', 'Oct–Dec'];
    return Scaffold(
      appBar: const TopBar(title: 'Court holidays'),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
            child: Row(children: [
              CircleIconButton(LucideIcons.chevronLeft, size: 36, onTap: () {
                year--;
                _reload();
              }),
              Expanded(child: Center(child: Text('$year', style: AppText.h3))),
              CircleIconButton(LucideIcons.chevronRight, size: 36, onTap: () {
                year++;
                _reload();
              }),
            ]),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Segmented(items: quarters, index: quarter, onChanged: (i) {
              quarter = i;
              _reload();
            }),
          ),
          const SizedBox(height: Space.md),
          ChipRow(
            labels: const ['National', 'Maharashtra', 'Goa', 'One court'],
            selected: court != null ? 3 : (state == null ? 0 : (state == 'Goa' ? 2 : 1)),
            onSelect: (i) async {
              if (i == 3) {
                final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id), fullscreen: true);
                if (c == null || !mounted) return;
                court = c;
              } else {
                court = null;
                state = const [null, 'Maharashtra', 'Goa'][i];
              }
              _reload();
            },
          ),
          if (court != null) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0), child: Text(court!.name, style: AppText.caption)),
          const SizedBox(height: Space.md),
          FutureBuilder<List<Holiday>>(
            future: _future,
            builder: (context, snap) {
              if (snap.hasError) return ErrorBlock(error: snap.error!, onRetry: _reload);
              if (!snap.hasData) return const LoadingBlock();
              if (snap.data!.isEmpty) {
                return EmptyBlock(court != null ? 'Holiday list not available yet for this court.' : 'No holidays loaded for this period yet.', icon: LucideIcons.calendarX2);
              }
              return GroupedList(children: [for (final h in snap.data!) HolidayRow(h: h)]);
            },
          ),
        ],
      ),
    );
  }
}
