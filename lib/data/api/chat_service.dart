import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../services/realtime_service.dart';
import '../../state/session.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import 'json.dart';

/// Edit my text within 15 minutes, delete for everyone within 1 hour.
const chatEditWindow = Duration(minutes: 15);
const chatDeleteWindow = Duration(hours: 1);
const chatTextMax = 4000;

/// Voice messages: at most this long.
const chatVoiceMaxSec = 600;

/// Group chats (16c): advocates only.
const groupTitleMax = 80;
const groupDescriptionMax = 500;

/// People per create / add request, and in a whole group (owner included).
const groupAddMax = 20;
const groupMax = 50;

const chatReportReasons = <String, String>{'spam': 'Spam', 'abuse': 'Abusive', 'harassment': 'Harassment', 'other': 'Something else'};

class ChatMember {
  const ChatMember({required this.id, this.name, this.photoUrl, this.role, this.lastReadMessageId, this.left = false, this.groupRole});
  final String id;
  final String? name;
  final String? photoUrl;

  /// client or advocate
  final String? role;
  final String? lastReadMessageId;
  final bool left;

  /// owner, admin, member; null outside groups.
  final String? groupRole;

  static ChatMember? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    return ChatMember(id: '${j['id']}', name: jStr(j['name']), photoUrl: jStr(j['photoUrl']), role: jStr(j['role']), lastReadMessageId: jStr(j['lastReadMessageId']), left: j['left'] == true, groupRole: jStr(j['groupRole']));
  }
}

/// The `group` part of a thread; null in other chats.
class ChatGroup {
  const ChatGroup({this.description, this.memberCount = 0, this.myRole = 'member'});
  final String? description;
  final int memberCount;

  /// owner, admin, member
  final String myRole;

  static ChatGroup? fromJson(Object? v) {
    final j = jMap(v);
    return j == null ? null : ChatGroup(description: jStr(j['description']), memberCount: jInt(j['memberCount']) ?? 0, myRole: jStr(j['myRole']) ?? 'member');
  }
}

class ChatThreadInfo {
  const ChatThreadInfo({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.avatarUrl,
    this.sosIncidentId,
    this.consultationId,
    this.otherMember,
    this.lastKind,
    this.lastPreview,
    this.lastSenderId,
    this.lastMessageAt,
    this.unreadCount = 0,
    this.mutedUntil,
    this.readOnly = false,
    this.blockedByMe = false,
    this.pinned = false,
    this.members = const [],
    this.group,
  });
  final String id;

  /// direct, consultation, sos, group
  final String kind;
  final String title;
  final String? subtitle;
  final String? avatarUrl;
  final String? sosIncidentId;
  final String? consultationId;
  final ChatMember? otherMember;
  final String? lastKind;
  final String? lastPreview;
  final String? lastSenderId;
  final DateTime? lastMessageAt;
  final int unreadCount;
  final DateTime? mutedUntil;

  /// No more messages can be sent (ended SOS, blocked, deleted account).
  final bool readOnly;
  final bool blockedByMe;
  final bool pinned;
  final List<ChatMember> members;
  final ChatGroup? group;

  bool get isGroup => kind == 'group';
  bool get isOwner => group?.myRole == 'owner';

  /// Owners can do everything admins can.
  bool get isAdmin => isOwner || group?.myRole == 'admin';
  int get memberCount => group?.memberCount ?? members.where((m) => !m.left).length;

  bool get sos => kind == 'sos';

  /// More than two people can be here: show who wrote each message.
  bool get many => kind == 'sos' || kind == 'group';
  bool get muted => mutedUntil != null && mutedUntil!.isAfter(DateTime.now());

  String get preview => switch (lastKind) {
        null => 'No messages yet',
        _ when jStr(lastPreview) != null => lastPreview!,
        'file' => 'File',
        'voice' => 'Voice message',
        'location' => 'Location',
        _ => 'Message',
      };

