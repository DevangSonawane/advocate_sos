import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/chat_service.dart';
import '../../data/api/consultation_service.dart';
import '../../data/api/me_service.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/open_request_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import '../cases/client_requests_screen.dart' show OpenRequestCard, OpenRequestScreen, acceptRequest, askChamberLocation;
import '../consultations/consultation_screen.dart';
import '../consultations/consultations_screen.dart' show ConsultationCard;
import '../nearby/advocate_picker_screen.dart';
import 'chat_thread_screen.dart';
import 'group_screens.dart';

export 'chat_thread_screen.dart';

/// The chats (`GET /v1/chats`): SOS first, then the newest. For advocates, also
/// surfaces incoming consultation requests and nearby client requests that are
/// waiting to open a chat.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, this.showBack = true, this.refreshTrigger});
  final bool showBack;
  final Listenable? refreshTrigger;
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> with LiveRefresh {
  static const _kinds = <String?, String>{
    null: 'All',
    'incoming': 'Incoming',
    'consultation': 'Consultations',
    'direct': 'Advocates',
    'group': 'Groups',
    'sos': 'SOS',
  };

  final search = TextEditingController();
  String? kind;
  late final pager = Pager<ChatThreadInfo>((c) => _fetch(kind, c));

  List<Consultation> _incomingConsults = const [];
  List<OpenRequest> _incomingRequests = const [];
  bool _incomingLocationNeeded = false;
  bool _incomingLoading = false;
  bool _incomingLoaded = false;
  Object? _incomingError;
  String? _loadedForUserId;

  static Future<(List<ChatThreadInfo>, String?)> _fetch(String? kind, String? cursor) =>
      kind == 'group' ? ChatService.instance.groups(cursor: cursor) : ChatService.instance.threads(kind: kind, cursor: cursor);

  bool get client => Session.instance.role == Role.client;
  int get _incomingCount => _incomingConsults.length + _incomingRequests.length;

  @override
  void initState() {
    super.initState();
    _loadedForUserId = Session.instance.user?.id;
    widget.refreshTrigger?.addListener(_onTrigger);
    Session.instance.addListener(_onSession);
    pager.load(reset: true);
    if (!client) _loadIncoming();
    listenLive(const {
      'chat:message',
      'chat:updated',
      'chat:thread',
      'chat:read',
      'chat:group',
      'consultation:updated',
      'open_request:updated',
      'connect',
    }, (e) {
      // I was removed, or the group is gone: every call on it is 404 now.
      if (e.name == 'chat:group' && e.data['removed'] == true) {
        pager.replaceWhere((t) => t.id == e.data['threadId'], (_) => null);
      }
      if (e.name == 'consultation:updated' || e.name == 'open_request:updated' || e.name == 'connect') {
        if (!client) _loadIncoming();
      }
      if (e.name != 'consultation:updated' && e.name != 'open_request:updated') {
        _quiet();
      }
    });
  }

  @override
  void didUpdateWidget(MessagesScreen old) {
    super.didUpdateWidget(old);
    if (old.refreshTrigger != widget.refreshTrigger) {
      old.refreshTrigger?.removeListener(_onTrigger);
      widget.refreshTrigger?.addListener(_onTrigger);
    }
  }

  @override
  void dispose() {
    widget.refreshTrigger?.removeListener(_onTrigger);
    Session.instance.removeListener(_onSession);
    search.dispose();
    pager.dispose();
    super.dispose();
  }

  void _onTrigger() {
    _quiet();
    if (!client) _loadIncoming();
  }

  void _onSession() {
    final uid = Session.instance.user?.id;
    if (uid == _loadedForUserId) return;
    _loadedForUserId = uid;
    pager.load(reset: true);
    if (!client) _loadIncoming();
  }

  bool _refreshing = false;

  /// Something changed while a refresh was running: do one more.
  bool _again = false;

  /// The first page again, without a spinner.
  Future<void> _quiet() async {
    if (kind == 'incoming') return;
    if (!pager.loaded) {
      if (!pager.loading) pager.load(reset: true);
      return;
    }
    if (_refreshing) {
      _again = true;
      return;
    }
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

  Future<void> _loadIncoming() async {
    if (client || _incomingLoading) return;
    if (mounted) setState(() => _incomingLoading = true);
    List<Consultation>? consults;
    OpenRequestHome? reqHome;
    Object? firstError;

    await Future.wait([
      () async {
        try {
          final (items, _) = await ConsultationService.instance.list(status: 'open', limit: 20);
          consults = [for (final c in items) if (c.pending || c.proposed || c.chatThreadId == null) c];
        } catch (e) {
          firstError ??= e;
        }
      }(),
      if (Session.instance.verifiedAdvocate)
        () async {
          try {
            reqHome = await OpenRequestService.instance.home();
          } catch (e) {
            // Unverified or unavailable open requests shouldn't hide consultations.
            if (e is! ApiException || (e.code != 'ADVOCATE_NOT_VERIFIED' && e.status != 403)) {
              firstError ??= e;
            }
          }
        }(),
    ]);

    if (!mounted) return;
    setState(() {
      _incomingLoading = false;
      if (consults != null) _incomingConsults = consults!;
      if (reqHome != null) {
        _incomingRequests = [for (final r in reqHome!.items) if (!r.accepted) r];
        _incomingLocationNeeded = reqHome!.locationNeeded;
      }
      _incomingLoaded = consults != null || reqHome != null;
      _incomingError = !_incomingLoaded ? firstError : null;
    });
  }

  Future<void> _open(ChatThreadInfo t) async {
    await push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
    if (!mounted) return;
    _quiet();
    MeService.instance.refreshQuietly();
  }

  Future<void> _newChat() async {
    final a = await push<AdvocateCard>(context, const AdvocatePickerScreen(title: 'New chat'));
    if (a == null || !mounted) return;
    try {
      final t = await ChatService.instance.openWith(a.id);
      if (!mounted) return;
      await push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
      if (mounted) _quiet();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _newGroup() async {
    await newGroup(context);
    if (mounted) _quiet();
  }

  Future<void> _openConsultation(Consultation c) async {
    await push(context, ConsultationDetailScreen(id: c.id, initial: c));
    if (!mounted) return;
    _loadIncoming();
    _quiet();
  }

  Future<void> _acceptConsultation(Consultation c) async {
    try {
      final accepted = await ConsultationService.instance.accept(c.id);
      if (!mounted) return;
      showToast(context, 'Accepted. Chat opened with ${accepted.client.name}.');
      _loadIncoming();
      _quiet();
      if (accepted.chatThreadId != null) {
        await push(context, ChatScreen(threadId: accepted.chatThreadId!, title: accepted.client.name));
        if (mounted) _quiet();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e.status == 409 || e.status == 404) _loadIncoming();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _hideRequest(OpenRequest r) async {
    setState(() => _incomingRequests = [for (final x in _incomingRequests) if (x.id != r.id) x]);
    try {
      await OpenRequestService.instance.hide(r.id);
    } catch (e) {
      if (mounted) {
        showApiError(context, e);
        _loadIncoming();
      }
    }
  }

  static bool _matches(ChatThreadInfo t, String q) => q.isEmpty || '${t.title} ${t.subtitle ?? ''} ${t.preview}'.toLowerCase().contains(q);

  List<Widget> _header(BuildContext context) {
    final labels = [
      for (final entry in _kinds.entries)
        entry.key == 'incoming' && _incomingCount > 0 ? '${entry.value} · $_incomingCount' : entry.value,
    ];
    return [
      PageHeading(
        'Messages',
        padding: EdgeInsets.fromLTRB(Space.gutter, widget.showBack ? Space.xs : Space.sm, Space.gutter, 0),
        trailing: !widget.showBack && !client
            ? Row(children: [
                CircleIconButton(LucideIcons.squarePen, onTap: _newChat),
                const SizedBox(width: 8),
                CircleIconButton(LucideIcons.usersRound, onTap: _newGroup),
              ])
            : null,
      ),
      const SizedBox(height: Space.md),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: SearchField(
          hint: kind == 'incoming' ? 'Search incoming requests' : 'Search by name',
          controller: search,
          onChanged: (_) => setState(() {}),
        ),
      ),
      if (!client) ...[
        const SizedBox(height: Space.sm),
        ChipRow(
          labels: labels,
          selected: _kinds.keys.toList().indexOf(kind),
          onSelect: (i) {
            final next = _kinds.keys.elementAt(i);
            setState(() => kind = next);
            if (next == 'incoming') {
              _loadIncoming();
            } else {
              pager.load(reset: true);
            }
          },
        ),
      ],
      const SizedBox(height: Space.sm),
    ];
  }

  Widget _incomingBanner() => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
        child: AppCard(
          color: AppColors.brassSoft,
          borderColor: AppColors.brass.withValues(alpha: 0.28),
          onTap: () => setState(() => kind = 'incoming'),
          child: Row(children: [
            const IconTile(LucideIcons.inbox, bg: AppColors.brass, fg: Colors.white, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  _incomingCount == 1 ? '1 incoming chat request' : '$_incomingCount incoming chat requests',
                  style: AppText.titleSm,
                ),
                Text('Waiting for your reply to start a chat', style: AppText.caption),
              ]),
            ),
            const Pill('Review', tone: Tone.brass),
          ]),
        ),
      );

  Widget _incomingBody(BuildContext context, String q) {
    final consults = [
      for (final c in _incomingConsults)
        if (q.isEmpty ||
            c.client.name.toLowerCase().contains(q) ||
            (c.description?.toLowerCase().contains(q) ?? false) ||
            c.matterType.toLowerCase().contains(q))
          c,
    ];
    final reqs = [
      for (final r in _incomingRequests)
        if (q.isEmpty || r.description.toLowerCase().contains(q) || r.areaText.toLowerCase().contains(q) || r.matterType.toLowerCase().contains(q))
          r,
    ];
    return RefreshIndicator(
      onRefresh: _loadIncoming,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: widget.showBack ? pageBottom(context) : Space.dock),
        children: [
          ..._header(context),
          if (_incomingLoading && !_incomingLoaded)
            const LoadingBlock()
          else if (_incomingError != null && !_incomingLoaded)
            ErrorBlock(error: _incomingError!, onRetry: _loadIncoming)
          else if (consults.isEmpty && reqs.isEmpty && !_incomingLocationNeeded)
            const EmptyBlock(
              'No incoming chat requests',
              icon: LucideIcons.inbox,
              detail: 'Consultation requests and nearby client requests waiting to start a chat appear here.',
            )
          else ...[
            if (consults.isNotEmpty) ...[
              const SectionHeader('Consultation requests'),
              for (final c in consults)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    ConsultationCard(c: c, client: false, onTap: () => _openConsultation(c)),
                    if (c.pending)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(children: [
                          Expanded(
                            child: AppButton('Review', compact: true, tone: ButtonTone.secondary, onTap: () => _openConsultation(c)),
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            flex: 2,
                            child: AppButton('Accept & chat', compact: true, icon: LucideIcons.messageCircle, onTap: () => _acceptConsultation(c)),
                          ),
                        ]),
                      ),
                  ]),
                ),
            ],
            if (reqs.isNotEmpty || _incomingLocationNeeded) ...[
              const SectionHeader('Nearby client requests'),
              if (_incomingLocationNeeded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                  child: AppCard(
                    onTap: () async {
                      await askChamberLocation(context);
                      if (mounted) _loadIncoming();
                    },
                    child: Row(children: [
                      const IconTile(LucideIcons.mapPin, bg: AppColors.navySoft, fg: AppColors.navy),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Set your chamber location', style: AppText.titleSm),
                          Text('To see client requests near you ready to chat', style: AppText.caption),
                        ]),
                      ),
                      const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
                    ]),
                  ),
                ),
              for (final r in reqs)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                  child: OpenRequestCard(
                    r: r,
                    onTap: () async {
                      await push(context, OpenRequestScreen(requestId: r.id, initial: r));
                      if (mounted) _loadIncoming();
                    },
                    onAccept: () async {
                      final x = await acceptRequest(context, r, onStale: _loadIncoming);
                      if (x != null && mounted) {
                        _loadIncoming();
                        _quiet();
                      }
                    },
                    onHide: () => _hideRequest(r),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = search.text.trim().toLowerCase();
    final Widget content;
    if (kind == 'incoming' && !client) {
      content = _incomingBody(context, q);
    } else {
      content = PagedList<ChatThreadInfo>(
        pager: pager,
        fullWidth: true,
        bottom: widget.showBack ? pageBottom(context) : Space.dock,
        onRefresh: client ? null : _loadIncoming,
        empty: 'No messages yet',
        emptyIcon: LucideIcons.messageCircle,
        emptyDetail: client ? 'A chat opens when an advocate accepts your consultation.' : 'Message an advocate from their profile, or accept a client\'s request.',
        header: [
          ..._header(context),
          if (!client && kind == null && q.isEmpty && _incomingCount > 0) _incomingBanner(),
        ],
        builder: (context, t) {
          if (!_matches(t, q)) return const SizedBox.shrink();
          final row = _ThreadRow(t: t, onTap: () => _open(t));
          // A line between chats, not after the last one shown.
          if (identical(t, pager.items.lastWhere((x) => _matches(x, q)))) return row;
          return Column(children: [
            row,
            const SectionDivider(padding: EdgeInsets.symmetric(horizontal: Space.gutter)),
          ]);
        },
      );
    }

    if (!widget.showBack) return SafeArea(bottom: false, child: content);
    return Scaffold(
      // Groups and new advocate chats are for advocates only.
      appBar: TopBar(
        actions: [
          if (!client) ...[
            CircleIconButton(LucideIcons.squarePen, onTap: _newChat),
            const SizedBox(width: 8),
            CircleIconButton(LucideIcons.usersRound, onTap: _newGroup),
          ],
        ],
      ),
      body: content,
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
