import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/media/open_file.dart';
import '../../core/media/pick_file.dart';
import '../../core/media/voice_recorder.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/chat_service.dart';
import '../../data/api/file_service.dart';
import '../../data/api/me_service.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/notification_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint, SosMessage, SosService;
import '../../services/location_service.dart';
import '../../services/realtime_service.dart';
import '../../services/sos_message.dart';
import '../../state/session.dart';
import '../client/advocate_profile_screen.dart';
import '../consultations/consultation_screen.dart';
import '../consultations/slot_form.dart' show askReport;
import '../sos/sos_message_widgets.dart' show SosMessageCard;
import '../sos/sos_widgets.dart' show navigateTo;
import 'chat_screen.dart' show ThreadAvatar;
import 'group_screens.dart';

/// One chat. REST loads and sends; the socket brings new messages, edits,
/// read marks and typing. After a reconnect the missed messages are fetched
/// with `after`. A message keeps its `clientMsgId` on retry, so it is never
/// sent twice.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.threadId, this.title, this.thread, this.sosIncidentId});
  final String threadId;

  /// Of an SOS chat, when it is known before the chat has loaded.
  final String? sosIncidentId;
  final String? title;
  final ChatThreadInfo? thread;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final svc = ChatService.instance;
  late ChatThreadInfo? t = widget.thread;

  /// Newest first.
  final items = <ChatMessage>[];
  String? older;
  bool loaded = false, loadingOlder = false;
  Object? error;
  bool uploading = false;

  final input = TextEditingController();
  ChatMessage? replying;
  ChatMessage? editing;

  StreamSubscription<SocketEvent>? _sub;
  final _typers = <String, Timer>{};
  Timer? _typingStop;
  DateTime? _typingSent;
  String? _readUpTo;
  String? _outerThread;

  String get me => svc.myId;

  @override
  void initState() {
    super.initState();
    _outerThread = svc.openThreadId;
    svc.openThreadId = widget.threadId;
    svc.join(widget.threadId);
    _sub = RealtimeService.instance.events.listen(_onEvent);
    input.addListener(_onTyping);
    SosMessageOutbox.instance.addListener(_onSosSent);
    _sosGone = SosService.instance.messageGone.where((x) => x == _sosId).listen((_) {
      if (mounted) setState(() => sosMessage = null);
    });
    _load();
    _loadSos();
  }

  @override
  void dispose() {
    svc.leave(widget.threadId);
    if (svc.openThreadId == widget.threadId) svc.openThreadId = _outerThread;
    _sub?.cancel();
    SosMessageOutbox.instance.removeListener(_onSosSent);
    _sosGone?.cancel();
    _typingStop?.cancel();
    for (final x in _typers.values) {
      x.cancel();
    }
    input.dispose();
    super.dispose();
  }

  // ---- loading ----

  bool _gone = false;

  /// I'm not in this chat any more (removed, left, deleted): every call is
  /// 404. Leave the chat and whatever is open on top of it.
  void _close([String text = 'This chat isn\'t available any more.']) {
    if (_gone || !mounted) return;
    _gone = true;
    showToast(context, text, icon: LucideIcons.info);
    final nav = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route == null) return;
    nav.popUntil((r) => r == route);
    if (nav.canPop()) nav.pop();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final (info, page) = await (svc.thread(widget.threadId), svc.messages(widget.threadId)).wait;
      if (!mounted) return;
      setState(() {
        t = info;
        final waiting = [for (final m in items) if (m.send != ChatSend.sent) m];
        items
          ..clear()
          ..addAll(waiting)
          ..addAll(page.$1);
        older = page.$2;
        loaded = true;
      });
      _markRead();
      if (sosMine == null) _loadSos();
    } catch (e) {
      if (!mounted) return;
      final x = e is ParallelWaitError ? _first(e) : e;
      x is ApiException && x.status == 404 ? _close() : setState(() => error = x);
    }
  }

  // ---- the SOS message, pinned at the top ----

  SosMessage? sosMessage;

  /// Whether I raised it; null until the SOS has loaded.
  bool? sosMine;
  String? sosFrom;
  bool _sosLoading = false;
  StreamSubscription<String>? _sosGone;
  String? get _sosId => t?.sosIncidentId ?? widget.sosIncidentId;

  Future<void> _loadSos() async {
    final id = _sosId;
    if (id == null || _sosLoading) return;
    _sosLoading = true;
    try {
      final i = await SosService.instance.incident(id);
      if (!mounted) return;
      setState(() {
        sosMine = i.myRole == 'requester';
        sosFrom = i.requester?.name;
      });
      _setSos(i.message ?? (i.hasMessage ? await SosService.instance.message(id) : null));
      _onSosSent();
    } catch (_) {
      // The chat works without it; the next connect tries again.
    } finally {
      _sosLoading = false;
    }
  }

  /// Answers can overtake each other: the later one stays.
  void _setSos(SosMessage? m) {
    if (mounted && m != null && !m.before(sosMessage)) setState(() => sosMessage = m);
  }

  /// What I just added to my own SOS.
  void _onSosSent() {
    final id = _sosId;
    if (id != null) _setSos(SosMessageOutbox.instance.sent(id));
  }

  /// Folded by hand; null follows the keyboard, which leaves little room.
  bool? _sosFolded;

  /// Pinned above the messages, as on the SOS screen.
  Widget _sosCard() {
    final mine = sosMine == true, first = sosFrom?.split(' ').first;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final folded = _sosFolded ?? typing;
    return Container(
      decoration: const BoxDecoration(color: AppColors.paper, border: Border(bottom: BorderSide(color: AppColors.line))),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * (typing ? 0.25 : 0.45)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, Space.sm),
        child: SosMessageCard(
          incidentId: _sosId!,
          message: sosMessage!,
          title: mine ? 'Your SOS message' : (first == null || first.isEmpty ? 'SOS message' : '$first\'s SOS message'),
          folded: folded,
          onFold: () => setState(() => _sosFolded = !folded),
        ),
      ),
    );
  }

  static Object _first(ParallelWaitError e) {
    final (a, b) = e.errors as (AsyncError?, AsyncError?);
    return (a ?? b)!.error;
  }

  Future<void> _older() async {
    final c = older;
    if (c == null || loadingOlder) return;
    loadingOlder = true;
    try {
      final (page, next) = await svc.messages(widget.threadId, before: c);
      if (!mounted) return;
      setState(() {
        for (final m in page) {
          if (!items.any((x) => x.id == m.id)) items.add(m);
        }
        older = next;
      });
    } catch (_) {
      // Scrolling again retries.
    } finally {
      loadingOlder = false;
    }
  }

  /// What I missed while offline.
  Future<void> _catchUp() async {
    if (!loaded) return _load();
    svc.join(widget.threadId);
    var last = items.where((m) => m.send == ChatSend.sent).firstOrNull?.id;
    if (last == null) return _load();
    try {
      for (var i = 0; i < 20 && mounted; i++) {
        final (page, next) = await svc.messages(widget.threadId, after: last, limit: 50);
        if (!mounted || page.isEmpty) break;
        setState(() => page.forEach(_upsert));
        last = page.last.id;
        if (next == null) break;
      }
      _markRead();
      _refreshThread();
    } on ApiException catch (e) {
      if (e.status == 404) _close();
    } catch (_) {}
  }

  Future<void> _refreshThread() async {
    try {
      final r = await svc.thread(widget.threadId);
      if (mounted) setState(() => t = r);
    } on ApiException catch (e) {
      if (e.status == 404) _close();
    } catch (_) {}
  }

  /// Adds or replaces a message by id or by my clientMsgId.
  void _upsert(ChatMessage m) {
    final i = items.indexWhere((x) => x.id == m.id || (m.clientMsgId != null && x.clientMsgId == m.clientMsgId));
    if (i >= 0) {
      items[i] = m;
    } else {
      final at = items.indexWhere((x) => x.send == ChatSend.sent && !x.createdAt.isAfter(m.createdAt));
      items.insert(at < 0 ? items.length : at, m);
    }
  }

  void _markRead() {
    final last = items.where((m) => m.send == ChatSend.sent).firstOrNull;
    if (last == null || last.id == _readUpTo) return;
    _readUpTo = last.id;
    svc.markRead(widget.threadId, last.id).then((_) {
      NotificationService.instance.refreshCount();
      MeService.instance.refreshQuietly();
    });
  }

  // ---- socket ----

  void _onEvent(SocketEvent e) {
    if (!mounted) return;
    if (e.name == 'connect') {
      _catchUp();
      _loadSos();
      return;
    }
    if (e.name == 'sos:message' && _sosId != null && e.data['incidentId'] == _sosId) return _setSos(SosMessage.parse(e.data['message']));
    if (e.data['threadId'] != widget.threadId) return;
    switch (e.name) {
      case 'chat:message':
        final m = ChatMessage.fromJson(e.data);
        setState(() {
          _typers.remove(m.senderId)?.cancel();
          _upsert(m);
        });
        _markRead();
        if (m.system) _refreshThread();
      case 'chat:updated':
        setState(() {
          final m = ChatMessage.fromJson(e.data);
          if (items.any((x) => x.id == m.id)) _upsert(m);
          if (editing?.id == m.id && m.deleted) _stopEditing();
        });
      case 'chat:group':
        e.data['removed'] == true ? _close('You\'re no longer in this group.') : _refreshThread();
      case 'chat:read':
        if (e.data['userId'] != me) _refreshThread();
      case 'chat:typing':
        final who = '${e.data['userId']}';
        if (who == me) return;
        setState(() {
          _typers.remove(who)?.cancel();
          if (e.data['typing'] == true) {
            _typers[who] = Timer(const Duration(seconds: 6), () {
              if (mounted) setState(() => _typers.remove(who));
            });
          }
        });
    }
  }

  void _onTyping() {
    setState(() {});
    if (editing != null || t?.readOnly == true) return;
    _typingStop?.cancel();
    if (input.text.isEmpty) return _stopTyping();
    final now = DateTime.now();
    if (_typingSent == null || now.difference(_typingSent!) > const Duration(seconds: 3)) {
      _typingSent = now;
      svc.typing(widget.threadId, true);
    }
    _typingStop = Timer(const Duration(seconds: 4), _stopTyping);
  }

  void _stopTyping() {
    if (_typingSent == null) return;
    _typingSent = null;
    svc.typing(widget.threadId, false);
  }

  // ---- sending ----

  Future<void> _sendText() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    if (text.length > chatTextMax) return showToast(context, 'Keep it under 4,000 characters.', icon: LucideIcons.circleAlert);
    final e = editing;
    if (e != null) {
      try {
        final m = await svc.edit(widget.threadId, e.id, text);
        if (!mounted) return;
        setState(() {
          _upsert(m);
          _stopEditing();
        });
      } catch (x) {
        if (mounted) showApiError(context, x);
      }
      return;
    }
    final draft = ChatDraft.text(text, replyTo: replying?.id);
    input.clear();
    _stopTyping();
    _send(draft);
  }

  Future<void> _send(ChatDraft d, {LocalFile? file, int? sec}) async {
    final pending = ChatMessage(
      id: 'local-${d.clientMsgId}',
      threadId: widget.threadId,
      kind: d.kind,
      senderId: me,
      body: d.body,
      file: file == null ? null : ChatFile(id: d.fileId!, mime: file.mime, sizeBytes: file.bytes.length),
      lat: d.lat,
      lng: d.lng,
      durationSec: sec,
      replyTo: d.replyTo,
      createdAt: DateTime.now(),
      clientMsgId: d.clientMsgId,
      send: ChatSend.sending,
      draft: d,
    );
    setState(() {
      final i = items.indexWhere((m) => m.clientMsgId == d.clientMsgId);
      i >= 0 ? items[i] = items[i].withSend(ChatSend.sending) : items.insert(0, pending);
      replying = null;
    });
    try {
      final m = await svc.send(widget.threadId, d);
      if (!mounted) return;
      setState(() => _upsert(m));
      _markRead();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final i = items.indexWhere((m) => m.clientMsgId == d.clientMsgId);
        // The socket may already have brought it.
        if (i >= 0 && items[i].send != ChatSend.sent) items[i] = items[i].withSend(ChatSend.failed);
      });
      showApiError(context, e);
      if (e is ApiException && (e.code == 'CHAT_READ_ONLY' || e.status == 404)) _refreshThread();
    }
  }

  Future<void> _attach() async {
    final what = await showAppSheet<String>(
      context,
      title: 'Attach',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, icon, label) in const [
              ('camera', LucideIcons.camera, 'Take a photo'),
              ('library', LucideIcons.image, 'Choose a photo'),
              ('document', LucideIcons.fileText, 'PDF or Word document'),
              ('location', LucideIcons.mapPin, 'My location'),
            ])
              ListRow(leading: IconTile(icon, bg: AppColors.navySoft, fg: AppColors.navy), title: label, chevron: false, onTap: () => Navigator.of(ctx).pop(k)),
          ]),
        ),
      ),
    );
    if (what == null || !mounted) return;
    if (what == 'location') return _sendLocation();
    final f = await pickLocalFile(context, PickSource.values.byName(what));
    if (f != null && mounted) _upload(f, 'chat');
  }

  Future<void> _sendLocation() async {
    final p = await LocationService.instance.here(ask: true);
    if (!mounted) return;
    if (p == null) return showToast(context, 'Couldn\'t get your location. Allow it in Settings and try again.', icon: LucideIcons.mapPinOff);
    if (await confirm(context, title: 'Send your location?', message: 'They see where you are now. It isn\'t live and won\'t update.', action: 'Send', destructive: false)) {
      _send(ChatDraft.location(p.lat, p.lng, replyTo: replying?.id));
    }
  }

  Future<void> _record() async {
    final r = await showAppSheet<(String, int)>(context, title: 'Voice message', child: const VoiceRecorder(maxSec: chatVoiceMaxSec, action: 'Stop and send'));
    if (r == null || !mounted) return;
    final file = File(r.$1);
    try {
      await _upload(LocalFile(bytes: await file.readAsBytes(), name: 'voice.m4a', mime: 'audio/m4a'), 'chat_voice', sec: r.$2);
    } finally {
      file.delete().ignore();
    }
  }

  Future<void> _upload(LocalFile f, String purpose, {int? sec}) async {
    setState(() => uploading = true);
    try {
      final s = await FileService.instance.upload(f, purpose, durationSec: sec);
      if (!mounted) return;
      setState(() => uploading = false);
      await _send(sec == null ? ChatDraft.file(s.id, replyTo: replying?.id) : ChatDraft.voice(s.id, replyTo: replying?.id), file: f, sec: sec);
    } catch (e) {
      if (!mounted) return;
      // SOS is never part of a plan: no upgrade sheet in its chat.
      if (t?.sos == true && e is ApiException && e.code == 'PLAN_LIMIT_REACHED') {
        showToast(context, 'Couldn\'t send this. You can still write a message.', icon: LucideIcons.circleAlert);
      } else {
        showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  // ---- message actions ----

  void _stopEditing() {
    editing = null;
    input.clear();
  }

  Future<void> _actions(ChatMessage m) async {
    if (m.system || m.deleted) return;
    if (m.send == ChatSend.sending) return;
    final mine = m.senderId == me;
    final age = DateTime.now().difference(m.createdAt);
    final canWrite = t?.readOnly != true;
    final pick = await showAppSheet<String>(
      context,
      title: 'Message',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, icon, label, show) in [
              ('retry', LucideIcons.refreshCw, 'Try again', m.send == ChatSend.failed),
              ('drop', LucideIcons.x, 'Don\'t send', m.send == ChatSend.failed),
              ('reply', LucideIcons.reply, 'Reply', m.send == ChatSend.sent && canWrite),
              ('copy', LucideIcons.copy, 'Copy text', m.body != null),
              ('edit', LucideIcons.pencil, 'Edit', m.send == ChatSend.sent && mine && m.kind == 'text' && age < chatEditWindow && canWrite),
              ('delete', LucideIcons.trash2, 'Delete for everyone', m.send == ChatSend.sent && ((mine && age < chatDeleteWindow) || t?.isAdmin == true)),
              ('report', LucideIcons.flag, 'Report', m.send == ChatSend.sent && !mine && m.senderId != null),
            ])
              if (show)
                ListRow(
                  leading: Icon(icon, size: 20, color: k == 'delete' || k == 'report' ? AppColors.oxblood : AppColors.ink2),
                  title: label,
                  titleStyle: k == 'delete' || k == 'report' ? AppText.titleSm.copyWith(color: AppColors.oxblood) : null,
                  chevron: false,
                  onTap: () => Navigator.of(ctx).pop(k),
                ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'retry':
        _send(m.draft!);
      case 'drop':
        setState(() => items.remove(m));
      case 'reply':
        setState(() {
          if (editing != null) _stopEditing();
          replying = m;
        });
      case 'copy':
        Clipboard.setData(ClipboardData(text: m.body!));
        showToast(context, 'Copied', icon: LucideIcons.copy);
      case 'edit':
        setState(() {
          replying = null;
          editing = m;
          input.text = m.body ?? '';
        });
      case 'delete':
        try {
          await svc.delete(widget.threadId, m.id);
          if (!mounted) return;
          setState(() => _upsert(ChatMessage(id: m.id, threadId: m.threadId, kind: m.kind, senderId: m.senderId, createdAt: m.createdAt, deletedAt: DateTime.now(), deletedReason: mine ? null : 'group_admin')));
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      case 'report':
        final r = await askReport(context, title: 'Report this message', reasons: chatReportReasons);
        if (r == null || !mounted) return;
        try {
          await svc.report(widget.threadId, m.id, r.$1, note: r.$2);
          if (mounted) showToast(context, 'Reported. Thank you.');
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
    }
  }

  // ---- thread menu ----

  Future<void> _info() async {
    final r = await push<Object>(context, GroupInfoScreen(thread: t!));
    if (!mounted) return;
    if (r == leftGroup) return _close('You\'re no longer in this group.');
    if (r is ChatThreadInfo) setState(() => t = r);
  }

  Future<void> _menu() async {
    final x = t;
    if (x == null) return;
    final other = x.otherMember;
    final pick = await showAppSheet<String>(
      context,
      title: x.title,
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, icon, label, show) in [
              ('info', LucideIcons.users, 'Group info', x.isGroup),
              ('profile', LucideIcons.circleUser, 'View profile', other?.role == 'advocate'),
              ('consultation', LucideIcons.calendarClock, 'View consultation', x.consultationId != null),
              ('unmute', LucideIcons.bell, 'Unmute', x.muted),
              ('mute8', LucideIcons.bellOff, 'Mute for 8 hours', !x.muted && !x.sos),
              ('mute', LucideIcons.bellOff, 'Mute for a year', !x.muted && !x.sos),
              ('unblock', LucideIcons.userCheck, 'Unblock', other != null && x.blockedByMe),
              ('block', LucideIcons.ban, 'Block', other != null && !x.sos && !x.blockedByMe),
            ])
              if (show)
                ListRow(
                  leading: Icon(icon, size: 20, color: k == 'block' ? AppColors.oxblood : AppColors.ink2),
                  title: label,
                  titleStyle: k == 'block' ? AppText.titleSm.copyWith(color: AppColors.oxblood) : null,
                  chevron: false,
                  onTap: () => Navigator.of(ctx).pop(k),
                ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    try {
      switch (pick) {
        case 'info':
          _info();
        case 'profile':
          push(context, AdvocateProfileScreen(advocateId: other!.id));
        case 'consultation':
          push(context, ConsultationDetailScreen(id: x.consultationId!));
        case 'unmute':
          await svc.mute(x.id, null);
          if (mounted) setState(() => t = t?.copyWith(unmute: true));
        case 'mute8' || 'mute':
          final until = await svc.mute(x.id, DateTime.now().add(pick == 'mute8' ? const Duration(hours: 8) : const Duration(days: 365)));
          if (!mounted) return;
          setState(() => t = t?.copyWith(mutedUntil: until));
          showToast(context, 'Muted', icon: LucideIcons.bellOff);
        case 'unblock':
          await NearbyService.instance.unblock(other!.id);
          await _refreshThread();
        case 'block':
          if (!await confirm(context, title: 'Block ${x.title}?', message: 'You won\'t be able to message or find each other.', action: 'Block')) return;
          await NearbyService.instance.block(other!.id);
          await _refreshThread();
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  // ---- view ----

  String get _subtitle {
    final x = t;
    if (_typers.isNotEmpty) return x?.many == true ? 'Someone is typing…' : 'Typing…';
    if (x == null) return '';
    return x.subtitle ??
        switch (x.kind) {
          'sos' => 'SOS chat',
          'consultation' => Session.instance.role == Role.client ? 'Your advocate' : 'Client',
          _ => x.otherMember?.role == 'advocate' ? 'Advocate' : '',
        };
  }

  @override
  Widget build(BuildContext context) {
    final x = t;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          decoration: const BoxDecoration(color: AppColors.paper, border: Border(bottom: BorderSide(color: AppColors.line))),
          child: SizedBox(
            height: 64,
            child: Row(children: [
              const SizedBox(width: 12),
              CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              if (x != null) ThreadAvatar(x, size: 38) else Avatar(widget.title ?? 'Chat', size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: x?.isGroup == true ? _info : null,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x?.title ?? widget.title ?? 'Chat', style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (_subtitle.isNotEmpty) Text(_subtitle, style: AppText.caption.copyWith(color: _typers.isEmpty ? AppColors.ink3 : AppColors.green), maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
                ),
              ),
              if (x != null) CircleIconButton(LucideIcons.ellipsis, filled: false, onTap: _menu),
              const SizedBox(width: 8),
            ]),
          ),
        ),
      ),
      body: !loaded
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : Column(children: [
              if (sosMessage?.isEmpty == false) _sosCard(),
              Expanded(child: items.isEmpty ? EmptyBlock('No messages yet', icon: LucideIcons.messageCircle, detail: x?.readOnly == true ? null : 'Say hello.') : _list()),
              if (x?.readOnly == true) _closed(x!) else _composer(),
            ]),
    );
  }

  Widget _list() => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.extentAfter < 400) _older();
          return false;
        },
        child: ListView.builder(
          reverse: true,
          padding: const EdgeInsets.all(Space.md),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final m = items[i];
            final prev = i + 1 < items.length ? items[i + 1] : null;
            final day = Fmt.ymd(Fmt.toIst(m.createdAt));
            final newDay = prev == null ? older == null : Fmt.ymd(Fmt.toIst(prev.createdAt)) != day;
            final author = t?.many == true && m.senderId != me && !m.system && (newDay || prev?.senderId != m.senderId) ? _name(m.senderId) : null;
            return Column(key: ValueKey(m.clientMsgId ?? m.id), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (newDay) Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: Space.md), child: Text(Fmt.relative(day), style: AppText.caption))),
              _Bubble(m: m, me: m.senderId == me, author: author, read: _isRead(m), readBy: t?.isGroup == true && m.senderId == me ? _readCount(m) : 0, replied: m.replyTo == null ? null : items.where((x) => x.id == m.replyTo).firstOrNull, onLongPress: () => _actions(m)),
            ]);
          },
        ),
      );

  String _name(String? id) => id == null ? 'Deleted user' : (t?.members.where((m) => m.id == id).firstOrNull?.name ?? (t?.otherMember?.id == id ? t!.otherMember!.name : null) ?? 'Member');

  /// In a group: how many have read it, from the message or from how far each
  /// member has read since.
  int _readCount(ChatMessage m) {
    final at = items.indexOf(m);
    var n = 0;
    for (final x in t?.members ?? const <ChatMember>[]) {
      if (x.id == me || x.left || x.lastReadMessageId == null) continue;
      final i = items.indexWhere((y) => y.id == x.lastReadMessageId);
      if (i >= 0 && i <= at) n++;
    }
    return n > m.readByCount ? n : m.readByCount;
  }

  /// Read when everyone else has read up to it (or past it).
  bool _isRead(ChatMessage m) {
    if (m.readByAll) return true;
    final others = [for (final x in t?.members ?? const <ChatMember>[]) if (x.id != me && !x.left) x, if ((t?.members ?? const []).isEmpty) ?t?.otherMember];
    if (others.isEmpty) return false;
    final at = items.indexOf(m);
    return others.every((o) {
      final i = items.indexWhere((x) => x.id == o.lastReadMessageId);
      return i >= 0 && i <= at;
    });
  }

  Widget _closed(ChatThreadInfo x) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: NoteBox(
            x.blockedByMe ? 'You blocked this person. Unblock them to send messages.' : (x.sos ? 'This SOS has ended. The chat stays here to read.' : 'You can\'t send messages in this chat any more.'),
            icon: LucideIcons.lock,
          ),
        ),
      );

  Widget _composer() {
    final ctx = editing ?? replying;
    final hasText = input.text.trim().isNotEmpty;
    return Container(
      decoration: const BoxDecoration(color: AppColors.paper, border: Border(top: BorderSide(color: AppColors.line))),
      padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + MediaQuery.paddingOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (ctx != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Icon(editing != null ? LucideIcons.pencil : LucideIcons.reply, size: 15, color: AppColors.navy),
              const SizedBox(width: 8),
              Expanded(child: Text(editing != null ? 'Editing message' : _snippet(ctx), style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis)),
              Pressable(
                onTap: () => setState(() {
                  if (editing != null) _stopEditing();
                  replying = null;
                }),
                child: const Padding(padding: EdgeInsets.all(6), child: Icon(LucideIcons.x, size: 16, color: AppColors.ink3)),
              ),
            ]),
          ),
        if (uploading) const Padding(padding: EdgeInsets.only(bottom: 8), child: LinearProgressIndicator(minHeight: 2)),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (editing == null) ...[CircleIconButton(LucideIcons.plus, onTap: uploading ? null : _attach), const SizedBox(width: 8)],
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 42),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(21), border: Border.all(color: AppColors.line)),
              child: TextField(
                controller: input,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                style: AppText.body.copyWith(color: AppColors.ink, height: 1.35),
                decoration: InputDecoration(isDense: true, border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 10), hintText: 'Message', hintStyle: AppText.body.copyWith(color: AppColors.ink4)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Pressable(
            onTap: hasText || editing != null ? _sendText : (uploading ? null : _record),
            child: Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
              child: Icon(editing != null ? LucideIcons.check : (hasText ? LucideIcons.arrowUp : LucideIcons.mic), size: 18, color: Colors.white, semanticLabel: editing != null ? 'Save' : (hasText ? 'Send' : 'Record a voice message')),
            ),
          ),
        ]),
      ]),
    );
  }
}