  ChatThreadInfo copyWith({int? unreadCount, DateTime? mutedUntil, bool unmute = false, bool? readOnly, bool? blockedByMe, String? lastKind, String? lastPreview, String? lastSenderId, DateTime? lastMessageAt}) => ChatThreadInfo(
        id: id,
        kind: kind,
        title: title,
        subtitle: subtitle,
        avatarUrl: avatarUrl,
        sosIncidentId: sosIncidentId,
        consultationId: consultationId,
        otherMember: otherMember,
        lastKind: lastKind ?? this.lastKind,
        lastPreview: lastPreview ?? this.lastPreview,
        lastSenderId: lastSenderId ?? this.lastSenderId,
        lastMessageAt: lastMessageAt ?? this.lastMessageAt,
        unreadCount: unreadCount ?? this.unreadCount,
        mutedUntil: unmute ? null : (mutedUntil ?? this.mutedUntil),
        readOnly: readOnly ?? this.readOnly,
        blockedByMe: blockedByMe ?? this.blockedByMe,
        pinned: pinned,
        members: members,
        group: group,
      );

  factory ChatThreadInfo.fromJson(Map<String, dynamic> j) {
    final last = jMap(j['lastMessage']);
    return ChatThreadInfo(
      id: '${j['id']}',
      kind: '${j['kind'] ?? 'direct'}',
      title: jStr(j['title']) ?? 'Chat',
      subtitle: jStr(j['subtitle']),
      avatarUrl: jStr(j['avatarUrl']),
      sosIncidentId: jStr(j['sosIncidentId']),
      consultationId: jStr(j['consultationId']),
      otherMember: ChatMember.fromJson(j['otherMember']),
      lastKind: jStr(last?['kind']),
      lastPreview: jStr(last?['preview']),
      lastSenderId: jStr(last?['senderId']),
      lastMessageAt: jTime(j['lastMessageAt']) ?? jTime(last?['createdAt']),
      unreadCount: jInt(j['unreadCount']) ?? 0,
      mutedUntil: jTime(j['mutedUntil']),
      readOnly: j['readOnly'] == true,
      blockedByMe: j['blockedByMe'] == true,
      pinned: j['pinned'] == true,
      members: [for (final m in jItems(j, 'members')) ChatMember.fromJson(m)!],
      group: ChatGroup.fromJson(j['group']),
    );
  }
}

class ChatFile {
  const ChatFile({required this.id, required this.mime, this.sizeBytes = 0});
  final String id;
  final String mime;
  final int sizeBytes;
  bool get isImage => mime.startsWith('image/');
  String get label => isImage ? 'Photo' : (mime == 'application/pdf' ? 'PDF document' : 'Word document');
}

