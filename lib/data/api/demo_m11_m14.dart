part of 'demo_backend.dart';

/// Demo state for Modules 11–14 (SOS, Leads, My notes, Nearby). Same JSON
/// shapes and error codes as the guide; sample data only.
class _DemoM11 {
  final advocates = <Map<String, dynamic>>[];
  final blocks = <Map<String, dynamic>>[];
  Map<String, dynamic> availability = {};
  Map<String, dynamic>? chamber;
  Map<String, dynamic> sosSettings = {};
  final contacts = <Map<String, dynamic>>[];
  final invites = <Map<String, dynamic>>[];
  final incidents = <Map<String, dynamic>>[];
  final incoming = <Map<String, dynamic>>[];
  final calls = <Map<String, dynamic>>[];
  final leads = <Map<String, dynamic>>[];
  final myNotes = <Map<String, dynamic>>[];
}

final _m = _DemoM11();

extension _DemoM11Routes on DemoBackend {
  void _seedM11() {
    final s = _m;
    for (final l in [s.advocates, s.blocks, s.contacts, s.invites, s.incidents, s.incoming, s.calls, s.leads, s.myNotes]) {
      l.clear();
    }
    s.availability = {'available': true, 'sosRadiusKm': 10, 'locationSharing': true, 'liveLocationFreshUntil': DateTime.now().toUtc().add(const Duration(minutes: 30)).toIso8601String()};
    s.chamber = {'lat': 18.5308, 'lng': 73.8475, 'area': 'Shivajinagar', 'city': 'Pune', 'placeId': null};
    s.sosSettings = {'countdownSec': 5, 'defaultCategory': 'A', 'shareLiveLocation': true, 'smsFallback': true, 'criticalAlerts': false, 'notifyBarAssociation': false, 'suspended': false, 'cooldownUntil': null};

    final court = _courtOut(_court(DemoBackend.primaryCourtId) ?? _courts.first);
    var k = 0;
    for (final a in Mock.advocates) {
      final areas = [for (final x in a.areas) x.toLowerCase()].where(const {'criminal', 'civil', 'family', 'property', 'consumer', 'labour'}.contains).toList();
      s.advocates.add({
        'id': 'adv-${a.id}',
        'name': a.name,
        'photoUrl': null,
        'verified': true,
        'yearsAtBar': a.years,
        'practiceAreas': areas.isEmpty ? ['civil'] : areas,
        'primaryCourt': court,
        'area': a.city,
        'available': a.available,
        // Rounded up to 0.5 km, like the API.
        'distanceKm': (a.distanceKm * 2).ceil() / 2,
        'bio': a.bio,
        'languages': a.languages,
        'barAssociation': a.barAssociation,
        'stats': {'sosResponded': a.responded},
        'sort': k++,
      });
    }

    s.contacts.addAll([
      _contact('ct-1', 'Aditya Kulkarni', '+919800012345', 'brother', 0, 'confirmed', account: {'id': 'u-aditya', 'name': 'Aditya Kulkarni', 'photoUrl': null}),
      _contact('ct-2', 'Sunanda Kulkarni', '+919800000006', 'mother', 1, 'invited'),
      _contact('ct-3', 'Neha Joshi', '+919800000007', 'friend', 2, 'none'),
    ]);
    s.invites.add({'id': 'inv-1', 'status': 'invited', 'from': {'id': 'u-priya', 'name': 'Priya Joshi', 'photoUrl': null}, 'invitedAt': _now()});

    // One open alert near the demo advocate, plus past ones for history.
    s.incoming.add({'incidentId': 'sos-near', 'category': 'A', 'distanceKm': 1.5, 'raisedAt': DateTime.now().toUtc().subtract(const Duration(minutes: 2)).toIso8601String(), 'status': 'active', 'acceptedCount': 0, 'myStatus': 'notified', 'band': 2, 'hasMessage': true, 'messageType': 'text'});
    for (final x in s.incoming) {
      x['requesterType'] = 'client';
    }
    // A colleague who raised one (11a).
    s.incoming.add({'incidentId': 'sos-colleague', 'category': 'B', 'requesterType': 'advocate', 'distanceKm': 3, 'raisedAt': DateTime.now().toUtc().subtract(const Duration(minutes: 5)).toIso8601String(), 'status': 'active', 'acceptedCount': 0, 'myStatus': 'notified', 'band': 3, 'currentRingKm': 3});
    final past = DateTime.now().toUtc().subtract(const Duration(days: 3));
    s.incidents.add(_incident('sos-past', 'SOS-2026-000311', 'resolved', 'A', past, myRole: 'requester', resolution: 'marked_safe', responders: [
      {'id': 'adv-a1', 'name': 'Adv. Rohan Deshpande', 'photoUrl': null, 'status': 'reached', 'distanceKm': 0, 'etaSec': 0, 'reachConfirmed': true, 'acceptedAt': past.add(const Duration(minutes: 1)).toIso8601String(), 'reachedAt': past.add(const Duration(minutes: 9)).toIso8601String()},
    ]));
    s.incidents.add(_incident('sos-near', 'SOS-2026-000377', 'active', 'A', DateTime.now().toUtc().subtract(const Duration(minutes: 2)), myRole: 'alerted')..['msg'] = {'text': 'They are waiting near the bus stop gate. Please hurry.', 'updatedAt': _now()});
    s.incidents.add(_incident('sos-colleague', 'SOS-2026-000379', 'active', 'B', DateTime.now().toUtc().subtract(const Duration(minutes: 5)), myRole: 'alerted', requesterType: 'advocate'));

    final t = DateTime.now().toUtc();
    s.leads.addAll([
      _lead('lead-1', 'Suresh Pawar', 'new', 'walk_in', t.subtract(const Duration(hours: 2)), phone: '+919800012399', matter: 'property', area: 'Hadapsar', enquiry: 'Boundary dispute with neighbour over a shared wall'),
      _lead('lead-2', 'Kavita Shinde', 'contacted', 'phone_call', t.subtract(const Duration(days: 1)), phone: '+919800012398', matter: 'family', area: 'Kothrud', enquiry: 'Maintenance claim after separation'),
      _lead('lead-3', 'Rahul Gaikwad', 'consultation', 'referral', t.subtract(const Duration(days: 2)), detail: 'Adv. Patil', matter: 'criminal', enquiry: 'Anticipatory bail', consultationAt: t.add(const Duration(days: 1))),
      _lead('lead-4', 'Meena Kale', 'quoted', 'network', t.subtract(const Duration(days: 4)), phone: '+919800012397', matter: 'consumer', enquiry: 'Builder delay in possession', fee: 2500000),
      _lead('lead-5', 'Anil Bhosale', 'closed', 'other', t.subtract(const Duration(days: 9)), matter: 'civil', closedReason: 'not_a_fit'),
    ]);

    s.myNotes.addAll([
      _noteObj('note-1', 'Documents to collect', '', 'todo', pinned: true, checklist: [
        {'id': 'c1', 'text': '7/12 extract', 'done': false},
        {'id': 'c2', 'text': 'सातबारा उतारा मूळ प्रत', 'done': true},
      ]),
      _noteObj('note-2', 'Bail arguments', 'No previous record. Co-accused already on bail. Cite Arnesh Kumar.', 'arguments'),
      _noteObj('note-3', 'Call client after hearing', 'Explain next date and documents needed.', 'client_call'),
    ]);
  }