String _snippet(ChatMessage m) => m.deleted
    ? m.deletedText
    : switch (m.kind) { 'voice' => 'Voice message', 'location' => 'Location', 'file' => m.body ?? m.file?.label ?? 'File', _ => m.body ?? '' };

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.me, this.author, required this.read, this.readBy = 0, this.replied, required this.onLongPress});
  final ChatMessage m;
  final bool me;
  final String? author;
  final bool read;

  /// Groups: how many members have read my message.
  final int readBy;
  final ChatMessage? replied;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    if (m.system) {
      return Center(
        child: Container(
          margin: const EdgeInsets.only(bottom: Space.sm, top: Space.xs),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(Radii.lg)),
          child: Text(m.body ?? '', textAlign: TextAlign.center, style: AppText.caption.copyWith(fontWeight: FontWeight.w600)),
        ),
      );
    }
    final fg = me ? Colors.white : AppColors.ink;
    final soft = fg.withValues(alpha: 0.7);
    final image = !m.deleted && m.file?.isImage == true;
    final Widget content = m.deleted
        ? Text(m.deletedText, style: AppText.body.copyWith(color: soft, fontStyle: FontStyle.italic, height: 1.4))
        : switch (m.kind) {
            'voice' => _Voice(m: m, fg: fg),
            'location' => _action(
                context,
                fg,
                LucideIcons.mapPin,
                'Location',
                'Open in maps',
                m.lat == null ? null : () => navigateTo(context, GeoPoint(m.lat!, m.lng!)),
              ),
            'file' when image => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Photo(fileId: m.file!.id),
                if (m.body != null) Padding(padding: const EdgeInsets.fromLTRB(6, 8, 6, 0), child: Text(m.body!, style: AppText.body.copyWith(color: fg, height: 1.4))),
              ]),
            'file' => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _action(context, fg, LucideIcons.fileText, m.file?.label ?? 'File', m.file == null ? 'Not available any more' : Fmt.bytes(m.file!.sizeBytes), m.file == null ? null : () => openStoredFile(context, m.file!.id)),
                if (m.body != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(m.body!, style: AppText.body.copyWith(color: fg, height: 1.4))),
              ]),
            _ => Text(m.body ?? 'Update the app to see this message.', style: AppText.body.copyWith(color: fg, height: 1.4)),
          };

    final status = switch (m.send) {
      ChatSend.sending => 'Sending…',
      ChatSend.failed => 'Not sent. Tap to retry.',
      _ => [if (m.editedAt != null && !m.deleted) 'Edited', if (readBy > 0 && !m.deleted) 'Read by $readBy', Fmt.time(m.createdAt)].join(' · '),
    };

    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: me ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          if (author != null) Padding(padding: const EdgeInsets.only(left: 12, bottom: 4, top: 6), child: Text(author!, style: AppText.caption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w600))),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.76),
            child: GestureDetector(
              onLongPress: onLongPress,
              onTap: m.send == ChatSend.failed ? onLongPress : null,
              child: Container(
                padding: EdgeInsets.all(image ? 6 : 12),
                decoration: BoxDecoration(
                  color: me ? (m.send == ChatSend.failed ? AppColors.oxblood : AppColors.navy) : AppColors.surface,
                  border: me ? null : Border.all(color: AppColors.line),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(me ? 18 : 6),
                    bottomRight: Radius.circular(me ? 6 : 18),
                  ),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                  if (replied != null && !m.deleted)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.only(left: 8),
                      decoration: BoxDecoration(border: Border(left: BorderSide(color: me ? Colors.white54 : AppColors.brass, width: 2))),
                      child: Text(_snippet(replied!), style: AppText.caption.copyWith(color: soft), maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  content,
                  const SizedBox(height: 4),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(status, style: AppText.caption.copyWith(fontSize: 10.5, color: me ? Colors.white70 : AppColors.ink4)),
                    if (me && m.send == ChatSend.sent && !m.deleted) ...[
                      const SizedBox(width: 4),
                      Icon(read ? LucideIcons.checkCheck : LucideIcons.check, size: 12, color: read ? const Color(0xFFE6CD98) : Colors.white70, semanticLabel: read ? 'Read' : 'Sent'),
                    ],
                  ]),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _action(BuildContext context, Color fg, IconData icon, String title, String sub, VoidCallback? onTap) => Pressable(
        onTap: onTap,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: me ? Colors.white.withValues(alpha: 0.15) : AppColors.surfaceSunk, borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 17, color: fg),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: AppText.label.copyWith(color: fg)),
              Text(sub, style: AppText.caption.copyWith(color: fg.withValues(alpha: 0.7))),
            ]),
          ),
        ]),
      );
}

