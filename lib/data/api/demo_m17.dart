part of 'demo_backend.dart';

/// Demo state for Module 17 (court data). Same JSON shapes and error codes
/// as the guide. Sample data only.
class _DemoM17 {
  /// Case id → CNR of the cases linked to court data.
  final linked = <String, String>{};
  final summaries = <String, String>{};
  final fails = <(String, http.Response)>[];
  final storedPdfs = <String>{};
  String firStatus = 'none';
  bool aiOn = true;
  bool firOn = true;
  bool on = true;
}

final _cd = _DemoM17();

extension DemoM17 on DemoBackend {
  /// `COURT_DATA`, AI summaries and FIR copies switched on or off.
  set courtDataOn(bool v) => _cd.on = v;
  set orderAiOn(bool v) => _cd.aiOn = v;
  set firPdfOn(bool v) => _cd.firOn = v;

  /// The status the summary of [orderId] has when it is next asked for.
  void setSummary(String orderId, String status) => _cd.summaries[orderId] = status;

  /// The next Module 17 request whose `METHOD /path` contains [part] fails.
  void failCourt(String part, int status, String code, {Map<String, dynamic>? details, int? retryAfter}) {
    final r = _err(status, code, 'Server text for $code', details: details);
    _cd.fails.add((part, http.Response(r.body, status, headers: {...r.headers, if (retryAfter != null) 'retry-after': '$retryAfter'})));
  }

  bool isLinked(String caseId) => _cd.linked.containsKey(caseId);

  void _seedM17() {
    _cd
      ..linked.clear()
      ..summaries.clear()
      ..fails.clear()
      ..storedPdfs.clear()
      ..firStatus = 'none'
      ..aiOn = true
      ..firOn = true
      ..on = true;
    _cd.linked['c1'] = 'MHPU010011872025';
    _cd.storedPdfs.add('ord-1');
  }

  static const _src = 'eCourts (via eCourtsIndia)';
  static const _code = 'India Code (via eCourtsIndia)';
  static const _ipc = {'key': '1860/45', 'title': 'Indian Penal Code, 1860'};
  static const _bns = {'key': '2023/45', 'title': 'Bharatiya Nyaya Sanhita, 2023'};

  /// cnr → (petitioner, respondent, case type, case no., court, matched court id, FIR)
  static const _records = {
    'MHPU010011872025': ('State of Maharashtra', 'Kunal Bhosale', 'Bail Application', 'BA 1187/2025', 'District and Sessions Court, Pune', DemoBackend.primaryCourtId, true),
    'MHPU020004122024': ('A. Patwardhan', 'S. Patwardhan', 'Matrimonial Petition', 'PA 412/2024', 'Family Court, Pune', 'ct-family', false),
    'DLND020047882015': ('Rohan Mehta', 'Union of India', 'Civil Suit', 'CS 4788/2015', 'Patiala House Courts, New Delhi', null, false),
    'MHPU010055512026': ('Anita Deshmukh', 'Pune Municipal Corporation', 'Regular Civil Suit', 'RCS 555/2026', 'District and Sessions Court, Pune', DemoBackend.primaryCourtId, false),
  };

