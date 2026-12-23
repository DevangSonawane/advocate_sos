part of 'demo_backend.dart';

/// Demo state for Module 18 (proxy counsel, feed, follow and connect). Same
/// JSON shapes and error codes as the guide.
class _DemoM18 {
  final proxies = <Map<String, dynamic>>[];
  final posts = <Map<String, dynamic>>[];
  final comments = <Map<String, dynamic>>[];
  final likes = <String, Set<String>>{};
  final saved = <String>[];

  /// `follower>followed`.
  final follows = <String>{};
  final connections = <Map<String, dynamic>>[];
  String? accepted;

  /// `FEED_MODE`.
  bool on = true;
  bool locationNeeded = false;
}

final _n = _DemoM18();

extension DemoM18 on DemoBackend {
  /// `FEED_MODE`: off = every feed, follow and connection route is a 404.
  bool get feedOn => _n.on;
  set feedOn(bool v) => _n.on = v;

  /// No primary court and no chamber location.
  set proxyLocationNeeded(bool v) => _n.locationNeeded = v;

  static const _guidelines = '2026-12-01';

  void _seedM18() {
    final s = _n;
    for (final l in [s.proxies, s.posts, s.comments, s.saved, s.connections]) {
      l.clear();
    }
    s.likes.clear();
    s.follows.clear();
    s.accepted = null;
    s.on = true;
    s.locationNeeded = false;
    final a = [for (final x in _m.advocates) '${x['id']}'];
    String adv(int i) => a[i % a.length];

    // 11:00 IST in [days] days.
    String at(int days, [int hour = 11]) => DateTime.parse(DemoBackend._midnightIst(DemoBackend._rel(days))).add(Duration(hours: hour)).toIso8601String();
    void proxy(String id, String kind, String needed, {required String by, String? to, String status = 'open', required String matter, String? stage, String? type, int? fee, int? km, String court = DemoBackend.primaryCourtId, Map<String, dynamic> d = const {}}) => s.proxies.add({
          'id': id, 'status': status, 'kind': kind, 'neededAt': needed, 'courtId': court, 'distanceKm': km, 'stage': stage, 'caseType': type, 'matter': matter, 'feePaise': fee, 'by': by, 'to': to,
          'details': {'caseNo': null, 'caseTitle': null, 'courtroom': null, 'itemNo': null, 'instructions': null, 'hearingId': null, 'chatThreadId': null, ...d},
          'acceptedAt': to == null ? null : _in(const Duration(hours: -6)), 'createdAt': _in(const Duration(hours: -8)),
        });
    proxy('px-1', 'pass_over', at(1), by: adv(0), matter: 'Cheque bounce, listed for evidence', stage: 'Evidence', type: 'criminal', fee: 150000, km: 2, d: {'caseNo': 'SCC 1182/2025', 'caseTitle': 'Deshmukh v. Rane', 'courtroom': 'Hall 9', 'itemNo': 14, 'instructions': 'Ask for a pass-over until 12:30. Our senior is in the High Court.'});
    proxy('px-2', 'mention', at(2), by: adv(1), matter: 'Urgent mention for interim relief', type: 'civil', km: 4, court: 'ct-civil');
    proxy('px-3', 'appearance', at(5, 14), by: adv(2), matter: 'Maintenance matter, listed for arguments', stage: 'Arguments', type: 'family', fee: 250000, km: 3, court: 'ct-family');
    proxy('px-mine', 'appearance', at(3), by: 'me', matter: 'Bail application, listed for hearing', stage: 'Hearing', type: 'criminal', fee: 200000, d: {'caseNo': 'BA 2210/2026', 'caseTitle': 'State v. Pawar', 'courtroom': 'Hall 4', 'itemNo': 6, 'instructions': 'Seek a short date if the IO is absent.'});
    proxy('px-took', 'pass_over', at(4), by: adv(1), to: 'me', status: 'accepted', matter: 'Partition suit, listed for issues', stage: 'Framing of issues', type: 'civil', d: {'caseNo': 'RCS 418/2024', 'caseTitle': 'Kale v. Kale', 'courtroom': 'Hall 2', 'itemNo': 21, 'chatThreadId': 'th-dir'});
    proxy('px-done', 'mention', at(-1), by: 'me', to: adv(0), status: 'accepted', matter: 'Consumer complaint, mentioning only', type: 'consumer', court: 'ct-dcdrc', d: {'chatThreadId': 'th-dir'});

    void post(String id, String by, int hoursAgo, String? body, List<String> tags, {List<String> likes = const [], bool review = false}) {
      s.posts.add({'id': id, 'by': by, 'body': body, 'tags': tags, 'media': <String>[], 'underReview': review, 'createdAt': _in(Duration(hours: -hoursAgo))});
      s.likes[id] = {...likes};
    }

    post('post-1', adv(0), 2, 'The Pune District Court registry now accepts corrected vakalatnamas at counter 3 until 1 pm. No need to join the main queue again.', ['Pune', 'DistrictCourt'], likes: [adv(1), adv(2), 'me']);
    post('post-2', adv(1), 6, 'Sharing a short note on default bail: the right accrues the moment the statutory period ends without a charge-sheet, and an oral application can be enough.\n\nHappy to discuss in the comments.', ['Bail', 'CriminalLaw'], likes: [adv(0)]);
    post('post-3', 'me', 20, 'Anyone else seeing longer dates in the family court this month?', ['FamilyCourt', 'Pune'], likes: [adv(0), adv(2)]);
    post('post-4', adv(2), 30, 'Our bar library has the new criminal law commentaries. Open to all members till 7 pm.', ['Library'], likes: const []);
    post('post-5', 'me', 48, 'Looking for views on e-filing timings before vacation.', ['eFiling'], review: true);
    void comment(String id, String post, String by, int minAgo, String body) => s.comments.add({'id': id, 'post': post, 'by': by, 'body': body, 'createdAt': _in(Duration(minutes: -minAgo))});
    comment('cm-1', 'post-1', adv(2), 90, 'Very useful, thank you.');
    comment('cm-2', 'post-1', 'me', 60, 'Does this apply to fresh filings too?');
    comment('cm-3', 'post-3', adv(0), 600, 'Yes, next dates are running into March.');

    s.saved.add('post-2');
    s.follows.addAll(['me>${adv(0)}', '${adv(0)}>me', '${adv(2)}>me']);
    s.connections.addAll([
      {'id': 'cx-1', 'from': adv(0), 'to': 'me', 'status': 'accepted', 'createdAt': _in(const Duration(days: -30))},
      {'id': 'cx-2', 'from': adv(1), 'to': 'me', 'status': 'pending', 'createdAt': _in(const Duration(hours: -3))},
    ]);
  }