/// A photo in a chat. Links last a few minutes, so a new one is fetched
/// when the picture is shown.
class _Photo extends StatefulWidget {
  const _Photo({required this.fileId});
  final String fileId;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late Future<String> url = FileService.instance.url(widget.fileId);

  @override
  void didUpdateWidget(_Photo old) {
    super.didUpdateWidget(old);
    if (old.fileId != widget.fileId) url = FileService.instance.url(widget.fileId);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => openStoredFile(context, widget.fileId),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: SizedBox(
            width: 220,
            height: 220,
            child: FutureBuilder<String>(
              future: url,
              builder: (context, s) {
                const broken = ColoredBox(color: AppColors.surfaceSunk, child: Center(child: Icon(LucideIcons.imageOff, color: AppColors.ink3)));
                if (s.hasError) return broken;
                if (!s.hasData) return const ColoredBox(color: AppColors.surfaceSunk, child: Center(child: Icon(LucideIcons.image, color: AppColors.ink3)));
                return Image.network(s.data!, fit: BoxFit.cover, errorBuilder: (_, _, _) => broken);
              },
            ),
          ),
        ),
      );
}

/// Play / pause a voice message.
class _Voice extends StatefulWidget {
  const _Voice({required this.m, required this.fg});
  final ChatMessage m;
  final Color fg;
  @override
  State<_Voice> createState() => _VoiceState();
}