  Map<String, dynamic> _courtData(String cnr) {
    final r = _records[cnr] ?? _records['MHPU010011872025']!;
    final d = DemoBackend._rel;
    return {
      'cnr': cnr,
      'source': _src,
      'lastSyncedAt': _in(const Duration(hours: -3)),
      'nextSyncAt': _in(const Duration(hours: 9)),
      'refreshStatus': 'completed',
      'nextRefreshAt': null,
      'fromCourt': {
        'cnr': cnr, 'title': '${r.$1} vs ${r.$2}', 'establishmentCode': cnr.substring(0, 6), 'courtComplexCode': null,
        'state': cnr.startsWith('DL') ? 'Delhi' : 'Maharashtra', 'stateCode': null, 'district': cnr.startsWith('DL') ? 'New Delhi' : 'Pune', 'districtCode': null,
        'courtName': r.$5, 'courtNo': '4', 'caseType': 'BA', 'caseTypeLabel': r.$3, 'caseStatus': 'PENDING', 'caseStatusLabel': 'Pending', 'stage': 'Arguments', 'category': null,
        'filingNumber': '2210/2025', 'filingDate': d(-90), 'registrationNumber': r.$4, 'registrationDate': d(-88), 'firstHearingDate': d(-80), 'nextHearingDate': d(6), 'lastHearingDate': d(-15),
        'decisionDate': null, 'disposalType': null, 'judges': ['Sample Judge A'],
        'petitioners': [r.$1], 'respondents': [r.$2], 'petitionerAdvocates': ['Public Prosecutor'], 'respondentAdvocates': ['Meera Kulkarni'],
        'actsAndSections': r.$7 ? 'Indian Penal Code 420' : null,
        'provisions': [if (r.$7) {'act': 'Indian Penal Code', 'actKey': '1860/45', 'unit': 's', 'number': '420'}],
        'firDetails': r.$7 ? {'caseNumber': '142', 'policeStation': 'Shivajinagar', 'year': '2025'} : null,
        'hearings': [
          {'date': d(-15), 'nextDate': d(6), 'purpose': 'Arguments', 'judge': 'Sample Judge A'},
          {'date': d(-45), 'nextDate': d(-15), 'purpose': 'Reply', 'judge': 'Sample Judge B'},
        ],
        'orders': [{'kind': 'interim', 'date': d(-15), 'title': 'Order on interim protection', 'filename': 'order-1.pdf'}],
        'providerUpdatedAt': null,
      },
    };
  }

  static const _orderText = '# Order\n\nHeard both sides.\n\n1. Interim protection is **continued** until the next date.\n2. The investigating officer shall file a report.\n\nStand over for arguments.';

  List<Map<String, dynamic>> _orders(String cnr) => [
        for (final (id, kind, days, title, text) in [('ord-1', 'interim', -15, 'Order on interim protection', true), ('ord-2', 'interim', -45, 'Notice to the State', true), ('ord-3', 'judgment', -80, null, false)])
          {
            'id': id, 'cnr': cnr, 'kind': kind, 'date': DemoBackend._rel(days), 'title': title, 'hasText': text,
            'pdf': {'stored': _cd.storedPdfs.contains(id), 'certified': true, 'sizeBytes': _cd.storedPdfs.contains(id) ? 184320 : null, 'label': 'Certified copy (eCourts via eCourtsIndia)'},
            'source': _src,
          },
      ];

  Map<String, dynamic> _pdfLink(String name, String label) =>
      {'url': 'https://files.demo.advo360/$name.pdf?sig=demo', 'expiresAt': _in(const Duration(minutes: 5)), 'servedFrom': 'storage', 'certified': true, 'sizeBytes': 184320, 'label': label};

  http.Response? _m17Route(http.Request r, List<String> p, Uri u) {
    final sub = p.length > 3 ? p[3] : '';
    final mine = switch (p[1]) {
      'court-cases' || 'court' || 'acts' => true,
      'cases' => sub.startsWith('court-') || sub == 'fir',
      'courts' => sub == 'live-streams' || sub == 'judges',
      _ => false,
    };
    if (!mine) return null;
    if (Session.instance.role == Role.client) return _err(403, 'FORBIDDEN', 'Advocates only.');
    final i = _cd.fails.indexWhere((f) => '${r.method} ${u.path}'.contains(f.$1));
    if (i >= 0) return _cd.fails.removeAt(i).$2;
    if (!_cd.on) return _notEnabled();
    return switch (p[1]) {
      'court-cases' => _courtCasesRoute(r, p, u),
      'court' => _ordersM17Route(r, p),
      'acts' => _actsRoute(p, u),
      'courts' => _courtExtrasRoute(p, u),
      _ => _caseCourtRoute(r, p, u),
    };
  }

  http.Response _notEnabled() => _err(422, 'COURT_DATA_NOT_ENABLED', 'Not enabled.');

  String _cnrOf(Map<String, dynamic> b) {
    final cnr = '${b['cnr'] ?? ''}'.replaceAll(RegExp(r'[\s\-]'), '').toUpperCase();
    if (!RegExp(r'^[A-Z]{4}\d{12}$').hasMatch(cnr)) throw _Bad(_invalid([('cnr', 'A CNR is 4 letters and 12 digits.')]));
    if (!_records.containsKey(cnr)) throw _Bad(_err(422, 'CNR_NOT_FOUND', 'No case found.'));
    return cnr;
  }

