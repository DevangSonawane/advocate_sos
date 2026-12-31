part of 'demo_backend.dart';

/// Demo state for Modules 15–20 (consultations, client side, credits, open
/// requests, chats with groups, careers, updates, bar directory, court
/// requests). Same JSON shapes and error codes as the changelog.
class _DemoM15 {
  final consultations = <Map<String, dynamic>>[];
  final threads = <Map<String, dynamic>>[];
  final messages = <String, List<Map<String, dynamic>>>{};
  final requests = <Map<String, dynamic>>[];
  final myRequests = <Map<String, dynamic>>[];
  final ledger = <Map<String, dynamic>>[];
  final jobs = <Map<String, dynamic>>[];
  final applications = <Map<String, dynamic>>[];
  final updates = <Map<String, dynamic>>[];
  final bookmarks = <Map<String, dynamic>>[];
  final courtRequests = <Map<String, dynamic>>[];
  Map<String, dynamic>? resume;
  int balance = 0;
  int groupsToday = 0;
}

final _x = _DemoM15();

extension _DemoM15Routes on DemoBackend {
  static const _me = {'id': 'me', 'name': 'Meera Kulkarni', 'photoUrl': null};
  static const _kunal = {'id': 'u-kunal', 'name': 'Kunal Bhosale', 'photoUrl': null};
  static const _live = {'pending', 'proposed', 'accepted'};

  String _in(Duration d) => DateTime.now().toUtc().add(d).toIso8601String();

  Map<String, dynamic> _advCard(String id) {
    final a = _m.advocates.where((x) => x['id'] == id).firstOrNull;
    if (a == null) return {..._me, 'verified': true, 'yearsAtBar': 12, 'practiceAreas': ['criminal', 'civil'], 'primaryCourt': _courtOut(_court(DemoBackend.primaryCourtId)!), 'area': 'Shivajinagar', 'available': true};
    return {for (final e in a.entries) if (!const {'bio', 'languages', 'barAssociation', 'stats', 'sort', 'distanceKm'}.contains(e.key)) e.key: e.value};
  }