  int get _connectionCount => _n.connections.where((c) => c['status'] == 'accepted').length;

  bool _blockedUser(String id) => _m.blocks.any((b) => b['userId'] == id);

  Map<String, dynamic> _person(String id) {
    final a = id == 'me' ? _advCard('me') : _byId(_m.advocates, id);
    final years = a?['yearsAtBar'];
    return {'id': id, 'name': a?['name'] ?? 'Advocate', 'photoUrl': null, 'verified': true, 'enrolmentYear': years is int ? DateTime.now().year - years : null, 'primaryCourt': a?['primaryCourt']};
  }

  http.Response? _m18Route(http.Request r, List<String> p, Uri u) {
    switch (p[1]) {
      case 'proxy-requests':
        return _client ? _forbid() : _proxyRoute(r, p, u);
      case 'feed' || 'posts' || 'comments' || 'connections':
        break;
      case 'users' when p.length == 4 && const {'posts', 'follow', 'followers', 'following'}.contains(p[3]):
        break;
      case 'me' when p.length == 3 && p[2] == 'saved-posts':
        break;
      default:
        return null;
    }
    if (_client) return _forbid();
    if (!_n.on) return _notFound();
    return switch (p[1]) { 'feed' => _feedRoute(p, u), 'posts' => _postsRoute(r, p, u), 'comments' => _commentsRoute(r, p), 'connections' => _connectionsRoute(r, p, u), 'me' => _json(200, _page([for (final id in _n.saved.reversed) ?_visiblePost(id)], u, _postOut)), _ => _usersRoute(r, p, u) };
  }

  // ───────────── Proxy counsel (18a) ─────────────

