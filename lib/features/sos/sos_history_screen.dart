import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import 'incident_report_screen.dart';

class SosHistoryScreen extends StatelessWidget {
  const SosHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('SOS history', subtitle: 'Alerts you raised, and alerts you responded to.'),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Row(children: const [
              _Count('3', 'Raised'),
              SizedBox(width: 8),
              _Count('9', 'Responded'),
              SizedBox(width: 8),
              _Count('11 min', 'Avg. arrival'),
            ]),
          ),
          const SectionHeader('Raised by you'),
          for (final i in Mock.incidents)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: AppCard(
                onTap: i.falseAlert ? null : () => push(context, IncidentReportScreen(incident: i)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 44,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(10)),
                    child: Column(children: [
                      Text(DateFormat('MMM').format(i.date).toUpperCase(), style: AppText.overline.copyWith(fontSize: 9.5)),
                      Text(DateFormat('d').format(i.date), style: AppText.numeral(20)),
                    ]),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(i.place, style: AppText.titleSm)),
                        Pill('Cat. ${i.category}', tone: i.category == 'A' ? Tone.red : Tone.amber),
                      ]),
                      const SizedBox(height: 4),
                      Text('${i.id} · ${DateFormat('h:mm a').format(i.date)}', style: AppText.caption),
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(i.falseAlert ? LucideIcons.circleX : LucideIcons.circleCheck, size: 14, color: i.falseAlert ? AppColors.ink3 : AppColors.green),
                        const SizedBox(width: 6),
                        Text(i.outcome, style: AppText.caption.copyWith(color: AppColors.ink2)),
                        if (!i.falseAlert) Text('  ·  ${i.responders} responders · ${i.duration}', style: AppText.caption),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.v, this.l);
  final String v;
  final String l;
  @override
  Widget build(BuildContext context) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: AppText.numeral(24)),
            const SizedBox(height: 6),
            Text(l, style: AppText.caption),
          ]),
        ),
      );
}