  void _seedM15() {
    final s = _x;
    for (final l in [s.consultations, s.threads, s.requests, s.myRequests, s.ledger, s.jobs, s.applications, s.updates, s.bookmarks, s.courtRequests]) {
      l.clear();
    }
    s.messages.clear();
    s.resume = null;
    s.balance = 25;
    s.groupsToday = 0;

    for (final (i, a) in _m.advocates.indexed) {
      a['openToWork'] = i.isOdd;
      a['hasResume'] = i.isOdd;
    }
    final advs = [for (final a in _m.advocates) a];
    final a1 = advs[0], a2 = advs[min(1, advs.length - 1)], a3 = advs[min(2, advs.length - 1)];
    Map<String, dynamic> person(Map<String, dynamic> a) => {'id': a['id'], 'name': a['name'], 'photoUrl': null, 'area': a['area']};

    // The first case is linked to its client's account.
    final c1 = _cases.where((c) => c['id'] == 'c1').firstOrNull;
    if (c1?['client'] is Map) {
      c1!['client'] = {...(c1['client'] as Map).cast<String, dynamic>(), 'linked': true, 'account': _kunal};
      c1['sharedWithClient'] = true;
      c1['feesSharedWithClient'] = true;
    }
    for (final d in _docs.where((d) => d['caseId'] == 'c1').take(2)) {
      d['access'] = 'client';
    }

    Map<String, dynamic> consult(String id, String status, {required Map<String, dynamic> client, required Map<String, dynamic> advocate, String matter = 'property', String? description, String? startsAt, String? thread, String? side, String? lead}) => {
          'id': id, 'status': status, 'matterType': matter, 'description': description, 'preferredMode': 'call', 'preferredAt': null,
          'startsAt': startsAt, 'durationMin': startsAt == null ? null : 30, 'mode': startsAt == null ? null : 'in_person', 'place': startsAt == null ? null : 'Chamber 214',
          'expiresAt': status == 'pending' || status == 'proposed' ? _in(const Duration(hours: 60)) : null,
          'client': client, 'advocate': advocate, 'distanceKm': 2.5, 'chatThreadId': thread, 'leadId': lead, 'declineReason': null, 'endReason': null, 'endedBy': null,
          'videoAvailable': false, 'createdAt': _in(const Duration(hours: -5)), 'reschedule': null, 'side': side,
        };
    s.consultations.addAll([
      consult('con-1', 'pending', client: {'id': 'u-priya', 'name': 'Priya Joshi', 'photoUrl': null}, advocate: _me, description: 'My landlord has not returned the deposit for five months.', side: 'advocate'),
      consult('con-2', 'accepted', client: _kunal, advocate: _me, matter: 'criminal', description: 'Bail application for my brother.', startsAt: _in(const Duration(days: 1)), thread: 'th-con', side: 'advocate', lead: 'lead-3'),
      consult('con-3', 'proposed', client: _me, advocate: person(a1), description: 'Boundary dispute with a neighbour.', startsAt: _in(const Duration(days: 2)), side: 'client'),
    ]);

    Map<String, dynamic> member(Map<String, dynamic> p, {String role = 'advocate', String? group}) => {'id': p['id'], 'name': p['name'], 'photoUrl': null, 'role': role, 'lastReadMessageId': null, 'left': false, 'groupRole': group};
    void thread(String id, String kind, {String? title, String? subtitle, required List<Map<String, dynamic>> members, List<(String?, String, int)> msgs = const [], int unread = 0, String? side, String? description}) {
      s.threads.add({'id': id, 'kind': kind, 'title': title, 'subtitle': subtitle, 'avatarUrl': null, 'sosIncidentId': kind == 'sos' ? 'sos-near' : null, 'consultationId': kind == 'consultation' ? 'con-2' : null, 'members': members, 'unread': unread, 'mutedUntil': null, 'readOnly': false, 'side': side, 'description': description});
      s.messages[id] = [for (final (from, body, ago) in msgs) _msg(id, from, body: body, at: _in(Duration(minutes: -ago)), kind: from == null ? 'system' : 'text')];
    }

    final me = member(_me);
    thread('thread-sos', 'sos', title: 'SOS-2611 · Responders', subtitle: '3 participants', side: 'advocate', members: [me, member(a1), member(a2)], msgs: [(null, 'Rohan joined', 30), ('${a1['id']}', 'Reached the station, speaking to the PI now.', 24)]);
    thread('th-con', 'consultation', members: [me, member(_kunal, role: 'client')], side: 'advocate', unread: 2, msgs: [('me', 'Please bring the employer letter in original.', 90), ('u-kunal', 'Thank you ma\'am.', 70), ('u-kunal', 'We will be there by 10:30.', 69)]);
    thread('th-dir', 'direct', members: [me, member(a1)], side: 'advocate', msgs: [('${a1['id']}', 'Can you take my matter in Hall 9 tomorrow?', 300)]);
    thread('th-grp', 'group', title: 'Pune criminal bar', description: 'Cause lists, circulars and proxy requests.', side: 'advocate', unread: 1, members: [member(_me, group: 'owner'), member(a1, group: 'admin'), member(a2, group: 'member'), member(a3, group: 'member')], msgs: [
      (null, 'Meera Kulkarni created the group', 900),
      ('me', 'Sharing the circular on the new cause list timings.', 800),
      ('${a2['id']}', 'Thanks. Does it apply from Monday?', 400),
    ]);
    thread('th-client', 'consultation', members: [me, member(a2)], side: 'client', msgs: [('${a2['id']}', 'Please share the sale deed when you can.', 200)]);
    for (final m in (s.threads.firstWhere((t) => t['id'] == 'th-grp')['members'] as List).skip(1).take(2)) {
      (m as Map)['lastReadMessageId'] = s.messages['th-grp']![2]['id'];
    }

    Map<String, dynamic> req(String id, String matter, String text, String area, int km, String urgency, int agoH, {String state = 'new', int accepts = 0}) => {
          'id': id, 'matterType': matter, 'description': text, 'areaText': area, 'urgency': urgency, 'preferredMode': 'in_person', 'distanceKm': km,
          'postedAt': _in(Duration(hours: -agoH)), 'expiresAt': _in(const Duration(hours: 40)), 'status': 'open', 'acceptCount': accepts, 'maxAccepts': 3, 'costCredits': 10, 'myState': state, 'dismissed': false,
          'name': const {'req-1': 'Neha Joshi', 'req-2': 'Imran Shaikh'}[id] ?? 'Sunil More',
        };
    s.requests.addAll([
      req('req-1', 'property', 'Neighbour has built a wall on our side of the plot. Need help with a notice and, if needed, a suit.', 'Kothrud, Pune', 3, 'this_week', 1, accepts: 1),
      req('req-2', 'criminal', 'Police have called my brother for questioning tomorrow morning. We need an advocate with us.', 'Hadapsar, Pune', 8, 'today', 3),
      req('req-3', 'consumer', 'Builder is two years late on possession and refuses a refund.', 'Baner, Pune', 6, 'flexible', 26, state: 'seen'),
    ]);
    s.myRequests.add({
      'id': 'my-1', 'matterType': 'family', 'description': 'I need advice on maintenance after separation.', 'areaText': 'Shivajinagar, Pune', 'urgency': 'this_week', 'preferredMode': 'call', 'status': 'open', 'acceptCount': 1, 'maxAccepts': 3,
      'createdAt': _in(const Duration(hours: -20)), 'expiresAt': _in(const Duration(hours: 52)), 'closedReason': null, 'chosenAdvocateId': null,
      'advocates': [{'advocate': _advCard('${a2['id']}'), 'chatThreadId': 'th-client', 'consultationId': null, 'acceptedAt': _in(const Duration(hours: -4))}],
    });
    s.ledger.add({'id': _id('cr'), 'kind': 'starting', 'delta': 25, 'balanceAfter': 25, 'openRequestId': null, 'createdAt': _in(const Duration(days: -12))});

    const kinds = {'Full-time': 'full_time', 'Associate': 'associate', 'Internship': 'internship'};
    for (final (i, j) in Mock.jobs.indexed) {
      s.jobs.add({
        'id': 'job-${i + 1}', 'title': j.title, 'orgName': j.org, 'kind': kinds[j.kind] ?? 'full_time', 'city': 'Pune', 'location': j.location, 'workMode': 'on_site',
        'practiceAreas': [for (final t in j.tags) t.toLowerCase()].where(const {'criminal', 'civil', 'family', 'property', 'consumer', 'labour'}.contains).toList(),
        'payText': j.pay, 'experienceText': j.experience, 'applyBy': DemoBackend._rel(20 + i), 'publishedAt': _in(Duration(days: -2 - i)), 'createdAt': _in(Duration(days: -3 - i)), 'status': 'live', 'closedReason': null, 'rejectReason': null,
        'description': j.description, 'courtId': DemoBackend.primaryCourtId, 'poster': advs[i % advs.length]['id'], 'mine': false,
      });
    }
    s.jobs.add({...s.jobs.first, 'id': 'job-mine', 'title': 'Junior for criminal practice', 'orgName': 'Chambers of Meera Kulkarni', 'mine': true, 'poster': 'me'});
    s.applications.add({'id': 'app-1', 'jobId': 'job-mine', 'mine': false, 'status': 'submitted', 'note': 'Two years in the JMFC courts, mostly bail matters.', 'resume': {'id': 'file-demo-cv', 'mime': 'application/pdf', 'sizeBytes': 220000}, 'appliedAt': _in(const Duration(days: -1)), 'statusAt': null, 'applicant': a3['id']});
    _files['file-demo-cv'] = {'id': 'file-demo-cv', 'purpose': 'resume', 'mime': 'application/pdf', 'sizeBytes': 220000, 'uploadStatus': 'uploaded'};

    const cats = ['judgment', 'court_practice', 'legislation', 'notification', 'bar_council'];
    for (final (i, u) in Mock.updates.indexed) {
      s.updates.add({
        'id': 'upd-${i + 1}', 'title': u.title, 'category': cats[i % cats.length], 'source': u.source, 'excerpt': u.excerpt, 'court': i == 0 ? 'Supreme Court' : null, 'readMins': 3 + i, 'publishedAt': _in(Duration(days: -1 - i * 2)), 'updatedAt': _in(Duration(days: -1 - i * 2)),
        'bodyMd': '${u.excerpt}\n\n## What changes\n\n- Check the **date of remand** first.\n- File with a certified copy of the order.\n\n> Sample text in the demo.\n\nRead the full text at the source before relying on it.',
        'sourceUrl': 'https://www.sci.gov.in/', 'file': i == 0 ? {'id': 'file-demo-cv', 'mime': 'application/pdf', 'sizeBytes': 220000} : null,
        'sourceType': 'editorial', 'publisher': u.source, 'originalUrl': 'https://www.sci.gov.in/', 'author': {'id': 'admin-1', 'name': 'Adv. R. Sharma'}, 'coverImage': null, 'imageUrl': null, 'attribution': null,
      });
    }
    // Imported news: a title, a short description and a link, never a body.
    Map<String, dynamic> news(int n, String title, String category, String publisher, String excerpt, int hours) => {
          'id': 'news-$n', 'title': title, 'category': category, 'source': publisher, 'excerpt': excerpt, 'court': null, 'readMins': 1, 'publishedAt': _in(Duration(hours: -hours)), 'updatedAt': _in(Duration(hours: -hours + 6)),
          'bodyMd': null, 'sourceUrl': 'https://news.example.in/story-$n', 'file': null,
          'sourceType': 'news', 'publisher': publisher, 'originalUrl': 'https://news.example.in/story-$n', 'author': null, 'coverImage': null, 'imageUrl': null, 'attribution': 'Powered by NewsData.io',
        };
    s.updates.insertAll(1, [
      news(1, 'Bombay High Court on anticipatory bail in cheque bounce cases', 'high_courts', 'Nyaya Times', 'The court said the trial court must look at the facts of each case before refusing bail.', 26),
      news(2, 'Draft amendments to consumer rules opened for public comment', 'amendments', 'Vidhi Patrika', 'The draft shortens the time for a written reply and allows hearings by video in every district.', 40),
    ]);
    s.courtRequests.add({'id': 'crq-1', 'name': 'Civil Court, Baramati', 'state': 'Maharashtra', 'district': 'Pune', 'city': 'Baramati', 'note': null, 'status': 'pending', 'court': null, 'rejectReason': null, 'createdAt': _in(const Duration(days: -2))});
  }

  http.Response _forbid() => _err(403, 'FORBIDDEN', 'You can\'t do this with your account.');

