import 'dart:async';

import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import 'file_service.dart';
import 'json.dart';
import 'network_service.dart';
import 'submit_keys.dart';

const postMaxChars = 3000;
const commentMaxChars = 1000;
const postMaxPhotos = 4;
const postMaxTags = 10;
const postMaxVideoSec = 60;

const postReportReasons = <String, String>{
  'spam': 'Spam',
  'abuse': 'Abuse',
  'harassment': 'Harassment',
  'misinformation': 'Misinformation',
  'solicitation': 'Solicitation',
  'other': 'Other',
};

/// Feed tabs: API value → label.
const feedTabs = <String, String>{'for_you': 'For you', 'following': 'Following', 'district_court': 'District Court'};

final _tag = RegExp(r'^[\p{L}\p{N}_-]{1,30}$', unicode: true);

/// "#Bail matters" → `Bailmatters`; null when it can't be a tag (letters,
/// digits, `_` and `-`, up to 30).
String? cleanTag(String s) {
  final t = s.replaceAll(RegExp(r'[#\s,]'), '');
  return _tag.hasMatch(t) ? t : null;
}

class PostMedia {
  const PostMedia({required this.fileId, this.url, this.expiresAt});
  final String fileId;

  /// Short-lived; null when the file isn't available. Refetch the post when
  /// it has expired.
  final String? url;
  final DateTime? expiresAt;

  bool get expired => expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  factory PostMedia.fromJson(Map<String, dynamic> j) => PostMedia(fileId: '${j['fileId']}', url: jStr(j['url']), expiresAt: jTime(j['expiresAt']));
}

/// The video of a post. Its link is short-lived, like a photo's.
class PostVideo {
  const PostVideo({required this.fileId, this.url, this.expiresAt, this.durationSec, this.thumbnail});
  final String fileId;
  final String? url;
  final DateTime? expiresAt;
  final int? durationSec;
  final PostMedia? thumbnail;

  bool get expired => expiresAt != null && !expiresAt!.isAfter(DateTime.now());

  static PostVideo? fromJson(Object? v) {
    final j = jMap(v);
    if (j == null) return null;
    final t = jMap(j['thumbnail']);
    return PostVideo(fileId: '${j['fileId']}', url: jStr(j['url']), expiresAt: jTime(j['expiresAt']), durationSec: jInt(j['durationSec']), thumbnail: t == null ? null : PostMedia.fromJson(t));
  }
}

class FeedPost {
  const FeedPost({
    required this.id,
    required this.author,
    this.body,
    this.tags = const [],
    this.media = const [],
    this.video,
    this.likeCount = 0,
    this.commentCount = 0,
    this.likedByMe = false,
    this.savedByMe = false,
    this.mine = false,
    this.underReview = false,
    required this.createdAt,
  });
  final String id;
  final NetPerson author;
  final String? body;
  final List<String> tags;
  final List<PostMedia> media;

  /// null for text and photo posts; [media] is empty when there is one.
  final PostVideo? video;
  final int likeCount;
  final int commentCount;
  final bool likedByMe;
  final bool savedByMe;
  final bool mine;

  /// Hidden until a moderator decides. Only its author still sees it.
  final bool underReview;
  final DateTime createdAt;

  FeedPost copyWith({int? likeCount, int? commentCount, bool? likedByMe, bool? savedByMe}) => FeedPost(
        id: id,
        author: author,
        body: body,
        tags: tags,
        media: media,
        video: video,
        likeCount: likeCount ?? this.likeCount,
        commentCount: commentCount ?? this.commentCount,
        likedByMe: likedByMe ?? this.likedByMe,
        savedByMe: savedByMe ?? this.savedByMe,
        mine: mine,
        underReview: underReview,
        createdAt: createdAt,
      );

  FeedPost withLike(bool on) => on == likedByMe ? this : copyWith(likedByMe: on, likeCount: (likeCount + (on ? 1 : -1)).clamp(0, 1 << 31));

