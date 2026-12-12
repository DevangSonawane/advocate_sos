import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../cases/cases_screen.dart' show relativeDay;

class ProxyScreen extends StatelessWidget {
  const ProxyScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(appBar: TopBar(title: 'Proxy counsel'), body: ProxyView());
}

/// Proxy Counsel & Appearance Delegation.
class ProxyView extends StatefulWidget {
  const ProxyView({super.key});
  @override
  State<ProxyView> createState() => _ProxyViewState();
}

class _ProxyViewState extends State<ProxyView> {
  int seg = 0;
  @override
  Widget build(BuildContext context) {
    final open = Mock.proxyRequests.where((r) => r.status == ProxyStatus.open).toList();
    final mine = Mock.proxyRequests.where((r) => r.status != ProxyStatus.open).toList();
    return ListView(
      padding: const EdgeInsets.only(top: Space.xs, bottom: Space.dock),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: AppCard(
            color: AppColors.navy,
            borderColor: null,
            onTap: () => push(context, const ProxyRequestScreen(), fullscreen: true),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Can\'t make it to court?', style: AppText.title.copyWith(color: Colors.white)),
                  const SizedBox(height: 4),
                  Text('Ask a verified advocate nearby to take a pass-over or appearance.', style: AppText.caption.copyWith(color: Colors.white70)),
                ]),
              ),
              const SizedBox(width: 12),
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: const Icon(LucideIcons.plus, size: 18, color: AppColors.navy),
              ),
            ]),
          ),
        ),
        const SizedBox(height: Space.md),
        ChipRow(labels: const ['Requests near you', 'Accepted by you'], counts: [open.length, mine.length], selected: seg, onSelect: (i) => setState(() => seg = i)),
        const SizedBox(height: Space.md),
        for (final r in seg == 0 ? open : mine)
          Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: ProxyCard(r: r)),
        const SizedBox(height: Space.xs),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Space.gutter),
          child: NoteBox('Fees are settled directly between advocates.'),
        ),
      ],
    );
  }
}

class ProxyCard extends StatelessWidget {
  const ProxyCard({super.key, required this.r, this.compact = false});
  final ProxyRequest r;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accepted = r.status == ProxyStatus.accepted;
    return AppCard(
      onTap: () => _detail(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(r.by, size: 32, verified: true),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.by, style: AppText.label, overflow: TextOverflow.ellipsis),
              Text('${r.distanceKm} km away', style: AppText.caption),
            ]),
          ),
          r.fee == null ? const Pill('Mutual favour', tone: Tone.navy) : Pill(inr(r.fee!), tone: Tone.brass),
        ]),
        const SizedBox(height: 12),
        Text(r.purpose, style: AppText.titleSm, maxLines: compact ? 1 : 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 6),
        Row(children: [
          const Icon(LucideIcons.landmark, size: 13, color: AppColors.ink3),
          const SizedBox(width: 6),
          Expanded(child: Text(r.court, style: AppText.caption, overflow: TextOverflow.ellipsis)),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          const Icon(LucideIcons.clock, size: 13, color: AppColors.ink3),
          const SizedBox(width: 6),
          Text('${relativeDay(r.when)}, ${DateFormat('h:mm a').format(r.when)}${r.item != null ? ' · ${r.item}' : ''}', style: AppText.caption),
          if (accepted) ...[const Spacer(), const Pill('Accepted', tone: Tone.green)],
        ]),
      ]),
    );
  }

  void _detail(BuildContext context) => showAppSheet(
        context,
        title: r.purpose,
        subtitle: 'Requested by ${r.by}',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
              child: Column(children: [
                KeyValue('Court', r.court),
                KeyValue('When', '${relativeDay(r.when)}, ${DateFormat('h:mm a').format(r.when)}'),
                KeyValue('Matter', r.matter),
                if (r.item != null) KeyValue('Board', r.item!),
                KeyValue('Arrangement', r.fee == null ? 'Mutual favour' : 'Fee · ${inr(r.fee!)}'),
              ]),
            ),
            const SizedBox(height: Space.lg),
            if (r.status == ProxyStatus.open)
              Row(children: [
                Expanded(child: AppButton('Message', tone: ButtonTone.secondary, icon: LucideIcons.messageCircle, onTap: () => Navigator.of(context).pop())),
                const SizedBox(width: Space.sm),
                Expanded(child: AppButton('Accept', icon: LucideIcons.check, onTap: () {
                  Navigator.of(context).pop();
                  showToast(context, 'Accepted. ${r.by} has been notified.');
                })),
              ])
            else
              AppButton('Mark as completed', onTap: () => Navigator.of(context).pop()),
          ]),
        ),
      );
}

class ProxyRequestScreen extends StatefulWidget {
  const ProxyRequestScreen({super.key});
  @override
  State<ProxyRequestScreen> createState() => _ProxyRequestScreenState();
}

class _ProxyRequestScreenState extends State<ProxyRequestScreen> {
  int kind = 0;
  int arrangement = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(title: 'Request a proxy', showBack: false, actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          Text('What do you need?', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Segmented(items: const ['Pass-over', 'Appearance', 'Mention'], index: kind, onChanged: (i) => setState(() => kind = i)),
          const SizedBox(height: Space.lg),
          const SelectField(label: 'Matter from your diary', value: 'Patwardhan v. Patwardhan · RCS 412/2024', leading: LucideIcons.briefcase),
          const SizedBox(height: Space.md),
          const SelectField(label: 'Court', value: 'Civil Judge Sr. Div., Pune · Room 4', leading: LucideIcons.landmark),
          const SizedBox(height: Space.md),
          const Row(children: [
            Expanded(child: SelectField(label: 'Date', value: 'Thu, 10 Dec', icon: LucideIcons.calendar)),
            SizedBox(width: Space.sm),
            Expanded(child: SelectField(label: 'Time', value: '2:30 PM', icon: LucideIcons.clock)),
          ]),
          const SizedBox(height: Space.md),
          const AppField(label: 'Instructions', hint: 'What should the proxy say or seek?', maxLines: 3, initial: 'Seek a short date; cross-examination of PW-2 to continue. Counsel engaged in the High Court.'),
          const SizedBox(height: Space.lg),
          Text('Arrangement', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Option(title: 'Mutual favour', sub: 'No fee', on: arrangement == 0, onTap: () => setState(() => arrangement = 0))),
            const SizedBox(width: Space.sm),
            Expanded(child: _Option(title: 'Stated fee', sub: '₹1,500', on: arrangement == 1, onTap: () => setState(() => arrangement = 1))),
          ]),
          const SizedBox(height: Space.lg),
          const SelectField(label: 'Send to', value: 'Verified advocates within 2 km of this court', leading: LucideIcons.radar),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton('Post request', onTap: () {
          Navigator.of(context).pop();
          showToast(context, 'Request sent to 23 advocates nearby');
        }),
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.title, required this.sub, required this.on, required this.onTap});
  final String title;
  final String sub;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: Radii.rMd,
            border: Border.all(color: on ? AppColors.navy : AppColors.line, width: on ? 1.5 : 1),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppText.titleSm),
                Text(sub, style: AppText.caption),
              ]),
            ),
            Icon(on ? LucideIcons.circleCheck : LucideIcons.circle, size: 18, color: on ? AppColors.ink : AppColors.ink4),
          ]),
        ),
      );
}