  Map<String, dynamic>? _byId(List<Map<String, dynamic>> l, String id) => l.where((x) => x['id'] == id).firstOrNull;

  /// Routes for Modules 15–20, or null when the path isn't one of them.
  http.Response? _m15Route(http.Request r, List<String> p, Uri u) {
    switch (p[1]) {
      case 'consultations':
        return _consultRoute(r, p, u);
      case 'client':
        return _clientRoute(r, p, u);
      case 'chats':
        return _chatsRoute(r, p, u);
      case 'credits':
        if (_client) return _forbid();
        if (p.length == 3) return _json(200, _page(_x.ledger.reversed.toList(), u, (e) => e));
        return _json(200, {'balance': _x.balance, 'costPerAccept': 10});
      case 'open-requests':
        return _requestsRoute(r, p, u);
      case 'jobs':
        return _client ? _forbid() : _jobsRoute(r, p, u);
      case 'resume':
        return _client ? _forbid() : _resumeRoute(r, p);
      case 'legal-news':
        return _legalNewsRoute(p, u);
      case 'updates':
      case 'bookmarks':
        return _updatesRoute(r, p, u);
      case 'court-requests':
        return _courtRequestRoute(r, p, u);
      case 'advocates':
        if (p.length == 4 && p[3] == 'resume' && p[2] != 'me') return _json(200, {'url': 'https://demo.advo360/v1/files/file-demo-cv/content', 'expiresAt': _in(const Duration(minutes: 5))});
      case 'cases':
        if (p.length == 4 && p[3] == 'client-link' && r.method == 'DELETE') {
          final c = _case(p[2])?['client'] as Map?;
          if (c == null || c['account'] == null) return _notFound('No client is linked.');
          c['account'] = null;
          c['linked'] = false;
          return _json(204, null);
        }
    }
    return null;
  }

  // ───────────── Consultations (15a, 15b) ─────────────

  Map<String, dynamic> _conOut(Map<String, dynamic> c) => {...c, if (_client) 'leadId': null}..remove('side');

  http.Response _consultRoute(http.Request r, List<String> p, Uri u) {
    final side = _client ? 'client' : 'advocate';
    final b = r.method == 'POST' ? _body(r) : const <String, dynamic>{};
    if (p.length == 2 && r.method == 'POST') {
      if (!_client) return _forbid();
      if ('${b['description'] ?? ''}'.trim().length < 10) return _invalid([('description', 'Write at least 10 characters.')]);
      final open = _x.consultations.where((c) => c['side'] == side && (c['advocate'] as Map)['id'] == b['advocateId'] && _live.contains(c['status'])).firstOrNull;
      if (open != null) return _err(409, 'CONSULTATION_ALREADY_OPEN', 'You already have an open request with this advocate.', details: {'consultation': _conOut(open)});
      final a = _byId(_m.advocates, '${b['advocateId']}');
      if (a == null) return _notFound('This profile is not available.');
      final c = <String, dynamic>{
        'id': _id('con'), 'status': 'pending', 'matterType': b['matterType'], 'description': b['description'], 'preferredMode': b['preferredMode'], 'preferredAt': b['preferredAt'],
        'startsAt': null, 'durationMin': null, 'mode': null, 'place': null, 'expiresAt': _in(const Duration(hours: 72)), 'client': _me,
        'advocate': {'id': a['id'], 'name': a['name'], 'photoUrl': null, 'area': a['area']}, 'distanceKm': null, 'chatThreadId': null, 'leadId': null, 'declineReason': null, 'endReason': null, 'endedBy': null, 'videoAvailable': false, 'createdAt': _now(), 'reschedule': null, 'side': side,
      };
      _x.consultations.add(c);
      return _json(201, _conOut(c));
    }
    if (p.length == 2) {
      final st = u.queryParameters['status'] ?? 'open';
      return _json(200, _page(_x.consultations.where((c) => c['side'] == side && switch (st) { 'all' => true, 'open' => _live.contains(c['status']), 'ended' => !_live.contains(c['status']), _ => c['status'] == st }).toList().reversed.toList(), u, _conOut));
    }
    final c = _byId(_x.consultations, p[2]);
    if (c == null || c['side'] != side) return _notFound('Consultation not found.');
    if (p.length == 3) return _json(200, _conOut(c));
    final started = c['startsAt'] != null && DateTime.parse('${c['startsAt']}').isBefore(DateTime.now());
    http.Response bad() => _err(409, 'CONSULTATION_STATUS_INVALID', 'This consultation changed. Refresh and try again.');
    Map<String, dynamic> slot() => {'startsAt': b['startsAt'], 'durationMin': b['durationMin'] ?? c['durationMin'] ?? 30, 'mode': b['mode'] ?? c['mode'] ?? 'in_person', 'place': b['place']};
    void end(String status, [Object? why]) => c.addAll({'status': status, 'endReason': why, 'endedBy': side, 'expiresAt': null, 'reschedule': null});
    switch (p.skip(3).join('/')) {
      case 'accept' when !_client && (c['status'] == 'pending' || c['status'] == 'proposed'):
        c.addAll({'status': 'accepted', 'expiresAt': null, if (b['startsAt'] != null) ...slot()});
        c['chatThreadId'] ??= _openThread((c['client'] as Map).cast<String, dynamic>(), kind: 'consultation', role: 'client')['id'];
      case 'propose' when !_client && (c['status'] == 'pending' || c['status'] == 'proposed'):
        c.addAll({'status': 'proposed', ...slot()});
      case 'decline' when !_client && (c['status'] == 'pending' || c['status'] == 'proposed'):
        end('declined');
        c['declineReason'] = b['reason'];
      case 'confirm' when _client && c['status'] == 'proposed':
        c.addAll({'status': 'accepted', 'expiresAt': null});
      case 'withdraw' when _client && (c['status'] == 'pending' || c['status'] == 'proposed'):
        end('withdrawn', b['reason']);
      case 'reschedule' when c['status'] == 'accepted' && !started:
        c['reschedule'] = {...slot(), 'proposedBy': side};
      case 'reschedule/confirm' when c['reschedule'] != null:
        c.addAll({...(c['reschedule'] as Map).cast<String, dynamic>()..remove('proposedBy'), 'reschedule': null});
      case 'reschedule/reject' when c['reschedule'] != null:
        c['reschedule'] = null;
      case 'cancel' when c['status'] == 'accepted' && !started:
        end('cancelled', b['reason']);
      case 'complete' when !_client && c['status'] == 'accepted' && started:
        end('completed');
      case 'no-show' when !_client && c['status'] == 'accepted' && started:
        end('no_show');
      default:
        return bad();
    }
    return _json(200, _conOut(c));
  }

  // ───────────── Client side (15c) ─────────────

