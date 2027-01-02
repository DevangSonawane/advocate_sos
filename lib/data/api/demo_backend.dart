import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../state/session.dart';
import '../mock.dart';
import '../models.dart' as m;
import 'api_client.dart';
import 'auth_service.dart';
import 'demo_pdf.dart';
import 'file_service.dart' show uploadRules;
import 'court_service.dart' show courtKinds, courtLiveTypes;
import 'token_store.dart';

part 'demo_m11_m14.dart';
part 'demo_m15_m20.dart';
part 'demo_m17.dart';
part 'demo_m18.dart';
part 'demo_m22.dart';

/// The client every Module 5–8 service uses: the real API when someone is
/// signed in, otherwise the in-memory [DemoBackend] (the signed-out demo
/// build and screenshot tests), so screens have a single code path.
ApiClient activeApi() => Session.instance.user == null ? DemoBackend.instance.api : AuthService.instance.api;

/// A small stand-in for the API's Module 5–8 routes, with the same JSON
/// shapes, status codes and error codes as the guide. Sample data only.
class DemoBackend {
  DemoBackend._() {
    reset();
  }
  static final instance = DemoBackend._();

  late final ApiClient api = ApiClient(
    tokens: TokenStore()
      ..accessToken = 'demo'
      ..accessExpiresAt = DateTime(2100),
    baseUrl: 'https://demo.advo360',
    client: MockClient(_handle),
  );

  /// Requests seen, as `METHOD /path?query` (tests check paging and ranges).
  final log = <String>[];

  final _notifs = <Map<String, dynamic>>[];
  final _prefPush = <String, bool>{};
  bool _showDetails = false;
  final _courts = <Map<String, dynamic>>[];
  final _holidays = <Map<String, dynamic>>[];
  final _cases = <Map<String, dynamic>>[];
  final _hearings = <Map<String, dynamic>>[];
  final _notes = <Map<String, dynamic>>[];
  final _fees = <Map<String, dynamic>>[];
  final _docs = <Map<String, dynamic>>[];
  final _files = <String, Map<String, dynamic>>{};

  /// The server's disk is low: new videos answer 503.
  bool videoUploadsPaused = false;
  final _events = <Map<String, dynamic>>[];
  final _calcs = <Map<String, dynamic>>[];
  final _rules = <Map<String, dynamic>>[];
  final _idem = <String, (String, http.Response)>{};
  var _seq = 0;
  static const quota = 5368709120;
  static const primaryCourtId = 'ct-pune';

  String _id(String p) => '$p-${(++_seq).toRadixString(16).padLeft(4, '0')}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  // ───────────────────────── dates (IST) ─────────────────────────

  static DateTime _istNow() => DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  static DateTime _today() {
    final n = _istNow();
    return DateTime.utc(n.year, n.month, n.day);
  }

  static DateTime _d(String ymd) => DateTime.utc(int.parse(ymd.substring(0, 4)), int.parse(ymd.substring(5, 7)), int.parse(ymd.substring(8, 10)));
  static String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String _rel(int days) => _ymd(_today().add(Duration(days: days)));

  /// Midnight IST of [ymd], as UTC.
  static String _midnightIst(String ymd) => _d(ymd).subtract(const Duration(hours: 5, minutes: 30)).toIso8601String();