  Map<String, dynamic> _proxyOut(Map<String, dynamic> x) {
    final role = x['by'] == 'me' ? 'requester' : (x['to'] == 'me' ? 'responder' : 'viewer');
    Map<String, dynamic>? who(Object? id) => id == null ? null : (_person('$id')..remove('verified'));
    return {
      for (final k in ['id', 'status', 'kind', 'neededAt', 'distanceKm', 'stage', 'caseType', 'matter', 'feePaise', 'acceptedAt', 'createdAt']) k: x[k],
      'court': _courtOut(_court('${x['courtId']}')!), 'requester': who(x['by']), 'responder': role == 'viewer' ? null : who(x['to']), 'myRole': role,
      'details': role == 'viewer' ? null : {...(x['details'] as Map).cast<String, dynamic>(), if (role != 'requester') 'hearingId': null},
    };
  }

  http.Response? _proxyTime(Object? iso) {
    final t = DateTime.tryParse('$iso');
    if (t == null) return _invalid([('neededAt', 'Pick a date and time.')]);
    final d = t.difference(DateTime.now());
    return d < const Duration(minutes: 30) || d > const Duration(days: 60) ? _err(422, 'NEEDED_AT_OUT_OF_RANGE', 'Choose a time between 30 minutes and 60 days from now.') : null;
  }

