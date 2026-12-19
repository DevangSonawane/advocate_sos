import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/network_service.dart';
import '../../state/session.dart';
import '../client/advocate_profile_screen.dart';
import '../profile/profile_screen.dart';

/// A person's profile; mine is my own page (the public one isn't served to me).
void openPerson(BuildContext context, String userId) => push(context, userId == NetworkService.myId ? const ProfileScreen() : AdvocateProfileScreen(advocateId: userId));

/// Runs a follow / connect action once at a time and shows what went wrong.
mixin _Act<W extends StatefulWidget> on State<W> {
  bool busy = false;

  Future<void> act(Future<void> Function() f, {String? done}) async {
    if (busy || !requireVerified(context)) return;
    setState(() => busy = true);
    try {
      await f();
      if (mounted && done != null) showToast(context, done);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'REQUEST_PENDING') {
        showToast(context, e.details?['direction'] == 'incoming' ? 'They already asked you to connect. You can accept now.' : 'You already asked to connect.', icon: LucideIcons.userPlus);
      } else {
        showApiError(context, e);
        // Answered or withdrawn meanwhile: show how it stands.
        if (e.status == 404 || e.status == 409) NetworkService.instance.sync(force: true);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

/// Connect → Requested → Connected, or Accept when they asked me. Nothing on myself.
class ConnectButton extends StatefulWidget {
  const ConnectButton({super.key, required this.person, this.compact = true});
  final NetPerson person;
  final bool compact;
  @override
  State<ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends State<ConnectButton> with _Act {
  final net = NetworkService.instance;
  NetPerson get p => widget.person;

  Future<void> _remove(Connection c) async {
    final ok = c.connected
        ? await confirm(context, title: 'Remove ${p.name}?', message: 'You won\'t be connected any more. You still follow each other until you unfollow.', action: 'Remove connection')
        : await confirm(context, title: 'Withdraw request?', message: '${p.name} won\'t see your request any more.', action: 'Withdraw');
    if (ok && mounted) await act(() => net.remove(c), done: c.connected ? 'Connection removed.' : 'Request withdrawn.');
  }

  @override
  Widget build(BuildContext context) => p.id == NetworkService.myId
      ? const SizedBox.shrink()
      : VerifiedGate(
          child: ListenableBuilder(
            listenable: net,
            builder: (context, _) {
              final c = net.connectionWith(p.id);
              final (String label, IconData icon, ButtonTone tone, VoidCallback f) = switch (c) {
                null => ('Connect', LucideIcons.userPlus, ButtonTone.primary, () => act(() => net.connect(p), done: 'Request sent.')),
                Connection(connected: true) => ('Connected', LucideIcons.userCheck, ButtonTone.secondary, () => _remove(c)),
                Connection(incoming: true) => ('Accept', LucideIcons.check, ButtonTone.primary, () => act(() => net.accept(c), done: 'You\'re connected.')),
                _ => ('Requested', LucideIcons.clock, ButtonTone.secondary, () => _remove(c)),
              };
              return AppButton(label, icon: icon, tone: tone, compact: widget.compact, onTap: busy ? null : f);
            },
          ),
        );
}

/// Accept / Decline for a request waiting for me.
class AnswerButtons extends StatefulWidget {
  const AnswerButtons({super.key, required this.connection, this.onDone});
  final Connection connection;
  final VoidCallback? onDone;
  @override
  State<AnswerButtons> createState() => _AnswerButtonsState();
}

class _AnswerButtonsState extends State<AnswerButtons> with _Act {
  Connection get c => widget.connection;

  @override
  Widget build(BuildContext context) => VerifiedGate(
        child: Row(children: [
          Expanded(
            child: AppButton('Decline',
                compact: true,
                tone: ButtonTone.secondary,
                onTap: busy
                    ? null
                    : () => act(() async {
                          await NetworkService.instance.decline(c);
                          widget.onDone?.call();
                        }, done: 'Request declined.')),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppButton('Accept',
                compact: true,
                onTap: busy
                    ? null
                    : () => act(() async {
                          await NetworkService.instance.accept(c);
                          widget.onDone?.call();
                        }, done: 'You\'re connected.')),
          ),
        ]),
      );
}

class FollowButton extends StatefulWidget {
  const FollowButton({super.key, required this.userId, this.compact = true, this.expand = true});
  final String userId;
  final bool compact;
  final bool expand;
  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> with _Act {
  @override
  Widget build(BuildContext context) => widget.userId == NetworkService.myId
      ? const SizedBox.shrink()
      : VerifiedGate(
          child: ListenableBuilder(
            listenable: NetworkService.instance,
            builder: (context, _) {
              final net = NetworkService.instance;
              final on = net.follows(widget.userId);
              return AppButton(
                on ? 'Following' : 'Follow',
                tone: ButtonTone.secondary,
                icon: on ? LucideIcons.check : LucideIcons.plus,
                compact: widget.compact,
                expand: widget.expand,
                onTap: busy ? null : () => act(() => on ? net.unfollow(widget.userId) : net.follow(widget.userId), done: on ? 'Unfollowed.' : 'Following.'),
              );
            },
          ),
        );
}

/// One advocate in a list.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.p, this.trailing, this.below});
  final NetPerson p;
  final Widget? trailing;
  final Widget? below;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: () => openPerson(context, p.id),
        child: Column(children: [
          Row(children: [
            Avatar(p.name, size: 44, photoUrl: p.photoUrl, verified: p.verified),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (p.line.isNotEmpty) Text(p.line, style: AppText.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ]),
          if (below != null) ...[const SizedBox(height: 12), below!],
        ]),
      );
}

/// "Advocates near your courts" (`GET /connections/suggestions`): verified
/// advocates only, hidden while empty.
class SuggestionsRow extends StatefulWidget {
  const SuggestionsRow({super.key});
  @override
  State<SuggestionsRow> createState() => _SuggestionsRowState();
}

class _SuggestionsRowState extends State<SuggestionsRow> {
  List<NetPerson> people = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Session.instance.verifiedAdvocate) return;
    try {
      final l = await NetworkService.instance.suggestions();
      if (mounted) setState(() => people = l);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SectionHeader('Advocates near your courts', padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm)),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, p) in people.indexed) ...[if (i > 0) const SizedBox(width: Space.sm), _Card(p)],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.p);
  final NetPerson p;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => openPerson(context, p.id),
        child: Container(
          width: 164,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rLg, border: Border.all(color: AppColors.line)),
          child: Column(children: [
            Avatar(p.name, size: 52, photoUrl: p.photoUrl, verified: p.verified),
            const SizedBox(height: 10),
            Text(p.name.replaceFirst('Adv. ', ''), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
            const SizedBox(height: 2),
            if (p.primaryCourt != null) Text(p.primaryCourt!.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.caption),
            if (p.mutualConnections > 0)
              Text('${p.mutualConnections} mutual connection${p.mutualConnections == 1 ? '' : 's'}', textAlign: TextAlign.center, style: AppText.caption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            const Spacer(),
            ConnectButton(person: p),
          ]),
        ),
      );
}