class _VoiceState extends State<_Voice> {
  /// Only one plays at a time.
  static _VoiceState? _current;
  AudioPlayer? _p;
  StreamSubscription<PlayerState>? _s;
  bool playing = false, loading = false;

  @override
  void dispose() {
    if (_current == this) _current = null;
    _s?.cancel();
    _p?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final id = widget.m.file?.id;
    if (id == null || loading) return;
    if (playing) return _p!.pause();
    setState(() => loading = true);
    try {
      if (_current != this) await _current?._p?.pause();
      _current = this;
      final p = _p ??= AudioPlayer();
      _s ??= p.playerStateStream.listen((s) {
        if (mounted) setState(() => playing = s.playing && s.processingState != ProcessingState.completed);
      });
      if (p.processingState == ProcessingState.idle || p.processingState == ProcessingState.completed) await p.setUrl(await FileService.instance.url(id));
      p.play();
    } catch (e) {
      if (mounted) showToast(context, 'Couldn\'t play the voice message.', icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sec = widget.m.durationSec ?? 0;
    return Pressable(
      onTap: _toggle,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(playing ? LucideIcons.pause : LucideIcons.play, size: 18, color: widget.fg, semanticLabel: playing ? 'Pause' : 'Play voice message'),
        const SizedBox(width: 8),
        for (var i = 0; i < 20; i++)
          Container(
            width: 2.5,
            height: 6.0 + (i * 7 % 13),
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(color: widget.fg.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(2)),
          ),
        const SizedBox(width: 8),
        Text('${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}', style: AppText.caption.copyWith(color: widget.fg.withValues(alpha: 0.8))),
      ]),
    );
  }
}