  http.Response _clientRoute(http.Request r, List<String> p, Uri u) {
    if (!_client) return _forbid();
    final shared = _cases.where((c) => c['deletedAt'] == null && c['sharedWithClient'] == true && (c['client'] as Map?)?['account'] != null).toList();
    List<Map<String, dynamic>> docs(String? id) => [for (final d in _docs) if (d['access'] == 'client' && shared.any((c) => c['id'] == d['caseId']) && (id == null || d['caseId'] == id)) d];
    Map<String, dynamic> out(Map<String, dynamic> c, {bool full = false}) {
      final o = _caseOut(c);
      final id = '${c['id']}';
      final fees = _feeTotals(id);
      return {
        for (final k in ['id', 'title', 'caseNo', 'cnr', 'stage', 'court', 'courtroom', 'judge', 'opponent', 'filedOn', 'nextHearingOn', 'disposed']) k: o[k],
        'caseType': c['type'],
        'advocate': _me,
        if (full) ...{
          'hearings': [for (final h in _hearings.where((h) => h['caseId'] == id)) _hearingOut(h)],
          'notes': [for (final n in _notes.where((n) => n['caseId'] == id && n['internal'] != true)) {'id': n['id'], 'body': n['body'], 'createdAt': n['createdAt'], 'author': {'name': 'Meera Kulkarni'}}],
          'fees': c['feesSharedWithClient'] != true ? null : {'items': [for (final f in _fees.where((f) => f['caseId'] == id)) _feeOut(f)], 'totalPaise': fees['totalPaise'], 'receivedPaise': fees['receivedPaise']},
          'documentCount': docs(id).length,
        },
      };
    }

    if (p.length == 3 && p[2] == 'home') {
      final next = shared.where((c) => _openHearing('${c['id']}') != null).firstOrNull;
      final h = next == null ? null : _openHearing('${next['id']}')!;
      return _json(200, {
        'nextHearing': h == null ? null : {'caseId': next!['id'], 'caseTitle': next['title'], 'date': h['date'], 'purpose': h['purpose'], 'courtroom': h['courtroom'], 'court': _caseOut(next)['court']},
        'advocates': [if (shared.isNotEmpty) {..._me, 'chatThreadId': 'th-client'}],
        'sharedDocuments': {'count': docs(null).length, 'latest': docs(null).take(3).toList()},
        'openRequests': _x.consultations.where((c) => c['side'] == 'client' && _live.contains(c['status'])).length,
      });
    }
    if (p.length == 3 && p[2] == 'documents') return _json(200, _page(docs(null), u, (d) => d));
    if (p[2] != 'cases') return _notFound();
    if (p.length == 3) {
      final st = u.queryParameters['status'] ?? 'active';
      return _json(200, _page(shared.where((c) => st == 'all' || (c['disposed'] == true) == (st == 'disposed')).toList(), u, out));
    }
    final c = _byId(shared, p[3]);
    if (c == null) return _notFound('Case not found.');
    if (p.length == 5 && p[4] == 'documents') return _json(200, _page(docs(p[3]), u, (d) => d));
    if (p.length == 5 && p[4] == 'link' && r.method == 'DELETE') {
      (c['client'] as Map).addAll({'account': null, 'linked': false});
      return _json(204, null);
    }
    return _json(200, out(c, full: true));
  }

  // ───────────── Chats (16a, 16b) and groups (16c) ─────────────

  Map<String, dynamic> _msg(String thread, String? from, {String? body, String kind = 'text', String? at, Map<String, dynamic>? file, Object? location, int? durationSec, String? replyTo, String? clientMsgId}) => {
        'id': _id('msg'), 'threadId': thread, 'senderId': from, 'kind': kind, 'body': body, 'file': file, 'location': location, 'durationSec': durationSec, 'replyTo': replyTo,
        'editedAt': null, 'deletedAt': null, 'deletedReason': null, 'createdAt': at ?? _now(), 'clientMsgId': clientMsgId,
      };

  Map<String, dynamic> _openThread(Map<String, dynamic> who, {String kind = 'direct', String role = 'advocate'}) {
    final have = _x.threads.where((t) => t['kind'] != 'group' && t['kind'] != 'sos' && (t['members'] as List).any((m) => (m as Map)['id'] == who['id'])).firstOrNull;
    if (have != null) return have;
    Map<String, dynamic> m(Map<String, dynamic> p, String role) => {'id': p['id'], 'name': p['name'], 'photoUrl': null, 'role': role, 'lastReadMessageId': null, 'left': false, 'groupRole': null};
    final t = <String, dynamic>{'id': _id('th'), 'kind': kind, 'title': null, 'subtitle': null, 'avatarUrl': null, 'sosIncidentId': null, 'consultationId': null, 'members': [m(_me, _client ? 'client' : 'advocate'), m(who, role)], 'unread': 0, 'mutedUntil': null, 'readOnly': false, 'side': _client ? 'client' : 'advocate', 'description': null};
    _x.threads.add(t);
    _x.messages['${t['id']}'] = [];
    return t;
  }

  Iterable<Map<String, dynamic>> _members(Map<String, dynamic> t) => (t['members'] as List).cast<Map<String, dynamic>>().where((m) => m['left'] != true);
  Map<String, dynamic>? _member(Map<String, dynamic> t, String id) => _members(t).where((m) => m['id'] == id).firstOrNull;

  Map<String, dynamic> _threadOut(Map<String, dynamic> t, {bool full = false}) {
    final group = t['kind'] == 'group';
    final other = t['kind'] == 'direct' || t['kind'] == 'consultation' ? _members(t).where((m) => m['id'] != 'me').firstOrNull : null;
    final last = _x.messages['${t['id']}']!.lastOrNull;
    final n = _members(t).length;
    final blocked = other != null && _m.blocks.any((b) => b['userId'] == other['id']);
    return {
      'id': t['id'], 'kind': t['kind'], 'title': t['title'] ?? other?['name'] ?? 'Chat', 'subtitle': group ? '$n member${n == 1 ? '' : 's'}' : t['subtitle'], 'avatarUrl': t['avatarUrl'],
      'sosIncidentId': t['sosIncidentId'], 'consultationId': t['consultationId'], 'otherMember': other,
      'lastMessage': last == null ? null : {'kind': last['kind'], 'preview': last['deletedAt'] != null ? 'Message deleted' : last['body'], 'senderId': last['senderId'], 'createdAt': last['createdAt']},
      'lastMessageAt': last?['createdAt'], 'unreadCount': t['unread'], 'mutedUntil': t['mutedUntil'], 'readOnly': t['readOnly'] == true || blocked, 'blockedByMe': blocked, 'pinned': t['kind'] == 'sos',
      'group': !group ? null : {'description': t['description'], 'memberCount': n, 'myRole': _member(t, 'me')?['groupRole']},
      if (full) 'members': t['members'],
    };
  }

  Map<String, dynamic> _msgOut(Map<String, dynamic> t, Map<String, dynamic> m) {
    final all = _x.messages['${t['id']}']!;
    final at = all.indexOf(m);
    final others = _members(t).where((x) => x['id'] != m['senderId']).toList();
    final read = others.where((x) => all.indexWhere((y) => y['id'] == x['lastReadMessageId']) >= at).length;
    final gone = m['deletedAt'] != null;
    return {...m, if (gone) ...{'body': null, 'file': null, 'location': null}, 'readBy': {'count': read, 'all': others.isNotEmpty && read == others.length}};
  }

