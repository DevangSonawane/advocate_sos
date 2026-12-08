import '../../core/ui.dart';
import '../../state/session.dart';
import '../premium/premium_screen.dart';

class ComposePostScreen extends StatefulWidget {
  const ComposePostScreen({super.key});
  @override
  State<ComposePostScreen> createState() => _ComposePostScreenState();
}

class _ComposePostScreenState extends State<ComposePostScreen> {
  final tags = {'Civil Court, Pune'};
  static const suggestions = [
    (LucideIcons.mapPin, 'Pune'),
    (LucideIcons.mapPin, 'Shivajinagar'),
    (LucideIcons.landmark, 'Civil Court, Pune'),
    (LucideIcons.landmark, 'Bombay High Court'),
    (LucideIcons.users, 'Pune Bar Association'),
  ];

  @override
  Widget build(BuildContext context) {
    final premium = Session.instance.premium;
    return Scaffold(
      appBar: TopBar(
        showBack: false,
        title: 'New post',
        actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          Row(children: [
            const Avatar('Meera Kulkarni', size: 40, verified: true, hue: 5),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Adv. Meera Kulkarni', style: AppText.titleSm),
              Text('Posting to verified members', style: AppText.caption),
            ]),
          ]),
          const SizedBox(height: Space.md),
          TextField(
            maxLines: 7,
            minLines: 5,
            style: AppText.body.copyWith(color: AppColors.ink, fontSize: 16.5),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'Share an update, a judgment note or a question for the Bar…',
              hintStyle: AppText.body.copyWith(color: AppColors.ink4, fontSize: 16.5),
            ),
          ),
          const Divider(),
          const SizedBox(height: Space.md),
          Text('Tag location, court or Bar Association', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in suggestions)
              ChoiceChipX(s.$2, icon: s.$1, selected: tags.contains(s.$2), onTap: () => setState(() => tags.contains(s.$2) ? tags.remove(s.$2) : tags.add(s.$2))),
          ]),
          const SizedBox(height: Space.xl),
          Row(children: [
            const _Attach(icon: LucideIcons.image, label: 'Photo'),
            const SizedBox(width: 8),
            const _Attach(icon: LucideIcons.fileText, label: 'PDF'),
            const SizedBox(width: 8),
            _Attach(
              icon: LucideIcons.video,
              label: 'Video',
              locked: !premium,
              onTap: premium ? null : () => push(context, const PremiumScreen(), fullscreen: true),
            ),
          ]),
          if (!premium) ...[
            const SizedBox(height: 10),
            Text('Video posts are available on Premium.', style: AppText.caption),
          ],
        ],
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton('Post', onTap: () => Navigator.of(context).pop())),
    );
  }
}

class _Attach extends StatelessWidget {
  const _Attach({required this.icon, required this.label, this.locked = false, this.onTap});
  final IconData icon;
  final String label;
  final bool locked;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap ?? () {},
          child: Container(
            height: 64,
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 19, color: AppColors.ink2),
                  const SizedBox(height: 4),
                  Text(label, style: AppText.caption.copyWith(color: AppColors.ink2)),
                ]),
              ),
              if (locked) const Positioned(right: 8, top: 8, child: Icon(LucideIcons.crown, size: 13, color: AppColors.brass)),
            ]),
          ),
        ),
      );
}