/// How a message I am sending stands.
enum ChatSend { sent, sending, failed }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.threadId,
    required this.kind,
    this.senderId,
    this.body,
    this.file,
    this.lat,
    this.lng,
    this.durationSec,
    this.replyTo,
    this.editedAt,
    this.deletedAt,
    this.deletedReason,
    required this.createdAt,
    this.clientMsgId,
    this.readByCount = 0,
    this.readByAll = false,
    this.send = ChatSend.sent,
    this.draft,
  });
  final String id;
  final String threadId;

  /// text, file, voice, location, system
  final String kind;

  /// null for system messages and deleted accounts.
  final String? senderId;
  final String? body;
  final ChatFile? file;
  final double? lat;
  final double? lng;
  final int? durationSec;
  final String? replyTo;
  final DateTime? editedAt;
  final DateTime? deletedAt;

  /// `account_deleted` when the writer's account is gone, `group_admin` when
  /// an owner or admin removed it.
  final String? deletedReason;
  final DateTime createdAt;
  final String? clientMsgId;
  final int readByCount;
  final bool readByAll;
  final ChatSend send;

  /// What to send again when [send] is failed.
  final ChatDraft? draft;

  bool get deleted => deletedAt != null;
  bool get system => kind == 'system';

  String get deletedText => switch (deletedReason) {
        'account_deleted' => 'Deleted user · message removed',
        'group_admin' => 'Removed by an admin',
        _ => 'This message was deleted',
      };

  ChatMessage withSend(ChatSend s) => ChatMessage(
        id: id,
        threadId: threadId,
        kind: kind,
        senderId: senderId,
        body: body,
        file: file,
        lat: lat,
        lng: lng,
        durationSec: durationSec,
        replyTo: replyTo,
        createdAt: createdAt,
        clientMsgId: clientMsgId,
        send: s,
        draft: draft,
      );

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    final f = jMap(j['file']);
    final l = jMap(j['location']);
    final r = jMap(j['readBy']);
    return ChatMessage(
      id: '${j['id']}',
      threadId: '${j['threadId'] ?? ''}',
      kind: '${j['kind'] ?? 'text'}',
      senderId: jStr(j['senderId']),
      body: jStr(j['body']),
      file: f == null ? null : ChatFile(id: '${f['id']}', mime: '${f['mime'] ?? ''}', sizeBytes: jInt(f['sizeBytes']) ?? 0),
      lat: jNum(l?['lat']),
      lng: jNum(l?['lng']),
      durationSec: jInt(j['durationSec']),
      replyTo: jStr(j['replyTo']),
      editedAt: jTime(j['editedAt']),
      deletedAt: jTime(j['deletedAt']),
      deletedReason: jStr(j['deletedReason']),
      createdAt: jTime(j['createdAt']) ?? DateTime.now(),
      clientMsgId: jStr(j['clientMsgId']),
      readByCount: jInt(r?['count']) ?? 0,
      readByAll: r?['all'] == true,
    );
  }
}

/// A message on its way out. The [clientMsgId] stays the same on every retry,
/// so the server never stores it twice.
class ChatDraft {
  ChatDraft.text(this.body, {this.replyTo}) : kind = 'text', fileId = null, lat = null, lng = null;
  ChatDraft.file(this.fileId, {String? caption, this.replyTo}) : kind = 'file', body = caption, lat = null, lng = null;
  ChatDraft.voice(this.fileId, {this.replyTo}) : kind = 'voice', body = null, lat = null, lng = null;
  ChatDraft.location(double this.lat, double this.lng, {this.replyTo}) : kind = 'location', body = null, fileId = null;

  final String kind;
  final String? body;
  final String? fileId;
  final double? lat;
  final double? lng;
  final String? replyTo;
  final String clientMsgId = const Uuid().v4();

  Map<String, Object?> toJson() => {
        'clientMsgId': clientMsgId,
        'kind': kind,
        'replyTo': ?replyTo,
        'body': ?trimmed(body),
        'fileId': ?fileId,
        if (lat != null) 'location': {'lat': lat, 'lng': lng},
      };
}

/// Modules 16a / 16b: chats. REST does the work; the socket only brings
/// live updates (see [RealtimeService]).
class ChatService {
  ChatService._();
  static final instance = ChatService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// My user id, to tell my messages from theirs (`me` in the demo).
  String get myId => Session.instance.user?.id ?? 'me';

  /// The chat on screen: its pushes show no banner.
  String? openThreadId;