  /// IST day of a UTC instant.
  static String _istDay(String iso) => _ymd(DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30)));

  static final _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String _pretty(String ymd) {
    final d = _d(ymd);
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  // ───────────────────────── seed ─────────────────────────

  /// Back to the sample data (tests call this between cases).
  void reset() {
    for (final l in [_courts, _holidays, _cases, _hearings, _notes, _fees, _docs, _events, _calcs, _rules]) {
      l.clear();
    }
    _files.clear();
    videoUploadsPaused = false;
    _idem.clear();
    log.clear();
    _seq = 0;
    _seedNotifications();

    Map<String, dynamic> court(String id, String name, String kind, String? district, String state, String? city, {String? hc, Map<String, String?> links = const {}, Map<String, List<(String, String)>> live = const {}}) => {
          'id': id,
          'name': name,
          'kind': kind,
          'district': district,
          'state': state,
          'city': city,
          'highCourtId': hc,
          'links': links,
          'live': {
            for (final t in courtLiveTypes.keys)
              t: [
                for (final (title, url) in live[t] ?? const <(String, String)>[])
                  {
                    'title': title, 'url': url, 'type': t, 'platform': url.contains('youtube.com') ? 'youtube' : 'website',
                    'note': t == 'vc_link'
                        ? 'Joining a hearing by video needs the court\'s permission (follow the court\'s VC rules).'
                        : (url.contains('youtube.com') ? null : 'Opens the court\'s own page. Some courts ask for your mobile number (OTP) there: that is the court\'s login, not Advo360\'s.'),
                  },
              ],
          },
        };
    _courts.addAll([
      court('ct-sci', 'Supreme Court of India', 'supreme_court', 'New Delhi', 'Delhi', 'New Delhi', links: {'website': 'https://www.sci.gov.in/'}, live: {'live_stream': [('Supreme Court webcast (NIC)', 'https://webcast.gov.in/scindia')]}),
      court('ct-bhc', 'Bombay High Court', 'high_court', 'Mumbai City', 'Maharashtra', 'Mumbai', links: {'website': 'https://bombayhighcourt.gov.in/bhc/'}, live: {'live_stream': [('Live Streaming', 'https://hcbombay.vconsol.com/live-courts/')]}),
      court('ct-dhc', 'High Court of Delhi', 'high_court', 'New Delhi', 'Delhi', 'New Delhi', links: {'website': 'https://delhihighcourt.nic.in/'}, live: {
        'live_stream': [('Delhi High Court on YouTube', 'https://www.youtube.com/@delhihighcourt-official4624')],
        'vc_link': [('VC links (in the daily cause list)', 'https://delhihighcourt.nic.in/')],
        'display_board': [('Physical display board', 'https://delhihighcourt.nic.in/app/physical-display-board')],
      }),
      court(primaryCourtId, 'District and Sessions Court, Pune', 'district_court', 'Pune', 'Maharashtra', 'Pune', hc: 'ct-bhc', links: {'website': 'https://pune.dcourts.gov.in/', 'ecourts': 'https://pune.dcourts.gov.in/'}, live: {'display_board': [('Court display board', 'https://pune.dcourts.gov.in/')]}),
      court('ct-civil', 'Civil Judge Senior Division, Pune', 'district_court', 'Pune', 'Maharashtra', 'Pune', hc: 'ct-bhc'),
      court('ct-jmfc', 'JMFC Court, Pune', 'magistrate_court', 'Pune', 'Maharashtra', 'Pune', hc: 'ct-bhc'),
      court('ct-family', 'Family Court, Pune', 'family_court', 'Pune', 'Maharashtra', 'Pune', hc: 'ct-bhc'),
      court('ct-dcdrc', 'District Consumer Commission, Pune', 'consumer_commission', 'Pune', 'Maharashtra', 'Pune'),
      court('ct-goa', 'District and Sessions Court, North Goa', 'district_court', 'North Goa', 'Goa', 'Panaji', hc: 'ct-bhc'),
    ]);
    _courts.sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));

    final y = _today().year;
    Map<String, dynamic> hol(String date, String name, {String? end, String kind = 'holiday', String scope = 'national', String? state, String? courtId, bool? filingOpen}) =>
        {'id': _id('hol'), 'date': date, 'endDate': end, 'name': name, 'kind': kind, 'scope': scope, 'state': state, 'courtId': courtId, 'appliesTo': 'all', 'filingOpen': filingOpen, 'sourceUrl': null};
    for (final yr in [y, y + 1]) {
      _holidays.addAll([
        hol('$yr-01-26', 'Republic Day'),
        hol('$yr-02-19', 'Chhatrapati Shivaji Maharaj Jayanti', scope: 'state', state: 'Maharashtra'),
        hol('$yr-05-01', 'Maharashtra Day', scope: 'state', state: 'Maharashtra'),
        hol('$yr-08-15', 'Independence Day'),
        hol('$yr-10-02', 'Gandhi Jayanti'),
        hol('$yr-12-25', 'Christmas'),
        hol('$yr-05-10', 'Summer vacation', end: '$yr-06-06', kind: 'vacation', scope: 'court', courtId: 'ct-bhc'),
      ]);
    }

    // Cases from the prototype's sample matters.
    const courtFor = {'c1': primaryCourtId, 'c2': 'ct-civil', 'c3': 'ct-jmfc', 'c4': 'ct-dcdrc', 'c5': 'ct-family'};
    for (final c in Mock.cases) {
      final created = DateTime.now().toUtc().subtract(Duration(days: Mock.today.difference(DateUtilsLite.dateOnly(c.filed)).inDays)).toIso8601String();
      _cases.add({
        'id': c.id,
        'title': c.title,
        'caseNo': c.caseNo,
        'cnr': c.cnr,
        'courtId': courtFor[c.id],
        'courtroom': c.courtroom,
        'judge': c.judge,
        'type': c.type.name,
        'act': c.act.isEmpty ? null : c.act,
        'stage': c.stage,
        'opponent': c.opponent,
        'filedOn': _ymdLocal(c.filed),
        'disposed': c.disposed,
        'sharedWithClient': c.sharedWithClient,
        'feesSharedWithClient': false,
        'client': {'name': c.client, 'phone': null, 'linked': false, 'invitedAt': null},
        'createdAt': created,
        'updatedAt': created,
        'deletedAt': null,
      });
      for (final h in c.hearings) {
        _hearings.add({
          'id': _id('hr'),
          'caseId': c.id,
          'date': _ymdLocal(h.date),
          'purpose': h.purpose,
          'courtroom': h.courtroom,
          'itemNo': h.outcome == null ? 18 : null,
          'outcome': h.outcome,
          'createdAt': created,
          'updatedAt': created,
        });
      }
      for (final n in c.notes) {
        _notes.add({'id': _id('nt'), 'caseId': c.id, 'body': n.text, 'internal': n.internal, 'author': {'id': 'me', 'fullName': 'Meera Kulkarni'}, 'createdAt': _localIso(n.date), 'updatedAt': _localIso(n.date)});
      }
      for (final f in c.fees) {
        _fees.add({'id': _id('fee'), 'caseId': c.id, 'date': _ymdLocal(f.date), 'label': f.label, 'amountPaise': f.amount * 100, 'received': f.received, 'createdAt': _localIso(f.date), 'updatedAt': _localIso(f.date)});
      }
      for (final d in c.docs) {
        _addDemoDoc(c.id, d);
      }
    }
    // An overdue hearing, so "Record outcome" shows in the demo.
    _hearings.add({'id': _id('hr'), 'caseId': 'c4', 'date': _rel(-3), 'purpose': 'Evidence affidavit', 'courtroom': 'Bench II', 'itemNo': 7, 'outcome': null, 'createdAt': _now(), 'updatedAt': _now()});

    for (final e in Mock.events.where((e) => e.kind == m.EventKind.appointment || e.kind == m.EventKind.reminder)) {
      final appt = e.kind == m.EventKind.appointment;
      _events.add({
        'id': _id('ev'),
        'kind': appt ? 'appointment' : 'reminder',
        'title': e.title,
        'startsAt': _localIso(e.start),
        'durationMin': appt ? e.duration.inMinutes : null,
        'place': e.place,
        'note': e.note,
        'caseId': e.caseId,
        'remindBeforeMin': appt ? [60] : [0],
        'limitationCalcId': null,
        'createdAt': _now(),
        'updatedAt': _now(),
      });
    }
    _seedM11();
    _seedM15();
    _seedM17();
    _seedM18();
    _seedM22();
  }

  /// The prototype's dates are phone-local wall clock: read them as IST.
  static String _ymdLocal(DateTime d) => _ymd(DateTime.utc(d.year, d.month, d.day));
  static String _localIso(DateTime d) => DateTime.utc(d.year, d.month, d.day, d.hour, d.minute).subtract(const Duration(hours: 5, minutes: 30)).toIso8601String();

  void _addDemoDoc(String caseId, m.CaseDoc d) {
    final fileId = _id('file');
    final size = _parseSize(d.size);
    final mime = switch (d.kind) { 'img' => 'image/jpeg', 'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', _ => 'application/pdf' };
    _files[fileId] = {'id': fileId, 'purpose': 'document', 'mime': mime, 'sizeBytes': size, 'uploadStatus': 'uploaded'};
    _docs.add({
      'id': _id('doc'),
      'fileId': fileId,
      'caseId': caseId,
      'name': d.name.replaceAll(RegExp(r'\.(pdf|jpg|docx)$'), ''),
      'kind': d.kind,
      'folder': d.folder,
      'access': d.access.name,
      'pages': d.kind == 'pdf' ? d.pages : null,
      'sizeBytes': size,
      'mime': mime,
      'scanStatus': 'pending',
      'createdAt': _localIso(d.date),
      'updatedAt': _localIso(d.date),
    });
  }

  static int _parseSize(String s) {
    final m = RegExp(r'([\d.]+)\s*(KB|MB|GB|B)').firstMatch(s);
    if (m == null) return 1024;
    final v = double.parse(m.group(1)!);
    return (v * switch (m.group(2)) { 'GB' => 1 << 30, 'MB' => 1 << 20, 'KB' => 1 << 10, _ => 1 }).round();
  }

  // ───────────────────────── HTTP plumbing ─────────────────────────

  http.Response _json(int status, Object? body) => http.Response(body == null ? '' : jsonEncode(body), status, headers: {'content-type': 'application/json'});
  http.Response _err(int status, String code, String message, {List<(String, String)> fields = const [], Map<String, dynamic>? details}) => _json(status, {
        'error': {
          'code': code,
          'message': message,
          if (fields.isNotEmpty || details != null) 'details': {...?details, if (fields.isNotEmpty) 'fields': [for (final f in fields) {'location': 'body', 'path': f.$1, 'message': f.$2, 'code': 'custom'}]},
          'requestId': 'demo-${_seq++}',
        }
      });
  http.Response _invalid(List<(String, String)> fields) => _err(400, 'VALIDATION_FAILED', 'Some fields are missing or invalid.', fields: fields);
  http.Response _notFound([String what = 'Not found.']) => _err(404, 'NOT_FOUND', what);

  Future<http.Response> _handle(http.Request r) async {
    log.add('${r.method} ${r.url.path}${r.url.query.isEmpty ? '' : '?${r.url.query}'}');
    final key = r.headers['Idempotency-Key'];
    if (key != null && _idem.containsKey(key)) {
      final (body, res) = _idem[key]!;
      if (body != r.body) return _err(422, 'IDEMPOTENCY_KEY_REUSED', 'This key was used for a different request.');
      return res;
    }
    http.Response res;
    try {
      res = _route(r);
    } on _Bad catch (b) {
      res = b.res;
    }
    if (key != null && res.statusCode < 300) _idem[key] = (r.body, res);
    return res;
  }

  Map<String, dynamic> _body(http.Request r) {
    if (r.body.isEmpty) return {};
    final b = jsonDecode(r.body);
    if (b is! Map) throw _Bad(_invalid([('body', 'Expected an object.')]));
    return b.cast<String, dynamic>();
  }

  /// `{ items, nextCursor }` with an offset cursor.
  Map<String, dynamic> _page(List<Map<String, dynamic>> all, Uri u, Map<String, dynamic> Function(Map<String, dynamic>) out) {
    final limit = int.tryParse(u.queryParameters['limit'] ?? '') ?? 20;
    if (limit < 1 || limit > 100) throw _Bad(_invalid([('limit', 'Number must be between 1 and 100.')]));
    final c = u.queryParameters['cursor'];
    final start = c == null ? 0 : int.tryParse(utf8.decode(base64.decode(c)).replaceFirst('o:', '')) ?? -1;
    if (start < 0) throw _Bad(_err(400, 'VALIDATION_FAILED', 'Some fields are missing or invalid.', fields: [('cursor', 'Invalid cursor.')]));
    final end = min(start + limit, all.length);
    return {
      'items': [for (final x in all.sublist(min(start, all.length), end)) out(x)],
      'nextCursor': end < all.length ? base64.encode(utf8.encode('o:$end')) : null,
    };
  }

  http.Response _route(http.Request r) {
    final u = r.url;
    final p = u.pathSegments;
    final q = u.queryParameters;
    final mth = r.method;
    if (p.length < 2 || p[0] != 'v1') return _notFound();

    // Module 22: plans and payments, and the limits on other routes.
    final m22 = _m22Route(r, p);
    if (m22 != null) return m22;
    // Files: upload ticket, PUT bytes, complete, url.
    if (p[1] == 'files') return _filesRoute(r, p);
    if (p[1] == 'notifications') return _notificationsRoute(r, p, u);
    // Module 17: court data.
    final m17 = _m17Route(r, p, u);
    if (m17 != null) return m17;
    // Module 18 (proxy counsel, feed, connections).
    final m18 = _m18Route(r, p, u);
    if (m18 != null) return m18;
    // Modules 15–20 (consultations, chats, careers, …).
    final m15 = _m15Route(r, p, u);
    if (m15 != null) return m15;
    // Modules 11–14 (SOS, Leads, My notes, Nearby).
    final m11 = _m11Route(r, p, u);
    if (m11 != null) return m11;
    if (mth == 'PUT') return _notFound();

    switch (p[1]) {
      case 'courts':
        return _courtsRoute(mth, p, u);
      case 'live-streams':
        return _liveStreamsRoute(mth, p, q);
      case 'holidays':
        return _holidaysRange(q);
      case 'cases':
        return _casesRoute(r, p, u);
      case 'documents':
        return _docsRoute(r, p, u);
      case 'diary':
        return _diaryRoute(r, p, u);
      case 'limitation':
        return _limitationRoute(r, p, u);
      case 'advocates':
        return _json(200, {'stats': {'cases': _cases.where((c) => c['deletedAt'] == null && c['disposed'] != true).length, 'sosResponded': 0, 'connections': _connectionCount}});
    }
    return _notFound();
  }

  // ───────────────────────── Module 5 ─────────────────────────

  Map<String, dynamic>? _court(String? id) => id == null ? null : _courts.where((c) => c['id'] == id).firstOrNull;

  Map<String, dynamic> _courtOut(Map<String, dynamic> c) {
    final hc = _court(c['highCourtId'] as String?);
    return {
      'id': c['id'],
      'name': c['name'],
      'kind': c['kind'],
      'district': c['district'],
      'state': c['state'],
      'city': c['city'],
      'highCourt': hc == null ? null : {'id': hc['id'], 'name': hc['name']},
      ..._liveOut(c),
    };
  }

  Map<String, dynamic> _liveOut(Map<String, dynamic> c) => {'hasLiveStream': (c['live'] as Map).values.any((l) => (l as List).isNotEmpty), 'liveStreams': c['live']};

  /// Any signed-in user; Supreme Court, High Courts A→Z, then the others.
  http.Response _liveStreamsRoute(String mth, List<String> p, Map<String, String> q) {
    if (mth != 'GET' || p.length != 2) return _notFound();
    final type = q['type'], text = q['q']?.toLowerCase();
    final bad = [
      for (final k in q.keys)
        if (!const {'q', 'type', 'state'}.contains(k)) (k, 'Unknown field.'),
      if (type != null && !courtLiveTypes.containsKey(type)) ('type', 'Unknown type.'),
      if (text != null && text.length < 2) ('q', 'Type at least 2 characters.'),
    ];
    if (bad.isNotEmpty) return _invalid(bad);
    int rank(Map<String, dynamic> c) => switch (c['kind']) { 'supreme_court' => 0, 'high_court' => 1, _ => 2 };
    final list = [
      for (final r in [0, 1, 2])
        for (final c in _courts)
          if (rank(c) == r && (text == null || '${c['name']}'.toLowerCase().contains(text)) && (q['state'] == null || '${c['state']}'.toLowerCase() == q['state']!.toLowerCase())) c,
    ];
    return _json(200, {
      'items': [
        for (final c in list)
          if ({for (final t in courtLiveTypes.keys) t: type == null || type == t ? (c['live'] as Map)[t] as List : const []} case final links when links.values.any((l) => l.isNotEmpty))
            {
              'court': {'id': c['id'], 'name': c['name'], 'state': c['state'], 'type': c['kind']},
              'links': links,
            },
      ],
      'nextCursor': null,
    });
  }

  http.Response _cached(Object body, int maxAge) =>
      http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json', 'cache-control': 'private, max-age=$maxAge', 'etag': '"${body.hashCode}"'});

  http.Response _courtsRoute(String mth, List<String> p, Uri u) {
    if (mth != 'GET') return _notFound();
    final q = u.queryParameters;
    if (p.length == 2) {
      final kinds = [for (final k in u.queryParametersAll['kind'] ?? const <String>[]) ...k.split(',')].where((k) => k.isNotEmpty).toSet();
      if (kinds.any((k) => !courtKinds.containsKey(k))) return _invalid([('kind', 'Unknown court kind.')]);
      final text = q['q']?.toLowerCase();
      final hc = q['highCourtId'];
      final list = _courts.where((c) {
        if (text != null && text.isNotEmpty && !['name', 'city', 'district', 'state'].any((f) => '${c[f] ?? ''}'.toLowerCase().contains(text))) return false;
        if (q['state'] != null && '${c['state']}'.toLowerCase() != q['state']!.toLowerCase()) return false;
        if (q['district'] != null && '${c['district']}'.toLowerCase() != q['district']!.toLowerCase()) return false;
        if (kinds.isNotEmpty && !kinds.contains(c['kind'])) return false;
        if (hc != null && c['id'] != hc && c['highCourtId'] != hc) return false;
        if (q['hasLiveStream'] == 'true' && _liveOut(c)['hasLiveStream'] != true) return false;
        return true;
      }).toList();
      return _cached(_page(list, u, (c) => {..._courtOut(c), 'hasJudgeData': c['id'] == primaryCourtId}), 300);
    }
    final c = _court(p[2]);
    if (c == null) return _notFound('Court not found.');
    if (p.length == 3) {
      final l = (c['links'] as Map).cast<String, String?>();
      final hc = _court(c['highCourtId'] as String?);
      final sci = _court('ct-sci')!;
      final hcLinks = hc == null ? null : (hc['links'] as Map).cast<String, String?>();
      return _cached({
        ..._courtOut(c),
        'address': null,
        'pincode': null,
        'phone': null,
        'location': null,
        'links': {
          'court': {'website': l['website'], 'ecourts': l['ecourts'], 'causeList': l['causeList'], 'displayBoard': l['displayBoard']},
          'highCourt': c['kind'] == 'high_court' || c['kind'] == 'supreme_court' || hc == null ? null : {'id': hc['id'], 'name': hc['name'], 'website': hcLinks!['website'], 'causeList': hcLinks['causeList']},
          'supremeCourt': c['id'] == 'ct-sci' ? null : {'id': sci['id'], 'name': sci['name'], 'website': (sci['links'] as Map)['website']},
        },
        'linksVerifiedAt': null,
      }, 300);
    }
    if (p.length == 4 && p[3] == 'holidays') {
      final year = int.tryParse(q['year'] ?? '') ?? _today().year;
      final items = _holidaysFor(c).where((h) => '${h['date']}'.startsWith('$year')).toList();
      return _cached({'items': items, 'nextCursor': null}, 3600);
    }
    return _notFound();
  }

  /// National, the court's state and the court's own rows.
  List<Map<String, dynamic>> _holidaysFor(Map<String, dynamic> c) => _holidays
      .where((h) => h['scope'] == 'national' || (h['scope'] == 'state' && h['state'] == c['state']) || (h['scope'] == 'court' && h['courtId'] == c['id']))
      .toList()
    ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));

  http.Response _holidaysRange(Map<String, String> q) {
    final from = q['from'], to = q['to'];
    if (from == null || to == null) return _invalid([if (from == null) ('from', 'Required'), if (to == null) ('to', 'Required')]);
    if (to.compareTo(from) < 0) return _invalid([('to', '"to" must be on or after "from".')]);
    if (_d(to).difference(_d(from)).inDays > 365) return _invalid([('to', 'The range can be at most 366 days.')]);
    final c = _court(q['courtId']);
    final base = c != null
        ? _holidaysFor(c)
        : _holidays.where((h) => h['scope'] == 'national' || (q['state'] != null && h['scope'] == 'state' && '${h['state']}'.toLowerCase() == q['state']!.toLowerCase())).toList();
    final items = base.where((h) => '${h['endDate'] ?? h['date']}'.compareTo(from) >= 0 && '${h['date']}'.compareTo(to) <= 0).toList()..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    return _cached({'items': items, 'nextCursor': null}, 3600);
  }

  // ───────────────────────── Module 6 ─────────────────────────

  Map<String, dynamic>? _case(String id, {bool deleted = false}) => _cases.where((c) => c['id'] == id && (deleted || c['deletedAt'] == null)).firstOrNull;

  Map<String, dynamic>? _openHearing(String caseId) {
    final open = _hearings.where((h) => h['caseId'] == caseId && h['outcome'] == null).toList()..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
    return open.firstOrNull;
  }

  Map<String, dynamic> _caseOut(Map<String, dynamic> c) {
    final nh = _openHearing('${c['id']}');
    final today = _ymd(_today());
    final status = nh == null ? 'none' : ('${nh['date']}'.compareTo(today) < 0 ? 'overdue' : (nh['date'] == today ? 'today' : 'upcoming'));
    final court = _court(c['courtId'] as String?);
    final out = Map<String, dynamic>.of(c)..remove('courtId');
    return {
      ...out,
      'court': court == null ? null : _courtOut(court),
      'nextHearingOn': nh?['date'],
      'nextHearing': nh == null ? null : {'date': nh['date'], 'purpose': nh['purpose']},
      'hearingStatus': status,
    };
  }

  List<(String, String)> _caseErrors(Map<String, dynamic> b, {required bool create}) {
    const allowed = {'title', 'type', 'caseNo', 'cnr', 'courtId', 'courtroom', 'judge', 'act', 'stage', 'opponent', 'filedOn', 'nextHearingOn', 'client', 'inviteClient', 'sharedWithClient', 'feesSharedWithClient', 'disposed'};
    final e = <(String, String)>[];
    for (final k in b.keys) {
      if (!allowed.contains(k) || (create && k == 'disposed')) e.add((k, 'Unknown field.'));
    }
    String? s(String k) => b[k] is String ? (b[k] as String).trim() : null;
    if (create || b.containsKey('title')) {
      if ((s('title') ?? '').isEmpty) {
        e.add(('title', 'Title is required.'));
      } else if (s('title')!.length > 200) {
        e.add(('title', 'At most 200 characters.'));
      }
    }
    if (create || b.containsKey('type')) {
      if (!const ['civil', 'criminal', 'family', 'property', 'consumer', 'labour', 'other'].contains(b['type'])) {
        e.add(('type', "Invalid enum value. Expected 'civil' | 'criminal' | 'family' | 'property' | 'consumer' | 'labour' | 'other', received '${b['type']}'"));
      }
    }
    final cnr = s('cnr');
    if (cnr != null && cnr.isNotEmpty && !RegExp(r'^[A-Z0-9]{16}$').hasMatch(cnr.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase())) {
      e.add(('cnr', 'A CNR is 16 letters and digits, e.g. MHPU010011872025.'));
    }
    if (b['courtId'] != null && _court('${b['courtId']}') == null) e.add(('courtId', 'Court not found.'));
    for (final (k, max) in [('caseNo', 100), ('courtroom', 50), ('judge', 120), ('act', 200), ('stage', 100), ('opponent', 200)]) {
      if ((s(k)?.length ?? 0) > max) e.add((k, 'At most $max characters.'));
    }
    for (final k in ['filedOn', 'nextHearingOn']) {
      if (b[k] != null && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch('${b[k]}')) e.add((k, 'Use YYYY-MM-DD.'));
    }
    final client = b['client'];
    if (client is Map) {
      final phone = client['phone'];
      if (phone != null && '$phone'.isNotEmpty && !RegExp(r'^(\+91)?[6-9]\d{9}$').hasMatch('$phone'.replaceAll(' ', ''))) e.add(('client.phone', 'Enter a 10-digit mobile number.'));
      if ((client['name'] == null || '${client['name']}'.trim().isEmpty)) e.add(('client.name', 'Client name is required.'));
    }
    if (b['inviteClient'] == true && (client is! Map || client['phone'] == null)) e.add(('client.phone', 'Add the client\'s mobile number to invite them.'));
    return e;
  }

  void _applyCase(Map<String, dynamic> c, Map<String, dynamic> b) {
    for (final e in b.entries) {
      final v = e.value is String && (e.value as String).trim().isEmpty ? null : (e.value is String ? (e.value as String).trim() : e.value);
      switch (e.key) {
        case 'cnr':
          c['cnr'] = v == null ? null : '$v'.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();
        case 'client':
          if (v == null) {
            c['client'] = null;
          } else {
            final m = (v as Map).cast<String, dynamic>();
            final phone = m['phone'] == null ? null : '+91${'${m['phone']}'.replaceAll(RegExp(r'\D'), '').substring(max(0, '${m['phone']}'.replaceAll(RegExp(r'\D'), '').length - 10))}';
            c['client'] = {'name': m['name'], 'phone': phone, 'linked': (c['client'] as Map?)?['linked'] == true, 'invitedAt': (c['client'] as Map?)?['invitedAt'], 'account': ?(c['client'] as Map?)?['account']};
          }
        case 'inviteClient':
          if (v == true && c['client'] is Map) (c['client'] as Map)['invitedAt'] = _now();
        case 'nextHearingOn':
          if (v != null && !_hearings.any((h) => h['caseId'] == c['id'] && h['date'] == v)) {
            _hearings.add({'id': _id('hr'), 'caseId': c['id'], 'date': v, 'purpose': null, 'courtroom': null, 'itemNo': null, 'outcome': null, 'createdAt': _now(), 'updatedAt': _now()});
          }
        default:
          c[e.key] = v;
      }
    }
    c['updatedAt'] = _now();
  }

  http.Response? _cnrClash(Map<String, dynamic> b, String? selfId, {String? cnr}) {
    final raw = cnr ?? (b['cnr'] is String ? (b['cnr'] as String).replaceAll(RegExp(r'[\s\-]'), '').toUpperCase() : null);
    if (raw == null || raw.isEmpty) return null;
    final clash = _cases.any((c) => c['id'] != selfId && c['deletedAt'] == null && c['cnr'] == raw);
    return clash ? _err(409, 'CASE_CNR_EXISTS', 'You already have a case with this CNR.', fields: [('cnr', 'You already have a case with this CNR.')]) : null;
  }

  http.Response _casesRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    final q = u.queryParameters;
    if (p.length == 2) {
      if (mth == 'POST') {
        final b = _body(r);
        final e = _caseErrors(b, create: true);
        if (e.isNotEmpty) return _invalid(e);
        final clash = _cnrClash(b, null);
        if (clash != null) return clash;
        final c = <String, dynamic>{
          'id': _id('case'),
          'title': null, 'caseNo': null, 'cnr': null, 'courtId': null, 'courtroom': null, 'judge': null, 'type': null, 'act': null,
          'stage': null, 'opponent': null, 'filedOn': null, 'disposed': false, 'sharedWithClient': true, 'feesSharedWithClient': false,
          'client': null, 'createdAt': _now(), 'updatedAt': _now(), 'deletedAt': null,
        };
        _applyCase(c, b);
        _cases.add(c);
        return _json(201, _caseOut(c));
      }
      final status = q['status'] ?? 'active';
      if (!const ['active', 'disposed', 'all', 'deleted'].contains(status)) return _invalid([('status', 'Unknown status.')]);
      final text = q['q']?.toLowerCase();
      final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
      var list = _cases.where((c) {
        final deleted = c['deletedAt'] != null;
        final ok = switch (status) {
          'deleted' => deleted && DateTime.parse('${c['deletedAt']}').isAfter(cutoff),
          'disposed' => !deleted && c['disposed'] == true,
          'all' => !deleted,
          _ => !deleted && c['disposed'] != true,
        };
        if (!ok) return false;
        if (text != null && text.isNotEmpty) {
          final hay = [c['title'], c['caseNo'], c['cnr'], (c['client'] as Map?)?['name'], c['opponent']].whereType<String>().join(' ').toLowerCase();
          if (!hay.contains(text)) return false;
        }
        if (q['courtId'] != null && c['courtId'] != q['courtId']) return false;
        if (q['type'] != null && c['type'] != q['type']) return false;
        return true;
      }).map(_caseOut).toList();
      if (q['sort'] == 'nextHearing') {
        list.sort((a, b) => a['nextHearingOn'] == null ? (b['nextHearingOn'] == null ? 0 : 1) : (b['nextHearingOn'] == null ? -1 : '${a['nextHearingOn']}'.compareTo('${b['nextHearingOn']}')));
      } else {
        list.sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
      }
      if (status == 'deleted') list = list.toList();
      return _json(200, _page(list, u, (x) => x));
    }

    final id = p[2];
    if (p.length == 4 && p[3] == 'restore' && mth == 'POST') {
      final c = _case(id, deleted: true);
      if (c == null || c['deletedAt'] == null || DateTime.parse('${c['deletedAt']}').isBefore(DateTime.now().toUtc().subtract(const Duration(days: 30)))) return _notFound('Case not found.');
      final clash = _cnrClash(const {}, id, cnr: c['cnr'] as String?);
      if (clash != null) return clash;
      c['deletedAt'] = null;
      return _json(200, _caseOut(c));
    }
    final c = _case(id);
    if (c == null) return _notFound('Case not found.');

    if (p.length == 3) {
      switch (mth) {
        case 'GET':
          final upcoming = _hearings.where((h) => h['caseId'] == id && '${h['date']}'.compareTo(_ymd(_today())) >= 0).toList()..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
          final past = _hearings.where((h) => h['caseId'] == id && '${h['date']}'.compareTo(_ymd(_today())) < 0).toList()..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
          final notes = _notes.where((n) => n['caseId'] == id).toList()..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
          return _json(200, {
            ..._caseOut(c),
            'hearings': [...upcoming.take(50), ...past.take(10)].map(_hearingOut).toList(),
            'notes': notes.take(5).map(_noteOut).toList(),
            'fees': _feeTotals(id),
            'documentCount': _docs.where((d) => d['caseId'] == id).length,
          });
        case 'PATCH':
          final b = _body(r);
          if (b.isEmpty) return _invalid([('body', 'Send at least one field.')]);
          final e = _caseErrors(b, create: false);
          if (e.isNotEmpty) return _invalid(e);
          final clash = _cnrClash(b, id);
          if (clash != null) return clash;
          final disposing = b['disposed'] ?? c['disposed'];
          if (b['nextHearingOn'] != null && disposing == true) return _err(409, 'CASE_DISPOSED', 'This case is closed. Reopen it (disposed: false) before adding hearings.');
          _applyCase(c, b);
          return _json(200, _caseOut(c));
        case 'DELETE':
          c['deletedAt'] = _now();
          return _json(204, null);
      }
      return _notFound();
    }

    final cid = id;
    switch (p[3]) {
      case 'hearings':
        if (p.length == 4) {
          if (mth == 'POST') {
            if (c['disposed'] == true) return _err(409, 'CASE_DISPOSED', 'This case is closed. Reopen it (disposed: false) before adding hearings.');
            final b = _body(r);
            final e = _hearingErrors(b, create: true);
            if (e.isNotEmpty) return _invalid(e);
            final h = {'id': _id('hr'), 'caseId': cid, 'date': b['date'], 'purpose': b['purpose'], 'courtroom': b['courtroom'], 'itemNo': b['itemNo'], 'outcome': null, 'createdAt': _now(), 'updatedAt': _now()};
            _hearings.add(h);
            return _json(201, _hearingOut(h));
          }
          final when = u.queryParameters['when'];
          final today = _ymd(_today());
          var list = _hearings.where((h) => h['caseId'] == cid).toList();
          if (when == 'upcoming') {
            list = list.where((h) => '${h['date']}'.compareTo(today) >= 0).toList()..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
          } else {
            if (when == 'past') list = list.where((h) => '${h['date']}'.compareTo(today) < 0).toList();
            list.sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
          }
          return _json(200, _page(list, u, _hearingOut));
        }
        final h = _hearings.where((h) => h['id'] == p[4] && h['caseId'] == cid).firstOrNull;
        if (h == null) return _notFound('Hearing not found.');
        if (mth == 'DELETE') {
          _hearings.remove(h);
          return _json(204, null);
        }
        final b = _body(r);
        final e = _hearingErrors(b, create: false);
        if (e.isNotEmpty) return _invalid(e);
        final date = '${b['date'] ?? h['date']}';
        if (b['outcome'] != null && date.compareTo(_ymd(_today())) > 0) {
          return _err(422, 'HEARING_NOT_HELD_YET', 'You can record the outcome on or after the hearing date.', fields: [('outcome', 'You can record the outcome on or after the hearing date.')]);
        }
        h.addAll(b);
        h['updatedAt'] = _now();
        return _json(200, _hearingOut(h));
      case 'notes':
        if (p.length == 4) {
          if (mth == 'POST') {
            final b = _body(r);
            final body = '${b['body'] ?? ''}';
            if (body.trim().isEmpty) return _invalid([('body', 'Write something first.')]);
            if (body.length > 5000) return _invalid([('body', 'At most 5000 characters.')]);
            final n = {'id': _id('nt'), 'caseId': cid, 'body': body, 'internal': b['internal'] ?? true, 'author': {'id': 'me', 'fullName': 'Meera Kulkarni'}, 'createdAt': _now(), 'updatedAt': _now()};
            _notes.add(n);
            return _json(201, _noteOut(n));
          }
          final list = _notes.where((n) => n['caseId'] == cid).toList()..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
          return _json(200, _page(list, u, _noteOut));
        }
        final n = _notes.where((n) => n['id'] == p[4] && n['caseId'] == cid).firstOrNull;
        if (n == null) return _notFound('Note not found.');
        if (mth == 'DELETE') {
          _notes.remove(n);
          return _json(204, null);
        }
        final b = _body(r);
        if (b.containsKey('body') && '${b['body']}'.trim().isEmpty) return _invalid([('body', 'Write something first.')]);
        n.addAll({'body': ?b['body'], 'internal': ?b['internal'], 'updatedAt': _now()});
        return _json(200, _noteOut(n));
      case 'fees':
        if (p.length == 4) {
          if (mth == 'POST') {
            final b = _body(r);
            final e = _feeErrors(b, create: true);
            if (e.isNotEmpty) return _invalid(e);
            final f = {'id': _id('fee'), 'caseId': cid, 'date': b['date'], 'label': b['label'], 'amountPaise': b['amountPaise'], 'received': b['received'] ?? false, 'createdAt': _now(), 'updatedAt': _now()};
            _fees.add(f);
            return _json(201, _feeOut(f));
          }
          final list = _fees.where((f) => f['caseId'] == cid).toList()..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
          return _json(200, {..._feeTotals(cid), ..._page(list, u, _feeOut)});
        }
        final f = _fees.where((f) => f['id'] == p[4] && f['caseId'] == cid).firstOrNull;
        if (f == null) return _notFound('Fee not found.');
        if (mth == 'DELETE') {
          _fees.remove(f);
          return _json(204, null);
        }
        final b = _body(r);
        final e = _feeErrors(b, create: false);
        if (e.isNotEmpty) return _invalid(e);
        f.addAll({...b, 'updatedAt': _now()});
        return _json(200, _feeOut(f));
    }
    return _notFound();
  }

  List<(String, String)> _hearingErrors(Map<String, dynamic> b, {required bool create}) => [
        if ((create || b.containsKey('date')) && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch('${b['date']}')) ('date', 'Pick the hearing date.'),
        if (b['outcome'] is String && (b['outcome'] as String).length > 1000) ('outcome', 'At most 1000 characters.'),
        if (b['itemNo'] != null && b['itemNo'] is! int) ('itemNo', 'Expected integer.'),
      ];

  List<(String, String)> _feeErrors(Map<String, dynamic> b, {required bool create}) => [
        if ((create || b.containsKey('date')) && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch('${b['date']}')) ('date', 'Pick a date.'),
        if ((create || b.containsKey('label')) && '${b['label'] ?? ''}'.trim().isEmpty) ('label', 'Add a label.'),
        if ((create || b.containsKey('amountPaise')) && (b['amountPaise'] is! int || (b['amountPaise'] as int) < 1))
          ('amountPaise', b['amountPaise'] is double ? 'Expected integer, received float' : 'Enter an amount.'),
      ];

  Map<String, dynamic> _hearingOut(Map<String, dynamic> h) => {'source': 'manual', ...h};
  Map<String, dynamic> _noteOut(Map<String, dynamic> n) => Map.of(n)..remove('caseId');
  Map<String, dynamic> _feeOut(Map<String, dynamic> f) => Map.of(f)..remove('caseId');

  Map<String, dynamic> _feeTotals(String caseId) {
    final fees = _fees.where((f) => f['caseId'] == caseId);
    final total = fees.fold<int>(0, (a, f) => a + (f['amountPaise'] as int));
    final got = fees.where((f) => f['received'] == true).fold<int>(0, (a, f) => a + (f['amountPaise'] as int));
    return {'feeTotalPaise': total, 'feeReceivedPaise': got, 'feeBalancePaise': total - got};
  }

  // ───────────────────────── Documents & files ─────────────────────────

  int get _used => _files.values.where((f) => f['uploadStatus'] == 'uploaded' && !'${f['purpose']}'.startsWith('sos_')).fold<int>(0, (a, f) => a + (f['sizeBytes'] as int));

  http.Response _filesRoute(http.Request r, List<String> p) {
    if (p.length == 3 && p[2] == 'uploads' && r.method == 'POST') {
      final b = _body(r);
      final sos = '${b['purpose']}'.startsWith('sos_'), rule = uploadRules['${b['purpose']}'];
      if (b['purpose'] == 'sos_video' && videoUploadsPaused) return _err(507, 'SOS_MEDIA_STORAGE_LOW', 'Video can\'t be added right now. Your SOS is active.');
      final voice = b['purpose'] == 'note_voice' || b['purpose'] == 'chat_voice';
      final video = b['purpose'] == 'feed_video', cover = b['purpose'] == 'feed_video_thumb';
      if (video && videoUploadsPaused) return _err(503, 'STORAGE_TEMPORARILY_UNAVAILABLE', 'Storage is temporarily unavailable.');
      final ok = sos
          ? rule?.mimes ?? const <String>{}
          : video
          ? const {'video/mp4'}
          : cover
          ? const {'image/jpeg', 'image/png', 'image/webp'}
          : voice
          ? const {'audio/m4a', 'audio/mp4', 'audio/aac', 'audio/mpeg'}
          : const {'image/jpeg', 'image/png', 'image/webp', 'image/heic', 'application/pdf', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'};
      if (!ok.contains(b['mime'])) return _invalid([('mime', 'This file type isn\'t allowed.')]);
      final size = (b['sizeBytes'] as num?)?.toInt() ?? 0;
      final maxMb = sos ? rule!.maxBytes >> 20 : video ? 50 : (cover ? 5 : (voice ? 15 : 25));
      if (size > maxMb << 20) return _invalid([('sizeBytes', 'The limit is $maxMb MB.')]);
      if (voice || video) {
        final d = (b['durationSec'] as num?)?.toInt();
        if (d == null || d < 1 || d > (video ? 60 : 600)) return _invalid([('durationSec', video ? 'Videos can be up to 60 seconds.' : 'Recordings can be up to 10 minutes.')]);
      }
      if (!sos && _used + size > quota) return _err(422, 'STORAGE_QUOTA_EXCEEDED', 'Storage full. Delete some documents.', details: {'bytesUsed': _used, 'quotaBytes': quota});
      final id = _id('file');
      _files[id] = {'id': id, 'purpose': b['purpose'], 'mime': b['mime'], 'sizeBytes': size, 'uploadStatus': 'pending', 'got': false, 'durationSec': b['durationSec']};
      return _json(201, {
        'fileId': id,
        'uploadUrl': 'https://demo.advo360/v1/files/$id/content?token=demo',
        'method': 'PUT',
        'headers': {'Content-Type': b['mime'], 'Content-Length': '$size'},
        'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 10)).toIso8601String(),
      });
    }
    final f = p.length > 2 ? _files[p[2]] : null;
    if (f == null) return _notFound('File not found.');
    if (p.length == 4 && p[3] == 'content' && r.method == 'PUT') {
      if (r.bodyBytes.length != f['sizeBytes']) return _err(422, 'UPLOAD_MISMATCH', 'The file didn\'t arrive whole. Try again.');
      f['got'] = true;
      f['bytes'] = r.bodyBytes;
      return http.Response('', 200);
    }
    if (p.length == 4 && p[3] == 'content' && r.method == 'GET') {
      final bytes = f['bytes'] as Uint8List? ?? (f['mime'] == 'application/pdf' ? demoBailApplication : null);
      return bytes == null ? _notFound() : http.Response.bytes(bytes, 200, headers: {'content-type': '${f['mime']}'});
    }
    if (p.length == 4 && p[3] == 'complete' && r.method == 'POST') {
      if (f['got'] != true && f['uploadStatus'] != 'uploaded') return _err(409, 'UPLOAD_NOT_FOUND', 'The file hasn\'t been uploaded yet.');
      f['uploadStatus'] = 'uploaded';
      return _json(200, {'id': f['id'], 'purpose': f['purpose'], 'mime': f['mime'], 'sizeBytes': f['sizeBytes'], 'uploadStatus': 'uploaded'});
    }
    if (p.length == 4 && p[3] == 'url') {
      return _json(200, {'url': 'https://demo.advo360/v1/files/${f['id']}/content?token=demo', 'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 5)).toIso8601String()});
    }
    if (p.length == 3 && r.method == 'DELETE') {
      if (_docs.any((d) => d['fileId'] == f['id'])) return _err(409, 'FILE_IN_USE', 'This file belongs to a document. Delete the document instead.');
      _files.remove(f['id']);
      return _json(204, null);
    }
    return _notFound();
  }

  static String _kindFor(String mime) => mime == 'application/pdf'
      ? 'pdf'
      : mime.startsWith('image/')
          ? 'img'
          : mime.contains('wordprocessingml')
              ? 'docx'
              : mime.startsWith('audio/')
                  ? 'audio'
                  : mime.startsWith('video/')
                      ? 'video'
                      : 'other';

  http.Response _docsRoute(http.Request r, List<String> p, Uri u) {
    const folders = ['Pleadings', 'Orders', 'Evidence', 'Receipts', 'Other'];
    const access = ['private', 'client', 'evidence'];
    final q = u.queryParameters;
    if (p.length == 2) {
      if (r.method == 'POST') {
        final b = _body(r);
        final f = _files['${b['fileId']}'];
        if (f == null || f['uploadStatus'] != 'uploaded') return _err(409, 'UPLOAD_NOT_COMPLETE', 'Finish the upload first.');
        if (_docs.any((d) => d['fileId'] == f['id'])) return _err(409, 'FILE_IN_USE', 'This file is already a document.');
        final e = <(String, String)>[
          if ('${b['name'] ?? ''}'.trim().isEmpty) ('name', 'Name the document.'),
          if (b['folder'] != null && !folders.contains(b['folder'])) ('folder', 'Unknown folder.'),
          if (b['access'] != null && !access.contains(b['access'])) ('access', 'Unknown access.'),
        ];
        if (e.isNotEmpty) return _invalid(e);
        if (b['caseId'] != null && _case('${b['caseId']}') == null) return _notFound('Case not found.');
        if (b['access'] == 'client' && b['caseId'] == null) return _err(422, 'DOCUMENT_NEEDS_CASE', 'Link the document to a case before sharing it with the client.');
        final d = {
          'id': _id('doc'),
          'fileId': f['id'],
          'caseId': b['caseId'],
          'name': '${b['name']}'.trim(),
          'kind': _kindFor('${f['mime']}'),
          'folder': b['folder'] ?? 'Pleadings',
          'access': b['access'] ?? 'private',
          'pages': null,
          'sizeBytes': f['sizeBytes'],
          'mime': f['mime'],
          'scanStatus': 'pending',
          'createdAt': _now(),
          'updatedAt': _now(),
        };
        _docs.add(d);
        return _json(201, d);
      }
      bool base(Map<String, dynamic> d) {
        if (q['caseId'] != null && d['caseId'] != q['caseId']) return false;
        if (q['access'] != null && d['access'] != q['access']) return false;
        final c = d['caseId'] == null ? null : _case('${d['caseId']}', deleted: true);
        return c == null || c['deletedAt'] == null;
      }

      final scoped = _docs.where(base).toList();
      final list = scoped.where((d) => q['folder'] == null || d['folder'] == q['folder']).toList()..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
      return _json(200, {
        'folders': {for (final f in folders) f: scoped.where((d) => d['folder'] == f).length},
        'storage': {'usedBytes': _used, 'quotaBytes': quota},
        ..._page(list, u, (x) => x),
      });
    }
    final d = _docs.where((d) => d['id'] == p[2]).firstOrNull;
    if (d == null) return _notFound('Document not found.');
    if (r.method == 'DELETE') {
      _docs.remove(d);
      _files.remove(d['fileId']);
      return _json(204, null);
    }
    if (r.method == 'PATCH') {
      final b = _body(r);
      final e = <(String, String)>[
        if (b.containsKey('name') && '${b['name'] ?? ''}'.trim().isEmpty) ('name', 'Name the document.'),
        if (b['folder'] != null && !folders.contains(b['folder'])) ('folder', 'Unknown folder.'),
        if (b['access'] != null && !access.contains(b['access'])) ('access', 'Unknown access.'),
      ];
      if (e.isNotEmpty) return _invalid(e);
      final caseId = b.containsKey('caseId') ? b['caseId'] : d['caseId'];
      if (caseId != null && _case('$caseId') == null) return _notFound('Case not found.');
      if ((b['access'] ?? d['access']) == 'client' && caseId == null) return _err(422, 'DOCUMENT_NEEDS_CASE', 'Link the document to a case before sharing it with the client.');
      d.addAll({...b, 'updatedAt': _now()});
      return _json(200, d);
    }
    return _json(200, d);
  }

  // ───────────────────────── Module 7 ─────────────────────────

  Map<String, dynamic>? _caseRef(String? id) {
    final c = id == null ? null : _case(id);
    return c == null ? null : {'id': c['id'], 'title': c['title'], 'caseNo': c['caseNo']};
  }

  Map<String, dynamic> _eventOut(Map<String, dynamic> e) => {...Map.of(e)..remove('caseId'), 'case': _caseRef(e['caseId'] as String?)};

  /// Every diary item in [from]…[to] (IST days).
  List<Map<String, dynamic>> _diaryItems(String from, String to, {Set<String> kinds = const {}, String? caseId}) {
    final out = <Map<String, dynamic>>[];
    bool want(String k) => kinds.isEmpty || kinds.contains(k);
    bool inRange(String d) => d.compareTo(from) >= 0 && d.compareTo(to) <= 0;
    final today = _ymd(_today());
    if (want('hearing')) {
      for (final h in _hearings) {
        final c = _case('${h['caseId']}');
        if (c == null || (caseId != null && c['id'] != caseId) || !inRange('${h['date']}')) continue;
        final court = _court(c['courtId'] as String?);
        final status = h['outcome'] != null ? 'done' : ('${h['date']}'.compareTo(today) < 0 ? 'overdue' : (h['date'] == today ? 'today' : 'upcoming'));
        out.add({
          'kind': 'hearing', 'id': h['id'], 'date': h['date'], 'startsAt': _midnightIst('${h['date']}'), 'allDay': true, 'endDate': null,
          'title': c['title'], 'durationMin': null, 'place': null, 'note': null, 'case': _caseRef('${c['id']}'),
          'hearing': {'purpose': h['purpose'], 'courtroom': h['courtroom'] ?? c['courtroom'], 'itemNo': h['itemNo'], 'outcome': h['outcome'], 'status': status, 'court': court == null ? null : {'id': court['id'], 'name': court['name']}, 'board': null},
          'event': null, 'holiday': null,
        });
      }
    }
    for (final e in _events) {
      if (!want('${e['kind']}')) continue;
      if (e['caseId'] != null && _case('${e['caseId']}') == null) continue;
      if (caseId != null && e['caseId'] != caseId) continue;
      final day = _istDay('${e['startsAt']}');
      if (!inRange(day)) continue;
      out.add({
        'kind': e['kind'], 'id': e['id'], 'date': day, 'startsAt': e['startsAt'], 'allDay': false, 'endDate': null, 'title': e['title'],
        'durationMin': e['durationMin'], 'place': e['place'], 'note': e['note'], 'case': _caseRef(e['caseId'] as String?), 'hearing': null,
        'event': {'remindBeforeMin': e['remindBeforeMin'], 'limitationCalcId': e['limitationCalcId']}, 'holiday': null,
      });
    }
    if (want('holiday') && caseId == null) {
      final mine = {primaryCourtId, for (final c in _cases) if (c['deletedAt'] == null && c['disposed'] != true && c['courtId'] != null) '${c['courtId']}'};
      final byId = <String, (Map<String, dynamic>, List<Map<String, dynamic>>)>{};
      for (final cid in mine) {
        final c = _court(cid);
        if (c == null) continue;
        for (final h in _holidaysFor(c)) {
          if (!('${h['endDate'] ?? h['date']}'.compareTo(from) >= 0 && '${h['date']}'.compareTo(to) <= 0)) continue;
          byId.putIfAbsent('${h['id']}', () => (h, [])).$2.add({'id': c['id'], 'name': c['name']});
        }
      }
      for (final (h, courts) in byId.values) {
        out.add({
          'kind': 'holiday', 'id': h['id'], 'date': h['date'], 'startsAt': _midnightIst('${h['date']}'), 'allDay': true, 'endDate': h['endDate'], 'title': h['name'],
          'durationMin': null, 'place': null, 'note': null, 'case': null, 'hearing': null, 'event': null,
          'holiday': {'holidayKind': h['kind'], 'scope': h['scope'], 'state': h['state'], 'appliesTo': h['appliesTo'], 'filingOpen': h['filingOpen'], 'courts': courts},
        });
      }
    }
    const order = {'holiday': 0, 'hearing': 1, 'appointment': 2, 'reminder': 2};
    out.sort((a, b) {
      final t = '${a['startsAt']}'.compareTo('${b['startsAt']}');
      return t != 0 ? t : order[a['kind']]!.compareTo(order[b['kind']]!);
    });
    return out;
  }

  List<(String, String)> _eventErrors(Map<String, dynamic> b, String kind, {required bool create}) {
    final e = <(String, String)>[];
    if (create && !const ['appointment', 'reminder'].contains(b['kind'])) e.add(('kind', "Expected 'appointment' | 'reminder'."));
    if (!create && b.containsKey('kind')) e.add(('kind', 'The kind can\'t be changed.'));
    if ((create || b.containsKey('title')) && '${b['title'] ?? ''}'.trim().isEmpty) e.add(('title', 'Title is required.'));
    if ((create || b.containsKey('startsAt')) && (b['startsAt'] == null || DateTime.tryParse('${b['startsAt']}') == null || !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch('${b['startsAt']}'))) {
      e.add(('startsAt', 'Use an ISO 8601 date-time, e.g. 2027-01-20T10:30:00+05:30.'));
    }
    if (b['durationMin'] != null) {
      if (kind == 'reminder') {
        e.add(('durationMin', 'A reminder has no duration.'));
      } else if (b['durationMin'] is! int || (b['durationMin'] as int) < 1 || (b['durationMin'] as int) > 1440) {
        e.add(('durationMin', 'Between 1 and 1440 minutes.'));
      }
    }
    final rem = b['remindBeforeMin'];
    if (rem is List) {
      if (rem.length > 3) e.add(('remindBeforeMin', 'At most 3 reminders.'));
      if (rem.toSet().length != rem.length) e.add(('remindBeforeMin', 'Each reminder time once.'));
      if (rem.any((x) => x is! int || x < 0 || x > 10080)) e.add(('remindBeforeMin', 'Between 0 and 10080 minutes.'));
    }
    if ('${b['place'] ?? ''}'.length > 200) e.add(('place', 'At most 200 characters.'));
    if ('${b['note'] ?? ''}'.length > 2000) e.add(('note', 'At most 2000 characters.'));
    return e;
  }

  static String _utc(String iso) => DateTime.parse(iso).toUtc().toIso8601String();

  http.Response _diaryRoute(http.Request r, List<String> p, Uri u) {
    final q = u.queryParameters;
    if (p.length == 2 && r.method == 'GET') {
      final from = q['from'], to = q['to'];
      if (from == null || to == null) return _invalid([if (from == null) ('from', 'Required'), if (to == null) ('to', 'Required')]);
      if (to.compareTo(from) < 0) return _invalid([('to', '"to" must be on or after "from".')]);
      if (_d(to).difference(_d(from)).inDays > 91) return _invalid([('to', 'The range can be at most 92 days.')]);
      final caseId = q['caseId'];
      if (caseId != null && _case(caseId) == null) return _notFound('Case not found.');
      final kinds = {for (final k in u.queryParametersAll['kind'] ?? const <String>[]) ...k.split(',')}..remove('');
      return _json(200, {'items': _diaryItems(from, to, kinds: kinds, caseId: caseId), 'nextCursor': null});
    }
    if (p.length == 3 && p[2] == 'today') {
      final t = _ymd(_today());
      final all = _diaryItems(t, t);
      final hearings = all.where((i) => i['kind'] == 'hearing').toList()
        ..sort((a, b) {
          final c = '${(a['hearing'] as Map)['court']?['name'] ?? ''}'.compareTo('${(b['hearing'] as Map)['court']?['name'] ?? ''}');
          return c != 0 ? c : ((a['hearing'] as Map)['itemNo'] as int? ?? 9999).compareTo((b['hearing'] as Map)['itemNo'] as int? ?? 9999);
        });
      return _json(200, {'date': t, 'hearings': hearings, 'events': all.where((i) => i['kind'] == 'appointment' || i['kind'] == 'reminder').toList(), 'holidays': all.where((i) => i['kind'] == 'holiday').toList()});
    }
    if (p.length >= 3 && p[2] == 'events') {
      if (p.length == 3 && r.method == 'POST') {
        final b = _body(r);
        final kind = '${b['kind']}';
        final e = _eventErrors(b, kind, create: true);
        if (e.isNotEmpty) return _invalid(e);
        if (b['caseId'] != null && _case('${b['caseId']}') == null) return _notFound('Case not found.');
        final ev = {
          'id': _id('ev'), 'kind': kind, 'title': '${b['title']}'.trim(), 'startsAt': _utc('${b['startsAt']}'),
          'durationMin': kind == 'appointment' ? b['durationMin'] : null, 'place': b['place'], 'note': b['note'], 'caseId': b['caseId'],
          'remindBeforeMin': b['remindBeforeMin'] ?? (kind == 'reminder' ? [0] : [60]), 'limitationCalcId': null, 'createdAt': _now(), 'updatedAt': _now(),
        };
        _events.add(ev);
        return _json(201, _eventOut(ev));
      }
      final ev = p.length == 4 ? _events.where((e) => e['id'] == p[3]).firstOrNull : null;
      if (ev == null || (ev['caseId'] != null && _case('${ev['caseId']}') == null)) return _notFound('Diary entry not found.');
      switch (r.method) {
        case 'GET':
          return _json(200, _eventOut(ev));
        case 'DELETE':
          _events.remove(ev);
          return _json(204, null);
        case 'PATCH':
          final b = _body(r);
          final e = _eventErrors(b, '${ev['kind']}', create: false);
          if (e.isNotEmpty) return _invalid(e);
          if (b['caseId'] != null && _case('${b['caseId']}') == null) return _notFound('Case not found.');
          for (final x in b.entries) {
            ev[x.key] = x.key == 'startsAt' && x.value != null ? _utc('${x.value}') : x.value;
          }
          ev['updatedAt'] = _now();
          return _json(200, _eventOut(ev));
      }
    }
    return _notFound();
  }

  // ───────────────────────── Module 8 ─────────────────────────

  static const _disclaimer = 'For reference only — verify before relying on it.';

  http.Response _limitationRoute(http.Request r, List<String> p, Uri u) {
    if (p.length == 3 && p[2] == 'rules') return _json(200, {'items': _rules, 'nextCursor': null});
    if (p.length == 3 && p[2] == 'calculate' && r.method == 'POST') {
      final (res, err) = _calculate(_body(r));
      return err ?? _json(200, res);
    }
    if (p.length >= 3 && p[2] == 'calculations') {
      if (p.length == 3 && r.method == 'POST') {
        final b = _body(r);
        if (b['reviewedAck'] != true) return _invalid([('reviewedAck', 'Required')]);
        if (b['caseId'] != null && _case('${b['caseId']}') == null) return _notFound('Case not found.');
        final input = Map.of(b)..removeWhere((k, _) => const {'reviewedAck', 'title', 'caseId', 'addToDiary'}.contains(k));
        final (res, err) = _calculate(input);
        if (err != null) return err;
        final id = _id('calc');
        final title = '${b['title'] ?? ''}'.trim().isNotEmpty ? '${b['title']}'.trim() : '${(res!['customPeriod'] as Map?)?['label'] ?? 'Custom period'}';
        final last = _d('${res!['adjustedDeadline']}');
        final reminders = [for (final n in [15, 7, 2]) last.subtract(Duration(days: n))].where((d) => !d.isBefore(_today())).map(_ymd).toList();
        String? diaryId;
        if (b['addToDiary'] != false) {
          diaryId = _id('ev');
          _events.add({
            'id': diaryId, 'kind': 'reminder', 'title': 'Last date: $title',
            'startsAt': last.subtract(const Duration(hours: 5, minutes: 30)).add(const Duration(hours: 10)).toIso8601String(),
            'durationMin': null, 'place': null, 'note': 'Limitation: ${res['custom'] == true ? 'custom period' : 'rule'}. $_disclaimer',
            'caseId': b['caseId'], 'remindBeforeMin': <int>[], 'limitationCalcId': id, 'createdAt': _now(), 'updatedAt': _now(),
          });
        }
        final calc = {'id': id, 'title': title, 'caseId': b['caseId'], 'reviewedAck': true, 'remindersAt': reminders, 'diaryEventId': diaryId, 'createdAt': _now(), 'updatedAt': _now(), ...res};
        _calcs.add(calc);
        return _json(201, _calcOut(calc));
      }
      if (p.length == 3) {
        final caseId = u.queryParameters['caseId'];
        final list = _calcs.where((c) => (caseId == null || c['caseId'] == caseId) && (c['caseId'] == null || _case('${c['caseId']}') != null)).toList()
          ..sort((a, b) => '${b['createdAt']}'.compareTo('${a['createdAt']}'));
        return _json(200, _page(list, u, _calcOut));
      }
      final c = _calcs.where((c) => c['id'] == p[3]).firstOrNull;
      if (c == null || (c['caseId'] != null && _case('${c['caseId']}') == null)) return _notFound('Calculation not found.');
      final ev = _events.where((e) => e['limitationCalcId'] == c['id']).firstOrNull;
      switch (r.method) {
        case 'GET':
          return _json(200, _calcOut(c));
        case 'DELETE':
          _calcs.remove(c);
          _events.removeWhere((e) => e['limitationCalcId'] == c['id']);
          return _json(204, null);
        case 'PATCH':
          final b = _body(r);
          final bad = b.keys.where((k) => k != 'title' && k != 'caseId').toList();
          if (bad.isNotEmpty || b.isEmpty) return _invalid([for (final k in bad.isEmpty ? ['title'] : bad) (k, bad.isEmpty ? 'Send title or caseId.' : 'Only title and caseId can change. Calculate again to change dates.')]);
          if (b['caseId'] != null && _case('${b['caseId']}') == null) return _notFound('Case not found.');
          if (b.containsKey('title')) {
            if ('${b['title'] ?? ''}'.trim().isEmpty) return _invalid([('title', 'Title is required.')]);
            c['title'] = '${b['title']}'.trim();
            ev?['title'] = 'Last date: ${c['title']}';
          }
          if (b.containsKey('caseId')) {
            c['caseId'] = b['caseId'];
            ev?['caseId'] = b['caseId'];
          }
          c['updatedAt'] = _now();
          return _json(200, _calcOut(c));
      }
    }
    return _notFound();
  }

  /// `daysRemaining` is always worked out fresh.
  Map<String, dynamic> _calcOut(Map<String, dynamic> c) => {...c, 'daysRemaining': _d('${c['adjustedDeadline']}').difference(_today()).inDays};

  static DateTime _addMonths(DateTime d, int months) {
    final y = d.year + (d.month - 1 + months) ~/ 12;
    final mo = (d.month - 1 + months) % 12 + 1;
    final last = DateTime.utc(y, mo + 1, 0).day;
    return DateTime.utc(y, mo, min(d.day, last));
  }

  (Map<String, dynamic>?, http.Response?) _calculate(Map<String, dynamic> b) {
    final hasRule = b['ruleCode'] != null;
    final custom = b['custom'] is Map ? (b['custom'] as Map).cast<String, dynamic>() : null;
    if (hasRule == (custom != null)) return (null, _invalid([('ruleCode', 'Choose a rule or enter a custom period (not both).')]));
    if (hasRule) {
      return (null, _err(422, 'LIMITATION_RULE_UNKNOWN', 'This rule is not available. Choose another rule or enter a custom period.', fields: [('ruleCode', 'This rule is not available. Choose another rule or enter a custom period.')]));
    }
    final units = [for (final k in ['days', 'months', 'years']) if (custom![k] != null) k];
    final e = <(String, String)>[];
    if (units.length != 1) e.add(('custom.days', 'Give exactly one of days, months or years.'));
    final unit = units.firstOrNull;
    final n = unit == null ? null : custom![unit];
    const maxes = {'days': 36500, 'months': 1200, 'years': 100};
    if (unit != null && (n is! int || n < 1 || n > maxes[unit]!)) e.add(('custom.$unit', 'Between 1 and ${maxes[unit]}.'));
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    final order = b['orderDate'], applied = b['copyAppliedOn'], received = b['copyReceivedOn'];
    if (order == null || !date.hasMatch('$order')) e.add(('orderDate', 'Enter the start date.'));
    if (received != null && applied == null) e.add(('copyAppliedOn', 'Enter the date you applied for the copy.'));
    if (applied != null && order != null && '$applied'.compareTo('$order') < 0) e.add(('copyAppliedOn', 'Can\'t be before the start date.'));
    if (applied != null && received != null && '$received'.compareTo('$applied') < 0) e.add(('copyReceivedOn', 'Can\'t be before the date you applied.'));
    if ('${custom?['label'] ?? ''}'.length > 120) e.add(('custom.label', 'At most 120 characters.'));
    final court = _court(b['courtId'] as String?);
    if (b['courtId'] != null && court == null) return (null, _notFound('Court not found.'));
    if (e.isNotEmpty) return (null, _invalid(e));

    final start = _d('$order');
    final label = '${custom!['label'] ?? 'Custom period'}';
    final copyOk = custom['copyTimeExcludable'] == true;
    final periodEnd = switch (unit) {
      'days' => start.add(Duration(days: n as int)),
      'months' => _addMonths(start, n as int),
      _ => _addMonths(start, (n as int) * 12),
    };
    final breakdown = <Map<String, dynamic>>[
      {'step': 'start', 'text': 'Start: start date — ${_pretty('$order')}', 'date': order, 'days': null},
      {'step': 's12_1', 'text': 'Day of the start date not counted (s.12(1)).', 'date': null, 'days': null},
      {'step': 'period', 'text': 'Period: $n ${n == 1 ? unit!.substring(0, unit.length - 1) : unit} → ${_pretty(_ymd(periodEnd))}', 'date': _ymd(periodEnd), 'days': null},
    ];
    final warnings = <String>[];
    var copyDays = 0;
    if (applied != null && received != null) {
      if (copyOk) {
        copyDays = _d('$received').difference(_d('$applied')).inDays;
        breakdown.add({'step': 's12_2', 'text': 'Copy time excluded (s.12(2)): applied ${_pretty('$applied')}, received ${_pretty('$received')} → $copyDays days', 'date': null, 'days': copyDays});
        breakdown.add({'step': 's12_2', 'text': 'Last date before checking court holidays: ${_pretty(_ymd(periodEnd.add(Duration(days: copyDays))))}', 'date': _ymd(periodEnd.add(Duration(days: copyDays))), 'days': null});
      } else {
        warnings.add('Copy time was not excluded: this period is not marked as allowing it.');
      }
    }
    final raw = periodEnd.add(Duration(days: copyDays));
    var adjusted = raw;
    String? latest;
    var certain = true;
    if (court == null) {
      certain = false;
      warnings.add('No court chosen: court holidays and weekends were not checked (s.4). Choose the court to check them.');
    } else {
      final hols = _holidaysFor(court);
      final years = <int>{};
      // Why the court is closed on [d]: sure reasons, and vacations whose
      // filing status is not known (they may or may not count).
      (List<String>, List<Map<String, dynamic>>) why(DateTime d) {
        final sure = <String>[];
        final unknown = <Map<String, dynamic>>[];
        if (d.weekday == DateTime.sunday) sure.add('Sunday');
        final nth = (d.day - 1) ~/ 7 + 1;
        if (d.weekday == DateTime.saturday && (nth == 2 || nth == 4)) sure.add('Saturday (court closed)');
        final y = _ymd(d);
        for (final h in hols) {
          if ('${h['date']}'.compareTo(y) > 0 || '${h['endDate'] ?? h['date']}'.compareTo(y) < 0) continue;
          if (h['kind'] == 'vacation' && h['filingOpen'] == true) continue;
          if (h['kind'] == 'vacation' && h['filingOpen'] == null) {
            unknown.add(h);
          } else {
            sure.add('${h['name']}');
          }
        }
        return (sure, unknown);
      }

      // Earliest: unknown days count as open. Latest: they count as closed.
      final closed = <String>[];
      var earliest = raw;
      while (why(earliest).$1.isNotEmpty) {
        years.add(earliest.year);
        earliest = earliest.add(const Duration(days: 1));
      }
      var last = raw;
      Map<String, dynamic>? vacation;
      while (true) {
        years.add(last.year);
        final (sure, unknown) = why(last);
        if (sure.isEmpty && unknown.isEmpty) break;
        vacation ??= unknown.firstOrNull;
        closed.add('${_pretty(_ymd(last))} (${[...sure, ...unknown.map((h) => h['name'])].join(', ')})');
        last = last.add(const Duration(days: 1));
      }
      adjusted = earliest;
      if (_ymd(last) != _ymd(earliest)) {
        certain = false;
        latest = _ymd(last);
        warnings.add('${vacation!['name']} (${_pretty('${vacation['date']}')} – ${_pretty('${vacation['endDate'] ?? vacation['date']}')}): it is not known whether filing is open, so these days may count — check with the registry.');
        warnings.add('The last date is ${_pretty(_ymd(earliest))} if the court is open on those days, or ${_pretty(latest)} if it is closed. Rely on the earlier date.');
      }
      if (closed.isNotEmpty) {
        breakdown.add({'step': 's4', 'text': 'Court closed: ${closed.join('; ')}', 'date': null, 'days': closed.length});
        if (certain) breakdown.add({'step': 's4', 'text': 'Next working day (s.4): ${_pretty(_ymd(adjusted))}', 'date': _ymd(adjusted), 'days': null});
      }
      if (!certain) breakdown.add({'step': 'uncertain', 'text': 'Not certain: earliest ${_pretty(_ymd(adjusted))}, latest ${_pretty(latest!)}', 'date': _ymd(adjusted), 'days': null});
      for (final y in years) {
        if (!hols.any((h) => '${h['date']}'.startsWith('$y'))) warnings.add('Court holidays for $y are not loaded for this court; only Sundays and Saturdays were checked.');
      }
    }
    final left = adjusted.difference(_today()).inDays;
    if (left < 0) warnings.add('The last date has passed. Condonation of delay (s.5) is not calculated.');
    warnings.add('Custom period: not from an approved rule — check the period yourself.');
    return (
      {
        'rule': null,
        'custom': true,
        'customPeriod': {'days': unit == 'days' ? n : null, 'months': unit == 'months' ? n : null, 'years': unit == 'years' ? n : null, 'label': label, 'copyTimeExcludable': copyOk},
        'court': court == null ? null : {'id': court['id'], 'name': court['name']},
        'orderDate': order,
        'copyAppliedOn': applied,
        'copyReceivedOn': received,
        'periodEnd': _ymd(periodEnd),
        'copyDaysExcluded': copyDays,
        'rawDeadline': _ymd(raw),
        'adjustedDeadline': _ymd(adjusted),
        'latestPossibleDeadline': latest,
        'certain': certain,
        'daysRemaining': left,
        'breakdown': breakdown,
        'assumptions': [
          's.12(1): the day the period starts from is not counted; counting starts the next day.',
          's.12(2) copy time: the days after the day you applied for the certified copy, up to and including the day you received it, are excluded (received date − applied date, in days). The day you applied is not excluded.',
          if (unit != 'days') 'Months and years end on the same date of the later month; if that month is shorter, on its last day (e.g. 31 Jan + 1 month = 28 Feb, or 29 Feb in a leap year).',
          's.4: if the last date falls on a day the court is closed, the next day it is open is used.',
          'Other exclusions (ss.13–15, 17) and condonation of delay (s.5) are not applied.',
        ],
        'warnings': warnings,
        'disclaimer': _disclaimer,
      },
      null
    );
  }
}

extension on DemoBackend {
  // ───────────────────────── Module 9 (bell list, prefs) ─────────────────────────

  static const _advocatePrefTypes = [
    ('updates.new', 'New legal updates', 'updates', true),
    ('hearing.reminder', 'Hearing reminders', 'reminders', true),
    ('diary.reminder', 'Diary reminders', 'reminders', true),
    ('limitation.reminder', 'Limitation deadlines', 'reminders', true),
    ('court.case_updated', 'Court updates', 'work', true),
    ('court.listed_today', 'Cases listed today', 'work', true),
    ('court.order_ai_ready', 'AI order summaries', 'work', true),
    ('court.fir_ready', 'FIR copies', 'work', true),
    ('chat.message', 'Chat messages', 'social', true),
    ('proxy.nearby', 'Proxy requests near you', 'work', true),
    ('proxy.accepted', 'Proxy request accepted', 'work', true),
    ('proxy.updated', 'Proxy request updates', 'work', true),
    ('proxy.expired', 'Proxy request expired', 'work', true),
    ('network.likes', 'Likes on your posts', 'social', true),
    ('network.comments', 'Comments on your posts', 'social', true),
    ('network.follow', 'New followers', 'social', true),
    ('network.connection_request', 'Connection requests', 'social', true),
    ('network.connection_accepted', 'Accepted connection requests', 'social', true),
    ('post.removed', 'Post removed', 'social', false),
    ('verification.approved', 'Verification approved', 'account', false),
    ('verification.rejected', 'Verification needs changes', 'account', false),
    ('advocate.suspended', 'Account suspended', 'account', false),
    ('advocate.reinstated', 'Account active again', 'account', false),
  ];

  void _seedNotifications() {
    _notifs.clear();
    _prefPush.clear();
    _showDetails = false;
    final now = DateTime.now().toUtc();
    String ago(Duration d) => now.subtract(d).toIso8601String();
    _notifs.addAll([
      {'id': _id('ntf'), 'type': 'hearing.reminder', 'title': 'Hearing tomorrow', 'body': 'Patil v. State · District Court, Pune', 'data': {'slot': 'evening_before'}, 'deepLink': 'advo360://notifications', 'priority': 'normal', 'readAt': null, 'createdAt': ago(const Duration(minutes: 2))},
      {'id': _id('ntf'), 'type': 'limitation.reminder', 'title': 'Limitation deadline in 7 days', 'body': 'Appeal against order · Last date 2027-01-15', 'data': {'daysBefore': 7}, 'deepLink': 'advo360://notifications', 'priority': 'normal', 'readAt': null, 'createdAt': ago(const Duration(hours: 3))},
      {'id': _id('ntf'), 'type': 'diary.reminder', 'title': 'Appointment at 15:00', 'body': 'Client meeting · Mehta v. Mehta', 'data': {'kind': 'appointment'}, 'deepLink': 'advo360://notifications', 'priority': 'normal', 'readAt': ago(const Duration(hours: 20)), 'createdAt': ago(const Duration(days: 1))},
      {'id': _id('ntf'), 'type': 'verification.approved', 'title': 'Your verification was approved', 'body': 'Welcome to the Bar. Your Digital ID is ready.', 'data': {}, 'deepLink': 'advo360://digital-id', 'priority': 'high', 'readAt': ago(const Duration(days: 2)), 'createdAt': ago(const Duration(days: 3))},
    ]);
  }

  http.Response _notificationsRoute(http.Request r, List<String> p, Uri u) {
    final mth = r.method;
    if (p.length == 2 && mth == 'GET') {
      final unread = u.queryParameters['unread'] == 'true';
      return _json(200, _page([for (final n in _notifs) if (!unread || n['readAt'] == null) n], u, (n) => n));
    }
    if (p.length == 3 && p[2] == 'unread-count' && mth == 'GET') return _json(200, {'count': _notifs.where((n) => n['readAt'] == null).length});
    if (p.length == 3 && p[2] == 'read' && mth == 'POST') {
      final b = _body(r);
      final ids = b['ids'];
      if ((ids == null) == (b['all'] != true)) return _invalid([('ids', 'Send either ids (up to 100) or all: true.')]);
      var n = 0;
      for (final x in _notifs) {
        if (x['readAt'] == null && (b['all'] == true || (ids as List).contains(x['id']))) {
          x['readAt'] = _now();
          n++;
        }
      }
      return _json(200, {'updated': n});
    }
    if (p.length == 3 && p[2] == 'prefs') {
      if (mth == 'PUT') {
        final b = _body(r);
        if (b.isEmpty) return _invalid([('', 'Send at least one field.')]);
        if (b['showDetailsOnLockScreen'] is bool) _showDetails = b['showDetailsOnLockScreen'] as bool;
        final items = (b['items'] as List? ?? const []);
        for (var i = 0; i < items.length; i++) {
          final it = (items[i] as Map).cast<String, dynamic>();
          final t = _advocatePrefTypes.where((x) => x.$1 == it['type']).firstOrNull;
          if (t == null) return _invalid([('items.$i.type', 'Unknown notification type.')]);
          if (!t.$4) return _invalid([('items.$i.type', 'This notification type cannot be turned off.')]);
          _prefPush[t.$1] = it['push'] == true;
        }
      } else if (mth != 'GET') {
        return _notFound();
      }
      return _json(200, {
        'showDetailsOnLockScreen': _showDetails,
        'items': [for (final t in _advocatePrefTypes) {'type': t.$1, 'label': t.$2, 'group': t.$3, 'push': _prefPush[t.$1] ?? t.$1 != 'updates.new', 'editable': t.$4}],
      });
    }
    return _notFound();
  }
}

class _Bad implements Exception {
  _Bad(this.res);
  final http.Response res;
}

/// `DateUtils.dateOnly` without importing Flutter material here.
abstract final class DateUtilsLite {
  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