  static const _candidates = [
    {'id': 'ct-pune', 'name': 'District and Sessions Court, Pune', 'district': 'Pune', 'state': 'Maharashtra', 'score': 0.6},
    {'id': 'ct-sci', 'name': 'Supreme Court of India', 'district': 'New Delhi', 'state': 'Delhi', 'score': 0.5},
  ];

  /// The matched court, or 409 `COURT_MATCH_NEEDED`.
  String _matchCourt(String cnr, Map<String, dynamic> b) {
    final id = b['courtId'] as String? ?? _records[cnr]!.$6;
    if (id == null) throw _Bad(_err(409, 'COURT_MATCH_NEEDED', 'Pick the court.', details: {'candidates': _candidates}));
    return id;
  }

  void _addCourtHearing(String caseId) => _hearings.add({
        'id': _id('hr'), 'caseId': caseId, 'date': DemoBackend._rel(6), 'purpose': 'Arguments', 'courtroom': '4', 'itemNo': null, 'outcome': null, 'source': 'court', 'createdAt': _now(), 'updatedAt': _now(),
      });

  http.Response _courtCasesRoute(http.Request r, List<String> p, Uri u) {
    final q = u.queryParameters;
    Map<String, dynamic>? existing(String cnr) => _cases.where((c) => c['cnr'] == cnr && c['deletedAt'] == null).firstOrNull;
    switch ((r.method, p.skip(2).join('/'))) {
      case ('POST', 'lookup'):
        final cnr = _cnrOf(_body(r));
        final id = _records[cnr]!.$6;
        final court = _court(id);
        return _json(200, {
          ..._courtData(cnr),
          'court': {'status': id == null ? 'needed' : 'matched', 'court': court == null ? null : {'id': id, 'name': court['name'], 'district': court['district'], 'state': court['state']}, 'candidates': id == null ? _candidates : const []},
          'existingCaseId': existing(cnr)?['id'],
          'linked': _cd.linked[existing(cnr)?['id']] == cnr,
        });
      case ('POST', 'link'):
        final b = _body(r);
        final cnr = _cnrOf(b);
        if (existing(cnr) != null) return _err(409, 'CASE_CNR_EXISTS', 'You already have a case with this CNR.');
        final rec = _records[cnr]!;
        final id = _id('case');
        _cases.add({
          'id': id, 'title': '${rec.$1} vs ${rec.$2}', 'caseNo': rec.$4, 'cnr': cnr, 'courtId': _matchCourt(cnr, b), 'courtroom': '4', 'judge': 'Sample Judge A', 'type': null, 'act': null,
          'stage': 'Arguments', 'opponent': rec.$2, 'filedOn': DemoBackend._rel(-90), 'disposed': false, 'sharedWithClient': true, 'feesSharedWithClient': false,
          'client': null, 'createdAt': _now(), 'updatedAt': _now(), 'deletedAt': null,
        });
        _cd.linked[id] = cnr;
        _addCourtHearing(id);
        return _json(201, {..._courtData(cnr), 'caseId': id});
      case ('GET', 'today'):
        final today = DemoBackend._rel(0);
        final date = q['date'] ?? today;
        if (date.compareTo(today) < 0 || date.compareTo(DemoBackend._rel(7)) > 0) return _invalid([('date', 'Today to 7 days ahead.')]);
        final c = _case('c1');
        return _json(200, {
          'items': [
            if (c != null && _cd.linked.containsKey('c1') && (date == today || date == DemoBackend._rel(6)))
              {
                'caseId': 'c1', 'caseTitle': c['title'], 'cnr': _cd.linked['c1'], 'date': date, 'courtNo': '4', 'listingNo': 18, 'judges': ['Sample Judge A'], 'courtName': 'District and Sessions Court, Pune',
                'listType': 'CRIMINAL', 'listingFor': 'ARGUMENTS', 'checkedAt': _in(const Duration(hours: -2)), 'source': _src,
              },
          ],
          'nextCursor': null,
        });
      case ('GET', 'search'):
        final text = (q['advocate'] ?? q['party'] ?? '').trim().toLowerCase();
        if (text.length < 2) return _invalid([('advocate', 'Enter an advocate or a party name.')]);
        final hits = [
          for (final e in _records.entries)
            if (q['advocate'] != null || '${e.value.$1} ${e.value.$2}'.toLowerCase().contains(text))
              {
                'cnr': e.key, 'title': '${e.value.$1} vs ${e.value.$2}', 'caseType': null, 'caseTypeLabel': e.value.$3, 'caseStatus': 'PENDING', 'registrationNumber': e.value.$4, 'filingDate': DemoBackend._rel(-90),
                'nextHearingDate': DemoBackend._rel(6), 'decisionDate': null, 'courtCode': null, 'courtName': e.value.$5, 'judges': <String>[], 'petitioners': [e.value.$1], 'respondents': [e.value.$2],
                'petitionerAdvocates': <String>[], 'respondentAdvocates': ['Meera Kulkarni'], 'existingCaseId': existing(e.key)?['id'],
              },
        ];
        final start = int.tryParse(q['cursor'] ?? '') ?? 0;
        final end = min(start + 3, hits.length);
        return _json(200, {'items': hits.sublist(start, end), 'nextCursor': end < hits.length ? '$end' : null, 'totalHits': hits.length, 'cached': false, 'fetchedAt': _now(), 'source': _src});
      case ('GET', 'search/filters'):
        const all = [('stateCode', 'MH', 'Maharashtra', null), ('stateCode', 'DL', 'Delhi', null), ('districtCode', 'MHPU', 'Pune', 'MH'), ('districtCode', 'MHMU', 'Mumbai', 'MH'), ('courtCode', 'MHPU01', 'District and Sessions Court, Pune', 'MH')];
        return _json(200, {
          'items': [
            for (final o in all)
              if ((q['field'] == null || q['field'] == o.$1) && o.$3.toLowerCase().contains('${q['q']}'.toLowerCase()) && (q['stateCode'] == null || o.$4 == null || q['stateCode'] == o.$4))
                {'field': o.$1, 'value': o.$2, 'label': o.$3, 'key': null, 'stateCode': o.$4},
          ],
          'nextCursor': null,
        });
    }
    return _notFound();
  }

