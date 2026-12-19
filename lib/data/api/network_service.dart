import 'package:flutter/foundation.dart';

import '../../state/session.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'court_service.dart' show CourtRef;
import 'demo_backend.dart';
import 'json.dart';
import 'submit_keys.dart';

/// An advocate in the network (author, follower, who liked, suggestion).
class NetPerson {
  const NetPerson({required this.id, required this.name, this.photoUrl, this.verified = false, this.enrolmentYear, this.primaryCourt, this.mutualConnections = 0});
  final String id;
  final String name;
  final String? photoUrl;
  final bool verified;
  final int? enrolmentYear;
  final CourtRef? primaryCourt;

  /// Suggestions only.
  final int mutualConnections;

  /// "District Court, Pune · Enrolled 2012"
  String get line => [?primaryCourt?.name, if (enrolmentYear != null) 'Enrolled $enrolmentYear'].join(' · ');

  factory NetPerson.fromJson(Map<String, dynamic>? j) => NetPerson(
        id: '${j?['id']}',
        name: jStr(j?['name']) ?? 'Advocate',
        photoUrl: jStr(j?['photoUrl']),
        verified: j?['verified'] == true,
        enrolmentYear: jInt(j?['enrolmentYear']),
        primaryCourt: CourtRef.fromJson(j?['primaryCourt']),
        mutualConnections: jInt(j?['mutualConnections']) ?? 0,
      );
}

/// A connection or a pending request. [id] is the connection's, not the person's.
class Connection {
  const Connection({required this.id, required this.status, required this.incoming, required this.person, this.createdAt});
  final String id;

  /// pending | accepted
  final String status;
  final bool incoming;
  final NetPerson person;
  final DateTime? createdAt;

  bool get connected => status == 'accepted';

  factory Connection.fromJson(Map<String, dynamic> j) => Connection(
        id: '${j['id']}',
        status: '${j['status']}',
        incoming: j['direction'] == 'incoming',
        person: NetPerson.fromJson(jMap(j['person'])),
        createdAt: jTime(j['createdAt']),
      );
}

/// Whether the Network tab exists for me. The server's `FEED_MODE` decides:
/// while it is off (or I'm not in the test) every feed, follow and
/// connection route answers 404 and the app shows none of it. Clients
/// never have it.
class NetworkAccess extends ChangeNotifier {
  NetworkAccess._();
  static final instance = NetworkAccess._();

  bool _on = false;
  String? _owner;

  bool get on => _on && _owner == NetworkService.myId && Session.instance.role == Role.advocate;

  /// Asks `GET /v1/feed`. Network trouble keeps the last answer.
  Future<void> check() async {
    if (Session.instance.role == Role.client) return;
    final me = NetworkService.myId;
    bool? answer;
    try {
      await NetworkService.instance.api.get('/v1/feed', query: {'limit': '1'});
      answer = true;
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 403) answer = false;
    } catch (_) {}
    if (answer == null || me != NetworkService.myId) return;
    if (answer == _on && _owner == me) return;
    _on = answer;
    _owner = me;
    notifyListeners();
  }

  /// `GET /v1/feed` itself just answered 404: it was switched off.
  void turnedOff() {
    if (!_on) return;
    _on = false;
    notifyListeners();
  }
}

/// Module 18c: follow and connect. Also remembers whom I follow and am
/// connected to: profiles and posts don't say, so the buttons need it.
class NetworkService extends ChangeNotifier {
  NetworkService._();
  static final instance = NetworkService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// My user id (`me` in the demo).
  static String get myId => Session.instance.user?.id ?? 'me';

  final _keys = SubmitKeys();

  // ---- my graph ----

  final _following = <String>{};
  final _byPerson = <String, Connection>{};
  String? _owner;
  bool _loaded = false;
  int _seq = 0;

  bool get _mine => _owner == myId;

  /// False until my follows and connections are known.
  bool get loaded => _loaded && _mine;
  bool follows(String userId) => _mine && _following.contains(userId);
  Connection? connectionWith(String userId) => _mine ? _byPerson[userId] : null;

  /// Requests waiting for my answer (the badge).
  int get incoming => _mine ? _byPerson.values.where((c) => c.incoming && !c.connected).length : 0;