  http.Response _proxyRoute(http.Request r, List<String> p, Uri u) {
    final all = _n.proxies;
    final post = r.method == 'POST';
    if (p.length == 2 && r.method == 'GET') {
      final q = u.queryParameters;
      if (q['scope'] == 'mine') {
        final l = [
          for (final x in all.reversed)
            if ((q['role'] != 'accepted' && x['by'] == 'me') || (q['role'] != 'requested' && x['to'] == 'me'))
              if (q['status'] == null || x['status'] == q['status']) x
        ];
        return _json(200, {..._page(l, u, _proxyOut), 'locationNeeded': false});
      }
      final l = [for (final x in all) if (!_n.locationNeeded && x['status'] == 'open' && x['by'] != 'me' && !_blockedUser('${x['by']}')) x]..sort((a, b) => '${a['neededAt']}'.compareTo('${b['neededAt']}'));
      return _json(200, {..._page(l, u, _proxyOut), 'locationNeeded': _n.locationNeeded});
    }
    if (p.length == 2 && post) {
      final b = _body(r);
      if (!const {'pass_over', 'appearance', 'mention'}.contains(b['kind'])) return _invalid([('kind', 'Choose one.')]);
      if ('${b['matter'] ?? ''}'.trim().isEmpty) return _invalid([('matter', 'Required.')]);
      if (all.where((x) => x['by'] == 'me' && (x['status'] == 'open' || x['status'] == 'accepted')).length >= 10) return _err(422, 'TOO_MANY_PROXY_REQUESTS', 'You can have 10 running requests at a time.');
      final h = b['hearingId'] == null ? null : _hearings.where((x) => x['id'] == b['hearingId']).firstOrNull;
      if (b['hearingId'] != null && h == null) return _notFound('Hearing not found.');
      final c = h == null ? null : _case('${h['caseId']}');
      final courtId = b['courtId'] ?? c?['courtId'];
      if (courtId == null) return h == null ? _invalid([('courtId', 'Choose the court.')]) : _err(422, 'CASE_HAS_NO_COURT', 'This case has no court. Choose one.');
      final at = b['neededAt'] ?? (h == null ? null : DateTime.parse(DemoBackend._midnightIst('${h['date']}')).add(const Duration(hours: 11)).toIso8601String());
      if (_proxyTime(at) case final http.Response bad) return bad;
      final shared = b['shareCaseDetails'] == false ? null : c;
      final x = <String, dynamic>{
        'id': _id('px'), 'status': 'open', 'kind': b['kind'], 'neededAt': at, 'courtId': courtId, 'distanceKm': null, 'stage': b['stage'] ?? c?['stage'], 'caseType': b['caseType'] ?? c?['type'], 'matter': '${b['matter']}'.trim(), 'feePaise': b['feePaise'], 'by': 'me', 'to': null,
        'details': {'caseNo': shared?['caseNo'], 'caseTitle': shared?['title'], 'courtroom': b['courtroom'] ?? h?['courtroom'], 'itemNo': b['itemNo'] ?? h?['itemNo'], 'instructions': b['instructions'], 'hearingId': h?['id'], 'chatThreadId': null},
        'acceptedAt': null, 'createdAt': _now(),
      };
      all.add(x);
      return _json(201, _proxyOut(x));
    }
    final x = p.length > 2 ? _byId(all, p[2]) : null;
    final mine = x?['by'] == 'me', took = x?['to'] == 'me';
    if (x == null || (!mine && !took && (x['status'] != 'open' || _blockedUser('${x['by']}')))) return _notFound('Request not found.');
    if (p.length == 3 && r.method == 'GET') return _json(200, _proxyOut(x));
    http.Response state(String m) => _err(409, 'PROXY_STATE', m);
    final d = (x['details'] as Map).cast<String, dynamic>();
    final until = DateTime.parse('${x['neededAt']}').difference(DateTime.now());
    if (p.length == 3 && r.method == 'PATCH') {
      if (!mine) return _forbid();
      if (x['status'] != 'open') return _err(409, 'PROXY_NOT_OPEN', 'This request isn\'t open any more.');
      final b = _body(r);
      if (b.isEmpty) return _invalid([('', 'Send at least one field.')]);
      if (b.containsKey('neededAt')) {
        if (_proxyTime(b['neededAt']) case final http.Response bad) return bad;
      }
      for (final e in b.entries) {
        if (const {'courtroom', 'itemNo', 'instructions'}.contains(e.key)) {
          d[e.key] = e.value;
        } else if (const {'neededAt', 'matter', 'stage', 'feePaise'}.contains(e.key)) {
          x[e.key] = e.value;
        } else {
          return _invalid([(e.key, 'This can\'t be changed.')]);
        }
      }
      x['details'] = d;
      return _json(200, _proxyOut(x));
    }
    if (!post || p.length != 4) return _notFound();
    void free() {
      _events.removeWhere((e) => e['id'] == 'ev-${x['id']}');
      x.addAll({'status': 'open', 'to': null, 'acceptedAt': null});
      d['chatThreadId'] = null;
      x['details'] = d;
    }

    switch (p[3]) {
      case 'accept':
        if (mine) return _err(422, 'CANNOT_ACCEPT_OWN', 'You can\'t accept your own request.');
        if (x['status'] != 'open' || until.isNegative) return _err(409, 'PROXY_NOT_OPEN', 'This request isn\'t open any more.');
        x.addAll({'status': 'accepted', 'to': 'me', 'acceptedAt': _now()});
        d['chatThreadId'] = _openThread(_byId(_m.advocates, '${x['by']}')!)['id'];
        x['details'] = d;
        _events.add({
          'id': 'ev-${x['id']}', 'kind': 'appointment', 'title': 'Proxy: ${x['matter']}', 'startsAt': x['neededAt'], 'durationMin': 30, 'place': _court('${x['courtId']}')!['name'], 'note': d['instructions'],
          'caseId': null, 'remindBeforeMin': [60], 'limitationCalcId': null, 'createdAt': _now(), 'updatedAt': _now(),
        });
      case 'release':
        if (!mine) return _forbid();
        if (x['status'] != 'accepted' || until.isNegative) return state('Nobody has accepted this request.');
        free();
      case 'withdraw':
        if (!took) return _forbid();
        if (x['status'] != 'accepted') return state('This request has changed.');
        if (until < const Duration(hours: 2)) return _err(409, 'TOO_LATE_TO_WITHDRAW', 'You can withdraw until 2 hours before.');
        free();
        return _json(200, _proxyOut(x));
      case 'cancel':
        if (!mine) return _forbid();
        if (!const {'open', 'accepted'}.contains(x['status']) || until.isNegative) return state('This request can\'t be cancelled now.');
        _events.removeWhere((e) => e['id'] == 'ev-${x['id']}');
        x['status'] = 'cancelled';
      case 'complete' || 'no-show':
        if (!mine) return _forbid();
        if (x['status'] != 'accepted' || !until.isNegative) return state('You can do this after the time has passed.');
        if (p[3] == 'no-show' && until < const Duration(hours: -48)) return state('This can be marked within 48 hours.');
        x['status'] = p[3] == 'complete' ? 'completed' : 'no_show';
      case 'report':
        if (mine) return _err(422, 'CANNOT_REPORT_OWN', 'You can\'t report your own request.');
        if (!const {'spam', 'fake', 'solicitation', 'abuse', 'other'}.contains(_body(r)['reason'])) return _invalid([('reason', 'Choose one.')]);
        return _json(201, {'ok': true});
      default:
        return _notFound();
    }
    return _json(200, _proxyOut(x));
  }

  // ───────────── Feed (18b) ─────────────

  Map<String, dynamic>? _visiblePost(String id) {
    final x = _byId(_n.posts, id);
    return x == null || (x['underReview'] == true && x['by'] != 'me') || _blockedUser('${x['by']}') ? null : x;
  }