  http.Response _caseCourtRoute(http.Request r, List<String> p, Uri u) {
    final id = p[2];
    final c = _case(id);
    if (c == null) return _notFound('Case not found.');
    final route = p.skip(3).join('/');
    if (r.method == 'POST' && route == 'court-link') {
      final b = _body(r);
      final cnr = _cnrOf(b);
      if (_cd.linked.containsKey(id) || (c['cnr'] != null && c['cnr'] != cnr)) return _err(409, 'COURT_LINK_EXISTS', 'Already linked.');
      c['courtId'] ??= _matchCourt(cnr, b);
      c['cnr'] = cnr;
      c['stage'] ??= 'Arguments';
      _cd.linked[id] = cnr;
      _addCourtHearing(id);
      return _json(201, {..._courtData(cnr), 'caseId': id});
    }
    final cnr = _cd.linked[id];
    if (cnr == null) return _notFound('Not linked.');
    const sync = 'eCourts (via eCourtsIndia)';
    switch ((r.method, route)) {
      case ('DELETE', 'court-link'):
        _cd.linked.remove(id);
        return _json(204, null);
      case ('GET', 'court-data'):
        return _json(200, _courtData(cnr));
      case ('POST', 'court-data/refresh'):
        return _json(200, {..._courtData(cnr), 'refreshStatus': 'pending', 'refresh': 'queued'});
      case ('GET', 'court-orders'):
        return _json(200, {'items': _orders(cnr), 'nextCursor': null});
      case ('GET', 'court-judges'):
        return _json(200, {
          'cnr': cnr, 'caseJudges': ['Sample Judge A'], 'caseJudgeLabel': 'Sample Judge A',
          'hearingJudges': [{'date': DemoBackend._rel(-15), 'judge': 'Sample Judge A'}, {'date': DemoBackend._rel(-45), 'judge': 'Sample Judge B'}],
          'courtroom': {'id': 'rm-4', 'courtNo': '4', 'courtName': 'Court No. 4', 'division': null, 'judges': ['Sample Judge A'], 'judgeLabel': 'Sample Judge A', 'lastSyncedAt': _now()},
          'lastSyncedAt': _now(), 'source': sync,
        });
      case ('GET', 'court-provisions'):
        final cites = ((_courtData(cnr)['fromCourt'] as Map)['provisions'] as List).cast<Map<String, dynamic>>();
        return _json(200, {
          'cnr': cnr, 'source': _code, 'citations': cites,
          'provisions': [for (final x in cites) {'actAsWritten': x['act'], 'actKey': x['actKey'], 'unit': x['unit'], 'number': x['number'], 'section': _sectionOf('1860/45', '420')}],
          'fetchedAt': _now(),
        });
      case ('POST', 'fir/lookup') || ('GET', 'fir/pdf'):
        if (!_cd.firOn) return _notEnabled();
        if (!_records[cnr]!.$7) return _err(422, 'FIR_NOT_IN_CASE', 'No FIR.');
        final out = {
          'id': 'fir-1', 'status': _cd.firStatus, 'lookupStatus': _cd.firStatus == 'none' ? 'FETCHABLE' : 'FETCHING',
          'fir': {'station': _body(r)['stationCode'] == null ? 'Shivajinagar' : 'Shivajinagar City', 'number': '142', 'year': 2025}, 'stored': false, 'label': 'FIR true copy (via eCourtsIndia)', 'error': null,
        };
        if (route == 'fir/lookup') return _json(200, out);
        if (_cd.firStatus == 'fetching') return _json(200, {...out, 'status': 'ready', 'lookupStatus': 'AVAILABLE', 'stored': true, ..._pdfLink('fir-1', 'FIR true copy (via eCourtsIndia)')});
        _cd.firStatus = 'fetching';
        return _json(202, {...out, 'status': 'fetching', 'lookupStatus': 'FETCHING', 'retryAfterSec': 60});
    }
    return _notFound();
  }