  /// Loads the graph once; [force] after something changed. Never throws.
  Future<void> sync({bool force = false}) async {
    if (!NetworkAccess.instance.on || (loaded && !force)) return;
    final seq = ++_seq;
    final me = myId;
    try {
      final verified = Session.instance.verifiedAdvocate;
      final r = await Future.wait([
        _all((c) => following(me, cursor: c, limit: 50)),
        // Unverified advocates get 403 here.
        for (final s in verified ? const ['accepted', 'incoming', 'outgoing'] : const <String>[]) _all((c) => connections(s, cursor: c, limit: 50)),
      ]);
      if (seq != _seq || me != myId) return;
      _following
        ..clear()
        ..addAll(r.first.cast<NetPerson>().map((p) => p.id));
      _byPerson
        ..clear()
        ..addEntries(r.skip(1).expand((l) => l.cast<Connection>()).map((c) => MapEntry(c.person.id, c)));
      _owner = me;
      _loaded = true;
      notifyListeners();
    } on ApiException catch (_) {}
  }

  static Future<List<Object>> _all(Future<(List<Object>, String?)> Function(String? cursor) page) async {
    final out = <Object>[];
    String? c;
    // Far more than anyone has; the 409s cover the rest.
    for (var i = 0; i < 40; i++) {
      final (items, next) = await page(c);
      out.addAll(items);
      if (next == null) break;
      c = next;
    }
    return out;
  }

  void _set(void Function() change) {
    if (!_mine) {
      _following.clear();
      _byPerson.clear();
      _owner = myId;
      _loaded = false;
    }
    // A load already under way is older than this change.
    _seq++;
    change();
    notifyListeners();
  }

  /// Sign-out: the next account starts empty.
  void clear() {
    _seq++;
    _following.clear();
    _byPerson.clear();
    _owner = null;
    _loaded = false;
  }

  // ---- follow ----

  Future<void> follow(String userId) async {
    await api.post('/v1/users/$userId/follow', auth: true);
    _set(() => _following.add(userId));
  }

  Future<void> unfollow(String userId) async {
    await api.delete('/v1/users/$userId/follow');
    _set(() => _following.remove(userId));
  }

  (List<NetPerson>, String?) _people(Map<String, dynamic>? j) => ([for (final i in jItems(j)) NetPerson.fromJson(i)], j?['nextCursor'] as String?);

  Future<(List<NetPerson>, String?)> followers(String userId, {String? cursor, int limit = 20}) async => _people(await api.get('/v1/users/$userId/followers', query: {'cursor': cursor, 'limit': '$limit'}));
  Future<(List<NetPerson>, String?)> following(String userId, {String? cursor, int limit = 20}) async => _people(await api.get('/v1/users/$userId/following', query: {'cursor': cursor, 'limit': '$limit'}));

  // ---- connect ----

  /// [status]: accepted | incoming | outgoing.
  Future<(List<Connection>, String?)> connections(String status, {String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/connections', query: {'status': status, 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) Connection.fromJson(i)], j?['nextCursor'] as String?);
  }

  /// 409 `ALREADY_CONNECTED` / `REQUEST_PENDING { connectionId, direction }`
  /// (kept here, so the button shows Accept or Requested), 422
  /// `RECENTLY_DECLINED { retryAt }`.
  Future<Connection> connect(NetPerson p) async {
    final body = {'userId': p.id};
    try {
      final c = await _keys.run('connect:${p.id}', body, (k) async => Connection.fromJson((await api.create('/v1/connections', body: body, key: k))!));
      _set(() => _byPerson[p.id] = c);
      return c;
    } on ApiException catch (e) {
      final id = e.details?['connectionId'];
      if (e.code == 'REQUEST_PENDING' && id != null) {
        _set(() => _byPerson[p.id] = Connection(id: '$id', status: 'pending', incoming: e.details?['direction'] == 'incoming', person: p));
      } else if (e.code == 'ALREADY_CONNECTED') {
        await sync(force: true);
      }
      rethrow;
    }
  }

  /// Also makes both follow each other.
  Future<Connection> accept(Connection c) async {
    final r = Connection.fromJson((await api.post('/v1/connections/${c.id}/accept', auth: true, body: const {}))!);
    _set(() {
      _byPerson[r.person.id] = r;
      _following.add(r.person.id);
    });
    return r;
  }

  Future<void> decline(Connection c) async {
    await api.post('/v1/connections/${c.id}/decline', auth: true, body: const {});
    _set(() => _byPerson.remove(c.person.id));
  }

  /// Remove a connection or withdraw a request. Doesn't unfollow.
  Future<void> remove(Connection c) async {
    await api.delete('/v1/connections/${c.id}');
    _set(() => _byPerson.remove(c.person.id));
  }

  /// "Advocates near your courts", at most 20.
  Future<List<NetPerson>> suggestions() async => _people(await api.get('/v1/connections/suggestions')).$1;
}
