import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';

/// Manually managed blog & legal updates.
class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key});
  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  int filter = 0;
  @override
  Widget build(BuildContext context) {
    final lead = Mock.updates.first;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Legal updates', subtitle: 'Edited by the AdvocateSOS desk and your Bar Association.'),
          const SizedBox(height: Space.md),
          ChipRow(labels: const ['All', 'Supreme Court', 'High Court', 'New Criminal Laws', 'Practice'], selected: filter, onSelect: (i) => setState(() => filter = i)),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Pressable(
              onTap: () => push(context, ArticleScreen(u: lead)),
              scale: 0.99,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  height: 170,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: AppColors.navy, borderRadius: Radii.rLg),
                  child: Stack(children: [
                    Positioned.fill(child: Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover)),
                    Positioned(right: 18, top: 14, bottom: 14, child: Opacity(opacity: 0.85, child: Image.asset('assets/images/scales.png'))),
                    Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: Align(alignment: Alignment.bottomLeft, child: Text('SUPREME COURT', style: AppText.overline.copyWith(color: AppColors.brass))),
                    ),
                  ]),
                ),
                const SizedBox(height: Space.md),
                Text(lead.title, style: AppText.h2),
                const SizedBox(height: 8),
                Text(lead.excerpt, style: AppText.body),
                const SizedBox(height: 10),
                Text('${lead.date} · ${lead.readMins} min read', style: AppText.caption),
              ]),
            ),
          ),
          const SizedBox(height: Space.lg),
          const Hairline(),
          for (final u in Mock.updates.skip(1)) ...[
            Pressable(
              onTap: () => push(context, ArticleScreen(u: u)),
              scale: 0.99,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u.category.toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
                  const SizedBox(height: 6),
                  Text(u.title, style: AppText.h3),
                  const SizedBox(height: 6),
                  Text('${u.source} · ${u.date} · ${u.readMins} min', style: AppText.caption),
                ]),
              ),
            ),
            const Hairline(indent: Space.gutter),
          ],
        ],
      ),
    );
  }
}

class ArticleScreen extends StatelessWidget {
  const ArticleScreen({super.key, required this.u});
  final LegalUpdate u;

  @override
  Widget build(BuildContext context) {
    final p = AppText.body.copyWith(color: AppColors.ink, fontSize: 16.5, height: 1.65, fontFamily: AppText.serifTitle.fontFamily);
    return Scaffold(
      appBar: TopBar(actions: [
        CircleIconButton(LucideIcons.bookmark, onTap: () => showToast(context, 'Saved')),
        CircleIconButton(LucideIcons.share, onTap: () {}),
      ]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          Text(u.category.toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
          const SizedBox(height: 12),
          Text(u.title, style: AppText.serifTitle.copyWith(fontSize: 30)),
          const SizedBox(height: Space.md),
          Row(children: [
            const Avatar('AdvocateSOS Desk', size: 32, hue: 1),
            const SizedBox(width: 10),
            Text('${u.source} · ${u.date} · ${u.readMins} min read', style: AppText.caption),
          ]),
          const SizedBox(height: Space.lg),
          const Divider(),
          const SizedBox(height: Space.lg),
          Text(u.excerpt, style: p.copyWith(fontWeight: FontWeight.w500)),
          const SizedBox(height: Space.md),
          Text(
            'The bench held that the statutory period begins on the date the magistrate first authorises detention, not the date of arrest. Courts below had taken differing views, and the clarification will affect a large number of pending default bail applications.',
            style: p,
          ),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.only(left: 16),
            decoration: const BoxDecoration(border: Border(left: BorderSide(color: AppColors.brass, width: 2))),
            child: Text('"The right to default bail is an indefeasible right that cannot be defeated by procedural delay."',
                style: AppText.serifTitle.copyWith(fontSize: 20, fontStyle: FontStyle.italic, color: AppColors.ink2)),
          ),
          const SizedBox(height: Space.md),
          Text('Practitioners should compute the period from the first remand order and file promptly on expiry, before the chargesheet is filed.', style: p),
          const SizedBox(height: Space.xl),
          AppCard(
            onTap: () {},
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const IconTile(LucideIcons.externalLink),
              const SizedBox(width: 12),
              Expanded(child: Text('Read the judgment on the official Supreme Court website', style: AppText.label)),
            ]),
          ),
        ],
      ),
    );
  }
}
