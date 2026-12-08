import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';

/// Auto-generated incident report.
class IncidentReportScreen extends StatelessWidget {
  const IncidentReportScreen({super.key, required this.incident});
  final Incident incident;

  @override
  Widget build(BuildContext context) {
    final i = incident;
    final t = i.date;
    String at(int m) => DateFormat('h:mm a').format(t.add(Duration(minutes: m)));
    final timeline = [
      (at(0), 'SOS raised', 'Category ${i.category} · countdown completed'),
      (at(0), 'Alerted 8 advocates within 2 km', '5 trusted contacts notified by push and SMS'),
      (at(1), 'Adv. Rohan Deshpande accepted', '0.8 km away'),
      (at(2), 'Expanded to 5 km band', '4 more advocates alerted'),
      (at(7), 'Adv. Rohan Deshpande reached', 'Confirmed on location'),
      (at(10), 'Bar Association informed', 'Secretary acknowledged'),
      (at(42), 'Marked safe by you', 'Live location sharing stopped'),
    ];

    return Scaffold(
      appBar: TopBar(title: i.id, actions: [CircleIconButton(LucideIcons.share, onTap: () => showToast(context, 'Report PDF ready to share'))]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          PageHeading(
            'Incident report',
            eyebrow: DateFormat('EEEE, d MMMM y').format(t),
          ),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Row(children: [
              _Stat(value: i.duration, label: 'Duration'),
              _Stat(value: '${i.responders}', label: 'Responders'),
              const _Stat(value: '7 min', label: 'First arrival'),
            ]),
          ),
          const SectionHeader('Summary'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
              child: Column(children: [
                KeyValue('Category', i.category == 'A' ? 'A · Immediate (30 min)' : 'B · Can wait (1 h+)'),
                KeyValue('Location', i.place),
                const KeyValue('Coordinates', '18.5308° N, 73.8475° E', mono: true),
                KeyValue('Outcome', i.outcome, valueColor: AppColors.green),
              ]),
            ),
          ),
          const SectionHeader('Timeline'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Column(children: [
                for (var k = 0; k < timeline.length; k++)
                  IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 64, child: Text(timeline[k].$1, style: AppText.caption.copyWith(color: AppColors.ink2))),
                      Column(children: [
                        Container(
                          width: 9,
                          height: 9,
                          margin: const EdgeInsets.only(top: 3),
                          decoration: BoxDecoration(color: k == 0 ? AppColors.oxblood : (k == timeline.length - 1 ? AppColors.green : AppColors.ink3), shape: BoxShape.circle),
                        ),
                        if (k < timeline.length - 1) Expanded(child: Container(width: 1, color: AppColors.line, margin: const EdgeInsets.symmetric(vertical: 3))),
                      ]),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(timeline[k].$2, style: AppText.label),
                            const SizedBox(height: 2),
                            Text(timeline[k].$3, style: AppText.caption),
                          ]),
                        ),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
          const SectionHeader('Responders'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var k = 0; k < Mock.responders.length; k++) ...[
                  if (k > 0) const Hairline(indent: 64),
                  ListRow(
                    leading: Avatar(Mock.responders[k].name, size: 36, verified: true),
                    title: Mock.responders[k].name,
                    subtitle: Mock.responders[k].court,
                    trailing: Text('${Mock.responders[k].distanceKm} km', style: AppText.caption),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: Space.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Column(children: [
              AppButton('Download PDF report', icon: LucideIcons.download, tone: ButtonTone.secondary, onTap: () => showToast(context, 'Saved to Files')),
              const SizedBox(height: Space.xs),
              AppButton('Report as false alert', tone: ButtonTone.ghost, onTap: () => showToast(context, 'Sent to admins for review', icon: LucideIcons.flag)),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: AppText.numeral(24)),
            const SizedBox(height: 6),
            Text(label, style: AppText.caption),
          ]),
        ),
      );
}
