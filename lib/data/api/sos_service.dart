import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import '../../state/session.dart';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<Map<String, dynamic>> _items(Map<String, dynamic>? j, [String key = 'items']) => [for (final x in (j?[key] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
DateTime? _time(Object? v) => v == null ? null : DateTime.tryParse('$v');
double? _num(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

/// `A` = danger to a person, `B` = urgent legal help.
String sosCategoryLabel(String c) => c == 'B' ? 'Category B · urgent legal help' : 'Category A · danger to a person';

String sosStatusLabel(String s) => switch (s) {
      'countdown' => 'Counting down',
      'active' => 'Sent · waiting for advocates',
      'responding' => 'Help is on the way',
      'resolved' => 'Ended',
      'cancelled' => 'Cancelled',
      'false_alert' => 'False alert',
      _ => s,
    };

String sosResolutionLabel(String? r) => switch (r) {
      'marked_safe' => 'Marked safe',
      'timed_out' => 'Closed after 6 h with no activity',
      'admin_closed' => 'Closed by Advo360',
      _ => '',
    };

String responderStatusLabel(String s) => switch (s) {
      'notified' => 'Alerted',
      'seen' => 'Seen',
      'accepted' => 'Accepted',
      'on_the_way' => 'On the way',
      'reached' => 'Reached',
      'declined' => 'Declined',
      'withdrawn' => 'Withdrew',
      'false_alert' => 'Reported false alert',
      _ => s,
    };

/// A point on the map (`lastLocation`, `exactLocation`, socket `sos:location`).
class GeoPoint {
  const GeoPoint(this.lat, this.lng, {this.at, this.accuracyM});
  final double lat;
  final double lng;
  final DateTime? at;
  final double? accuracyM;

  static GeoPoint? fromJson(Object? v) {
    final j = _map(v);
    if (j == null || _num(j['lat']) == null || _num(j['lng']) == null) return null;
    return GeoPoint(_num(j['lat'])!, _num(j['lng'])!, at: _time(j['at']), accuracyM: _num(j['accuracyM']));
  }

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, if (accuracyM != null) 'accuracyM': accuracyM!.clamp(0, 5000)};
}

class SosCounts {
  const SosCounts({this.notified = 0, this.seen = 0, this.accepted = 0, this.reached = 0});
  final int notified;
  final int seen;
  final int accepted;
  final int reached;

  factory SosCounts.fromJson(Object? v) {
    final j = _map(v);
    return SosCounts(notified: _int(j?['notified']) ?? 0, seen: _int(j?['seen']) ?? 0, accepted: _int(j?['accepted']) ?? 0, reached: _int(j?['reached']) ?? 0);
  }
}

/// An accepted responder (on the incident, accept, status, `sos:responder`).
class SosResponder {
  const SosResponder({required this.id, required this.name, this.photoUrl, this.status = 'accepted', this.distanceKm, this.etaSec, this.reachConfirmed = false});
  final String id;
  final String name;
  final String? photoUrl;

  /// accepted, on_the_way, reached (withdrawn ones drop off).
  final String status;
  final double? distanceKm;
  final int? etaSec;
  final bool reachConfirmed;

  int get step => switch (status) { 'reached' => 3, 'on_the_way' => 2, _ => 1 };

  factory SosResponder.fromJson(Map<String, dynamic> j) => SosResponder(
        id: '${j['id']}',
        name: '${j['name'] ?? ''}',
        photoUrl: j['photoUrl'] as String?,
        status: '${j['status'] ?? 'accepted'}',
        distanceKm: _num(j['distanceKm']),
        etaSec: _int(j['etaSec']),
        reachConfirmed: j['reachConfirmed'] == true,
      );
}

/// The widest search ring. The search starts at 1 km and widens by 1 km
/// every 15 s until two advocates accepted.
const sosMaxRingKm = 7;
const sosRingStep = Duration(seconds: 15);

/// The longest text of an SOS message.
const sosMessageMaxChars = 500;

/// The most photos of an SOS message. It has one video at most.
const sosMaxPhotos = 5;

/// What a message consists of, before the content may be seen: "Has a voice
/// note", or "Text + 2 photos + video".
String sosMessageChip(String? type, {int images = 0, bool video = false}) {
  if (images == 0 && !video) {
    return switch (type) {
      'audio' => 'Has a voice note',
      'both' => 'Has a message and voice note',
      _ => 'Has a message',
    };
  }
  return [
    if (type == 'text' || type == 'both') 'Text',
    if (type == 'audio' || type == 'both') 'Voice note',
    if (images > 0) '$images photo${images == 1 ? '' : 's'}',
    if (video) 'Video',
  ].indexed.map((e) => e.$1 == 0 ? e.$2 : e.$2.toLowerCase()).join(' + ');
}

/// The audio of an SOS message. [url] works for 5 minutes: ask for the
/// message again after that. Never stored.
class SosAudio {
  const SosAudio({required this.url, this.expiresAt, this.mime, this.durationSec});
  final String url;
  final DateTime? expiresAt;
  final String? mime;
  final int? durationSec;

  bool get expired => expiresAt != null && !DateTime.now().add(const Duration(seconds: 5)).isBefore(expiresAt!);

  static SosAudio? fromJson(Object? v) {
    final j = _map(v), url = j?['url'];
    return url is String && url.isNotEmpty ? SosAudio(url: url, expiresAt: _time(j!['expiresAt']), mime: j['mime'] as String?, durationSec: _int(j['durationSec'])) : null;
  }
}

/// A photo of an SOS message, or the still image of its video. [url] works
/// for 5 minutes, like every link of the message. Never stored.
class SosImage {
  const SosImage({required this.fileId, required this.url, this.expiresAt, this.mime});
  final String fileId;
  final String url;
  final DateTime? expiresAt;
  final String? mime;

  bool get expired => expiresAt != null && !DateTime.now().add(const Duration(seconds: 5)).isBefore(expiresAt!);

  /// [fileId] when the server names none (the still image).
  static SosImage? fromJson(Object? v, {String? fileId}) {
    final j = _map(v), url = j?['url'], id = j?['fileId'] ?? fileId;
    return url is String && url.isNotEmpty && id != null ? SosImage(fileId: '$id', url: url, expiresAt: _time(j!['expiresAt']), mime: j['mime'] as String?) : null;
  }
}

/// The video of an SOS message. Downloaded first, then played: the server
/// can't stream it.
class SosVideo {
  const SosVideo({required this.fileId, required this.url, this.expiresAt, this.mime, this.sizeBytes, this.durationSec, this.thumbnail});
  final String fileId;
  final String url;
  final DateTime? expiresAt;
  final String? mime;
  final int? sizeBytes;
  final int? durationSec;
  final SosImage? thumbnail;

  bool get expired => expiresAt != null && !DateTime.now().add(const Duration(seconds: 5)).isBefore(expiresAt!);

  static SosVideo? fromJson(Object? v) {
    final j = _map(v), url = j?['url'];
    if (url is! String || url.isEmpty) return null;
    final id = '${j!['fileId']}';
    return SosVideo(
      fileId: id,
      url: url,
      expiresAt: _time(j['expiresAt']),
      mime: j['mime'] as String?,
      sizeBytes: _int(j['sizeBytes']),
      durationSec: _int(j['durationSec']),
      thumbnail: SosImage.fromJson(j['thumbnail'], fileId: '$id/still'),
    );
  }
}

/// The one message of an SOS: text, audio, up to 5 photos and a video. For
/// the requester and the advocates; the server decides from when on.
class SosMessage {
  const SosMessage({this.text, this.audio, this.images = const [], this.video, this.updatedAt});
  final String? text;
  final SosAudio? audio;
  final List<SosImage> images;
  final SosVideo? video;
  final DateTime? updatedAt;

  bool get hasWords => text != null || audio != null;
  bool get hasMedia => images.isNotEmpty || video != null;
  bool get isEmpty => !hasWords && !hasMedia;

  /// text, audio, both; null when there are only photos or a video.
  String? get type => !hasWords ? null : (audio == null ? 'text' : (text == null ? 'audio' : 'both'));

  /// Whether this is an older answer than [other] (they can overtake each
  /// other).
  bool before(SosMessage? other) => updatedAt != null && other?.updatedAt != null && updatedAt!.isBefore(other!.updatedAt!);

  /// Null when there is no message.
  static SosMessage? fromJson(Object? v) {
    final m = parse(v);
    return m == null || m.isEmpty ? null : m;
  }

  /// Like [fromJson], but a message that was emptied comes as an empty one.
  static SosMessage? parse(Object? v) {
    final j = _map(v);
    if (j == null) return null;
    final text = j['text'] as String?;
    return SosMessage(
      text: text == null || text.isEmpty ? null : text,
      audio: SosAudio.fromJson(j['audio']),
      images: [for (final x in (j['images'] as List? ?? const [])) ?SosImage.fromJson(x)],
      video: SosVideo.fromJson(j['video']),
      updatedAt: _time(j['updatedAt']),
    );
  }
}

/// The incident object (raise, active, send-now, resolve, `GET /sos/{id}`).
class SosIncident {
  const SosIncident({
    required this.id,
    required this.code,
    required this.status,
    this.category = 'A',
    this.band,
    this.myRole = 'requester',
    this.requesterType = 'client',
    this.requester,
    this.countdownEndsAt,
    this.createdAt,
    this.activatedAt,
    this.endedAt,
    this.resolution,
    this.counts = const SosCounts(),
    this.responders = const [],
    this.participants = const [],
    this.chatThreadId,
    this.lastLocation,
    this.addressText,
    this.note,
    this.videoAvailable = false,
    this.nextRingAt,
    this.hasMessage = false,
    this.messageType,
    this.imageCount = 0,
    this.hasVideo = false,
    this.message,
  });
  final String id;
  final String code;

  /// countdown, active, responding, resolved, cancelled, false_alert
  final String status;
  final String category;

  /// The ring being searched now (`currentRingKm`), 1 to 7 km. Null during
  /// the countdown.
  final int? band;

  /// When the search widens next. Null at 7 km, once two advocates accepted,
  /// and when the SOS isn't live.
  final DateTime? nextRingAt;

  /// All a trusted contact learns about the message.
  final bool hasMessage;

  /// text, audio, both; null when there are only photos or a video.
  final String? messageType;
  final int imageCount;
  final bool hasVideo;
  String get messageChip => sosMessageChip(messageType, images: imageCount, video: hasVideo);

  /// Null for contacts, and when there is none.
  final SosMessage? message;

  /// requester, responder, contact
  final String myRole;

  /// Who raised it: client, advocate.
  final String requesterType;

  /// Only when the server names them.
  final SosPerson? requester;

  /// Show the countdown from this, never from a local timer.
  final DateTime? countdownEndsAt;
  final DateTime? createdAt;
  final DateTime? activatedAt;
  final DateTime? endedAt;
  final String? resolution;
  final SosCounts counts;
  final List<SosResponder> responders;
  final List<String> participants;

  /// null in countdown and for contacts.
  final String? chatThreadId;
  final GeoPoint? lastLocation;
  final String? addressText;

  /// null for contacts.
  final String? note;

  /// false: LiveKit is down or switched off, so calls only ring.
  final bool videoAvailable;

  bool get open => status == 'countdown' || status == 'active' || status == 'responding';
  bool get ended => !open;
  bool get isRequester => myRole == 'requester';
  bool get isContact => myRole == 'contact';

  SosIncident copyWith({String? status, int? band, SosCounts? counts, List<SosResponder>? responders, GeoPoint? lastLocation, String? resolution, SosMessage? message}) => SosIncident(
        id: id,
        code: code,
        status: status ?? this.status,
        category: category,
        band: band ?? this.band,
        myRole: myRole,
        requesterType: requesterType,
        requester: requester,
        countdownEndsAt: countdownEndsAt,
        createdAt: createdAt,
        activatedAt: activatedAt,
        endedAt: endedAt,
        resolution: resolution ?? this.resolution,
        counts: counts ?? this.counts,
        responders: responders ?? this.responders,
        participants: participants,
        chatThreadId: chatThreadId,
        lastLocation: lastLocation ?? this.lastLocation,
        addressText: addressText,
        note: note,
        videoAvailable: videoAvailable,
        nextRingAt: nextRingAt,
        hasMessage: message == null ? hasMessage : !message.isEmpty,
        messageType: message == null ? messageType : message.type,
        imageCount: message == null ? imageCount : message.images.length,
        hasVideo: message == null ? hasVideo : message.video != null,
        // An emptied one is no message.
        message: message == null ? this.message : (message.isEmpty ? null : message),
      );

  /// The socket's `sos:status`: a null `nextRingAt` means it stopped widening.
  SosIncident withStatus(Map<String, dynamic> d) {
    final ring = _int(d['currentRingKm']) ?? _int(d['band']);
    return SosIncident._ring(
      copyWith(status: d['status'] as String?, band: ring, counts: d['counts'] is Map ? SosCounts.fromJson(d['counts']) : null),
      nextRingAt: d.containsKey('nextRingAt') ? _time(d['nextRingAt']) : (ring == null || ring == band ? nextRingAt : null),
    );
  }

  /// [i] with this [nextRingAt], also when it is null.
  SosIncident._ring(SosIncident i, {required this.nextRingAt})
      : id = i.id,
        code = i.code,
        status = i.status,
        category = i.category,
        band = i.band,
        myRole = i.myRole,
        requesterType = i.requesterType,
        requester = i.requester,
        countdownEndsAt = i.countdownEndsAt,
        createdAt = i.createdAt,
        activatedAt = i.activatedAt,
        endedAt = i.endedAt,
        resolution = i.resolution,
        counts = i.counts,
        responders = i.responders,
        participants = i.participants,
        chatThreadId = i.chatThreadId,
        lastLocation = i.lastLocation,
        addressText = i.addressText,
        note = i.note,
        videoAvailable = i.videoAvailable,
        hasMessage = i.hasMessage,
        messageType = i.messageType,
        imageCount = i.imageCount,
        hasVideo = i.hasVideo,
        message = i.message;

  factory SosIncident.fromJson(Map<String, dynamic> raw) {
    final j = _map(raw['incident']) ?? raw;
    final message = SosMessage.fromJson(j['message']);
    return SosIncident(
      id: '${j['id']}',
      code: '${j['code'] ?? ''}',
      status: '${j['status'] ?? 'active'}',
      category: '${j['category'] ?? 'A'}',
      band: _int(j['currentRingKm']) ?? _int(j['band']),
      myRole: '${j['myRole'] ?? 'requester'}',
      requesterType: '${j['requesterType'] ?? 'client'}',
      requester: SosPerson.fromJson(j['requester']),
      countdownEndsAt: _time(j['countdownEndsAt']),
      createdAt: _time(j['createdAt']),
      activatedAt: _time(j['activatedAt']),
      endedAt: _time(j['endedAt']),
      resolution: j['resolution'] as String?,
      counts: SosCounts.fromJson(j['counts']),
      responders: [for (final r in _items(j, 'responders')) SosResponder.fromJson(r)],
      participants: [for (final p in (j['participants'] as List? ?? const [])) '$p'],
      chatThreadId: j['chatThreadId'] as String?,
      lastLocation: GeoPoint.fromJson(j['lastLocation']),
      addressText: j['addressText'] as String?,
      note: j['note'] as String?,
      videoAvailable: j['videoAvailable'] == true,
      nextRingAt: _time(j['nextRingAt']),
      hasMessage: j['hasMessage'] == true,
      messageType: j['messageType'] as String?,
      imageCount: _int(j['imageCount']) ?? message?.images.length ?? 0,
      hasVideo: j['hasVideo'] == true || message?.video != null,
      message: message,
    );
  }
}

/// `POST /v1/sos` answer: the incident plus who will be alerted.
class SosRaised {
  const SosRaised(this.incident, {this.advocatesInRange = 0, this.contacts = 0, this.messageSent = false});
  final SosIncident incident;

  /// The message went out with it. False: add it now.
  final bool messageSent;
  final int advocatesInRange;
  final int contacts;
}

class SosSettings {
  const SosSettings({
    this.countdownSec = 5,
    this.defaultCategory = 'A',
    this.shareLiveLocation = true,
    this.smsFallback = true,
    this.criticalAlerts = false,
    this.notifyBarAssociation = false,
    this.suspended = false,
    this.cooldownUntil,
  });
  final int countdownSec;
  final String defaultCategory;
  final bool shareLiveLocation;

  /// Saved but not live yet ("coming soon").
  final bool smsFallback;
  final bool criticalAlerts;
  final bool notifyBarAssociation;

  /// Read-only.
  final bool suspended;
  final DateTime? cooldownUntil;

  bool get coolingDown => cooldownUntil != null && cooldownUntil!.isAfter(DateTime.now());

  factory SosSettings.fromJson(Map<String, dynamic> j) => SosSettings(
        countdownSec: _int(j['countdownSec']) ?? 5,
        defaultCategory: '${j['defaultCategory'] ?? 'A'}',
        shareLiveLocation: j['shareLiveLocation'] != false,
        smsFallback: j['smsFallback'] == true,
        criticalAlerts: j['criticalAlerts'] == true,
        notifyBarAssociation: j['notifyBarAssociation'] == true,
        suspended: j['suspended'] == true,
        cooldownUntil: _time(j['cooldownUntil']),
      );
}

class SosHistoryItem {
  const SosHistoryItem({required this.id, required this.code, required this.category, required this.status, this.resolution, this.myStatus, required this.createdAt});
  final String id;
  final String code;
  final String category;
  final String status;
  final String? resolution;

  /// For `role=responded`: declined, accepted, reached, withdrawn, …
  final String? myStatus;
  final DateTime createdAt;

  /// Still open, and I accepted it.
  bool get responding => const {'active', 'responding'}.contains(status) && const {'accepted', 'on_the_way', 'reached'}.contains(myStatus);

  factory SosHistoryItem.fromJson(Map<String, dynamic> j) => SosHistoryItem(
        id: '${j['id']}',
        code: '${j['code'] ?? ''}',
        category: '${j['category'] ?? 'A'}',
        status: '${j['status']}',
        resolution: j['resolution'] as String?,
        myStatus: j['myStatus'] as String?,
        createdAt: _time(j['createdAt']) ?? DateTime.now(),
      );
}

class SosHistoryStats {
  const SosHistoryStats({this.raised = 0, this.responded = 0, this.avgArrivalMin});
  final int raised;
  final int responded;
  final double? avgArrivalMin;

  factory SosHistoryStats.fromJson(Object? v) {
    final j = _map(v);
    return SosHistoryStats(raised: _int(j?['raised']) ?? 0, responded: _int(j?['responded']) ?? 0, avgArrivalMin: _num(j?['avgArrivalMin']));
  }
}

class SosTimelineItem {
  const SosTimelineItem(this.kind, this.text, this.at);
  final String kind;
  final String text;
  final DateTime at;
}

class SosReportResponder {
  const SosReportResponder({required this.id, required this.name, required this.status, this.acceptedAt, this.reachedAt, this.reachConfirmed = false});
  final String id;
  final String name;
  final String status;
  final DateTime? acceptedAt;
  final DateTime? reachedAt;
  final bool reachConfirmed;
}

/// `GET /v1/sos/{id}/report`. `pdf` is always null for now: on screen only.
class SosReport {
  const SosReport({
    required this.code,
    required this.category,
    required this.status,
    this.raisedAt,
    this.activatedAt,
    this.firstAcceptAt,
    this.firstReachAt,
    this.endedAt,
    this.resolution,
    this.maxBand,
    this.timeline = const [],
    this.responders = const [],
    this.calls = const [],
    this.location,
  });
  final String code;
  final String category;
  final String status;
  final DateTime? raisedAt;
  final DateTime? activatedAt;
  final DateTime? firstAcceptAt;
  final DateTime? firstReachAt;
  final DateTime? endedAt;
  final String? resolution;
  final int? maxBand;
  final List<SosTimelineItem> timeline;
  final List<SosReportResponder> responders;
  final List<SosCall> calls;
  final GeoPoint? location;

  factory SosReport.fromJson(Map<String, dynamic> j) {
    final s = _map(j['summary']) ?? const <String, dynamic>{};
    return SosReport(
      code: '${s['code'] ?? ''}',
      category: '${s['category'] ?? 'A'}',
      status: '${s['status'] ?? ''}',
      raisedAt: _time(s['raisedAt']),
      activatedAt: _time(s['activatedAt']),
      firstAcceptAt: _time(s['firstAcceptAt']),
      firstReachAt: _time(s['firstReachAt']),
      endedAt: _time(s['endedAt']),
      resolution: s['resolution'] as String?,
      maxBand: _int(s['maxBand']),
      timeline: [for (final t in _items(j, 'timeline')) SosTimelineItem('${t['kind']}', '${t['text'] ?? ''}', _time(t['at']) ?? DateTime.now())],
      responders: [
        for (final r in _items(j, 'responders'))
          SosReportResponder(
            id: '${r['id']}',
            name: '${r['name'] ?? ''}',
            status: '${r['status'] ?? ''}',
            acceptedAt: _time(r['acceptedAt']),
            reachedAt: _time(r['reachedAt']),
            reachConfirmed: r['reachConfirmed'] == true,
          ),
      ],
      calls: [for (final c in _items(j, 'calls')) SosCall.fromJson(c)],
      location: GeoPoint.fromJson(j['location']),
    );
  }
}

/// An alert as an alerted advocate sees it before accepting: category,
/// rounded distance and time only (no name, no place).
class SosBrief {
  const SosBrief({required this.incidentId, this.category = 'A', this.requesterType = 'client', this.distanceKm, this.raisedAt, this.status = 'active', this.acceptedCount = 0, this.myStatus = 'notified', this.band, this.hasMessage = false, this.messageType, this.imageCount = 0, this.hasVideo = false, this.message});
  final String incidentId;
  final String category;

  /// client, advocate (a colleague needs help).
  final String requesterType;
  final double? distanceKm;
  final DateTime? raisedAt;
  final String status;
  final int acceptedCount;

  /// notified, seen, accepted, on_the_way, reached, declined, …
  final String myStatus;
  final int? band;

  /// There is a message.
  final bool hasMessage;

  /// The message itself, when the server sends it along.
  final SosMessage? message;

  /// text, audio, both; null when there are only photos or a video.
  final String? messageType;
  final int imageCount;
  final bool hasVideo;
  String get messageChip => sosMessageChip(messageType, images: imageCount, video: hasVideo);

  bool get accepted => myStatus == 'accepted' || myStatus == 'on_the_way' || myStatus == 'reached';
  bool get fromAdvocate => requesterType == 'advocate';

  SosBrief copyWith({String? status, int? acceptedCount}) => SosBrief(
        incidentId: incidentId,
        category: category,
        requesterType: requesterType,
        distanceKm: distanceKm,
        raisedAt: raisedAt,
        status: status ?? this.status,
        acceptedCount: acceptedCount ?? this.acceptedCount,
        myStatus: myStatus,
        band: band,
        hasMessage: hasMessage,
        messageType: messageType,
        imageCount: imageCount,
        hasVideo: hasVideo,
        message: message,
      );

  factory SosBrief.fromJson(Map<String, dynamic> j) => SosBrief(
        incidentId: '${j['incidentId'] ?? j['id']}',
        category: '${j['category'] ?? 'A'}',
        requesterType: '${j['requesterType'] ?? 'client'}',
        distanceKm: _num(j['distanceKm']),
        raisedAt: _time(j['raisedAt']),
        status: '${j['status'] ?? 'active'}',
        acceptedCount: _int(j['acceptedCount']) ?? 0,
        myStatus: '${j['myStatus'] ?? 'notified'}',
        band: _int(j['currentRingKm']) ?? _int(j['band']),
        hasMessage: j['hasMessage'] == true,
        messageType: j['messageType'] as String?,
        imageCount: _int(j['imageCount']) ?? 0,
        hasVideo: j['hasVideo'] == true,
        message: SosMessage.fromJson(j['message']),
      );
}

class SosPerson {
  const SosPerson({required this.id, required this.name, this.photoUrl});
  final String id;
  final String name;
  final String? photoUrl;

  static SosPerson? fromJson(Object? v) {
    final j = _map(v);
    return j == null ? null : SosPerson(id: '${j['id']}', name: '${j['name'] ?? ''}', photoUrl: j['photoUrl'] as String?);
  }
}

/// `POST /v1/sos/{id}/accept`: what an accepted responder may now see.
class SosAccepted {
  const SosAccepted({required this.responder, this.requester, this.exactLocation, this.addressText, this.note, this.chatThreadId, this.participants = const [], this.message});
  final SosResponder responder;

  /// The requester's message, if any.
  final SosMessage? message;
  final SosPerson? requester;
  final GeoPoint? exactLocation;
  final String? addressText;
  final String? note;
  final String? chatThreadId;
  final List<String> participants;

  factory SosAccepted.fromJson(Map<String, dynamic> j) => SosAccepted(
        responder: SosResponder.fromJson(_map(j['responder']) ?? const {}),
        requester: SosPerson.fromJson(j['requester']),
        exactLocation: GeoPoint.fromJson(j['exactLocation']),
        addressText: j['addressText'] as String?,
        note: j['note'] as String?,
        chatThreadId: j['chatThreadId'] as String?,
        participants: [for (final p in (j['participants'] as List? ?? const [])) '$p'],
        message: SosMessage.fromJson(j['message']),
      );
}

/// One person's way into the LiveKit room (`providerData`). Short-lived:
/// never stored or logged, always asked for again.
class CallAccess {
  const CallAccess(this.url, this.token);
  final String url;
  final String token;

  static CallAccess? fromJson(Object? v) {
    final j = _map(v);
    final url = j?['url'], token = j?['token'];
    return url is String && url.isNotEmpty && token is String && token.isNotEmpty ? CallAccess(url, token) : null;
  }
}

/// A call between two people in an SOS (guide 11v). The API rings, answers
/// and ends it; LiveKit carries audio and video.
class SosCall {
  const SosCall({required this.id, required this.incidentId, required this.callerId, required this.calleeId, required this.status, this.startedAt, this.answeredAt, this.endedAt, this.endReason, this.mediaStartedAt, this.durationSec, this.videoAvailable = false, this.access});
  final String id;
  final String incidentId;
  final String callerId;
  final String calleeId;

  /// ringing, active, declined, missed, ended
  final String status;
  final DateTime? startedAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final String? endReason;

  /// Both joined: the call timer runs from here.
  final DateTime? mediaStartedAt;
  final int? durationSec;
  final bool videoAvailable;

  /// Mine. Only in the answer and in `GET` one call while active.
  final CallAccess? access;

  bool get live => status == 'ringing' || status == 'active';

  factory SosCall.fromJson(Map<String, dynamic> j) => SosCall(
        id: '${j['callId'] ?? j['id']}',
        incidentId: '${j['incidentId'] ?? ''}',
        callerId: '${j['callerId'] ?? ''}',
        calleeId: '${j['calleeId'] ?? ''}',
        status: '${j['status'] ?? 'ringing'}',
        startedAt: _time(j['startedAt']),
        answeredAt: _time(j['answeredAt']),
        endedAt: _time(j['endedAt']),
        endReason: j['endReason'] as String?,
        mediaStartedAt: _time(j['mediaStartedAt']),
        durationSec: _int(j['durationSec']),
        videoAvailable: j['videoAvailable'] == true,
        access: CallAccess.fromJson(j['providerData']),
      );
}

/// A trusted contact (raiser side). `appUser` stays false until confirmed:
/// never show "Not on Advo360" from it.
class TrustedContact {
  const TrustedContact({required this.id, required this.name, this.relation, required this.phone, this.group, this.sort = 0, this.appUser = false, this.linkStatus = 'none', this.linkedAccount, this.sms = 'later'});
  final String id;
  final String name;
  final String? relation;

  /// `+91…`
  final String phone;
  final String? group;
  final int sort;
  final bool appUser;

  /// none, invited, accepted (you must confirm), confirmed, declined
  final String linkStatus;
  final SosPerson? linkedAccount;

  /// `later` = SMS alerts are not live yet.
  final String sms;

  bool get confirmed => linkStatus == 'confirmed';
  bool get waiting => linkStatus == 'invited' || linkStatus == 'accepted';

  factory TrustedContact.fromJson(Map<String, dynamic> j) {
    final link = _map(j['link']);
    return TrustedContact(
      id: '${j['id']}',
      name: '${j['name'] ?? ''}',
      relation: j['relation'] as String?,
      phone: '${j['phone'] ?? ''}',
      group: j['group'] as String?,
      sort: _int(j['sort']) ?? 0,
      appUser: j['appUser'] == true,
      linkStatus: '${link?['status'] ?? 'none'}',
      linkedAccount: SosPerson.fromJson(link?['account']),
      sms: '${j['sms'] ?? 'later'}',
    );
  }
}

/// An invite I received to be someone's trusted contact.
class ContactInvite {
  const ContactInvite({required this.id, required this.status, required this.from, this.invitedAt});
  final String id;

  /// invited, accepted, …
  final String status;
  final SosPerson from;
  final DateTime? invitedAt;

  factory ContactInvite.fromJson(Map<String, dynamic> j) => ContactInvite(
        id: '${j['id']}',
        status: '${j['status'] ?? 'invited'}',
        from: SosPerson.fromJson(j['from']) ?? const SosPerson(id: '', name: 'Someone'),
        invitedAt: _time(j['invitedAt']),
      );
}

/// Module 11: SOS. Clients and advocates (11a, verified or not) raise,
/// verified advocates respond, anyone can be a trusted contact.
class SosService {
  SosService._();
  static final instance = SosService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  static const _storage = FlutterSecureStorage();
  static const _kContacts = 'sos.contactsCache';

  /// Bumped after anything changes (history, contacts), so lists reload.
  int version = 0;

  // ---- Raiser ----

  /// The SOS I raised that is still open, as last heard. While it is open an
  /// advocate gets no alerts and can't accept another (11a §c).
  final own = ValueNotifier<SosIncident?>(null);
  int _ownSeq = 0;

  void _setOwn(SosIncident? i) {
    _ownSeq++;
    own.value = i;
  }

  SosIncident _track(SosIncident i) {
    if (!i.isRequester) return i;
    if (i.open) {
      _setOwn(i);
    } else {
      ownEnded(i.id);
    }
    return i;
  }

  /// [id] has ended. Nothing happens when it isn't mine.
  void ownEnded(String id) {
    if (own.value?.id == id) _setOwn(null);
  }

  /// Signed out.
  void clear() {
    _setOwn(null);
    _accepted.clear();
  }

  /// One press = one key: the same key is reused on retries inside this call.
  /// [messageText] and [audioFileId] (a finished `sos_audio` upload) go along
  /// as its message. The SOS never fails because of them: if the server
  /// refuses it with a message, it goes out again at once without.
  Future<SosRaised> raise({required GeoPoint location, String? category, String? addressText, String? note, int? countdownSec, String? key, String? messageText, String? audioFileId}) async {
    final message = _messageBody(messageText, audioFileId);
    final body = {
      'location': location.toJson(),
      'category': ?category,
      if (addressText != null && addressText.trim().isNotEmpty) 'addressText': addressText.trim(),
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      'countdownSec': ?countdownSec,
    };
    Map<String, dynamic> j;
    var sent = message.isNotEmpty;
    try {
      j = (await api.raiseSos('/v1/sos', key: key ?? const Uuid().v4(), body: {...body, if (sent) 'message': message}))!;
    } on ApiException catch (e) {
      if (!sent || !const {'VALIDATION_FAILED', 'NOT_FOUND', 'UPLOAD_NOT_COMPLETE'}.contains(e.code)) rethrow;
      sent = false;
      // Another body, so another key.
      j = (await api.raiseSos('/v1/sos', key: const Uuid().v4(), body: body))!;
    }
    final inc = _track(SosIncident.fromJson(j));
    final p = _map(j['preview']);
    version++;
    return SosRaised(inc, advocatesInRange: _int(p?['advocatesInRange']) ?? 0, contacts: _int(p?['contacts']) ?? 0, messageSent: sent);
  }

  static Map<String, String> _messageBody(String? text, String? fileId) {
    final t = text?.trim() ?? '';
    return {if (t.isNotEmpty) 'text': t, 'audioFileId': ?fileId};
  }

  /// Adds or replaces the text and the voice note while the SOS is open:
  /// sending either one replaces both. Photos and video stay.
  Future<SosMessage?> setMessage(String id, {String? text, String? fileId}) => _changeMessage(id, _messageBody(text, fileId));

  /// Adds one photo (a finished `sos_image` upload). Adding it twice changes
  /// nothing; a 6th is refused with `SOS_MESSAGE_IMAGE_LIMIT`.
  Future<SosMessage?> addImage(String id, String fileId) async => SosMessage.parse(await api.post('/v1/sos/$id/message/images', auth: true, body: {'fileId': fileId}));

  Future<SosMessage?> removeImage(String id, String fileId) async => SosMessage.parse(await api.delete('/v1/sos/$id/message/images/$fileId'));

  /// Sets or replaces the video (`sos_video`) with its still image
  /// (`sos_video_thumb`): a new video drops the old still.
  Future<SosMessage?> setVideo(String id, String fileId, {String? thumbFileId}) => _changeMessage(id, {'videoFileId': fileId, 'videoThumbFileId': ?thumbFileId});

  Future<SosMessage?> removeVideo(String id) => _changeMessage(id, {'videoFileId': null});

  /// Fields that aren't sent stay as they are.
  Future<SosMessage?> _changeMessage(String id, Map<String, Object?> body) async => SosMessage.parse(await api.post('/v1/sos/$id/message', auth: true, body: body));

  /// Requester and accepted advocates only (others: 404). Brings fresh
  /// links. Empty when there is no message.
  /// 404 when it isn't mine to see (any more): I declined or withdrew, or the
  /// SOS ended without me. Whoever shows it takes it away ([messageGone]).
  Future<SosMessage?> message(String id) async {
    try {
      return SosMessage.parse(await api.get('/v1/sos/$id/message'));
    } on ApiException catch (e) {
      if (e.status == 404) _messageGone.add(id);
      rethrow;
    }
  }

  final _messageGone = StreamController<String>.broadcast();

  /// The SOS whose message the server no longer gives me.
  Stream<String> get messageGone => _messageGone.stream;

  /// My open SOS, or null (204) when nothing is open.
  Future<SosIncident?> active() async {
    final seq = _ownSeq;
    final j = await api.get('/v1/sos/active');
    if (j == null || j['incident'] == null) {
      // Unless one was raised while this was on its way.
      if (seq == _ownSeq) _setOwn(null);
      return null;
    }
    return _track(SosIncident.fromJson(j));
  }

  Future<SosIncident> sendNow(String id) async => _track(SosIncident.fromJson((await api.post('/v1/sos/$id/send-now', auth: true))!));

  /// Only during the countdown; doesn't count toward the daily limit.
  Future<void> cancel(String id, {String? reason}) async {
    await api.post('/v1/sos/$id/cancel', auth: true, body: {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()});
    ownEnded(id);
    version++;
  }

  /// "I'm safe".
  Future<SosIncident> resolve(String id) async {
    final i = SosIncident.fromJson((await api.post('/v1/sos/$id/resolve', auth: true, body: {'resolution': 'marked_safe'}))!);
    ownEnded(id);
    version++;
    return i;
  }

  Future<SosSettings> settings() async => SosSettings.fromJson((await api.get('/v1/sos/settings'))!);

  Future<SosSettings> saveSettings(Map<String, Object?> fields) async => SosSettings.fromJson((await api.put('/v1/sos/settings', body: fields))!);

  Future<(List<SosHistoryItem>, String?, SosHistoryStats)> history({String role = 'raised', String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/sos/history', query: {'role': role, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in _items(j)) SosHistoryItem.fromJson(i)], j?['nextCursor'] as String?, SosHistoryStats.fromJson(j?['stats']));
  }

  /// Requester, accepted responder or confirmed contact; others get 404.
  Future<SosIncident> incident(String id) async => _track(SosIncident.fromJson((await api.get('/v1/sos/$id'))!));

  Future<SosReport> report(String id) async => SosReport.fromJson((await api.get('/v1/sos/$id/report'))!);

  /// REST fallback for the socket: 1–20 points, 60 calls a minute.
  Future<void> postLocations(String id, List<GeoPoint> points) async {
    if (points.isEmpty) return;
    await api.post('/v1/sos/$id/location', auth: true, body: {
      'points': [
        for (final p in points.length > 20 ? points.sublist(points.length - 20) : points)
          {...p.toJson(), 'recordedAt': (p.at ?? DateTime.now()).toUtc().toIso8601String()},
      ],
    });
  }

  // ---- Responder (verified advocates) ----

  Future<(List<SosBrief>, String?)> incoming({String? cursor}) async {
    final j = await api.get('/v1/sos/incoming', query: {'cursor': cursor});
    return ([for (final i in _items(j)) SosBrief.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<SosBrief> brief(String id) async => SosBrief.fromJson((await api.get('/v1/sos/$id/brief'))!);

  /// Stops the repeat pushes. Call as soon as the alert shows.
  Future<void> seen(String id) async => api.post('/v1/sos/$id/seen', auth: true);

  /// What accepting showed me, for when the server can't be asked again.
  final _accepted = <String, SosAccepted>{};

  /// The SOS I accepted, opened again. Accepting again returns the same
  /// answer, except while my own SOS is open (`SOS_OWN_ACTIVE`): then it is
  /// put together from the incident.
  Future<SosAccepted> reopen(String id) async {
    try {
      return await accept(id);
    } on ApiException catch (e) {
      if (e.code != 'SOS_OWN_ACTIVE') rethrow;
      return acceptedFrom(await incident(id));
    }
  }

  SosAccepted acceptedFrom(SosIncident i, {String myStatus = 'accepted'}) {
    final had = _accepted[i.id];
    final me = Session.instance.user?.id;
    return SosAccepted(
      responder: i.responders.where((r) => r.id == me || r.id == had?.responder.id).firstOrNull ?? had?.responder ?? SosResponder(id: me ?? '', name: '', status: myStatus),
      requester: i.requester ?? had?.requester,
      exactLocation: i.lastLocation ?? had?.exactLocation,
      addressText: i.addressText ?? had?.addressText,
      note: i.note ?? had?.note,
      chatThreadId: i.chatThreadId ?? had?.chatThreadId,
      participants: i.participants,
      message: i.message ?? had?.message,
    );
  }

  /// SOS I accepted that are still open ("My responses"). They stay mine
  /// while my own SOS is open, when `incoming` is empty.
  Future<List<SosHistoryItem>> openResponses() async {
    final (items, _, _) = await history(role: 'responded');
    return [for (final i in items) if (i.responding) i];
  }

  /// Accepting again returns the same answer. 409 `SOS_OWN_ACTIVE` while my
  /// own SOS is open.
  Future<SosAccepted> accept(String id) async {
    final a = _accepted[id] = SosAccepted.fromJson((await api.post('/v1/sos/$id/accept', auth: true))!);
    version++;
    return a;
  }

  Future<void> decline(String id) async {
    await api.post('/v1/sos/$id/decline', auth: true);
    version++;
  }

  /// [status]: on_the_way | reached. Send the location: "reached" is
  /// confirmed within 150 m of the requester.
  Future<SosResponder> setStatus(String id, String status, {GeoPoint? location, int? etaSec}) async => SosResponder.fromJson(_map((await api.post('/v1/sos/$id/status', auth: true, body: {
        'status': status,
        if (location != null) 'location': location.toJson(),
        if (etaSec != null) 'etaSec': etaSec.clamp(0, 86400),
      }))!['responder'])!);

  Future<void> withdraw(String id, {String? reason}) async {
    await api.post('/v1/sos/$id/withdraw', auth: true, body: {if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim()});
    version++;
  }

  Future<void> falseAlert(String id, {String? note}) async {
    await api.post('/v1/sos/$id/false-alert', auth: true, body: {if (note != null && note.trim().isNotEmpty) 'note': note.trim()});
    version++;
  }

  // ---- Trusted contacts (raiser) ----

  Future<List<TrustedContact>> contacts() async {
    final j = await api.get('/v1/sos/contacts');
    final list = [for (final i in _items(j)) TrustedContact.fromJson(i)];
    _storage.write(key: _kContacts, value: jsonEncode([for (final c in list) {'name': c.name, 'phone': c.phone}])).catchError((_) {});
    return list;
  }

  /// Name + phone of the last loaded contacts (for the SMS fallback offline).
  Future<List<(String, String)>> cachedContacts() async {
    try {
      final raw = await _storage.read(key: _kContacts);
      if (raw == null) return const [];
      return [for (final c in (jsonDecode(raw) as List)) ('${c['name']}', '${c['phone']}')];
    } catch (_) {
      return const [];
    }
  }

  /// Max 10. 409 `CONTACT_EXISTS` for the same phone twice.
  Future<TrustedContact> addContact({required String name, required String phone, String? relation, String? group}) async {
    final c = TrustedContact.fromJson((await api.create('/v1/sos/contacts', body: {
      'name': name.trim(),
      'phone': phone.replaceAll(' ', ''),
      if (relation != null && relation.trim().isNotEmpty) 'relation': relation.trim(),
      if (group != null && group.trim().isNotEmpty) 'group': group.trim(),
    }))!);
    version++;
    return c;
  }

  /// Changing the phone resets the link to `none`.
  Future<TrustedContact> updateContact(String id, Map<String, Object?> fields) async {
    final c = TrustedContact.fromJson((await api.patch('/v1/sos/contacts/$id', body: fields))!);
    version++;
    return c;
  }

  Future<void> deleteContact(String id) async {
    await api.delete('/v1/sos/contacts/$id');
    version++;
  }

  /// Every contact id once, in the new order.
  Future<List<TrustedContact>> reorder(List<String> ids) async {
    final j = await api.put('/v1/sos/contacts/order', body: {'ids': ids});
    return [for (final i in _items(j)) TrustedContact.fromJson(i)];
  }

  /// Only when an Advo360 account has that number (422 `CONTACT_NOT_ON_APP`).
  Future<TrustedContact> invite(String id) async => TrustedContact.fromJson((await api.post('/v1/sos/contacts/$id/invite', auth: true))!);

  /// After the contact accepted: [confirm] true links, false rejects.
  Future<TrustedContact> confirmLink(String id, bool confirm) async => TrustedContact.fromJson((await api.post('/v1/sos/contacts/$id/confirm-link', auth: true, body: {'confirm': confirm}))!);

  // ---- Invites I received ----

  Future<List<ContactInvite>> invites() async => [for (final i in _items(await api.get('/v1/sos/contact-invites'))) ContactInvite.fromJson(i)];

  Future<ContactInvite> acceptInvite(String id) async => ContactInvite.fromJson((await api.post('/v1/sos/contact-invites/$id/accept', auth: true))!);

  Future<void> declineInvite(String id) async => api.post('/v1/sos/contact-invites/$id/decline', auth: true);

  // ---- Calls (11v) ----

  /// State, and a fresh token while it is active (reconnect, app restart).
  Future<SosCall> call(String incidentId, String callId) async => SosCall.fromJson((await api.get('/v1/sos/$incidentId/calls/$callId'))!);

  /// A responder always calls the requester (no [calleeId]); the requester
  /// must name the responder once 2 or more accepted.
  Future<SosCall> startCall(String incidentId, {String? calleeId}) async =>
      SosCall.fromJson((await api.create('/v1/sos/$incidentId/calls', body: {'calleeId': ?calleeId}))!);

  Future<SosCall> answerCall(String incidentId, String callId) async => SosCall.fromJson((await api.post('/v1/sos/$incidentId/calls/$callId/answer', auth: true))!);

  Future<SosCall> declineCall(String incidentId, String callId) async => SosCall.fromJson((await api.post('/v1/sos/$incidentId/calls/$callId/decline', auth: true))!);

  Future<SosCall> endCall(String incidentId, String callId) async => SosCall.fromJson((await api.post('/v1/sos/$incidentId/calls/$callId/end', auth: true))!);
}