  http.Response _chatsRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    final n = p.length;
    final side = _client ? 'client' : 'advocate';
    if (n == 2 && mth == 'GET') {
      final kind = u.queryParameters['kind'];
      if (kind != null && !const {'direct', 'consultation', 'sos'}.contains(kind)) return _invalid([('kind', 'Unknown kind.')]);
      final l = _x.threads.where((t) => t['side'] == side && _member(t, 'me') != null && (kind == null || t['kind'] == kind)).map(_threadOut).toList()
        ..sort((a, b) => a['pinned'] != b['pinned'] ? (a['pinned'] == true ? -1 : 1) : '${b['lastMessageAt'] ?? '9'}'.compareTo('${a['lastMessageAt'] ?? '9'}'));
      return _json(200, _page(l, u, (t) => t));
    }
    if (n == 2 && mth == 'POST') {
      final id = '${(_body(r)['memberIds'] as List? ?? const []).firstOrNull}';
      final have = _x.threads.where((t) => t['kind'] != 'group' && t['kind'] != 'sos' && t['side'] == side && _member(t, id) != null).firstOrNull;
      if (have != null) return _json(200, _threadOut(have, full: true));
      final a = _byId(_m.advocates, id);
      if (a == null || _client) return _notFound('No chat with this person yet.');
      return _json(201, _threadOut(_openThread(a), full: true));
    }
    if (n == 3 && p[2] == 'groups' && mth == 'POST') return _createGroup(r);

