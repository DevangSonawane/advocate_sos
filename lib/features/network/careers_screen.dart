import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';

class CareersScreen extends StatelessWidget {
  const CareersScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(appBar: TopBar(title: 'Careers'), body: CareersView());
}

class CareersView extends StatefulWidget {
  const CareersView({super.key});
  @override
  State<CareersView> createState() => _CareersViewState();
}

class _CareersViewState extends State<CareersView> {
  int filter = 0;
  @override
  Widget build(BuildContext context) {
    final jobs = Mock.jobs.where((j) => filter == 0 || (filter == 1 ? j.kind != 'Internship' : j.kind == 'Internship')).toList();
    return ListView(
      padding: const EdgeInsets.only(top: Space.xs, bottom: Space.dock),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: AppCard(
                  onTap: () => push(context, const ResumeScreen()),
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const IconTile(LucideIcons.fileUser, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('My résumé', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label),
                        Text('Visible to verified', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                      ]),
                    ),
                  ]),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppCard(
                  onTap: () => push(context, const PostJobScreen(), fullscreen: true),
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const IconTile(LucideIcons.briefcaseBusiness, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Post opening', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label),
                        Text('Job or internship', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                      ]),
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: Space.md),
        ChipRow(labels: const ['All', 'Jobs', 'Internships'], selected: filter, onSelect: (i) => setState(() => filter = i)),
        const SizedBox(height: Space.md),
        for (final j in jobs) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: JobCard(j: j)),
      ],
    );
  }
}

class JobCard extends StatelessWidget {
  const JobCard({super.key, required this.j});
  final Job j;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => push(context, JobDetailScreen(j: j)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(11)),
              child: Text(j.org[0], style: AppText.h3.copyWith(color: AppColors.navy)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(j.title, style: AppText.titleSm),
                const SizedBox(height: 2),
                Text('${j.org} · ${j.location}', style: AppText.caption),
              ]),
            ),
            const Icon(LucideIcons.bookmark, size: 18, color: AppColors.ink3),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(j.kind, tone: j.kind == 'Internship' ? Tone.brass : Tone.navy),
            Pill(j.pay),
            Pill(j.experience),
          ]),
          const SizedBox(height: 12),
          Text('${j.posted} · ${j.applicants} applicants', style: AppText.caption),
        ]),
      );
}

class JobDetailScreen extends StatelessWidget {
  const JobDetailScreen({super.key, required this.j});
  final Job j;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.share, onTap: () {}), CircleIconButton(LucideIcons.flag, onTap: () => showToast(context, 'Reported to moderators'))]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          Text(j.org.toUpperCase(), style: AppText.overline.copyWith(color: AppColors.brass)),
          const SizedBox(height: 10),
          Text(j.title, style: AppText.h1),
          const SizedBox(height: 8),
          Text('${j.location} · Posted ${j.posted}', style: AppText.body),
          const SizedBox(height: Space.lg),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
            child: Column(children: [
              KeyValue('Type', j.kind),
              KeyValue('Compensation', j.pay),
              KeyValue('Experience', j.experience),
              KeyValue('Practice', j.tags.join(', ')),
            ]),
          ),
          const SectionHeader('About the role', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          Text(j.description, style: AppText.body.copyWith(color: AppColors.ink)),
          const SizedBox(height: Space.lg),
          AppCard(
            child: Row(children: [
              const Avatar('Adv. Vikram Patil', size: 40, verified: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Posted by Adv. Vikram Patil', style: AppText.label),
                  Text('Verified · 19 years at the Bar', style: AppText.caption),
                ]),
              ),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: Row(children: [
          Expanded(child: AppButton('Contact', tone: ButtonTone.secondary, onTap: () {})),
          const SizedBox(width: Space.sm),
          Expanded(flex: 2, child: AppButton('Apply with résumé', onTap: () => showToast(context, 'Application sent'))),
        ]),
      ),
    );
  }
}

class ResumeScreen extends StatefulWidget {
  const ResumeScreen({super.key});
  @override
  State<ResumeScreen> createState() => _ResumeScreenState();
}

class _ResumeScreenState extends State<ResumeScreen> {
  int vis = 1;
  bool open = true;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          const PageHeading('My résumé', subtitle: 'Share it with chambers and firms on Advo360.'),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 48,
                  decoration: BoxDecoration(color: AppColors.oxbloodSoft, borderRadius: BorderRadius.circular(8)),
                  child: const Icon(LucideIcons.fileText, size: 18, color: AppColors.oxblood),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Meera_Kulkarni_CV.pdf', style: AppText.titleSm),
                    Text('2 pages · updated 3 weeks ago', style: AppText.caption),
                  ]),
                ),
                const AppButton('Replace', compact: true, expand: false, tone: ButtonTone.secondary),
              ]),
            ),
          ),
          const SectionHeader('Who can see it'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Segmented(items: const ['Only me', 'Verified', 'Everyone'], index: vis, onChanged: (i) => setState(() => vis = i)),
          ),
          const SizedBox(height: Space.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: Text(
              ['Hidden. Attach it only when you apply.', 'Visible to verified advocates and firms.', 'Visible to anyone with the link.'][vis],
              style: AppText.caption,
            ),
          ),
          const SizedBox(height: Space.md),
          GroupedList(children: [
            ListRow(title: 'Open to opportunities', subtitle: 'Shows a badge on your profile', trailing: AppSwitch(value: open, onChanged: (v) => setState(() => open = v))),
            const ListRow(title: 'Copy share link', subtitle: 'advo360.in/r/meera-k', trailing: Icon(LucideIcons.link, size: 17, color: AppColors.ink3)),
          ]),
        ],
      ),
    );
  }
}

class PostJobScreen extends StatelessWidget {
  const PostJobScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(title: 'Post an opening', showBack: false, actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: const [
          _Kind(),
          SizedBox(height: Space.lg),
          AppField(label: 'Title', hint: 'e.g. Junior Associate — Litigation'),
          SizedBox(height: Space.md),
          AppField(label: 'Chamber / firm', initial: 'Chambers of Adv. Meera Kulkarni'),
          SizedBox(height: Space.md),
          Row(children: [
            Expanded(child: AppField(label: 'Location', initial: 'Shivajinagar, Pune')),
            SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Pay / stipend', hint: '₹')),
          ]),
          SizedBox(height: Space.md),
          AppField(label: 'Description', hint: 'Responsibilities, courts, expectations', maxLines: 4),
          SizedBox(height: Space.md),
          NoteBox('Listings are reviewed by moderators before they go live.', icon: LucideIcons.shieldCheck),
        ],
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton('Submit for review', onTap: () => Navigator.of(context).pop())),
    );
  }
}

class _Kind extends StatefulWidget {
  const _Kind();
  @override
  State<_Kind> createState() => _KindState();
}

class _KindState extends State<_Kind> {
  int i = 0;
  @override
  Widget build(BuildContext context) => Segmented(items: const ['Job', 'Internship'], index: i, onChanged: (v) => setState(() => i = v));
}