  Map<String, dynamic> _contact(String id, String name, String phone, String? relation, int sort, String link, {Map<String, dynamic>? account}) => {
        'id': id,
        'name': name,
        'relation': relation,
        'phone': phone,
        'group': null,
        'sort': sort,
        'appUser': link == 'confirmed',
        'link': {'status': link, 'account': link == 'confirmed' || link == 'accepted' ? account : null},
        'sms': 'later',
        'createdAt': _now(),
      };

  Map<String, dynamic> _incident(String id, String code, String status, String cat, DateTime at, {required String myRole, String requesterType = 'client', String? resolution, List<Map<String, dynamic>> responders = const [], String? note}) => {
        'id': id,
        'code': code,
        'status': status,
        'category': cat,
        'band': status == 'countdown' ? null : 2,
        'currentRingKm': status == 'countdown' ? null : 2,
        'nextRingAt': null,
        'myRole': myRole,
        'requesterType': requesterType,
        'countdownEndsAt': at.add(Duration(seconds: (_m.sosSettings['countdownSec'] as int?) ?? 5)).toIso8601String(),
        'createdAt': at.toIso8601String(),
        'activatedAt': status == 'countdown' ? null : at.add(const Duration(seconds: 5)).toIso8601String(),
        'endedAt': status == 'resolved' || status == 'cancelled' ? at.add(const Duration(minutes: 20)).toIso8601String() : null,
        'resolution': resolution,
        'counts': {'notified': 6, 'seen': 3, 'accepted': responders.length, 'reached': responders.where((r) => r['status'] == 'reached').length},
        'responders': [...responders],
        'participants': ['me'],
        'chatThreadId': 'thread-$id',
        'lastLocation': {'lat': 18.5201, 'lng': 73.8602, 'at': at.toIso8601String()},
        'addressText': 'Near FC Road bus stop, Shivajinagar',
        'note': note,
        'videoAvailable': true,
      };