  Map<String, dynamic> _postOut(Map<String, dynamic> x) {
    final id = '${x['id']}';
    return {
      'id': id, 'author': _person('${x['by']}'), 'body': x['body'], 'tags': x['tags'],
      'media': [for (final f in x['media'] as List) {'fileId': f, 'url': 'https://demo.advo360/v1/files/$f/content', 'expiresAt': _in(const Duration(minutes: 5)), 'mime': 'image/jpeg'}],
      'video': _videoOut(x),
      'likeCount': _n.likes[id]!.length, 'commentCount': _n.comments.where((c) => c['post'] == id && !_blockedUser('${c['by']}')).length, 'likedByMe': _n.likes[id]!.contains('me'), 'savedByMe': _n.saved.contains(id),
      'mine': x['by'] == 'me', 'underReview': x['underReview'] == true, 'createdAt': x['createdAt'],
    };
  }

  Map<String, dynamic>? _videoOut(Map<String, dynamic> x) {
    if (x['video'] == null) return null;
    Map<String, dynamic> file(Object? id, String mime) => {'fileId': id, 'url': 'https://demo.advo360/v1/files/$id/content?token=demo', 'expiresAt': _in(const Duration(minutes: 15)), 'mime': mime};
    return {...file(x['video'], 'video/mp4'), 'durationSec': _files[x['video']]?['durationSec'], 'thumbnail': file(x['thumb'], 'image/jpeg')};
  }

  Map<String, dynamic> _commentOut(Map<String, dynamic> c) =>
      {'id': c['id'], 'author': _person('${c['by']}'), 'body': c['body'], 'mine': c['by'] == 'me', 'canDelete': c['by'] == 'me' || _byId(_n.posts, '${c['post']}')?['by'] == 'me', 'underReview': false, 'createdAt': c['createdAt']};