  factory FeedPost.fromJson(Map<String, dynamic> j) => FeedPost(
        id: '${j['id']}',
        author: NetPerson.fromJson(jMap(j['author'])),
        body: jStr(j['body']),
        tags: jStrings(j['tags']),
        media: [for (final m in jItems(j, 'media')) PostMedia.fromJson(m)],
        video: PostVideo.fromJson(j['video']),
        likeCount: jInt(j['likeCount']) ?? 0,
        commentCount: jInt(j['commentCount']) ?? 0,
        likedByMe: j['likedByMe'] == true,
        savedByMe: j['savedByMe'] == true,
        mine: j['mine'] == true,
        underReview: j['underReview'] == true,
        createdAt: jTime(j['createdAt']) ?? DateTime.now(),
      );
}

class PostComment {
  const PostComment({required this.id, required this.author, required this.body, this.mine = false, this.canDelete = false, this.underReview = false, required this.createdAt});
  final String id;
  final NetPerson author;
  final String body;
  final bool mine;

  /// My comment, or any comment on my post.
  final bool canDelete;
  final bool underReview;
  final DateTime createdAt;

  factory PostComment.fromJson(Map<String, dynamic> j) => PostComment(
        id: '${j['id']}',
        author: NetPerson.fromJson(jMap(j['author'])),
        body: '${j['body'] ?? ''}',
        mine: j['mine'] == true,
        canDelete: j['canDelete'] == true,
        underReview: j['underReview'] == true,
        createdAt: jTime(j['createdAt']) ?? DateTime.now(),
      );
}

class Guidelines {
  const Guidelines({required this.version, required this.text, this.acceptedVersion});
  final String version;
  final String text;
  final String? acceptedVersion;
  bool get accepted => acceptedVersion == version;
}

/// What happened to a post, for every list showing it.
/// [blocked]: everything by this user is gone instead.
typedef PostChange = ({String id, FeedPost? post, bool created, String? blocked});

/// Module 18b: posts, likes, saves, comments, reports. Any advocate reads;
/// only verified ones act (403 `ADVOCATE_NOT_VERIFIED`).
class FeedService {
  FeedService._();
  static final instance = FeedService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  final _keys = SubmitKeys();
  final _changes = StreamController<PostChange>.broadcast();
  final _busy = <String>{};

  Stream<PostChange> get changes => _changes.stream;

  /// Shows [p]'s new state (or that it's gone, with null) in every open list.
  void announce(String id, FeedPost? p, {bool created = false}) => _changes.add((id: id, post: p, created: created, blocked: null));

  /// I blocked [userId]: their posts leave every open list.
  void announceBlocked(String userId) => _changes.add((id: '', post: null, created: false, blocked: userId));

  (List<FeedPost>, String?) _page(Map<String, dynamic>? j) => ([for (final i in jItems(j)) FeedPost.fromJson(i)], j?['nextCursor'] as String?);

  /// [tab]: a key of [feedTabs]. Newest first.
  Future<(List<FeedPost>, String?)> feed(String tab, {String? tag, String? cursor, int limit = 20}) async =>
      _page(await api.get('/v1/feed', query: {'tab': tab, 'tag': tag, 'cursor': cursor, 'limit': '$limit'}));

  Future<(List<FeedPost>, String?)> byUser(String userId, {String? cursor, int limit = 20}) async => _page(await api.get('/v1/users/$userId/posts', query: {'cursor': cursor, 'limit': '$limit'}));
  Future<(List<FeedPost>, String?)> saved({String? cursor, int limit = 20}) async => _page(await api.get('/v1/me/saved-posts', query: {'cursor': cursor, 'limit': '$limit'}));

  Future<FeedPost> post(String id) async => FeedPost.fromJson((await api.get('/v1/posts/$id'))!);

