import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';
import '../../state/session.dart';
import '../chat/chat_screen.dart';
import 'careers_screen.dart';
import 'compose_post_screen.dart';
import 'proxy_screen.dart';

class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key});
  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  int seg = 0;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(children: [
        PageHeading(
          'Network',
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
          trailing: Row(children: [
            ListenableBuilder(listenable: Session.instance, builder: (_, _) => CircleIconButton(LucideIcons.messageCircle, badge: Session.instance.counts.unreadChat > 0, onTap: () => push(context, const MessagesScreen()))),
            const SizedBox(width: 8),
            Pressable(
              onTap: () => push(context, const ComposePostScreen(), fullscreen: true),
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
                child: const Icon(LucideIcons.penLine, size: 17, color: Colors.white),
              ),
            ),
          ]),
        ),
        const SizedBox(height: Space.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Segmented(items: const ['Feed', 'Proxy counsel', 'Careers'], index: seg, onChanged: (i) => setState(() => seg = i)),
        ),
        const SizedBox(height: Space.sm),
        Expanded(
          child: IndexedStack(index: seg, children: const [
            FeedView(),
            ProxyView(),
            CareersView(),
          ]),
        ),
      ]),
    );
  }
}

class FeedView extends StatefulWidget {
  const FeedView({super.key});
  @override
  State<FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<FeedView> {
  int filter = 0;
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: Space.xs, bottom: Space.dock),
      children: [
        ChipRow(labels: const ['For you', 'Pune', 'District Court', 'Bombay HC', 'Following'], selected: filter, onSelect: (i) => setState(() => filter = i)),
        const SizedBox(height: Space.md),
        PostCard(p: Mock.posts[0]),
        PostCard(p: Mock.posts[1]),
        const _PeopleRow(),
        PostCard(p: Mock.posts[2]),
        PostCard(p: Mock.posts[3]),
      ],
    );
  }
}

class _PeopleRow extends StatelessWidget {
  const _PeopleRow();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SectionHeader('Advocates near your courts', padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm)),
          SizedBox(
            height: 184,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              itemCount: Mock.advocates.length,
              separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
              itemBuilder: (_, i) {
                final a = Mock.advocates[i];
                return Container(
                  width: 150,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rLg, border: Border.all(color: AppColors.line)),
                  child: Column(children: [
                    Avatar(a.name, size: 52, verified: true),
                    const SizedBox(height: 10),
                    Text(a.name.replaceFirst('Adv. ', ''), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
                    const SizedBox(height: 2),
                    Text(a.practice, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                    const Spacer(),
                    const AppButton('Connect', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.userPlus),
                  ]),
                );
              },
            ),
          ),
        ]),
      );
}

class PostCard extends StatefulWidget {
  const PostCard({super.key, required this.p});
  final Post p;
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool liked = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    return Container(
      margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
      padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 6),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rLg, border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(p.author, size: 40, verified: p.verified),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.author, style: AppText.titleSm),
              Text('${p.role} · ${p.ago}', style: AppText.caption),
            ]),
          ),
          GestureDetector(onTap: () => _more(context), child: const Icon(LucideIcons.ellipsis, size: 18, color: AppColors.ink3)),
        ]),
        const SizedBox(height: 12),
        Text(p.text, style: AppText.body.copyWith(color: AppColors.ink, height: 1.5)),
        if (p.media != null) ...[
          const SizedBox(height: 12),
          p.isVideo ? _VideoBlock(caption: p.media!) : _FileBlock(name: p.media!),
        ],
        if (p.tags.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in p.tags) Pill(t, icon: t.contains('Court') || t.contains('HC') ? LucideIcons.landmark : LucideIcons.mapPin),
          ]),
        ],
        const SizedBox(height: 6),
        const Divider(),
        Row(children: [
          _Act(
            icon: LucideIcons.heart,
            label: '${p.likes + (liked ? 1 : 0)}',
            active: liked,
            onTap: () => setState(() => liked = !liked),
          ),
          _Act(icon: LucideIcons.messageCircle, label: '${p.comments}', onTap: () => _comments(context)),
          _Act(icon: LucideIcons.repeat2, label: 'Share', onTap: () {}),
          const Spacer(),
          _Act(icon: LucideIcons.bookmark, label: '', onTap: () {}),
        ]),
      ]),
    );
  }

  void _more(BuildContext context) => showAppSheet(
        context,
        title: 'Post options',
        child: Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: GroupedList(inset: 52, children: const [
            ListRow(leading: Icon(LucideIcons.bookmark, size: 20), title: 'Save post', chevron: false),
            ListRow(leading: Icon(LucideIcons.userMinus, size: 20), title: 'Unfollow', chevron: false),
            ListRow(leading: Icon(LucideIcons.flag, size: 20, color: AppColors.oxblood), title: 'Report to moderators', chevron: false),
            ListRow(leading: Icon(LucideIcons.ban, size: 20, color: AppColors.oxblood), title: 'Block this member', chevron: false),
          ]),
        ),
      );

  void _comments(BuildContext context) => showAppSheet(
        context,
        title: '${widget.p.comments} comments',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final c in const [
              ('Adv. Rohan Deshpande', 'Very useful, thank you. Does this apply to pending applications as well?'),
              ('Adv. Ananya Iyer', 'Shared with my juniors.'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Avatar(c.$1, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.$1, style: AppText.label),
                        const SizedBox(height: 3),
                        Text(c.$2, style: AppText.bodySm.copyWith(color: AppColors.ink)),
                      ]),
                    ),
                  ),
                ]),
              ),
            const SearchField(hint: 'Add a comment'),
          ]),
        ),
      );
}

class _Act extends StatelessWidget {
  const _Act({required this.icon, required this.label, required this.onTap, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 10, 18, 6),
          child: Row(children: [
            Icon(icon, size: 18, color: active ? AppColors.oxblood : AppColors.ink2),
            if (label.isNotEmpty) ...[const SizedBox(width: 6), Text(label, style: AppText.caption.copyWith(color: AppColors.ink2, fontWeight: FontWeight.w600))],
          ]),
        ),
      );
}

class _FileBlock extends StatelessWidget {
  const _FileBlock({required this.name});
  final String name;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.paper, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
        child: Row(children: [
          const IconTile(LucideIcons.fileText, size: 36, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
          const SizedBox(width: 10),
          Expanded(child: Text(name, style: AppText.label)),
          const Icon(LucideIcons.download, size: 16, color: AppColors.ink3),
        ]),
      );
}

class _VideoBlock extends StatelessWidget {
  const _VideoBlock({required this.caption});
  final String caption;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: Radii.rMd,
            gradient: const LinearGradient(colors: [AppColors.navy, AppColors.navyDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Stack(children: [
            Center(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), shape: BoxShape.circle),
                child: const Icon(LucideIcons.play, size: 20, color: AppColors.ink),
              ),
            ),
            Positioned(
              left: 12,
              bottom: 10,
              child: Text(caption, style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
            ),
            const Positioned(right: 10, top: 10, child: Pill('Premium', tone: Tone.brass, icon: LucideIcons.crown)),
          ]),
        ),
      );
}