    final t = _byId(_x.threads, p[2]);
    if (t == null || t['side'] != side || _member(t, 'me') == null) return _notFound('Chat not found.');
    final msgs = _x.messages['${t['id']}']!;
    if (n == 3 && mth == 'GET') return _json(200, _threadOut(t, full: true));
    final act = n > 3 ? p[3] : null;
    if (act == 'group' || act == 'members' || act == 'leave' || (n == 3 && mth == 'DELETE')) return _groupRoute(r, p, t);
    if (act == 'mute' && mth == 'PUT') {
      t['mutedUntil'] = _body(r)['until'];
      return _json(200, {'mutedUntil': t['mutedUntil']});
    }
    if (act == 'read' && mth == 'POST') {
      t['unread'] = 0;
      _member(t, 'me')!['lastReadMessageId'] = _body(r)['upToMessageId'];
      return _json(200, {'unreadCount': 0});
    }
    if (act != 'messages') return _notFound();
    if (n == 4 && mth == 'GET') {
      final q = u.queryParameters;
      final limit = int.tryParse(q['limit'] ?? '') ?? 30;
      final newest = msgs.reversed.toList();
      var from = 0, to = newest.length;
      if (q['before'] != null) from = newest.indexWhere((m) => m['id'] == q['before']) + 1;
      if (q['after'] != null) to = max(0, newest.indexWhere((m) => m['id'] == q['after']));
      final page = newest.sublist(from, to).take(limit).toList();
      return _json(200, {'items': [for (final m in page) _msgOut(t, m)], 'nextCursor': q['after'] == null && from + page.length < newest.length && page.isNotEmpty ? page.last['id'] : null});
    }
    if (n == 4 && mth == 'POST') {
      final b = _body(r);
      final same = msgs.where((m) => m['clientMsgId'] == b['clientMsgId']).firstOrNull;
      if (same != null) return _json(200, _msgOut(t, same));
      if (_threadOut(t)['readOnly'] == true) return _err(403, 'CHAT_READ_ONLY', 'You can\'t send messages in this chat.');
      if (b['kind'] == 'text' && '${b['body'] ?? ''}'.trim().isEmpty) return _invalid([('body', 'Write a message.')]);
      final f = b['fileId'] == null ? null : _files['${b['fileId']}'];
      if (b['fileId'] != null && f == null) return _err(409, 'UPLOAD_NOT_COMPLETE', 'Finish the upload first.');
      final m = _msg('${t['id']}', 'me', kind: '${b['kind']}', body: b['body'] as String?, file: f == null ? null : {'id': f['id'], 'mime': f['mime'], 'sizeBytes': f['sizeBytes']}, location: b['location'], durationSec: f?['durationSec'] as int?, replyTo: b['replyTo'] as String?, clientMsgId: b['clientMsgId'] as String?);
      msgs.add(m);
      return _json(201, _msgOut(t, m));
    }
    final m = n > 4 ? msgs.where((m) => m['id'] == p[4]).firstOrNull : null;
    if (m == null || m['kind'] == 'system') return _notFound('Message not found.');
    if (n == 6 && p[5] == 'report') return _json(201, {'id': _id('rep')});
    final age = DateTime.now().toUtc().difference(DateTime.parse('${m['createdAt']}'));
    if (mth == 'PATCH') {
      if (m['senderId'] != 'me') return _forbid();
      if (age.inMinutes >= 15) return _err(409, 'MESSAGE_EDIT_EXPIRED', 'You can edit a message for 15 minutes.');
      m.addAll({'body': _body(r)['body'], 'editedAt': _now()});
      return _json(200, _msgOut(t, m));
    }
    if (mth == 'DELETE') {
      // Group owners and admins may delete anyone's, at any time.
      final admin = const {'owner', 'admin'}.contains(_member(t, 'me')!['groupRole']);
      if (m['senderId'] != 'me' && !admin) return _forbid();
      if (!admin && age.inMinutes >= 60) return _err(409, 'MESSAGE_DELETE_EXPIRED', 'You can delete a message for an hour.');
      m.addAll({'deletedAt': _now(), 'deletedReason': m['senderId'] == 'me' ? 'sender' : 'group_admin'});
      return _json(204, null);
    }
    return _notFound();
  }

  /// Ids that can't be added: not a verified advocate, or blocked.
  List<String> _cantAdd(List<String> ids) => [for (final id in ids) if (_byId(_m.advocates, id) == null || _m.blocks.any((b) => b['userId'] == id)) id];
  http.Response _unavailable(List<String> ids) => _err(422, 'MEMBERS_NOT_AVAILABLE', 'Some people can\'t be added.', details: {'userIds': ids});
  void _say(Map<String, dynamic> t, String text) => _x.messages['${t['id']}']!.add(_msg('${t['id']}', null, body: text, kind: 'system'));
  Map<String, dynamic> _groupMember(String id, String role) {
    final a = id == 'me' ? _me : _byId(_m.advocates, id)!;
    return {'id': id, 'name': a['name'], 'photoUrl': null, 'role': 'advocate', 'lastReadMessageId': null, 'left': false, 'groupRole': role};
  }

  List<(String, String)> _groupErrors(Map<String, dynamic> b, {required bool create}) {
    final t = '${b['title'] ?? ''}'.trim();
    return [
      if ((create || b.containsKey('title')) && (t.isEmpty || t.length > 80)) ('title', 'Use 1 to 80 characters.'),
      if ('${b['description'] ?? ''}'.length > 500) ('description', 'At most 500 characters.'),
    ];
  }

  http.Response _createGroup(http.Request r) {
    if (_client) return _forbid();
    final b = _body(r);
    final ids = {for (final i in (b['memberIds'] as List? ?? const [])) '$i'}..remove('me');
    final e = _groupErrors(b, create: true);
    if (ids.isEmpty || ids.length > 20) e.add(('memberIds', 'Pick 1 to 20 people.'));
    if (e.isNotEmpty) return _invalid(e);
    if (_x.groupsToday >= 5) return _err(429, 'GROUP_LIMIT_REACHED', 'You can create 5 groups a day.', details: {'retryAt': _in(const Duration(hours: 10))});
    final no = _cantAdd([...ids]);
    if (no.isNotEmpty) return _unavailable(no);
    _x.groupsToday++;
    final t = <String, dynamic>{
      'id': _id('th'), 'kind': 'group', 'title': '${b['title']}'.trim(), 'subtitle': null, 'avatarUrl': null, 'sosIncidentId': null, 'consultationId': null,
      'members': [_groupMember('me', 'owner'), for (final i in ids) _groupMember(i, 'member')], 'unread': 0, 'mutedUntil': null, 'readOnly': false, 'side': 'advocate', 'description': b['description'],
    };
    _x.threads.add(t);
    _x.messages['${t['id']}'] = [];
    _say(t, 'Meera Kulkarni created the group');
    return _json(201, _threadOut(t, full: true));
  }

  http.Response _groupRoute(http.Request r, List<String> p, Map<String, dynamic> t) {
    if (t['kind'] != 'group') return _notFound();
    final mth = r.method;
    final role = '${_member(t, 'me')!['groupRole']}';
    final owner = role == 'owner', admin = owner || role == 'admin';
    http.Response need() => _err(403, 'GROUP_ROLE_REQUIRED', 'Only the group owner or an admin can do this.');
    http.Response ok() => _json(200, _threadOut(t, full: true));

    void leave(Map<String, dynamic> m) {
      (t['members'] as List).remove(m);
      if (_members(t).isEmpty) {
        _x.threads.remove(t);
      } else if (m['groupRole'] == 'owner') {
        (_members(t).where((x) => x['groupRole'] == 'admin').firstOrNull ?? _members(t).first)['groupRole'] = 'owner';
      }
      _say(t, '${m['name']} left');
    }

    if (p.length == 3) {
      if (!owner) return need();
      _x.threads.remove(t);
      return _json(204, null);
    }
    if (p[3] == 'group' && mth == 'PATCH') {
      if (!admin) return need();
      final b = _body(r);
      final e = _groupErrors(b, create: false);
      if (e.isNotEmpty) return _invalid(e);
      if (b.containsKey('title')) t['title'] = '${b['title']}'.trim();
      if (b.containsKey('description')) t['description'] = jsonDecode(jsonEncode(b['description'])) == '' ? null : b['description'];
      _say(t, 'Meera Kulkarni changed the group');
      return ok();
    }
    if (p[3] == 'leave' && mth == 'POST') {
      leave(_member(t, 'me')!);
      return _json(204, null);
    }
    if (p[3] != 'members') return _notFound();
    if (p.length == 4 && mth == 'POST') {
      if (!admin) return need();
      final ids = [for (final i in (_body(r)['userIds'] as List? ?? const [])) if (_member(t, '$i') == null) '$i'];
      if (ids.length > 20) return _invalid([('userIds', 'Pick 1 to 20 people.')]);
      final no = _cantAdd(ids);
      if (no.isNotEmpty) return _unavailable(no);
      if (_members(t).length + ids.length > 50) return _err(422, 'GROUP_FULL', 'A group can have at most 50 members.');
      for (final i in ids) {
        (t['members'] as List).add(_groupMember(i, 'member'));
        _say(t, 'Meera Kulkarni added ${_member(t, i)!['name']}');
      }
      return ok();
    }
    final m = p.length > 4 ? _member(t, p[4]) : null;
    if (m == null) return _notFound('Member not found.');
    if (p.length == 5 && mth == 'DELETE') {
      if (m['id'] == 'me') {
        leave(m);
        return _json(204, null);
      }
      if (!admin || (!owner && m['groupRole'] != 'member')) return need();
      (t['members'] as List).remove(m);
      _say(t, 'Meera Kulkarni removed ${m['name']}');
      return _json(204, null);
    }
    if (p.length == 6 && p[5] == 'role' && mth == 'PUT') {
      if (!owner) return need();
      if (m['groupRole'] == 'owner') return _err(422, 'CANNOT_CHANGE_OWNER', 'The owner\'s role can\'t be changed.');
      m['groupRole'] = _body(r)['role'];
      return ok();
    }
    return _notFound();
  }

  // ───────────── Open requests (15d) ─────────────

  Map<String, dynamic> _reqOut(Map<String, dynamic> x) {
    final mine = x['myState'] == 'accepted';
    return {
      for (final e in x.entries) if (!const {'name', 'dismissed'}.contains(e.key)) e.key: e.value,
      'client': mine ? {'name': x['name'], 'photoUrl': null} : null,
    };
  }

  http.Response _requestsRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    final q = u.queryParameters;
    final n = p.length;
    if (_client) {
      if (n == 2 && mth == 'POST') {
        final b = _body(r);
        if ('${b['description'] ?? ''}'.trim().length < 20) return _invalid([('description', 'Write at least 20 characters.')]);
        if (_x.myRequests.where((x) => x['status'] == 'open' || x['status'] == 'full').length >= 3) return _err(409, 'OPEN_REQUEST_LIMIT', 'You can have 3 open requests at a time.');
        final hours = const {'today': 24, 'this_week': 72}[b['urgency']] ?? 168;
        final x = <String, dynamic>{...b, 'id': _id('my'), 'status': 'open', 'acceptCount': 0, 'maxAccepts': 3, 'createdAt': _now(), 'expiresAt': _in(Duration(hours: hours)), 'closedReason': null, 'chosenAdvocateId': null, 'advocates': []}
          ..remove('lat')
          ..remove('lng');
        _x.myRequests.add(x);
        return _json(201, x);
      }
      if (n == 3 && p[2] == 'mine') {
        final st = q['status'] ?? 'active';
        return _json(200, _page(_x.myRequests.reversed.where((x) => st == 'all' || (x['status'] == 'open' || x['status'] == 'full') == (st == 'active')).toList(), u, (x) => x));
      }
      final x = n < 3 ? null : _byId(_x.myRequests, p[2] == 'mine' ? p[3] : p[2]);
      if (x == null) return _notFound('Request not found.');
      if (mth == 'PATCH') {
        if (x['acceptCount'] != 0) return _err(409, 'OPEN_REQUEST_LOCKED', 'An advocate has accepted, so this can\'t be changed.');
        x.addAll(_body(r));
      } else if (n == 4 && p[3] == 'close') {
        final b = _body(r);
        x.addAll({'status': 'closed', 'closedReason': b['reason'], 'chosenAdvocateId': b['advocateId']});
      }
      return _json(200, x);
    }
    final live = _x.requests.where((x) => x['dismissed'] != true).toList();
    if (n == 3 && p[2] == 'home') {
      final l = live.where((x) => x['myState'] == 'new' || x['myState'] == 'seen').toList();
      return _json(200, {'items': _m.chamber == null ? [] : [for (final x in l.take(5)) _reqOut(x)], 'total': _m.chamber == null ? 0 : l.length, 'creditBalance': _x.balance, 'locationNeeded': _m.chamber == null});
    }
    if (n == 3 && p[2] == 'feed') {
      if (_m.chamber == null) return _json(200, {'items': [], 'nextCursor': null, 'locationNeeded': true});
      final types = (q['matterType'] ?? '').split(',').where((x) => x.isNotEmpty).toSet();
      final l = live.where((x) {
        if (q['hidden'] == 'true' ? x['myState'] != 'hidden' : (x['myState'] == 'hidden' || x['myState'] == 'accepted')) return false;
        if (types.isNotEmpty && !types.contains(x['matterType'])) return false;
        if (q['urgency'] != null && x['urgency'] != q['urgency']) return false;
        if ((x['distanceKm'] as int) > (int.tryParse(q['radiusKm'] ?? '') ?? 10)) return false;
        final within = const {'24h': 24, '3d': 72, '7d': 168}[q['postedWithin']];
        return within == null || DateTime.now().difference(DateTime.parse('${x['postedAt']}')).inHours < within;
      }).toList()
        ..sort((a, b) => q['sort'] == 'distance' ? (a['distanceKm'] as int).compareTo(b['distanceKm'] as int) : '${b['postedAt']}'.compareTo('${a['postedAt']}'));
      return _json(200, {..._page(l, u, _reqOut), 'locationNeeded': false});
    }
    if (n == 3 && p[2] == 'accepted') return _json(200, _page(live.where((x) => x['myState'] == 'accepted').toList(), u, _reqOut));
    final x = n < 3 ? null : _byId(live, p[2]);
    if (x == null) return _notFound('Request not found.');
    if (n == 3) {
      if (x['myState'] == 'new') x['myState'] = 'seen';
      return _json(200, _reqOut(x));
    }
    switch (p[3]) {
      case 'hide':
        if (x['myState'] == 'accepted') return _err(409, 'OPEN_REQUEST_LOCKED', 'You have accepted this request.');
        x['myState'] = mth == 'DELETE' ? 'seen' : 'hidden';
        return mth == 'DELETE' ? _json(204, null) : _json(200, _reqOut(x));
      case 'dismiss':
        x['dismissed'] = true;
        return _json(204, null);
      case 'report':
        return _json(201, {'id': _id('rep')});
      case 'accept':
        if (x['myState'] == 'accepted') return _json(200, _reqOut(x));
        final cost = x['costCredits'] as int;
        if (_body(r)['credits'] != cost) return _err(409, 'PRICE_CHANGED', 'The cost has changed. Check it and accept again.', details: {'costCredits': cost});
        if (x['acceptCount'] == x['maxAccepts']) return _err(409, 'OPEN_REQUEST_FULL', 'Other advocates have taken this request.');
        if (_x.balance < cost) return _err(409, 'CREDITS_INSUFFICIENT', 'You don\'t have enough credits.', details: {'balance': _x.balance, 'costCredits': cost});
        _x.balance -= cost;
        _x.ledger.add({'id': _id('cr'), 'kind': 'accept', 'delta': -cost, 'balanceAfter': _x.balance, 'openRequestId': x['id'], 'createdAt': _now()});
        final t = _openThread({'id': 'u-${x['id']}', 'name': x['name']}, kind: 'consultation', role: 'client');
        final lead = _lead(_id('lead'), '${x['name']}', 'new', 'client_app', DateTime.now().toUtc(), matter: '${x['matterType']}', area: '${x['areaText']}', enquiry: '${x['description']}')..['openRequestId'] = x['id'];
        _m.leads.add(lead);
        x.addAll({'myState': 'accepted', 'acceptCount': (x['acceptCount'] as int) + 1, 'chatThreadId': t['id'], 'consultationId': null, 'leadId': lead['id'], 'creditsPaid': cost, 'acceptedAt': _now(), 'refundedAt': null});
        return _json(200, _reqOut(x));
    }
    return _notFound();
  }

  // ───────────── Careers (19a, 19b) ─────────────

  Map<String, dynamic> _jobOut(Map<String, dynamic> j) {
    final app = _x.applications.where((a) => a['mine'] == true && a['jobId'] == j['id']).firstOrNull;
    final poster = _advCard('${j['poster']}');
    final court = _court(j['courtId'] as String?);
    return {
      for (final e in j.entries) if (!const {'mine', 'poster', 'courtId', 'rejectReason'}.contains(e.key)) e.key: e.value,
      'isMine': j['mine'], 'myApplicationStatus': app?['status'], 'court': court == null ? null : _courtOut(court),
      'poster': {for (final k in ['id', 'name', 'photoUrl', 'verified', 'yearsAtBar']) k: poster[k]},
      if (j['mine'] == true) ...{'rejectReason': j['rejectReason'], 'applicantCount': _x.applications.where((a) => a['mine'] != true && a['jobId'] == j['id']).length},
    };
  }

  Map<String, dynamic> _appOut(Map<String, dynamic> a) => {
        for (final k in ['id', 'jobId', 'status', 'note', 'resume', 'appliedAt', 'statusAt']) k: a[k],
        if (a['mine'] == true) 'job': _jobOut(_byId(_x.jobs, '${a['jobId']}')!) else 'applicant': _advCard('${a['applicant']}'),
      };

  http.Response _jobsRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    final q = u.queryParameters;
    final n = p.length;
    if (n == 2 && mth == 'GET') {
      final areas = (q['practiceArea'] ?? '').split(',').where((x) => x.isNotEmpty).toSet();
      final text = q['q']?.toLowerCase();
      return _json(200, _page(_x.jobs.where((j) {
        if (j['status'] != 'live') return false;
        for (final (k, f) in const [('kind', 'kind'), ('workMode', 'workMode'), ('courtId', 'courtId')]) {
          if (q[k] != null && j[f] != q[k]) return false;
        }
        if (q['city'] != null && '${j['city']}'.toLowerCase() != q['city']!.toLowerCase()) return false;
        if (areas.isNotEmpty && !(j['practiceAreas'] as List).any(areas.contains)) return false;
        return text == null || '${j['title']} ${j['orgName']}'.toLowerCase().contains(text);
      }).toList(), u, _jobOut));
    }
    if (n == 2 && mth == 'POST') {
      final b = _body(r);
      if ('${b['title'] ?? ''}'.trim().length < 3) return _invalid([('title', 'Write the job title.')]);
      final j = <String, dynamic>{'practiceAreas': [], 'workMode': 'on_site', ...b, 'id': _id('job'), 'status': 'pending_review', 'closedReason': null, 'rejectReason': null, 'publishedAt': null, 'createdAt': _now(), 'poster': 'me', 'mine': true};
      _x.jobs.add(j);
      return _json(201, _jobOut(j));
    }
    if (p[2] == 'mine') return _json(200, _page(_x.jobs.where((j) => j['mine'] == true && (q['status'] == null || j['status'] == q['status'])).toList().reversed.toList(), u, _jobOut));
    if (p[2] == 'applications') {
      if (p[3] == 'mine') return _json(200, _page(_x.applications.where((a) => a['mine'] == true && (q['status'] == null || a['status'] == q['status'])).toList(), u, _appOut));
      final a = _byId(_x.applications, p[3]);
      if (a == null) return _notFound('Application not found.');
      switch (n > 4 ? p[4] : '') {
        case 'withdraw':
          a['status'] = 'withdrawn';
        case 'status':
          if (a['status'] == 'rejected' || a['status'] == 'hired') return _err(409, 'APPLICATION_STATUS_INVALID', 'This was already decided.');
          a['status'] = _body(r)['status'];
        case 'chat':
          return _json(200, _threadOut(_openThread(_byId(_m.advocates, '${a['applicant']}')!), full: true));
        default:
          return _notFound();
      }
      a['statusAt'] = _now();
      return _json(200, _appOut(a));
    }
    final j = _byId(_x.jobs, p[2]);
    if (j == null) return _notFound('Listing not found.');
    if (n == 3) {
      if (mth == 'DELETE') {
        _x.jobs.remove(j);
        _x.applications.removeWhere((a) => a['jobId'] == j['id']);
        return _json(204, null);
      }
      if (mth == 'PATCH') {
        final b = _body(r);
        j.addAll(b);
        if (b.keys.any((k) => k != 'applyBy')) j['status'] = 'pending_review';
      }
      return _json(200, _jobOut(j));
    }
    switch (p[3]) {
      case 'close':
        j.addAll({'status': 'closed', 'closedReason': _body(r)['reason']});
        return _json(200, _jobOut(j));
      case 'reopen':
        j.addAll({'status': 'pending_review', 'closedReason': null, 'applyBy': ?_body(r)['applyBy']});
        return _json(200, _jobOut(j));
      case 'report':
        return _json(201, {'id': _id('rep')});
      case 'applications':
        return _json(200, _page(_x.applications.where((a) => a['mine'] != true && a['jobId'] == j['id'] && (q['status'] == null || a['status'] == q['status'])).toList(), u, _appOut));
      case 'apply':
        final b = _body(r);
        if (_x.applications.any((a) => a['mine'] == true && a['jobId'] == j['id'] && a['status'] != 'withdrawn')) return _err(409, 'ALREADY_APPLIED', 'You have already applied.');
        final f = b['resumeFileId'] != null ? _files['${b['resumeFileId']}'] : (_x.resume == null ? null : _files['${(_x.resume!['file'] as Map)['id']}']);
        if (f == null) return _err(422, 'RESUME_REQUIRED', 'Add a résumé to apply.');
        _x.applications.removeWhere((a) => a['mine'] == true && a['jobId'] == j['id']);
        final a = <String, dynamic>{'id': _id('app'), 'jobId': j['id'], 'mine': true, 'status': 'submitted', 'note': b['note'], 'resume': {'id': f['id'], 'mime': f['mime'], 'sizeBytes': f['sizeBytes']}, 'appliedAt': _now(), 'statusAt': null};
        _x.applications.add(a);
        return _json(201, _appOut(a));
    }
    return _notFound();
  }

  http.Response _resumeRoute(http.Request r, List<String> p) {
    String link() => 'https://api.advsos360.com/r/${_id('demo')}';
    if (r.method == 'PUT') {
      final b = _body(r);
      final f = _files['${b['fileId']}'];
      if (f == null) return _err(409, 'UPLOAD_NOT_COMPLETE', 'Finish the upload first.');
      final open = b['visibility'] == 'everyone';
      _x.resume = {'file': {'id': f['id'], 'mime': f['mime'], 'sizeBytes': f['sizeBytes']}, 'visibility': b['visibility'], 'shareUrl': open ? (_x.resume?['shareUrl'] ?? link()) : null, 'updatedAt': _now()};
    } else if (r.method == 'DELETE') {
      _x.resume = null;
      return _json(204, null);
    } else if (p.length == 3 && p[2] == 'link') {
      if (_x.resume?['visibility'] != 'everyone') return _notFound('No link to replace.');
      _x.resume!['shareUrl'] = link();
    }
    return _json(200, {'resume': _x.resume});
  }

  // ───────────── Updates, bar directory, court requests ─────────────

  /// The same news items as in `/v1/updates`, with their full text. The
  /// second is an older one without a body.
  http.Response _legalNewsRoute(List<String> p, Uri u) {
    const cats = {'court', 'legislation', 'profession', 'sports', 'politics', 'policy'};
    Map<String, dynamic> out(Map<String, dynamic> x) {
      final old = x['id'] == 'news-2', source = x['publisher'];
      return {
        'id': x['id'], 'title': x['title'], 'summary': x['excerpt'], 'imageUrl': x['imageUrl'], 'sourceName': source, 'sourceUrl': 'https://news.example.in', 'originalUrl': x['originalUrl'], 'publishedAt': x['publishedAt'],
        'category': x['category'] == 'high_courts' ? 'court' : 'legislation',
        'bodyAvailable': !old,
        'content': old ? null : '${x['excerpt']}\n\nThe bench asked the police to file a reply within two weeks. Until then no arrest may be made in the matter.\n\nThis is sample text in the demo.',
        'readMins': old ? null : 2, 'provider': old ? 'newsdata' : 'gnews',
        'credit': {'sourceName': source, 'sourceUrl': 'https://news.example.in', 'originalUrl': x['originalUrl'], 'publishedAt': x['publishedAt'], 'creditText': 'Originally published by $source'},
        'attribution': old ? null : 'Powered by GNews',
      };
    }

    final all = _x.updates.where((x) => x['sourceType'] == 'news').toList();
    if (p.length == 3) {
      final x = _byId(all, p[2]);
      return x == null ? _notFound('Article not found.') : _json(200, out(x));
    }
    final c = u.queryParameters['category'];
    if (c != null && !cats.contains(c)) return _invalid([('category', 'Unknown category.')]);
    return _json(200, _page([for (final x in all.map(out)) if (c == null || x['category'] == c) x], u, (x) => x));
  }

  http.Response _updatesRoute(http.Request r, List<String> p, Uri u) {
    final q = u.queryParameters;
    if (p[1] == 'bookmarks') {
      if (r.method == 'GET') return _json(200, _page(_x.bookmarks.reversed.toList(), u, (b) => b));
      final id = _body(r)['targetId'];
      _x.bookmarks.removeWhere((b) => b['targetId'] == id);
      if (r.method == 'DELETE') return _json(204, null);
      final x = _byId(_x.updates, '$id');
      if (x == null) return _notFound('Update not found.');
      final b = {'targetType': 'legal_update', 'targetId': id, 'title': x['title'], 'savedAt': _now()};
      _x.bookmarks.add(b);
      return _json(201, b);
    }
    Map<String, dynamic> out(Map<String, dynamic> x, {bool full = false}) => {
          for (final e in x.entries) if (full || !const {'bodyMd', 'sourceUrl', 'file', 'updatedAt'}.contains(e.key)) e.key: e.value,
          'bookmarked': _x.bookmarks.any((b) => b['targetId'] == x['id']),
        };
    if (p.length == 2) {
      final text = q['q']?.toLowerCase(), type = q['sourceType'];
      if (type != null && type != 'news' && type != 'editorial') return _invalid([('sourceType', 'Use news or editorial.')]);
      return _json(200, _page(_x.updates.where((x) => (type == null || x['sourceType'] == type) && (q['category'] == null || x['category'] == q['category']) && (text == null || '${x['title']} ${x['excerpt']}'.toLowerCase().contains(text))).toList(), u, out));
    }
    if (p[2] == 'home') return _json(200, {'items': [for (final x in _x.updates.take(3)) out(x)]});
    final x = _byId(_x.updates, p[2]);
    return x == null ? _notFound('Update not found.') : _json(200, out(x, full: true));
  }

  http.Response _courtRequestRoute(http.Request r, List<String> p, Uri u) {
    if (r.method == 'GET') return _json(200, _page(_x.courtRequests.reversed.toList(), u, (c) => c));
    final b = _body(r);
    final name = '${b['name'] ?? ''}'.trim(), state = '${b['state'] ?? ''}'.trim();
    final e = [if (name.length < 3) ('name', 'Enter the court\'s full name.'), if (state.isEmpty) ('state', 'Enter the state.')];
    if (e.isNotEmpty) return _invalid(e);
    if (_x.courtRequests.any((c) => c['status'] == 'pending' && '${c['name']}'.toLowerCase() == name.toLowerCase())) return _err(409, 'COURT_REQUEST_EXISTS', 'This court is already being added.');
    final c = {'id': _id('crq'), 'name': name, 'state': state, 'district': b['district'], 'city': b['city'], 'note': b['note'], 'status': 'pending', 'court': null, 'rejectReason': null, 'createdAt': _now()};
    _x.courtRequests.add(c);
    return _json(201, c);
  }
}
