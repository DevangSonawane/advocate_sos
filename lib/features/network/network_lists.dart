import '../../core/ui.dart';
import '../../data/api/feed_service.dart';
import '../../data/api/network_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import 'person_widgets.dart';
import 'post_widgets.dart';

/// People who liked, follow or are followed.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, required this.title, required this.empty, required this.fetch});

  PeopleScreen.followers({super.key, required String userId, String? name})
      : title = name == null ? 'Followers' : 'Followers of $name',
        empty = 'No followers yet',
        fetch = ((c) => NetworkService.instance.followers(userId, cursor: c));

  PeopleScreen.following({super.key, required String userId, String? name})
      : title = name == null ? 'Following' : '$name follows',
        empty = 'Not following anyone yet',
        fetch = ((c) => NetworkService.instance.following(userId, cursor: c));

  final String title;
  final String empty;
  final Future<(List<NetPerson>, String?)> Function(String? cursor) fetch;
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  late final pager = Pager<NetPerson>(widget.fetch);

  @override
  void initState() {
    super.initState();
    NetworkService.instance.sync();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(title: widget.title),
        body: PagedList<NetPerson>(
          pager: pager,
          header: const [SizedBox(height: Space.xs)],
          empty: widget.empty,
          emptyIcon: LucideIcons.users,
          builder: (context, p) => PersonRow(p: p, trailing: FollowButton(userId: p.id, expand: false)),
        ),
      );
}

/// Posts I saved (`GET /v1/me/saved-posts`).
class SavedPostsScreen extends StatelessWidget {
  const SavedPostsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Saved posts'),
        body: ListenableBuilder(
          listenable: Session.instance,
          builder: (context, _) => Session.instance.verifiedAdvocate
              ? PostList(
                  fetch: (c) => FeedService.instance.saved(cursor: c),
                  savedOnly: true,
                  header: const [SizedBox(height: Space.xs)],
                  empty: 'No saved posts',
                  emptyIcon: LucideIcons.bookmark,
                  emptyDetail: 'Tap the bookmark on a post to keep it here.',
                )
              : const Padding(padding: EdgeInsets.only(top: Space.md), child: EmptyBlock(verifiedOnly, icon: LucideIcons.badgeCheck)),
        ),
      );
}

/// Someone's posts (`GET /v1/users/{id}/posts`). Mine also show likes and
/// comments as they come, and which are under review.
class UserPostsScreen extends StatelessWidget {
  const UserPostsScreen({super.key, required this.userId, required this.title});
  UserPostsScreen.mine({super.key})
      : userId = NetworkService.myId,
        title = 'My posts';
  final String userId;
  final String title;

  @override
  Widget build(BuildContext context) {
    final mine = userId == NetworkService.myId;
    return Scaffold(
      appBar: TopBar(title: title),
      body: PostList(
        fetch: (c) => FeedService.instance.byUser(userId, cursor: c),
        shows: (p) => mine && p.mine,
        header: const [SizedBox(height: Space.xs)],
        empty: mine ? 'You haven\'t posted yet' : 'No posts yet',
        emptyDetail: mine ? 'Likes and comments on your posts show here.' : null,
      ),
    );
  }
}

/// The feed for one tag.
class TagFeedScreen extends StatefulWidget {
  const TagFeedScreen({super.key, required this.tag});
  final String tag;
  @override
  State<TagFeedScreen> createState() => _TagFeedScreenState();
}

class _TagFeedScreenState extends State<TagFeedScreen> {
  String tab = 'for_you';
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(title: '#${widget.tag}'),
        body: PostList(
          key: ValueKey(tab),
          fetch: (c) => FeedService.instance.feed(tab, tag: widget.tag, cursor: c),
          shows: (p) => tab == 'for_you' && p.tags.any((t) => t.toLowerCase() == widget.tag.toLowerCase()),
          header: [
            const SizedBox(height: Space.xs),
            ChipRow(labels: feedTabs.values.toList(), selected: feedTabs.keys.toList().indexOf(tab), onSelect: (i) => setState(() => tab = feedTabs.keys.elementAt(i))),
            const SizedBox(height: Space.md),
          ],
          empty: 'No posts with this tag',
          emptyIcon: LucideIcons.hash,
        ),
      );
}

/// Requests for me, my connections, and requests I sent.
class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key, this.initialTab = 0});

  /// 0 requests, 1 connections, 2 sent.
  final int initialTab;
  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> with LiveRefresh {
  static const _statuses = ['incoming', 'accepted', 'outgoing'];
  late int tab = widget.initialTab;
  late final pager = Pager<Connection>((c) => net.connections(_statuses[tab], cursor: c));
  final net = NetworkService.instance;
  bool _verified = false;

  @override
  void initState() {
    super.initState();
    Session.instance.addListener(_onSession);
    net.addListener(_onNet);
    _onSession();
    listenLive(const {'connection:updated', 'connect'}, (e) {
      if (_verified && (e.name == 'connection:updated' || pager.error != null)) pager.load(reset: true);
    });
  }

  @override
  void dispose() {
    Session.instance.removeListener(_onSession);
    net.removeListener(_onNet);
    pager.dispose();
    super.dispose();
  }

  void _onSession() {
    final v = Session.instance.verifiedAdvocate;
    if (v == _verified) return;
    _verified = v;
    if (v) pager.load(reset: true);
    if (mounted) setState(() {});
  }

  /// Answered, withdrawn or removed here: the row goes at once.
  void _onNet() {
    if (!net.loaded || !pager.loaded) return;
    pager.replaceWhere((c) {
      final now = net.connectionWith(c.person.id);
      return now == null || now.id != c.id || now.status != c.status;
    }, (_) => null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Connections'),
        body: !_verified
            ? const Padding(padding: EdgeInsets.only(top: Space.md), child: EmptyBlock(verifiedOnly, icon: LucideIcons.badgeCheck, detail: 'You can connect with other advocates when your enrolment is verified.'))
            : PagedList<Connection>(
                pager: pager,
                onRefresh: () => net.sync(force: true),
                header: [
                  const SizedBox(height: Space.xs),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: ListenableBuilder(
                      listenable: net,
                      builder: (context, _) => Segmented(
                        items: [net.incoming > 0 ? 'Requests (${net.incoming})' : 'Requests', 'Connected', 'Sent'],
                        index: tab,
                        onChanged: (i) {
                          if (i == tab) return;
                          setState(() => tab = i);
                          pager.load(reset: true);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                ],
                empty: const ['No requests waiting', 'No connections yet', 'No requests sent'][tab],
                emptyIcon: LucideIcons.users,
                builder: (context, c) => PersonRow(
                  p: c.person,
                  below: tab == 0 ? AnswerButtons(connection: c) : ConnectButton(person: c.person),
                ),
                footer: const [SizedBox(height: Space.sm), SuggestionsRow()],
              ),
      );
}