  List<Map<String, dynamic>> _visiblePosts() => [for (final x in _n.posts) ?_visiblePost('${x['id']}')]..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));

  /// The server's checks on posts and comments, or null when fine.
  http.Response? _refuse(String text) {
    if (RegExp(r'\d{4}\s?\d{4}\s?\d{4}|\b[A-Z]{5}\d{4}[A-Z]\b').hasMatch(text)) return _err(422, 'ID_NUMBERS_NOT_ALLOWED', 'Remove Aadhaar, PAN or other ID numbers.');
    if (RegExp(r'[\w.]+@[\w.]+\.\w+|(\+91[\s-]?)?\b[6-9]\d{9}\b').hasMatch(text)) return _err(422, 'CONTACT_DETAILS_NOT_ALLOWED', 'Remove phone numbers and email addresses.');
    if (RegExp(r'(₹|\bRs\.?)\s?\d|\bfees?\s+(only|just|from)\b', caseSensitive: false).hasMatch(text)) return _err(422, 'FEES_NOT_ALLOWED_IN_POSTS', 'Fees can\'t be advertised in posts.');
    return null;
  }

  http.Response _feedRoute(List<String> p, Uri u) {
    if (p.length == 3 && p[2] == 'guidelines') return _json(200, {'version': _guidelines, 'text': 'Guidelines coming soon', 'acceptedVersion': _n.accepted});
    final q = u.queryParameters;
    final tag = q['tag']?.replaceFirst('#', '').toLowerCase();
    bool show(Map<String, dynamic> x) => switch (q['tab'] ?? 'for_you') {
          'following' => _n.follows.contains('me>${x['by']}'),
          'district_court' => (_person('${x['by']}')['primaryCourt'] as Map?)?['id'] == DemoBackend.primaryCourtId,
          _ => true,
        };
    return _json(200, _page([for (final x in _visiblePosts()) if (show(x) && (tag == null || (x['tags'] as List).any((t) => '$t'.toLowerCase() == tag))) x], u, _postOut));
  }

  http.Response _postsRoute(http.Request r, List<String> p, Uri u) {
    if (p.length == 2 && r.method == 'POST') {
      final b = _body(r);
      final text = '${b['body'] ?? ''}'.trim();
      final media = [for (final f in (b['mediaFileIds'] as List? ?? const [])) '$f'];
      final tags = [for (final t in (b['tags'] as List? ?? const [])) '$t'.replaceFirst('#', '')];
      final video = b['videoFileId'], thumb = b['thumbnailFileId'];
      if (video != null) {
        if (_videoLimit() case final http.Response full) return full;
        if (b.containsKey('isVideo')) return _invalid([('isVideo', 'Not used with videoFileId.')]);
        if (media.isNotEmpty) return _invalid([('mediaFileIds', 'A post has photos or a video, not both.')]);
        if (_files[video]?['purpose'] != 'feed_video' || _n.posts.any((x) => x['video'] == video)) return _invalid([('videoFileId', 'Upload the video again.')]);
        if (_files[thumb]?['purpose'] != 'feed_video_thumb') return _invalid([('thumbnailFileId', 'A video needs a cover.')]);
      } else if (thumb != null) {
        return _invalid([('videoFileId', 'A cover needs a video.')]);
      }
      if (text.isEmpty && media.isEmpty && video == null) return _invalid([('body', 'Write something or add a photo.')]);
      if (text.length > 3000) return _invalid([('body', 'At most 3,000 characters.')]);
      if (media.length > 4) return _invalid([('mediaFileIds', 'At most 4 photos.')]);
      if (tags.length > 10) return _invalid([('tags', 'At most 10 tags.')]);
      if (media.any((f) => _files[f]?['purpose'] != 'post_media')) return _err(422, 'REFERENCE_NOT_FOUND', 'A photo is missing. Add it again.');
      if (_n.accepted != _guidelines && b['guidelinesAccepted'] != true) return _err(422, 'GUIDELINES_NOT_ACCEPTED', 'Accept the community guidelines first.');
      if (_refuse('$text ${tags.join(' ')}') case final http.Response bad) return bad;
      _n.accepted = _guidelines;
      final x = {'id': _id('post'), 'by': 'me', 'body': text.isEmpty ? null : text, 'tags': tags, 'media': media, 'video': video, 'thumb': thumb, 'underReview': false, 'createdAt': _now()};
      _n.posts.add(x);
      if (video != null) _p.videosUsed++;
      _n.likes['${x['id']}'] = {};
      return _json(201, _postOut(x));
    }
    final x = p.length > 2 ? _visiblePost(p[2]) : null;
    if (x == null) return _notFound('Post not found.');
    final id = p[2];
    final on = r.method == 'POST';
    if (p.length == 3) {
      if (r.method == 'GET') return _json(200, _postOut(x));
      if (r.method != 'DELETE') return _notFound();
      if (x['by'] != 'me') return _forbid();
      _n.posts.remove(x);
      _n.saved.remove(id);
      _n.comments.removeWhere((c) => c['post'] == id);
      return _json(204, null);
    }
    switch (p[3]) {
      case 'like':
        if (x['underReview'] == true) return _notFound('Post not found.');
        on ? _n.likes[id]!.add('me') : _n.likes[id]!.remove('me');
        return _json(204, null);
      case 'save':
        _n.saved.remove(id);
        if (on) _n.saved.add(id);
        return _json(204, null);
      case 'likes':
        return _json(200, _page([for (final l in _n.likes[id]!) if (!_blockedUser(l)) _person(l)], u, (x) => x));
      case 'comments' when on:
        final text = '${_body(r)['body'] ?? ''}'.trim();
        if (text.isEmpty || text.length > 1000) return _invalid([('body', 'Write 1 to 1,000 characters.')]);
        if (_refuse(text) case final http.Response bad) return bad;
        final c = {'id': _id('cm'), 'post': id, 'by': 'me', 'body': text, 'createdAt': _now()};
        _n.comments.add(c);
        return _json(201, _commentOut(c));
      case 'comments':
        return _json(200, _page([for (final c in _n.comments) if (c['post'] == id && !_blockedUser('${c['by']}')) c]..sort((a, b) => '${a['createdAt']}'.compareTo('${b['createdAt']}')), u, _commentOut));
      case 'report':
        return _report(r, x['by'] == 'me');
    }
    return _notFound();
  }

  http.Response _report(http.Request r, bool own) {
    if (own) return _err(422, 'CANNOT_REPORT_OWN', 'You can\'t report your own content.');
    if (!const {'spam', 'abuse', 'harassment', 'misinformation', 'solicitation', 'other'}.contains(_body(r)['reason'])) return _invalid([('reason', 'Choose one.')]);
    return _json(201, {'ok': true});
  }

  http.Response _commentsRoute(http.Request r, List<String> p) {
    final c = p.length > 2 ? _byId(_n.comments, p[2]) : null;
    if (c == null) return _notFound('Comment not found.');
    if (p.length == 4 && p[3] == 'report') return _report(r, c['by'] == 'me');
    if (p.length != 3 || r.method != 'DELETE') return _notFound();
    if (_commentOut(c)['canDelete'] != true) return _forbid();
    _n.comments.remove(c);
    return _json(204, null);
  }

  // ───────────── Follow and connect (18c) ─────────────

  http.Response _usersRoute(http.Request r, List<String> p, Uri u) {
    final id = p[2];
    if (id != 'me' && (_byId(_m.advocates, id) == null || _blockedUser(id))) return _notFound('This profile is not available.');
    List<Map<String, dynamic>> people(Iterable<String> ids) => [for (final x in ids) if (!_blockedUser(x)) _person(x)];
    switch (p[3]) {
      case 'posts':
        return _json(200, _page([for (final x in _visiblePosts()) if (x['by'] == id) x], u, _postOut));
      case 'followers':
        return _json(200, _page(people([for (final f in _n.follows) if (f.endsWith('>$id')) f.split('>').first]), u, (x) => x));
      case 'following':
        return _json(200, _page(people([for (final f in _n.follows) if (f.startsWith('$id>')) f.split('>').last]), u, (x) => x));
    }
    if (id == 'me') return _err(422, 'CANNOT_FOLLOW_SELF', 'You can\'t follow yourself.');
    r.method == 'POST' ? _n.follows.add('me>$id') : _n.follows.remove('me>$id');
    return _json(204, null);
  }

  Map<String, dynamic> _connectionOut(Map<String, dynamic> c) {
    final incoming = c['to'] == 'me';
    return {'id': c['id'], 'status': c['status'], 'direction': incoming ? 'incoming' : 'outgoing', 'person': _person('${c[incoming ? 'from' : 'to']}'), 'createdAt': c['createdAt']};
  }

  http.Response _connectionsRoute(http.Request r, List<String> p, Uri u) {
    final all = _n.connections;
    if (p.length == 2 && r.method == 'GET') {
      final st = u.queryParameters['status'] ?? 'accepted';
      return _json(200, _page([
        for (final c in all.reversed)
          if (!_blockedUser('${c['from']}') && !_blockedUser('${c['to']}'))
            if (switch (st) { 'incoming' => c['status'] == 'pending' && c['to'] == 'me', 'outgoing' => c['status'] == 'pending' && c['from'] == 'me', _ => c['status'] == 'accepted' }) c
      ], u, _connectionOut));
    }
    if (p.length == 2) {
      final to = '${_body(r)['userId']}';
      if (to == 'me') return _err(422, 'CANNOT_CONNECT_SELF', 'You can\'t connect with yourself.');
      if (_byId(_m.advocates, to) == null || _blockedUser(to)) return _notFound('This profile is not available.');
      final have = all.where((c) => c['from'] == to || c['to'] == to).firstOrNull;
      if (have?['status'] == 'accepted') return _err(409, 'ALREADY_CONNECTED', 'You\'re already connected.');
      if (have != null) return _err(409, 'REQUEST_PENDING', 'A request is already pending.', details: {'connectionId': have['id'], 'direction': have['to'] == 'me' ? 'incoming' : 'outgoing'});
      final c = {'id': _id('cx'), 'from': 'me', 'to': to, 'status': 'pending', 'createdAt': _now()};
      all.add(c);
      return _json(201, _connectionOut(c));
    }
    if (p[2] == 'suggestions') {
      final known = {for (final c in all) ...['${c['from']}', '${c['to']}']};
      return _json(200, {'items': [for (final (i, a) in _m.advocates.indexed) if (!known.contains(a['id']) && !_blockedUser('${a['id']}')) {..._person('${a['id']}'), 'mutualConnections': i % 3}].take(20).toList()});
    }
    final c = _byId(all, p[2]);
    if (c == null) return _notFound('Request not found.');
    if (p.length == 3 && r.method == 'DELETE') {
      all.remove(c);
      return _json(204, null);
    }
    if (p.length != 4 || c['to'] != 'me' || c['status'] != 'pending') return _notFound('Request not found.');
    if (p[3] == 'accept') {
      c['status'] = 'accepted';
      _n.follows.addAll(['me>${c['from']}', '${c['from']}>me']);
      return _json(200, _connectionOut(c));
    }
    if (p[3] != 'decline') return _notFound();
    all.remove(c);
    return _json(204, null);
  }
}