  Future<Guidelines> guidelines() async {
    final j = await api.get('/v1/feed/guidelines');
    return Guidelines(version: '${j?['version']}', text: '${j?['text'] ?? ''}', acceptedVersion: jStr(j?['acceptedVersion']));
  }

  /// A link to [p]'s video that hasn't lapsed, for when the old one failed.
  /// The post is asked first, so one that's gone (404) leaves every list.
  Future<String> freshVideoUrl(FeedPost p) async {
    try {
      final now = await post(p.id);
      announce(p.id, now);
      if (now.video?.url case final String url) return url;
    } on ApiException catch (e) {
      if (e.status == 404) announce(p.id, null);
      if (e.status == 404 || e.isNetwork) rethrow;
    }
    return FileService.instance.url(p.video!.fileId, fresh: true);
  }

  /// Text with either photos (`post_media` uploads) or one video
  /// (`feed_video` and its `feed_video_thumb`). There is no editing.
  Future<FeedPost> create({String? body, List<String> tags = const [], List<String> mediaFileIds = const [], String? videoFileId, String? thumbnailFileId, bool guidelinesAccepted = false}) {
    assert(videoFileId == null || (mediaFileIds.isEmpty && thumbnailFileId != null), 'a video goes alone and needs a cover');
    final b = {
      'body': ?trimmed(body),
      if (tags.isNotEmpty) 'tags': tags,
      if (mediaFileIds.isNotEmpty) 'mediaFileIds': mediaFileIds,
      'videoFileId': ?videoFileId,
      'thumbnailFileId': ?thumbnailFileId,
      if (guidelinesAccepted) 'guidelinesAccepted': true,
    };
    return _keys.run('post', b, (k) async {
      final p = FeedPost.fromJson((await api.create('/v1/posts', body: b, key: k))!);
      announce(p.id, p, created: true);
      return p;
    });
  }

  Future<void> delete(String id) async {
    await api.delete('/v1/posts/$id');
    announce(id, null);
  }

  // ---- like, save: shown at once, put back when refused ----

  Future<void> setLike(FeedPost p, bool on) => _toggle(p, 'like', on, p.withLike(on), (now) => now.withLike(!on));
  Future<void> setSaved(FeedPost p, bool on) => _toggle(p, 'save', on, p.copyWith(savedByMe: on), (now) => now.copyWith(savedByMe: !on));

  Future<void> _toggle(FeedPost p, String what, bool on, FeedPost next, FeedPost Function(FeedPost) undo) async {
    // One at a time per post: quick double taps can't cross on the way.
    if (!_busy.add('$what:${p.id}')) return;
    announce(p.id, next);
    try {
      await (on ? api.post('/v1/posts/${p.id}/$what', auth: true) : api.delete('/v1/posts/${p.id}/$what'));
    } catch (_) {
      announce(p.id, undo(next));
      rethrow;
    } finally {
      _busy.remove('$what:${p.id}');
    }
  }

  Future<(List<NetPerson>, String?)> likes(String postId, {String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/posts/$postId/likes', query: {'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) NetPerson.fromJson(i)], j?['nextCursor'] as String?);
  }

  // ---- comments: flat, oldest first ----

  Future<(List<PostComment>, String?)> comments(String postId, {String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/posts/$postId/comments', query: {'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) PostComment.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<PostComment> comment(String postId, String body) {
    final b = {'body': body.trim()};
    return _keys.run('comment:$postId', b, (k) async => PostComment.fromJson((await api.create('/v1/posts/$postId/comments', body: b, key: k))!));
  }

  Future<void> deleteComment(String id) => api.delete('/v1/comments/$id');

  // ---- report ----

  Future<void> reportPost(String id, String reason, {String? note}) => api.post('/v1/posts/$id/report', auth: true, body: {'reason': reason, 'note': ?trimmed(note)});
  Future<void> reportComment(String id, String reason, {String? note}) => api.post('/v1/comments/$id/report', auth: true, body: {'reason': reason, 'note': ?trimmed(note)});
}