  http.Response _ordersM17Route(http.Request r, List<String> p) {
    if (p.length < 4 || p[2] != 'orders') return _notFound();
    final link = _cd.linked.entries.firstOrNull;
    final o = link == null ? null : _orders(link.value).where((x) => x['id'] == p[3]).firstOrNull;
    if (o == null) return _notFound('Order not found.');
    final id = p[3];
    if (p.length == 4) return _json(200, {...o, 'caseId': link!.key, 'text': o['hasText'] == true ? _orderText : null, 'textSource': o['hasText'] == true ? 'order_md' : null});
    if (p[4] == 'pdf') {
      if (o['kind'] == 'judgment') return _err(422, 'COURT_ORDER_UNAVAILABLE', 'Not published.');
      _cd.storedPdfs.add(id);
      return _json(200, _pdfLink(id, 'Certified copy (eCourts via eCourtsIndia)'));
    }
    if (p[4] == 'ai-summary') {
      if (!_cd.aiOn) return _notEnabled();
      if (r.method == 'POST' && _cd.summaries[id] != 'ready') _cd.summaries[id] = 'pending';
      final s = _cd.summaries[id] ?? 'none';
      return _json(r.method == 'POST' && s == 'pending' ? 202 : 200, {
        'orderId': id, 'status': s, 'label': 'AI summary — may contain mistakes, read the order',
        'summary': s != 'ready'
            ? null
            : {
                'executiveSummary': 'Interim protection continues until the next date.', 'plainSummary': 'The accused can\'t be arrested before the next hearing.', 'orderNature': 'Interim', 'outcome': 'Protection continued',
                'orderDate': o['date'], 'judges': ['Sample Judge A'], 'directions': ['The investigating officer shall file a report.'], 'nextHearingDate': DemoBackend._rel(6), 'statutes': [{'act': 'Indian Penal Code', 'section': '420'}],
              },
        'readyAt': s == 'ready' ? _now() : null,
      });
    }
    return _notFound();
  }

