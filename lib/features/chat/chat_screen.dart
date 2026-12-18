import '../../core/ui.dart';
import '../../data/api/chat_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import 'chat_thread_screen.dart';

import 'group_screens.dart';

export 'chat_thread_screen.dart';

/// The chats (`GET /v1/chats`): SOS first, then the newest.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, this.showBack = true});
  final bool showBack;
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> with LiveRefresh {
  static const _kinds = <String?, String>{null: 'All', 'consultation': 'Consultations', 'direct': 'Advocates', 'group': 'Groups', 'sos': 'SOS'};
  final search = TextEditingController();
  String? kind;
  late final pager = Pager<ChatThreadInfo>((c) => _fetch(kind, c));

  static Future<(List<ChatThreadInfo>, String?)> _fetch(String? kind, String? cursor) => kind == 'group' ? ChatService.instance.groups(cursor: cursor) : ChatService.instance.threads(kind: kind, cursor: cursor);

  bool get client => Session.instance.role == Role.client;

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'chat:message', 'chat:updated', 'chat:thread', 'chat:read', 'chat:group', 'connect'}, (e) {
      // I was removed, or the group is gone: every call on it is 404 now.
      if (e.name == 'chat:group' && e.data['removed'] == true) pager.replaceWhere((t) => t.id == e.data['threadId'], (_) => null);
      _quiet();
    });
  }

  @override
  void dispose() {
    search.dispose();
    pager.dispose();
    super.dispose();
  }

  bool _refreshing = false;

  /// Something changed while a refresh was running: do one more.
  bool _again = false;

  /// The first page again, without a spinner.
  Future<void> _quiet() async {
    if (_refreshing) {
      _again = true;
      return;
    }
    if (!pager.loaded) return;
    _refreshing = true;
    _again = false;
    final k = kind;
    try {
      final (items, next) = await _fetch(k, null);
      if (!mounted || k != kind) return;
      pager.items
        ..clear()
        ..addAll(items);
      pager.cursor = next;
      pager.replaceWhere((_) => false, (t) => t);
    } catch (_) {
      // The list on screen stays.
    } finally {
      _refreshing = false;
    }
    if (_again && mounted) await _quiet();
  }

  Future<void> _open(ChatThreadInfo t) async {
    await push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
    if (mounted) _quiet();
  }

  Future<void> _newGroup() async {
    await newGroup(context);
    if (mounted) _quiet();
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final list = PagedList<ChatThreadInfo>(
      pager: pager,
      fullWidth: true,
      bottom: Space.dock,
      empty: 'No messages yet',
      emptyIcon: LucideIcons.messageCircle,
      emptyDetail: client ? 'A chat opens when an advocate accepts your consultation.' : 'Message an advocate from their profile, or accept a client\'s request.',
      header: [
        PageHeading('Messages', padding: EdgeInsets.fromLTRB(Space.gutter, widget.showBack ? Space.xs : Space.sm, Space.gutter, 0)),
        const SizedBox(height: Space.md),
        Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: SearchField(hint: 'Search by name', controller: search, onChanged: (_) => setState(() {}))),
        if (!client) ...[
          const SizedBox(height: Space.sm),
          ChipRow(
            labels: _kinds.values.toList(),
            selected: _kinds.keys.toList().indexOf(kind),
            onSelect: (i) {
              setState(() => kind = _kinds.keys.elementAt(i));
              pager.load(reset: true);
            },
          ),
        ],
        const SizedBox(height: Space.sm),
      ],
      builder: (context, t) => q.isNotEmpty && !t.title.toLowerCase().contains(q) ? const SizedBox.shrink() : _ThreadRow(t: t, onTap: () => _open(t)),
    );
    if (!widget.showBack) return SafeArea(bottom: false, child: list);
    return Scaffold(
      // Groups are for advocates only.
      appBar: TopBar(actions: [if (!client) CircleIconButton(LucideIcons.usersRound, onTap: _newGroup)]),
      body: list,
    );
  }
}

/// The round picture of a chat.
class ThreadAvatar extends StatelessWidget {
  const ThreadAvatar(this.t, {super.key, this.size = 50});
  final ChatThreadInfo t;
  final double size;
  @override
  Widget build(BuildContext context) => switch (t.kind) {
        'sos' => IconTile(LucideIcons.siren, size: size, radius: size / 2, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
        'group' when t.avatarUrl != null => Avatar(t.title, size: size, photoUrl: t.avatarUrl),
        'group' => IconTile(LucideIcons.users, size: size, radius: size / 2, bg: AppColors.navySoft, fg: AppColors.navy),
        _ => Avatar(t.title, size: size, photoUrl: t.avatarUrl, verified: t.otherMember?.role == 'advocate'),
      };
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.t, required this.onTap});
  final ChatThreadInfo t;
  final VoidCallback onTap;

  String get _time {
    final at = t.lastMessageAt;
    if (at == null) return '';
    final day = Fmt.ymd(Fmt.toIst(at));
    return day == Fmt.ymd(Fmt.todayIst()) ? Fmt.time(at) : Fmt.relative(day);
  }

  @override
  Widget build(BuildContext context) {
    final unread = t.unreadCount > 0;
    final mine = t.lastSenderId != null && t.lastSenderId == ChatService.instance.myId;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: 12),
        child: Row(children: [
          ThreadAvatar(t),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(t.title, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (t.muted) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(LucideIcons.bellOff, size: 13, color: AppColors.ink3)),
                Text(_time, style: AppText.caption.copyWith(color: unread ? AppColors.navy : AppColors.ink3)),
              ]),
              const SizedBox(height: 3),
              Row(children: [
                Expanded(child: Text('${mine ? 'You: ' : ''}${t.preview}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodySm.copyWith(color: unread ? AppColors.ink : AppColors.ink3))),
                if (unread)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    constraints: const BoxConstraints(minWidth: 20),
                    height: 20,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(10)),
                    child: Text(t.unreadCount > 99 ? '99+' : '${t.unreadCount}', style: AppText.caption.copyWith(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