  Map<String, dynamic> _lead(String id, String name, String stage, String source, DateTime at, {String? phone, String? matter, String? area, String? enquiry, String? detail, DateTime? consultationAt, int? fee, String? closedReason}) => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': null,
        'matterType': matter,
        'area': area,
        'source': source,
        'sourceDetail': detail,
        'enquiry': enquiry,
        'stage': stage,
        'nextStep': null,
        'feeQuotedPaise': fee,
        'consultationAt': consultationAt?.toIso8601String(),
        'consultationMode': consultationAt == null ? null : 'in_person',
        'followUpAt': null,
        'caseId': null,
        'openRequestId': null,
        'closedReason': closedReason,
        'receivedAt': at.toIso8601String(),
        'updatedAt': at.toIso8601String(),
        'deletedAt': null,
        'activities': [
          {'id': _id('act'), 'kind': 'created', 'text': null, 'data': {}, 'actorId': 'me', 'at': at.toIso8601String()},
        ],
      };

  Map<String, dynamic> _noteObj(String id, String title, String body, String tag, {bool pinned = false, List<Map<String, dynamic>> checklist = const []}) => {
        'id': id,
        'title': title,
        'body': body,
        'tag': tag,
        'case': null,
        'pinned': pinned,
        'checklist': [...checklist],
        'voice': null,
        'reminderAt': null,
        'editedAt': _now(),
        'createdAt': _now(),
        'deletedAt': null,
      };

  bool get _client => Session.instance.role == Role.client;

  /// Routes for M11–M14, or null when the path isn't one of them.
  http.Response? _m11Route(http.Request r, List<String> p, Uri u) {
    switch (p[1]) {
      case 'advocates':
        return _advocatesRoute(r, p, u);
      case 'users':
        if (p.length == 4 && p[3] == 'block') return _blockRoute(r, p[2]);
      case 'me':
        if (p.length == 3 && p[2] == 'blocks' && r.method == 'GET') return _json(200, _page(_m.blocks.reversed.toList(), u, (b) => b));
      case 'sos':
        return _sosRoute(r, p, u);
      case 'leads':
        return _leadsRoute(r, p, u);
      case 'notes':
        return _notesRoute(r, p, u);
    }
    return null;
  }

  // ───────────── Nearby (M14) ─────────────

  http.Response? _advocatesRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    final q = u.queryParameters;
    if (p.length == 3 && p[2] == 'me') {
      if (mth == 'PATCH') {
        final b = _body(r);
        if (b.containsKey('chamberLocation')) {
          final c = b['chamberLocation'];
          if (c is Map && ((c['area'] as String?)?.trim().length ?? 0) < 2) return _invalid([('chamberLocation.area', 'Enter the area.')]);
          _m.chamber = c is Map ? c.cast<String, dynamic>() : null;
          return _json(200, {'advocate': {'chamberLocation': _m.chamber}});
        }
        return null;
      }
      if (mth == 'GET') return _json(200, {'stats': {'cases': _cases.where((c) => c['deletedAt'] == null && c['disposed'] != true).length, 'sosResponded': 0, 'connections': _connectionCount}, 'chamberLocation': _m.chamber});
    }
    if (p.length == 4 && p[2] == 'me' && p[3] == 'availability') {
      if (_client) return _err(403, 'FORBIDDEN', 'Only advocates can do this.');
      if (mth == 'PUT') {
        final b = _body(r);
        for (final k in ['available', 'locationSharing']) {
          if (b[k] is bool) _m.availability[k] = b[k];
        }
        if (b['locationSharing'] == false) _m.availability['liveLocationFreshUntil'] = null;
      }
      return _json(200, _m.availability);
    }
    if (p.length == 4 && p[2] == 'me' && p[3] == 'location' && mth == 'PUT') {
      if (_m.availability['locationSharing'] != true) return _json(200, {'stored': false, 'freshUntil': null});
      final until = DateTime.now().toUtc().add(const Duration(minutes: 30)).toIso8601String();
      _m.availability['liveLocationFreshUntil'] = until;
      return _json(200, {'stored': true, 'freshUntil': until});
    }
    if (p.length == 3 && (p[2] == 'nearby' || p[2] == 'search') && mth == 'GET') {
      final nearby = p[2] == 'nearby';
      final hasPoint = q['lat'] != null && q['lng'] != null;
      final area = q['area']?.toLowerCase();
      if (nearby && !hasPoint && area == null) return _invalid([('lat', 'Send lat and lng, or area.')]);
      final radius = int.tryParse(q['radiusKm'] ?? '10') ?? -1;
      if (nearby && hasPoint && !const [2, 5, 10, 25].contains(radius)) return _invalid([('radiusKm', 'radiusKm must be one of 2, 5, 10, 25.')]);
      final name = q['q']?.toLowerCase();
      final areas = (q['practiceArea'] ?? '').split(',').where((x) => x.isNotEmpty).toSet();
      final lang = q['language']?.toLowerCase();
      final blocked = _m.blocks.map((b) => b['userId']).toSet();
      var list = _m.advocates.where((a) {
        if (blocked.contains(a['id'])) return false;
        if (nearby && a['available'] != true) return false;
        if (!nearby && q['available'] != null && '${a['available']}' != q['available']) return false;
        if (name != null && !'${a['name']}'.toLowerCase().contains(name)) return false;
        if (areas.isNotEmpty && !(a['practiceAreas'] as List).any(areas.contains)) return false;
        if (lang != null && !(a['languages'] as List).any((l) => '$l'.toLowerCase() == lang)) return false;
        if (area != null && !'${a['area']}'.toLowerCase().contains(area) && !'Pune'.toLowerCase().contains(area)) return false;
        if (nearby && hasPoint && (a['distanceKm'] as num) > radius) return false;
        return true;
      }).toList();
      if (nearby && hasPoint) {
        list.sort((a, b) => (a['distanceKm'] as num).compareTo(b['distanceKm'] as num));
      } else {
        list.sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
      }
      Map<String, dynamic> out(Map<String, dynamic> a) => {
            for (final e in a.entries)
              if (!const {'bio', 'languages', 'barAssociation', 'stats', 'sort'}.contains(e.key)) e.key: e.value,
            'distanceKm': hasPoint ? a['distanceKm'] : null,
          };
      final page = _page(list, u, out);
      return _json(200, nearby ? {'total': list.length, ...page} : page);
    }
    if (p.length == 3 && mth == 'GET' && !const {'me', 'nearby', 'search'}.contains(p[2])) {
      final a = _m.advocates.where((x) => x['id'] == p[2]).firstOrNull;
      if (a == null || _m.blocks.any((b) => b['userId'] == p[2])) return _notFound('This profile is not available.');
      return _json(200, {...a, 'distanceKm': u.queryParameters['lat'] == null ? null : a['distanceKm']}..remove('sort'));
    }
    return null;
  }

  http.Response _blockRoute(http.Request r, String userId) {
    if (r.method == 'DELETE') {
      _m.blocks.removeWhere((b) => b['userId'] == userId);
      return _json(204, null);
    }
    if (r.method != 'POST') return _notFound();
    if (userId == Session.instance.user?.id) return _err(422, 'CANNOT_BLOCK_SELF', 'You can\'t block yourself.');
    final a = _m.advocates.where((x) => x['id'] == userId).firstOrNull;
    final b = _m.blocks.where((x) => x['userId'] == userId).firstOrNull ?? {'userId': userId, 'name': a?['name'] ?? 'User', 'photoUrl': null, 'blockedAt': _now()};
    if (!_m.blocks.contains(b)) _m.blocks.add(b);
    return _json(201, b);
  }

  // ───────────── SOS (M11) ─────────────

  /// My own open SOS.
  Map<String, dynamic>? get _ownSos => _m.incidents.where((x) => x['myRole'] == 'requester' && const {'countdown', 'active', 'responding'}.contains(x['status'])).firstOrNull;

  Map<String, dynamic>? _inc(String id) => _m.incidents.where((i) => i['id'] == id).firstOrNull;

  http.Response? _sosRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    final n = p.length;
    if (n == 2 && mth == 'POST') return _raise(r);
    if (n == 3) {
      switch (p[2]) {
        case 'active':
          final i = _ownSos;
          return i == null ? _json(204, null) : _json(200, {'incident': _view(_tick(i))});
        case 'settings':
          if (mth == 'PUT') {
            final b = _body(r);
            final cd = b['countdownSec'];
            if (cd != null && (cd is! int || cd < 3 || cd > 15)) return _invalid([('countdownSec', 'Pick 3 to 15 seconds.')]);
            for (final k in ['countdownSec', 'defaultCategory', 'shareLiveLocation', 'smsFallback', 'criticalAlerts', 'notifyBarAssociation']) {
              if (b.containsKey(k)) _m.sosSettings[k] = b[k];
            }
          }
          return _json(200, _m.sosSettings);
        case 'history':
          final role = u.queryParameters['role'] ?? 'raised';
          final list = _m.incidents.where((i) => role == 'raised' ? i['myRole'] == 'requester' : i['myRole'] == 'responder' || i['myStatus'] != null).toList().reversed.toList();
          return _json(200, {
            'stats': {'raised': _m.incidents.where((i) => i['myRole'] == 'requester').length, 'responded': _m.incidents.where((i) => i['myRole'] == 'responder').length, 'avgArrivalMin': 8.5},
            ..._page(list, u, (i) => {'id': i['id'], 'code': i['code'], 'category': i['category'], 'status': i['status'], 'resolution': i['resolution'], 'myStatus': i['myStatus'], 'createdAt': i['createdAt']}),
          });
        case 'incoming':
          if (_ownSos != null) return _json(200, {'items': <Object>[], 'nextCursor': null});
          return _json(200, _page(_m.incoming.where((x) => const {'active', 'responding'}.contains(x['status'])).toList(), u, (x) => x));
        case 'contacts':
          if (mth == 'POST') return _addContact(r);
          _m.contacts.sort((a, b) => (a['sort'] as int).compareTo(b['sort'] as int));
          return _json(200, {'items': _m.contacts, 'nextCursor': null});
        case 'contact-invites':
          return _json(200, {'items': _m.invites, 'nextCursor': null});
      }
    }
    if (n == 4 && p[2] == 'contacts' && p[3] == 'order' && mth == 'PUT') {
      final ids = [for (final x in (_body(r)['ids'] as List? ?? const [])) '$x'];
      if (ids.length != _m.contacts.length || !_m.contacts.every((c) => ids.contains(c['id']))) return _invalid([('ids', 'Send every contact id once.')]);
      for (final c in _m.contacts) {
        c['sort'] = ids.indexOf(c['id'] as String);
      }
      _m.contacts.sort((a, b) => (a['sort'] as int).compareTo(b['sort'] as int));
      return _json(200, {'items': _m.contacts, 'nextCursor': null});
    }
    if (p[2] == 'contacts' && n >= 4) {
      final c = _m.contacts.where((x) => x['id'] == p[3]).firstOrNull;
      if (c == null) return _notFound();
      if (n == 4 && mth == 'DELETE') {
        _m.contacts.remove(c);
        return _json(204, null);
      }
      if (n == 4 && mth == 'PATCH') {
        final b = _body(r);
        for (final k in ['name', 'relation', 'group']) {
          if (b.containsKey(k)) c[k] = b[k];
        }
        if (b['phone'] != null) {
          final ph = _phone('${b['phone']}');
          if (ph == null) return _invalid([('phone', 'Enter a valid Indian mobile number.')]);
          if (ph != c['phone']) c['link'] = {'status': 'none', 'account': null};
          c['phone'] = ph;
          c['appUser'] = false;
        }
        return _json(200, c);
      }
      final link = (c['link'] as Map)['status'];
      if (n == 5 && p[4] == 'invite' && mth == 'POST') {
        if (link == 'confirmed' || link == 'invited' || link == 'accepted') return _err(409, 'CONTACT_LINK_CONFLICT', 'This contact is already invited or linked.');
        if ((c['phone'] as String).endsWith('7')) return _err(422, 'CONTACT_NOT_ON_APP', 'This contact is not on Advo360 yet.');
        c['link'] = {'status': 'invited', 'account': null};
        return _json(200, c);
      }
      if (n == 5 && p[4] == 'confirm-link' && mth == 'POST') {
        if (link != 'accepted') return _err(409, 'CONTACT_LINK_CONFLICT', 'They haven\'t accepted yet.');
        final yes = _body(r)['confirm'] == true;
        c['link'] = {'status': yes ? 'confirmed' : 'none', 'account': yes ? (c['link'] as Map)['account'] : null};
        c['appUser'] = yes;
        return _json(200, c);
      }
      return _notFound();
    }
    if (p[2] == 'contact-invites' && n == 5 && mth == 'POST') {
      final i = _m.invites.where((x) => x['id'] == p[3]).firstOrNull;
      if (i == null) return _notFound();
      if (p[4] == 'accept') {
        i['status'] = 'accepted';
        return _json(200, i);
      }
      if (p[4] == 'decline') {
        _m.invites.remove(i);
        return _json(204, null);
      }
    }
    if (n < 3) return null;
    final i = _inc(p[2]);
    if (i == null) return _notFound();
    _tick(i);
    final act = n >= 4 ? p[3] : null;
    if (act == null && mth == 'GET') {
      if (i['myRole'] == 'alerted') return _notFound();
      return _json(200, {'incident': _view(i)});
    }
    switch (act) {
      case 'send-now':
        if (i['status'] != 'countdown') return _err(409, 'SOS_STATE_CONFLICT', 'This SOS was already sent.');
        _activate(i);
        return _json(200, {'incident': _view(i)});
      case 'cancel':
        if (i['status'] != 'countdown') return _err(409, 'SOS_STATE_CONFLICT', 'Your SOS was already sent. Use "I am safe" to end it.');
        i['status'] = 'cancelled';
        i['endedAt'] = _now();
        return _json(204, null);
      case 'resolve':
        if (!const {'active', 'responding'}.contains(i['status'])) return _err(409, 'SOS_STATE_CONFLICT', 'This SOS has already ended.');
        i['status'] = 'resolved';
        i['resolution'] = 'marked_safe';
        i['endedAt'] = _now();
        return _json(200, {'incident': _view(i)});
      case 'message' when mth == 'GET':
        final asked = i['myRole'] == 'alerted' && const {'active', 'responding'}.contains(i['status']) && _m.incoming.any((x) => x['incidentId'] == i['id']);
        if (!asked && (!const {'requester', 'responder'}.contains(i['myRole']) || i['myStatus'] == 'withdrawn')) return _notFound();
        return _json(200, _message(i) ?? _noMessage(i));
      case 'message' when p.length > 4 && p[4] == 'images':
        if (i['myRole'] != 'requester') return _notFound();
        if (!const {'countdown', 'active', 'responding'}.contains(i['status'])) return _err(409, 'SOS_STATE_CONFLICT', 'This SOS has already ended.');
        final had = [...?((i['msg'] as Map?)?['images'] as List?)];
        if (mth == 'DELETE' && p.length == 6) {
          if (!had.remove(p[5])) return _notFound('This photo isn\'t in the message.');
        } else if (mth == 'POST' && p.length == 5) {
          final id = _body(r)['fileId'];
          if (!had.contains(id)) had.add(id);
        } else {
          return _notFound();
        }
        return _setMessage(i, {'imageFileIds': had}) ?? _json(200, _message(i) ?? _noMessage(i));
      case 'message' when mth == 'POST':
        if (i['myRole'] != 'requester') return _notFound();
        if (!const {'countdown', 'active', 'responding'}.contains(i['status'])) return _err(409, 'SOS_STATE_CONFLICT', 'This SOS has already ended.');
        final bad = _setMessage(i, _body(r));
        return bad ?? _json(200, _message(i) ?? _noMessage(i));
      case 'report':
        return _json(200, _report(i));
      case 'location':
        return _json(204, null);
      case 'brief':
        final b = _m.incoming.where((x) => x['incidentId'] == i['id']).firstOrNull;
        if (b == null) return _notFound();
        return _json(200, {...b, 'message': _message(i)});
      case 'seen':
        _m.incoming.where((x) => x['incidentId'] == i['id']).firstOrNull?['myStatus'] ??= 'seen';
        return _json(204, null);
      case 'accept':
        if (_client) return _err(403, 'FORBIDDEN', 'Only advocates can respond.');
        final b = _m.incoming.where((x) => x['incidentId'] == i['id']).firstOrNull;
        if (b == null) return _notFound();
        if (_ownSos != null) return _err(409, 'SOS_OWN_ACTIVE', 'You have your own open SOS. End it before accepting another.');
        b['myStatus'] = b['myStatus'] == 'on_the_way' || b['myStatus'] == 'reached' ? b['myStatus'] : 'accepted';
        b['acceptedCount'] = 1;
        i['myRole'] = 'responder';
        i['myStatus'] = b['myStatus'];
        return _json(200, {
          'responder': {'id': 'me', 'name': 'You', 'photoUrl': null, 'status': b['myStatus'], 'distanceKm': 1.5, 'etaSec': null, 'reachConfirmed': false},
          'requester': i['requesterType'] == 'advocate' ? {'id': 'adv-a1', 'name': 'Adv. Rohan Deshpande', 'photoUrl': null} : {'id': 'u-priya', 'name': 'Priya Joshi', 'photoUrl': null},
          'exactLocation': i['lastLocation'],
          'addressText': i['addressText'],
          'note': i['requesterType'] == 'advocate' ? 'Being threatened outside the court gate' : 'Two men following me near the bus stop',
          'chatThreadId': i['chatThreadId'],
          'participants': ['u-priya', 'me'],
          'message': _message(i),
        });
      case 'decline':
        _m.incoming.removeWhere((x) => x['incidentId'] == i['id']);
        return _json(204, null);
      case 'status':
        final b = _body(r);
        final st = b['status'];
        if (st != 'on_the_way' && st != 'reached') return _invalid([('status', 'Send on_the_way or reached.')]);
        final br = _m.incoming.where((x) => x['incidentId'] == i['id']).firstOrNull;
        br?['myStatus'] = st;
        i['myStatus'] = st;
        return _json(200, {
          'responder': {'id': 'me', 'name': 'You', 'photoUrl': null, 'status': st, 'distanceKm': st == 'reached' ? 0 : 1.2, 'etaSec': st == 'reached' ? 0 : 420, 'reachConfirmed': st == 'reached'},
        });
      case 'withdraw' || 'false-alert':
        _m.incoming.removeWhere((x) => x['incidentId'] == i['id']);
        i['myStatus'] = act == 'withdraw' ? 'withdrawn' : 'false_alert';
        return _json(204, null);
      case 'calls':
        if (n == 4 && mth == 'POST') {
          final c = {
            'callId': _id('call'),
            'incidentId': i['id'],
            'callerId': 'me',
            'calleeId': _body(r)['calleeId'] ?? 'u-priya',
            'status': 'ringing',
            'startedAt': _now(),
            'answeredAt': null,
            'endedAt': null,
            'endReason': null,
            'mediaStartedAt': null,
            'durationSec': null,
            'provider': 'livekit',
            'videoAvailable': false,
            'providerData': null,
          };
          _m.calls.add(c);
          return _json(201, c);
        }
        if (n == 5 && mth == 'GET') {
          final c = _m.calls.where((x) => x['callId'] == p[4]).firstOrNull;
          return c == null ? _notFound() : _json(200, c);
        }
        if (n == 6) {
          final c = _m.calls.where((x) => x['callId'] == p[4]).firstOrNull;
          if (c == null) return _notFound();
          final live = c['status'] == 'ringing' || c['status'] == 'active';
          if (!live) return _err(409, 'SOS_CALL_STATE_CONFLICT', 'This call is ended.');
          switch (p[5]) {
            case 'answer':
              c['status'] = 'active';
              c['answeredAt'] = _now();
            case 'decline':
              c['status'] = 'declined';
              c['endReason'] = 'declined';
              c['endedAt'] = _now();
            case 'end':
              c['status'] = 'ended';
              c['endReason'] = 'hung_up';
              c['endedAt'] = _now();
          }
          return _json(200, c);
        }
    }
    return _notFound();
  }

  String? _phone(String s) {
    final d = s.replaceAll(RegExp(r'[\s-]'), '');
    final m = RegExp(r'^(?:\+91)?([6-9]\d{9})$').firstMatch(d);
    return m == null ? null : '+91${m.group(1)}';
  }

  http.Response _addContact(http.Request r) {
    final b = _body(r);
    final name = '${b['name'] ?? ''}'.trim();
    final ph = _phone('${b['phone'] ?? ''}');
    final errs = [if (name.isEmpty) ('name', 'Enter a name.'), if (ph == null) ('phone', 'Enter a valid Indian mobile number.')];
    if (errs.isNotEmpty) return _invalid(errs);
    if (_m.contacts.length >= 10) return _err(422, 'CONTACTS_LIMIT', 'You can add up to 10 contacts.');
    if (_m.contacts.any((c) => c['phone'] == ph)) return _err(409, 'CONTACT_EXISTS', 'This number is already a contact.', fields: [('phone', 'This number is already a contact.')]);
    final c = _contact(_id('ct'), name, ph!, (b['relation'] as String?)?.trim().isEmpty ?? true ? null : b['relation'] as String, _m.contacts.length, 'none');
    c['group'] = (b['group'] as String?)?.trim().isEmpty ?? true ? null : b['group'];
    _m.contacts.add(c);
    return _json(201, c);
  }

  http.Response _raise(http.Request r) {
    final open = _ownSos;
    if (open != null) return _err(409, 'SOS_ALREADY_ACTIVE', 'You already have an SOS open.', details: {'incident': {'id': open['id'], 'status': open['status']}});
    final b = _body(r);
    final loc = b['location'];
    if (loc is! Map || loc['lat'] is! num || loc['lng'] is! num) return _invalid([('location', 'Send your location.')]);
    final cd = (b['countdownSec'] as int?) ?? (_m.sosSettings['countdownSec'] as int);
    final i = _incident(_id('sos'), 'SOS-2026-${(400 + _m.incidents.length).toString().padLeft(6, '0')}', 'countdown', '${b['category'] ?? _m.sosSettings['defaultCategory']}', DateTime.now().toUtc(), myRole: 'requester', requesterType: _client ? 'client' : 'advocate', note: b['note'] as String?);
    i['countdownEndsAt'] = DateTime.now().toUtc().add(Duration(seconds: cd)).toIso8601String();
    i['counts'] = {'notified': 0, 'seen': 0, 'accepted': 0, 'reached': 0};
    i['lastLocation'] = {'lat': loc['lat'], 'lng': loc['lng'], 'at': _now()};
    i['addressText'] = b['addressText'];
    if (b['message'] is Map) {
      final bad = _setMessage(i, (b['message'] as Map).cast<String, dynamic>());
      if (bad != null) return bad;
    }
    _m.incidents.add(i);
    return _json(201, {
      'incident': _view(i),
      'preview': {'advocatesInRange': _m.advocates.where((a) => a['available'] == true).length, 'contacts': _m.contacts.where((c) => (c['link'] as Map)['status'] == 'confirmed').length},
    });
  }

  /// Changes the one message of [i], or the error. Fields that aren't sent
  /// stay; text and voice note replace each other.
  http.Response? _setMessage(Map<String, dynamic> i, Map<String, dynamic> b) {
    final text = b['text'], fileId = b['audioFileId'] ?? b['fileId'];
    final words = text != null || fileId != null;
    final images = b['imageFileIds'] as List?, video = b['videoFileId'], still = b['videoThumbFileId'];
    if (!words && images == null && !b.containsKey('videoFileId') && still == null) return _invalid([('body', 'Send a text, a voice note, photos or a video.')]);
    if (text != null && (text is! String || text.trim().isEmpty || text.length > 500)) return _invalid([('text', 'Write 1 to 500 characters.')]);
    if (images != null && images.length > 5) return _err(422, 'SOS_MESSAGE_IMAGE_LIMIT', 'You can add up to 5 photos.');
    if (still != null && video == null) return _invalid([('videoThumbFileId', 'Send the video with it.')]);
    for (final (id, purpose) in [(fileId, 'sos_audio'), for (final x in images ?? const []) (x, 'sos_image'), (video, 'sos_video'), (still, 'sos_video_thumb')]) {
      if (id == null) continue;
      final f = _files[id];
      if (f == null || f['purpose'] != purpose) return _notFound('File not found.');
      if (f['uploadStatus'] != 'uploaded') return _err(409, 'UPLOAD_NOT_COMPLETE', 'The file is still uploading.');
    }
    i['msg'] = {
      ...?(i['msg'] as Map<String, dynamic>?),
      if (words) ...{'text': text, 'fileId': fileId},
      'images': ?images,
      if (b.containsKey('videoFileId')) ...{'video': video, 'still': still},
      'updatedAt': _now(),
    };
    return null;
  }

  Map<String, dynamic> _noMessage(Map<String, dynamic> i) =>
      {'hasMessage': false, 'messageType': null, 'imageCount': 0, 'hasVideo': false, 'text': null, 'audio': null, 'images': <Object>[], 'video': null, 'updatedAt': (i['msg'] as Map?)?['updatedAt']};

  Map<String, dynamic>? _message(Map<String, dynamic> i) {
    final m = i['msg'] as Map<String, dynamic>?;
    if (m == null) return null;
    Map<String, dynamic>? link(Object? id) {
      final f = _files[id];
      return f == null ? null : {'url': 'https://demo.advo360/v1/files/$id/content?token=demo', 'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 5)).toIso8601String(), 'mime': f['mime']};
    }

    final audio = link(m['fileId']), video = link(m['video']);
    final images = [for (final x in m['images'] as List? ?? const []) if (link(x) case final l?) {'fileId': x, ...l}];
    if (m['text'] == null && audio == null && images.isEmpty && video == null) return null;
    return {
      'hasMessage': true,
      'messageType': audio == null ? (m['text'] == null ? null : 'text') : (m['text'] == null ? 'audio' : 'both'),
      'imageCount': images.length,
      'hasVideo': video != null,
      'text': m['text'],
      'audio': audio == null ? null : {...audio, 'durationSec': _files[m['fileId']]!['durationSec']},
      'images': images,
      'video': video == null ? null : {'fileId': m['video'], ...video, 'sizeBytes': _files[m['video']]!['sizeBytes'], 'durationSec': _files[m['video']]!['durationSec'], 'thumbnail': link(m['still'])},
      'updatedAt': m['updatedAt'],
    };
  }

  void _activate(Map<String, dynamic> i) {
    i['status'] = 'active';
    i['activatedAt'] = _now();
    i['counts'] = {'notified': 4, 'seen': 0, 'accepted': 0, 'reached': 0};
  }

  /// The demo "server": countdowns send themselves; a responder accepts
  /// 20 s after it went out and is on the way at 40 s.
  Map<String, dynamic> _tick(Map<String, dynamic> i) {
    if (i['myRole'] != 'requester') return i;
    final now = DateTime.now().toUtc();
    if (i['status'] == 'countdown' && now.isAfter(DateTime.parse('${i['countdownEndsAt']}'))) _activate(i);
    final at = DateTime.tryParse('${i['activatedAt']}');
    if (at != null && const {'active', 'responding'}.contains(i['status'])) {
      final s = now.difference(at).inSeconds;
      // 1 km, then one more every 15 s up to 7.
      final ring = (1 + s ~/ 15).clamp(1, 7);
      i['band'] = i['currentRingKm'] = ring;
      i['nextRingAt'] = ring == 7 ? null : at.add(Duration(seconds: 15 * ring)).toIso8601String();
      if (s >= 20) {
        final st = s >= 40 ? 'on_the_way' : 'accepted';
        i['status'] = 'responding';
        i['counts'] = {'notified': 4, 'seen': 3, 'accepted': 1, 'reached': 0};
        i['responders'] = [
          {'id': 'adv-a1', 'name': 'Adv. Rohan Deshpande', 'photoUrl': null, 'status': st, 'distanceKm': 1.5, 'etaSec': st == 'on_the_way' ? 360 : null, 'reachConfirmed': false},
        ];
      }
    }
    return i;
  }

  Map<String, dynamic> _view(Map<String, dynamic> i) {
    final m = _message(i), contact = i['myRole'] == 'contact';
    return {
      ...i,
      'hasMessage': m != null,
      'messageType': m?['messageType'],
      'imageCount': m?['imageCount'] ?? 0,
      'hasVideo': m?['hasVideo'] ?? false,
      'message': contact ? null : m,
      if (contact) ...{'chatThreadId': null, 'addressText': null, 'note': null},
    }..remove('msg');
  }

  Map<String, dynamic> _report(Map<String, dynamic> i) {
    final rs = [for (final x in i['responders'] as List) (x as Map).cast<String, dynamic>()];
    final created = '${i['createdAt']}';
    return {
      'summary': {
        'code': i['code'],
        'category': i['category'],
        'status': i['status'],
        'resolution': i['resolution'],
        'raisedAt': created,
        'activatedAt': i['activatedAt'],
        'firstAcceptAt': rs.isEmpty ? null : rs.first['acceptedAt'],
        'firstReachAt': rs.isEmpty ? null : rs.first['reachedAt'],
        'endedAt': i['endedAt'],
        'maxBand': i['band'],
      },
      'location': i['lastLocation'],
      'responders': [for (final x in rs) {'id': x['id'], 'name': x['name'], 'status': x['status'], 'acceptedAt': x['acceptedAt'], 'reachedAt': x['reachedAt'], 'reachConfirmed': x['reachConfirmed']}],
      'calls': [for (final c in _m.calls.where((c) => c['incidentId'] == i['id'])) c],
      'timeline': [
        {'kind': 'raised', 'text': 'SOS raised', 'at': created},
        if (i['activatedAt'] != null) {'kind': 'activated', 'text': 'Alert sent to advocates within 1 km', 'at': i['activatedAt']},
        for (final x in rs) ...[
          if (x['acceptedAt'] != null) {'kind': 'accepted', 'text': '${x['name']} accepted', 'at': x['acceptedAt']},
          if (x['reachedAt'] != null) {'kind': 'reached', 'text': '${x['name']} reached', 'at': x['reachedAt']},
        ],
        if (i['endedAt'] != null) {'kind': 'resolved', 'text': i['status'] == 'cancelled' ? 'Cancelled' : 'Marked safe', 'at': i['endedAt']},
      ],
    };
  }

  // ───────────── Leads (M12) ─────────────

  Map<String, dynamic>? _leadById(String id, {bool deleted = false}) => _m.leads.where((l) => l['id'] == id && (deleted || l['deletedAt'] == null)).firstOrNull;

  String _nextStep(Map<String, dynamic> l) {
    final f = DateTime.tryParse('${l['followUpAt']}');
    final c = DateTime.tryParse('${l['consultationAt']}');
    String when(DateTime t) {
      final x = t.add(const Duration(hours: 5, minutes: 30));
      const d = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final h = x.hour % 12 == 0 ? 12 : x.hour % 12;
      return '${d[x.weekday - 1]} ${x.day} ${mo[x.month - 1]}, $h:${x.minute.toString().padLeft(2, '0')} ${x.hour < 12 ? 'AM' : 'PM'}';
    }

    return switch (l['stage']) {
      'new' => 'Call back today',
      'contacted' => f != null ? 'Follow up ${when(f)}' : 'Book a consultation',
      'consultation' => c != null ? 'Consultation ${when(c)}' : 'Book a consultation',
      'quoted' => f != null ? 'Follow up ${when(f)}' : 'Waiting for the client',
      'retained' => 'Case opened',
      _ => 'Closed',
    };
  }

  Map<String, dynamic> _leadOut(Map<String, dynamic> l, {bool activities = false}) {
    final o = Map<String, dynamic>.of(l)..['nextStep'] = _nextStep(l);
    if (!activities) {
      o.remove('activities');
    } else {
      o['activities'] = (l['activities'] as List).reversed.toList();
    }
    return o;
  }

  void _act(Map<String, dynamic> l, String kind, {String? text, Map<String, dynamic> data = const {}}) {
    (l['activities'] as List).add({'id': _id('act'), 'kind': kind, 'text': text, 'data': data, 'actorId': 'me', 'at': _now()});
    l['updatedAt'] = _now();
  }

  void _moveLead(Map<String, dynamic> l, String to, {String by = 'stage'}) {
    final from = l['stage'];
    if (from == to) return;
    l['stage'] = to;
    _act(l, 'stage_changed', data: {'by': by, 'from': from, 'to': to});
  }

  http.Response _stageInvalid(Map<String, dynamic> l, String to, String msg) {
    const open = ['new', 'contacted', 'consultation', 'quoted'];
    final s = l['stage'] as String;
    final allowed = s == 'closed' ? ['contacted'] : (s == 'retained' ? <String>[] : [...open.skip(open.indexOf(s) + 1), 'retained', 'closed']);
    return _err(422, 'LEAD_STAGE_INVALID', msg, details: {'from': s, 'to': to, 'allowed': allowed});
  }

  http.Response? _leadsRoute(http.Request r, List<String> p, Uri u) {
    if (_client) return _err(403, 'FORBIDDEN', 'Leads are for advocates.');
    final mth = r.method;
    final q = u.queryParameters;
    final n = p.length;
    if (n == 2 && mth == 'GET') {
      final deleted = q['deleted'] == 'true';
      final stage = q['stage'] ?? (deleted ? 'all' : 'open');
      final text = q['q']?.toLowerCase();
      final list = _m.leads.where((l) {
        if (deleted != (l['deletedAt'] != null)) return false;
        if (stage == 'open' && !const {'new', 'contacted', 'consultation', 'quoted'}.contains(l['stage'])) return false;
        if (stage != 'open' && stage != 'all' && l['stage'] != stage) return false;
        if (q['source'] != null && l['source'] != q['source']) return false;
        if (q['origin'] != null && (l['openRequestId'] != null) != (q['origin'] == 'open_request')) return false;
        if (q['matterType'] != null && l['matterType'] != q['matterType']) return false;
        if (text != null && ![l['name'], l['enquiry'], l['area'], l['sourceDetail'], l['phone']].any((v) => v != null && '$v'.toLowerCase().contains(text))) return false;
        return true;
      }).toList()
        ..sort((a, b) => deleted ? '${b['deletedAt']}'.compareTo('${a['deletedAt']}') : '${b['receivedAt']}'.compareTo('${a['receivedAt']}'));
      return _json(200, _page(list, u, _leadOut));
    }
    if (n == 2 && mth == 'POST') {
      final b = _body(r);
      final name = '${b['name'] ?? ''}'.trim();
      final phone = b['phone'] == null ? null : _phone('${b['phone']}');
      final errs = [
        if (name.isEmpty) ('name', 'Name is required.'),
        if (!const {'referral', 'walk_in', 'phone_call', 'network', 'other'}.contains(b['source'])) ('source', 'Pick a source.'),
        if (b['phone'] != null && phone == null) ('phone', 'Enter a valid Indian mobile number.'),
      ];
      if (errs.isNotEmpty) return _invalid(errs);
      final l = _lead(_id('lead'), name, 'new', '${b['source']}', DateTime.now().toUtc(), phone: phone, matter: b['matterType'] as String?, area: b['area'] as String?, enquiry: b['enquiry'] as String?, detail: b['sourceDetail'] as String?);
      l['email'] = b['email'];
      _m.leads.add(l);
      return _json(201, _leadOut(l));
    }
    if (n == 3 && p[2] == 'summary') {
      final live = _m.leads.where((l) => l['deletedAt'] == null);
      final by = <String, int>{for (final s in const ['new', 'contacted', 'consultation', 'quoted', 'retained', 'closed']) s: live.where((l) => l['stage'] == s).length};
      return _json(200, {
        'open': by['new']! + by['contacted']! + by['consultation']! + by['quoted']!,
        'retained': by['retained'],
        'feesQuotedPaise': live.where((l) => l['stage'] == 'quoted').fold<int>(0, (a, l) => a + ((l['feeQuotedPaise'] as int?) ?? 0)),
        'byStage': by,
      });
    }
    if (n < 3) return null;
    final act = n >= 4 ? p[3] : null;
    final l = _leadById(p[2], deleted: act == 'restore');
    if (l == null) return _notFound('Lead not found.');
    final open = const {'new', 'contacted', 'consultation', 'quoted'}.contains(l['stage']);
    if (act == null) {
      switch (mth) {
        case 'GET':
          return _json(200, _leadOut(l, activities: true));
        case 'PATCH':
          final b = _body(r);
          if (b.containsKey('phone') && b['phone'] != null && _phone('${b['phone']}') == null) return _invalid([('phone', 'Enter a valid Indian mobile number.')]);
          for (final k in ['name', 'phone', 'email', 'matterType', 'area', 'sourceDetail', 'enquiry']) {
            if (b.containsKey(k)) l[k] = k == 'phone' && b[k] != null ? _phone('${b[k]}') : b[k];
          }
          l['updatedAt'] = _now();
          return _json(200, _leadOut(l));
        case 'DELETE':
          l['deletedAt'] = _now();
          return _json(204, null);
      }
    }
    final b = mth == 'POST' ? _body(r) : const <String, dynamic>{};
    switch (act) {
      case 'restore':
        if (l['deletedAt'] == null) return _json(200, _leadOut(l));
        l['deletedAt'] = null;
        return _json(200, _leadOut(l));
      case 'activities':
        final kind = b['kind'];
        if (!const {'called', 'whatsapp', 'chat', 'note'}.contains(kind)) return _invalid([('kind', 'Pick a kind.')]);
        if (kind == 'note' && '${b['text'] ?? ''}'.trim().isEmpty) return _invalid([('text', 'Write the note.')]);
        _act(l, '$kind', text: b['text'] as String?);
        final a = (l['activities'] as List).last;
        if (kind != 'note' && l['stage'] == 'new') _moveLead(l, 'contacted', by: '$kind');
        return _json(201, a);
      case 'reminder':
        if (!open) return _stageInvalid(l, l['stage'] as String, 'Follow-ups are only for open leads.');
        final at = b['at'] == null ? null : DateTime.tryParse('${b['at']}');
        if (b['at'] != null && (at == null || at.isBefore(DateTime.now()))) return _invalid([('at', 'Pick a time in the future.')]);
        l['followUpAt'] = at?.toUtc().toIso8601String();
        _act(l, 'reminder_set', data: {'at': l['followUpAt']});
        return _json(200, _leadOut(l));
      case 'consultation':
        if (!open) return _stageInvalid(l, 'consultation', 'A lead can\'t move from ${l['stage']} to consultation.');
        final at = DateTime.tryParse('${b['startsAt']}');
        if (at == null || at.isBefore(DateTime.now())) return _invalid([('startsAt', 'Pick a time in the future.')]);
        if (l['stage'] == 'quoted') return _stageInvalid(l, 'consultation', 'A lead can\'t move from quoted to consultation.');
        l['consultationAt'] = at.toUtc().toIso8601String();
        l['consultationMode'] = b['mode'];
        _act(l, 'consultation_booked', data: {'mode': b['mode'], 'startsAt': l['consultationAt']});
        _moveLead(l, 'consultation');
        return _json(200, _leadOut(l));
      case 'quote':
        if (!open) return _stageInvalid(l, 'quoted', 'A lead can\'t move from ${l['stage']} to quoted.');
        final amt = b['amountPaise'];
        if (amt is! int || amt < 0) return _invalid([('amountPaise', 'Enter an amount.')]);
        l['feeQuotedPaise'] = amt;
        _act(l, 'quote_sent', text: b['note'] as String?, data: {'amountPaise': amt});
        _moveLead(l, 'quoted');
        return _json(200, _leadOut(l));
      case 'convert':
        if (l['stage'] == 'retained') return _stageInvalid(l, 'retained', 'This lead is already a case. Its stage can no longer change.');
        if (!open) return _stageInvalid(l, 'retained', 'Reopen the lead first.');
        final now = _now();
        final c = <String, dynamic>{
          'id': _id('case'),
          'title': (b['title'] as String?) ?? l['name'],
          'caseNo': null, 'cnr': null, 'courtId': b['courtId'], 'courtroom': null, 'judge': null,
          'type': b['caseType'] ?? l['matterType'] ?? 'other',
          'act': null, 'stage': null, 'opponent': null, 'filedOn': null, 'disposed': false,
          'sharedWithClient': true, 'feesSharedWithClient': false,
          'client': {'name': l['name'], 'phone': l['phone'], 'linked': false, 'invitedAt': null},
          'createdAt': now, 'updatedAt': now, 'deletedAt': null,
        };
        if (l['enquiry'] != null) {
          _notes.add({'id': _id('nt'), 'caseId': c['id'], 'body': l['enquiry'], 'internal': true, 'author': {'id': 'me', 'fullName': 'You'}, 'createdAt': now, 'updatedAt': now});
        }
        _cases.add(c);
        l['caseId'] = c['id'];
        _act(l, 'converted', data: {'caseId': c['id']});
        _moveLead(l, 'retained');
        return _json(201, {'caseId': c['id'], 'lead': _leadOut(l), 'clientLinked': false});
      case 'stage':
        final to = b['stage'];
        if (to == 'contacted') {
          if (l['stage'] == 'new' || l['stage'] == 'closed') {
            final reopen = l['stage'] == 'closed';
            l['closedReason'] = null;
            _moveLead(l, 'contacted');
            if (reopen) _act(l, 'reopened');
            return _json(200, _leadOut(l));
          }
          return _stageInvalid(l, 'contacted', 'A lead can\'t move from ${l['stage']} to contacted.');
        }
        if (to == 'closed') {
          if (!open) return _stageInvalid(l, 'closed', 'A lead can\'t move from ${l['stage']} to closed.');
          if (!const {'not_a_fit', 'lost', 'duplicate', 'other'}.contains(b['reason'])) return _invalid([('reason', 'Pick why the lead is closed.')]);
          l['closedReason'] = b['reason'];
          l['followUpAt'] = null;
          _moveLead(l, 'closed');
          _act(l, 'closed', data: {'reason': b['reason']});
          return _json(200, _leadOut(l));
        }
        return _invalid([('stage', 'Send contacted or closed.')]);
      case 'refer':
        if (!open) return _stageInvalid(l, 'closed', 'Only open leads can be referred.');
        final to = '${b['advocateId'] ?? ''}';
        if (to == Session.instance.user?.id) return _err(422, 'LEAD_REFER_SELF', 'You can\'t refer a lead to yourself.');
        if (!_m.advocates.any((a) => a['id'] == to)) return _err(422, 'LEAD_REFER_TARGET_INVALID', 'You can refer a lead only to a verified advocate.');
        final live = _x.consultations.where((c) => c['leadId'] == l['id'] && const {'pending', 'proposed', 'accepted'}.contains(c['status'])).firstOrNull;
        if (live != null) return _err(409, 'LEAD_HAS_CONSULTATION', 'End the consultation with this client first.', details: {'consultationId': live['id'], 'status': live['status']});
        l['closedReason'] = 'referred';
        _act(l, 'referred', text: b['note'] as String?, data: {'advocateId': to});
        _moveLead(l, 'closed');
        return _json(200, _leadOut(l));
    }
    return _notFound();
  }

  // ───────────── My notes (M13) ─────────────

  Map<String, dynamic>? _noteById(String id, {bool deleted = false}) => _m.myNotes.where((x) => x['id'] == id && (deleted || x['deletedAt'] == null)).firstOrNull;

  Map<String, dynamic>? _caseRef(Object? id) {
    if (id == null) return null;
    final c = _case('$id');
    return c == null ? null : {'id': c['id'], 'caseNo': c['caseNo'], 'title': c['title']};
  }

  http.Response? _notesRoute(http.Request r, List<String> p, Uri u) {
    if (_client) return _err(403, 'FORBIDDEN', 'My notes are for advocates.');
    final mth = r.method;
    final q = u.queryParameters;
    final n = p.length;
    if (n == 2 && mth == 'GET') {
      final deleted = q['deleted'] == 'true';
      final text = q['q']?.toLowerCase();
      final list = _m.myNotes.where((x) {
        if (deleted != (x['deletedAt'] != null)) return false;
        if (q['tag'] != null && x['tag'] != q['tag']) return false;
        if (q['pinned'] != null && '${x['pinned']}' != q['pinned']) return false;
        if (q['caseId'] != null && (x['case'] as Map?)?['id'] != q['caseId']) return false;
        if (text != null) {
          final hay = [x['title'], x['body'], for (final c in x['checklist'] as List) (c as Map)['text']].join(' ').toLowerCase();
          if (!hay.split(RegExp(r'\s+')).any((w) => w.startsWith(text)) && !hay.contains(text)) return false;
        }
        return true;
      }).toList()
        ..sort((a, b) => deleted
            ? '${b['deletedAt']}'.compareTo('${a['deletedAt']}')
            : (a['pinned'] == b['pinned'] ? '${b['editedAt']}'.compareTo('${a['editedAt']}') : (a['pinned'] == true ? -1 : 1)));
      return _json(200, _page(list, u, (x) => x));
    }
    if (n == 2 && mth == 'POST') {
      final b = _body(r);
      final cl = [for (final c in (b['checklist'] as List? ?? const [])) (c as Map).cast<String, dynamic>()];
      if ('${b['title'] ?? ''}'.trim().isEmpty && '${b['body'] ?? ''}'.trim().isEmpty && cl.isEmpty) return _invalid([('body', 'Write a title, some text or a checklist item.')]);
      final x = _noteObj(_id('note'), '${b['title'] ?? ''}', '${b['body'] ?? ''}', '${b['tag'] ?? 'general'}', pinned: b['pinned'] == true, checklist: cl);
      x['case'] = _caseRef(b['caseId']);
      _m.myNotes.add(x);
      return _json(201, x);
    }
    if (n < 3) return null;
    final act = n >= 4 ? p[3] : null;
    final x = _noteById(p[2], deleted: act == 'restore');
    if (x == null) return _notFound('Note not found.');
    final b = mth == 'GET' || mth == 'DELETE' ? const <String, dynamic>{} : _body(r);
    http.Response? conflict() {
      final ifAt = b['ifEditedAt'];
      if (ifAt == null) return _invalid([('ifEditedAt', 'Send the editedAt of the note you edited.')]);
      if (ifAt != x['editedAt']) return _err(409, 'NOTE_CONFLICT', 'This note was changed on another device.', details: {'note': x});
      return null;
    }

    switch (act) {
      case null:
        if (mth == 'GET') return _json(200, x);
        if (mth == 'DELETE') {
          x['deletedAt'] = _now();
          return _json(204, null);
        }
        if (mth == 'PATCH') {
          final content = b.keys.any(const {'title', 'body', 'tag', 'caseId', 'checklist'}.contains);
          if (content) {
            final c = conflict();
            if (c != null) return c;
            for (final k in ['title', 'body', 'tag', 'checklist']) {
              if (b.containsKey(k)) x[k] = b[k];
            }
            if (b.containsKey('caseId')) x['case'] = _caseRef(b['caseId']);
            final ids = [for (final c in x['checklist'] as List) (c as Map)['id']];
            if (ids.toSet().length != ids.length) return _invalid([('checklist.0.id', 'Item ids must be unique.')]);
            x['editedAt'] = DateTime.now().toUtc().add(const Duration(milliseconds: 1)).toIso8601String();
          }
          if (b['pinned'] is bool) x['pinned'] = b['pinned'];
          return _json(200, x);
        }
      case 'restore':
        x['deletedAt'] = null;
        return _json(200, x);
      case 'reminder':
        final at = b['at'] == null ? null : DateTime.tryParse('${b['at']}');
        if (b['at'] != null && (at == null || at.isBefore(DateTime.now()) || at.isAfter(DateTime.now().add(const Duration(days: 366))))) return _invalid([('at', 'Pick a time in the future.')]);
        x['reminderAt'] = at?.toUtc().toIso8601String();
        return _json(200, x);
      case 'voice':
        final c = conflict();
        if (c != null) return c;
        final fid = b['fileId'];
        if (fid == null) {
          final old = (x['voice'] as Map?)?['fileId'];
          if (old != null) _files.remove(old);
          x['voice'] = null;
        } else {
          final f = _files['$fid'];
          if (f == null || f['uploadStatus'] != 'uploaded') return _notFound('File not found.');
          if (_m.myNotes.any((o) => o != x && (o['voice'] as Map?)?['fileId'] == fid)) return _err(409, 'FILE_IN_USE', 'That recording is already on another note.');
          x['voice'] = {'fileId': fid, 'durationSec': f['durationSec'] ?? 0, 'sizeBytes': f['sizeBytes'], 'mime': f['mime']};
        }
        x['editedAt'] = DateTime.now().toUtc().add(const Duration(milliseconds: 1)).toIso8601String();
        return _json(200, x);
    }
    return _notFound();
  }
}
