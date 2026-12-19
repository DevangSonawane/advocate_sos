import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/feed_service.dart';
import '../../data/api/network_service.dart';
import '../../state/session.dart';
import '../chat/chat_screen.dart';
import '../profile/edit_profile_screen.dart';
import 'careers_screen.dart';
import 'compose_post_screen.dart';
import 'network_lists.dart';
import 'person_widgets.dart';
import 'post_widgets.dart';
import 'proxy_screen.dart';

class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key});
  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  int seg = 0;

  @override
  void initState() {
    super.initState();
    NetworkService.instance.sync();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(children: [
        PageHeading(
          'Network',
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, 0),
          trailing: ListenableBuilder(
            listenable: Listenable.merge([Session.instance, NetworkService.instance]),
            builder: (context, _) => Row(children: [
              CircleIconButton(LucideIcons.messageCircle, badge: Session.instance.counts.unreadChat > 0, onTap: () => push(context, const MessagesScreen())),
              const SizedBox(width: 8),
              CircleIconButton(LucideIcons.users, badge: NetworkService.instance.incoming > 0, onTap: () => push(context, const ConnectionsScreen())),
              const SizedBox(width: 8),
              VerifiedGate(
                child: Pressable(
                  onTap: () => push(context, const ComposePostScreen(), fullscreen: true),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
                    child: const Icon(LucideIcons.penLine, size: 17, color: Colors.white, semanticLabel: 'New post'),
                  ),
                ),
              ),
            ]),
          ),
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

/// `GET /v1/feed`, newest first.
class FeedView extends StatefulWidget {
  const FeedView({super.key});
  @override
  State<FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<FeedView> {
  String tab = 'for_you';

  /// Bumped to load again (a court was set).
  int rev = 0;

  bool _shows(FeedPost p) => switch (tab) {
        'for_you' => true,
        'district_court' => p.author.primaryCourt != null,
        _ => false,
      };

  @override
  Widget build(BuildContext context) => PostList(
        key: ValueKey('$tab$rev'),
        bottom: Space.dock,
        fetch: (c) => FeedService.instance.feed(tab, cursor: c),
        shows: _shows,
        // The feed was switched off (FEED_MODE): the tab goes.
        onError: (e) {
          if (e is ApiException && e.status == 404) NetworkAccess.instance.turnedOff();
        },
        between: tab == 'for_you' ? const SuggestionsRow() : null,
        header: [
          const SizedBox(height: Space.xs),
          Row(children: [
            Expanded(child: ChipRow(labels: feedTabs.values.toList(), selected: feedTabs.keys.toList().indexOf(tab), onSelect: (i) => setState(() => tab = feedTabs.keys.elementAt(i)))),
            Padding(
              padding: const EdgeInsets.only(left: 8, right: Space.gutter),
              child: VerifiedGate(child: CircleIconButton(LucideIcons.bookmark, size: 36, onTap: () => push(context, const SavedPostsScreen()))),
            ),
          ]),
          const SizedBox(height: Space.md),
        ],
        empty: switch (tab) { 'following' => 'Nothing from people you follow', 'district_court' => 'No posts from your court', _ => 'No posts yet' },
        emptyDetail: switch (tab) {
          'following' => 'Follow or connect with advocates to see their posts here.',
          'district_court' => 'Posts by advocates at your primary court appear here. Make sure yours is set.',
          _ => 'Be the first to share something with the Bar.',
        },
        emptyAction: tab == 'district_court'
            ? AppButton('Primary court', icon: LucideIcons.landmark, tone: ButtonTone.secondary, onTap: () async {
                await push(context, const EditProfileScreen());
                if (mounted) setState(() => rev++);
              })
            : null,
      );
}