  /// SOS chats first, then newest. [kind]: direct, consultation, sos. The API
  /// has no `group` filter: use [groups].
  Future<(List<ChatThreadInfo>, String?)> threads({String? kind, String? cursor, int limit = 30}) async {
    final j = await api.get('/v1/chats', query: {'kind': kind, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) ChatThreadInfo.fromJson(i)], j?['nextCursor'] as String?);
  }

  /// Only my groups, picked out of the full list page by page.
  Future<(List<ChatThreadInfo>, String?)> groups({String? cursor}) async {
    final out = <ChatThreadInfo>[];
    var c = cursor;
    for (var i = 0; i < 10; i++) {
      final (page, next) = await threads(cursor: c, limit: 50);
      out.addAll(page.where((t) => t.isGroup));
      c = next;
      if (c == null || out.length >= 20) break;
    }
    return (out, c);
  }

  Future<ChatThreadInfo> thread(String id) async => ChatThreadInfo.fromJson((await api.get('/v1/chats/$id'))!);

  /// Two advocates: opens (or returns) their chat. Client ↔ advocate: the
  /// chat from their accepted consultation, else 404.
  Future<ChatThreadInfo> openWith(String userId) async => ChatThreadInfo.fromJson((await api.create('/v1/chats', body: {'memberIds': [userId]}))!);

  /// Newest first. Older: [before] = `nextCursor`. Missed while offline:
  /// [after] = the last message id I have.
  Future<(List<ChatMessage>, String?)> messages(String threadId, {String? before, String? after, int limit = 30}) async {
    final j = await api.get('/v1/chats/$threadId/messages', query: {'before': before, 'after': after, 'limit': '$limit'});
    return ([for (final i in jItems(j)) ChatMessage.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<ChatMessage> send(String threadId, ChatDraft d) async => ChatMessage.fromJson((await api.post('/v1/chats/$threadId/messages', auth: true, body: d.toJson()))!);

  Future<ChatMessage> edit(String threadId, String messageId, String body) async => ChatMessage.fromJson((await api.patch('/v1/chats/$threadId/messages/$messageId', body: {'body': body.trim()}))!);

  Future<void> delete(String threadId, String messageId) => api.delete('/v1/chats/$threadId/messages/$messageId');

  Future<void> report(String threadId, String messageId, String reason, {String? note}) => api.create('/v1/chats/$threadId/messages/$messageId/report', body: {'reason': reason, 'note': ?trimmed(note)});

  /// Only moves forward. Best effort: the next open marks it again.
  Future<void> markRead(String threadId, String upToMessageId) async {
    try {
      await api.post('/v1/chats/$threadId/read', auth: true, body: {'upToMessageId': upToMessageId});
    } on ApiException catch (_) {}
  }

  /// null unmutes.
  Future<DateTime?> mute(String threadId, DateTime? until) async => jTime((await api.put('/v1/chats/$threadId/mute', body: {'until': until?.toUtc().toIso8601String()}))?['mutedUntil']);

  // ---- groups (16c) ----

  static String newKey() => const Uuid().v4();

  /// [key]: the Idempotency-Key, the same on a retry. 422
  /// `MEMBERS_NOT_AVAILABLE` names who can't be added in `details.userIds`.
  Future<ChatThreadInfo> createGroup({required String title, String? description, String? photoFileId, required List<String> memberIds, required String key}) async => ChatThreadInfo.fromJson((await api.post(
        '/v1/chats/groups',
        auth: true,
        headers: {'Idempotency-Key': key},
        body: {'title': title.trim(), 'description': ?trimmed(description), 'photoFileId': ?photoFileId, 'memberIds': memberIds},
      ))!);

  /// [fields]: title, description, photoFileId (null removes the photo).
  Future<ChatThreadInfo> updateGroup(String id, Map<String, Object?> fields) async => ChatThreadInfo.fromJson((await api.patch('/v1/chats/$id/group', body: fields))!);

  Future<ChatThreadInfo> addMembers(String id, List<String> userIds) async => ChatThreadInfo.fromJson((await api.post('/v1/chats/$id/members', auth: true, body: {'userIds': userIds}))!);

  Future<void> removeMember(String id, String userId) => api.delete('/v1/chats/$id/members/$userId');

  /// Owner only. [role]: admin, member.
  Future<ChatThreadInfo> setGroupRole(String id, String userId, String role) async => ChatThreadInfo.fromJson((await api.put('/v1/chats/$id/members/$userId/role', body: {'role': role}))!);

  Future<void> leaveGroup(String id) => api.post('/v1/chats/$id/leave', auth: true, body: const {});

  /// Owner only: gone for everyone.
  Future<void> deleteGroup(String id) => api.delete('/v1/chats/$id');

  // ---- socket ----

  void join(String threadId) => RealtimeService.instance.emit('chat:join', {'threadId': threadId});
  void leave(String threadId) => RealtimeService.instance.emit('chat:leave', {'threadId': threadId});
  void typing(String threadId, bool v) => RealtimeService.instance.emit('chat:typing', {'threadId': threadId, 'typing': v});
}
