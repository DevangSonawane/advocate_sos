import '../../core/ui.dart';
import '../../data/api/advocate_service.dart' show practiceAreas;
import '../../data/api/court_service.dart';
import '../../data/api/nearby_service.dart';
import '../courts/court_picker.dart';

String practiceLabel(String code) => practiceAreas[code] ?? (code.isEmpty ? code : '${code[0].toUpperCase()}${code.substring(1)}');

/// One advocate in Nearby / search. Shows the area text and a rounded
/// distance only, never a position. No distance chip for area-only results.
class AdvocateTile extends StatelessWidget {
  const AdvocateTile({super.key, required this.a, this.onTap});
  final AdvocateCard a;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Avatar(a.name, size: 48, verified: a.verified, photoUrl: a.photoUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(a.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (a.available) ...[const SizedBox(width: 6), const Pill('Available', tone: Tone.green, dot: true)],
              ]),
              const SizedBox(height: 3),
              Text(
                [
                  if (a.practiceAreas.isNotEmpty) a.practiceAreas.take(2).map(practiceLabel).join(', '),
                  if (a.yearsAtBar != null) '${a.yearsAtBar} yrs',
                ].join(' · '),
                style: AppText.bodySm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Row(children: [
                const Icon(LucideIcons.mapPin, size: 12, color: AppColors.ink3),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    [if (a.area != null) a.area!, if (a.primaryCourt != null) a.primaryCourt!.name].join(' · '),
                    style: AppText.caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            ]),
          ),
          if (a.distanceKm != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(Radii.pill)),
              child: Text(kmLabel(a.distanceKm!), style: AppText.label.copyWith(fontSize: 12)),
            ),
          ],
        ]),
      );
}

/// Practice areas, court and language. Returns the new filters (the name
/// `q` is kept as is).
Future<AdvocateFilters?> editAdvocateFilters(BuildContext context, AdvocateFilters f, {Court? court}) =>
    showAppSheet<AdvocateFilters>(context, title: 'Filters', child: _FilterSheet(initial: f, court: court));

/// The court picked in the filter sheet, kept for its name.
Court? lastFilterCourt;

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, this.court});
  final AdvocateFilters initial;
  final Court? court;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final areas = {...widget.initial.practiceAreas};
  late Court? court = widget.court ?? (widget.initial.courtId == null ? null : lastFilterCourt);
  late final lang = TextEditingController(text: widget.initial.language);

  @override
  void dispose() {
    lang.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Practice area', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in practiceAreas.entries)
              ChoiceChipX(e.value, selected: areas.contains(e.key), onTap: () => setState(() => areas.contains(e.key) ? areas.remove(e.key) : areas.add(e.key))),
          ]),
          const SizedBox(height: Space.md),
          SelectField(
            label: 'Court',
            value: court?.name ?? 'Any court',
            onTap: () async {
              final c = await push<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id, allowNone: true));
              if (c != null) setState(() => court = c.id.isEmpty ? null : c);
            },
          ),
          const SizedBox(height: Space.sm),
          AppField(label: 'Language', hint: 'e.g. Marathi', controller: lang),
          const SizedBox(height: Space.md),
          Row(children: [
            Expanded(
              child: AppButton('Clear', tone: ButtonTone.secondary, onTap: () {
                lastFilterCourt = null;
                Navigator.of(context).pop(AdvocateFilters(q: widget.initial.q));
              }),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: AppButton('Apply', onTap: () {
                lastFilterCourt = court;
                Navigator.of(context).pop(AdvocateFilters(
                  q: widget.initial.q,
                  practiceAreas: [for (final k in practiceAreas.keys) if (areas.contains(k)) k],
                  courtId: court?.id,
                  language: lang.text.trim().length >= 2 ? lang.text.trim() : null,
                ));
              }),
            ),
          ]),
        ]),
      );
}