  Map<String, dynamic>? _sectionOf(String key, String number) {
    final old = key == '1860/45' && number == '420';
    if (!old && !(key == '2023/45' && number == '318')) return null;
    return {
      'act': {...old ? _ipc : _bns, 'state': null, 'year': old ? 1860 : 2023, 'inForce': !old, 'url': 'https://www.indiacode.nic.in/'},
      'unit': 's', 'number': number, 'heading': old ? 'Cheating and dishonestly inducing delivery of property' : 'Cheating',
      'text': 'Sample text of this section for the demo.',
      'offence': {'cognizable': true, 'bailable': false, 'punishment': 'Imprisonment up to 7 years and fine', 'triableBy': 'Magistrate of the first class', 'offences': <Object>[]},
      'offenceSource': null,
      'equivalents': _equivalentsOf(key, number),
      'url': 'https://www.indiacode.nic.in/',
    };
  }

  List<Map<String, dynamic>> _equivalentsOf(String key, String number) => [
        if (key == '1860/45' && number == '420') {..._bns, 'unit': 's', 'number': '318', 'relation': 'replaced', 'direction': 'successor'},
        if (key == '2023/45' && number == '318') {..._ipc, 'unit': 's', 'number': '420', 'relation': 'replaced', 'direction': 'predecessor'},
      ];

  http.Response _actsRoute(List<String> p, Uri u) {
    final q = u.queryParameters;
    switch (p.skip(2).join('/')) {
      case 'search':
        final t = '${q['q']}'.toLowerCase();
        final hits = [
          for (final (act, n, h) in [(_ipc, '420', 'Cheating and dishonestly inducing delivery of property'), (_bns, '318', 'Cheating')])
            if ('${act['title']} $n $h'.toLowerCase().contains(t)) {...act, 'unit': 's', 'number': n, 'heading': h, 'url': null},
        ];
        return _json(200, {'total': hits.length, 'hits': hits, 'source': _code});
      case 'resolve':
        final t = '${q['name']}'.toLowerCase();
        final m = t.contains('ipc') || t.contains('penal') ? _ipc : (t.contains('bns') || t.contains('nyaya') ? _bns : null);
        return _json(200, {'match': m, 'candidates': m == null && t.contains('code') ? [_ipc, _bns] : const [], 'source': _code});
      case 'section':
        final s = _sectionOf('${q['key']}', '${q['number']}');
        return s == null ? _notFound('Not in India Code.') : _json(200, {...s, 'corpusVersion': 'demo', 'source': _code});
      case 'section/equivalents':
        return _json(200, {'key': q['key'], 'unit': q['unit'] ?? 's', 'number': q['number'], 'equivalents': _equivalentsOf('${q['key']}', '${q['number']}'), 'source': _code});
    }
    return _notFound();
  }

  http.Response _courtExtrasRoute(List<String> p, Uri u) {
    final c = _court(p[2]);
    if (c == null) return _notFound('Court not found.');
    if (p[3] == 'live-streams') {
      return _json(200, {
        'items': [if (c['id'] == 'ct-sci') {'id': 'ls-1', 'courtId': c['id'], 'title': 'Court No. 1', 'url': 'https://www.sci.gov.in/', 'kind': 'gov', 'sortOrder': 1}],
        'nextCursor': null,
      });
    }
    final has = c['id'] == DemoBackend.primaryCourtId;
    final t = u.queryParameters['judge']?.toLowerCase();
    return _json(200, {
      'courtId': c['id'], 'courtName': c['name'], 'hasJudgeData': has, 'lastSyncedAt': has ? _now() : null, 'source': _src,
      'benches': [
        if (has)
          {
            'id': 'bn-1', 'name': 'District Court, Pune', 'district': 'Pune', 'lastSyncedAt': _now(),
            'courtrooms': [
              for (final (no, judge) in [('4', 'Sample Judge A'), ('5', 'Sample Judge B'), ('6', null)])
                if (t == null || (judge?.toLowerCase().contains(t) ?? false))
                  {'id': 'rm-$no', 'courtNo': no, 'courtName': 'Court No. $no', 'division': null, 'judges': [?judge], 'judgeLabel': judge ?? 'Judge not listed'},
            ],
          },
      ],
    });
  }
}
