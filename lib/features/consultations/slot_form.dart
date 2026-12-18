import '../../core/ui.dart';
import '../../data/api/lead_service.dart' show consultationModes;

/// A consultation time: the instant, length, mode and place.
typedef Slot = ({DateTime startsAt, int durationMin, String mode, String? place});

/// A future IST date and time picked by the user, as an instant.
Future<DateTime?> pickFuture(BuildContext context, {DateTime? initial}) async {
  final start = initial == null ? null : Fmt.toIst(initial);
  final d = await pickDay(context, initial: start ?? Fmt.todayIst(), first: Fmt.todayIst(), last: Fmt.todayIst().add(const Duration(days: 365)));
  if (d == null || !context.mounted) return null;
  final t = await pickTime(context, initial: start == null ? null : TimeOfDay(hour: start.hour, minute: start.minute));
  if (t == null) return null;
  return Fmt.fromIst(DateTime(d.year, d.month, d.day, t.hour, t.minute));
}

/// Asks for a time. Null when dismissed.
Future<Slot?> askSlot(BuildContext context, {required String title, String? subtitle, required String action, Slot? initial, String? mode, DateTime? suggested}) =>
    showAppSheet<Slot>(context, title: title, subtitle: subtitle, child: _SlotForm(action: action, initial: initial, mode: mode, suggested: suggested));

class _SlotForm extends StatefulWidget {
  const _SlotForm({required this.action, this.initial, this.mode, this.suggested});
  final String action;
  final Slot? initial;
  final String? mode;
  final DateTime? suggested;
  @override
  State<_SlotForm> createState() => _SlotFormState();
}

class _SlotFormState extends State<_SlotForm> {
  static const _lengths = [15, 30, 45, 60];
  late DateTime? when = widget.initial?.startsAt ?? (widget.suggested != null && widget.suggested!.isAfter(DateTime.now()) ? widget.suggested : null);
  late int duration = widget.initial?.durationMin ?? 30;
  late String mode = widget.initial?.mode ?? (consultationModes.containsKey(widget.mode) ? widget.mode! : 'in_person');
  late final place = TextEditingController(text: widget.initial?.place);
  String? err;

  @override
  void dispose() {
    place.dispose();
    super.dispose();
  }

  void _done() {
    final w = when;
    if (w == null || !w.isAfter(DateTime.now())) return setState(() => err = 'Pick a time in the future.');
    Navigator.of(context).pop((startsAt: w, durationMin: duration, mode: mode, place: mode == 'in_person' ? place.text : null));
  }

  @override
  Widget build(BuildContext context) {
    final lengths = {..._lengths, duration}.toList()..sort();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectField(
          label: 'When',
          value: when == null ? 'Pick a date and time' : Fmt.when(when!),
          icon: LucideIcons.calendar,
          onTap: () async {
            final w = await pickFuture(context, initial: when);
            if (w != null && mounted) {
              setState(() {
                when = w;
                err = null;
              });
            }
          },
        ),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(err!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
        const SizedBox(height: Space.md),
        Text('Length', style: AppText.label),
        const SizedBox(height: Space.xs),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final l in lengths) ChoiceChipX(l == 60 ? '1 h' : '$l min', selected: duration == l, onTap: () => setState(() => duration = l))]),
        const SizedBox(height: Space.md),
        Text('Mode', style: AppText.label),
        const SizedBox(height: Space.xs),
        Segmented(items: consultationModes.values.toList(), index: consultationModes.keys.toList().indexOf(mode), onChanged: (i) => setState(() => mode = consultationModes.keys.elementAt(i))),
        if (mode == 'in_person') ...[
          const SizedBox(height: Space.md),
          AppField(label: 'Place (optional)', controller: place, hint: 'e.g. Chamber, Shivajinagar'),
        ],
        const SizedBox(height: Space.md),
        AppButton(widget.action, onTap: _done),
      ]),
    );
  }
}

/// An optional reason (shown to the other person in the app, never in a
/// push). Null when dismissed, '' when left empty.
Future<String?> askReason(BuildContext context, {required String title, required String subtitle, required String action}) {
  final c = TextEditingController();
  return showAppSheet<String>(
    context,
    title: title,
    subtitle: subtitle,
    child: Builder(
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppField(label: 'Reason (optional)', controller: c, maxLines: 2),
          const SizedBox(height: Space.md),
          AppButton(action, tone: ButtonTone.danger, onTap: () => Navigator.of(ctx).pop(c.text.trim())),
        ]),
      ),
    ),
  );
}

/// Picks one of [reasons] with an optional note, for every Report sheet.
Future<(String, String)?> askReport(BuildContext context, {required String title, required Map<String, String> reasons}) {
  final c = TextEditingController();
  var picked = reasons.keys.first;
  return showAppSheet<(String, String)>(
    context,
    title: title,
    subtitle: 'A moderator will look at it. They won\'t be told who reported it.',
    child: StatefulBuilder(
      builder: (ctx, set) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in reasons.entries) ChoiceChipX(e.value, selected: picked == e.key, onTap: () => set(() => picked = e.key))]),
          const SizedBox(height: Space.md),
          AppField(label: 'Anything else? (optional)', controller: c, maxLines: 2),
          const SizedBox(height: Space.md),
          AppButton('Report', tone: ButtonTone.danger, onTap: () => Navigator.of(ctx).pop((picked, c.text.trim()))),
        ]),
      ),
    ),
  );
}
