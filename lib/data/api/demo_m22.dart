part of 'demo_backend.dart';

/// Demo state for Module 22 (plans, coupons, payments). Same JSON shapes and
/// error codes as the guide.
class _DemoM22 {
  final orders = <String, Map<String, dynamic>>{};
  final usedCoupons = <String>{};

  /// `POST /v1/payments/orders` for something to pay. Off by default: the
  /// demo has no Razorpay account.
  bool paymentsOn = false;

  /// Razorpay's own message to the server: what the next look at an order
  /// finds.
  String? webhook;
  bool verifyFails = false;
  String? planId;
  String? validUntil;

  /// Features whose limit counts as reached.
  final reached = <String>{};

  /// Video posts a month instead of the plan's: `(null,)` is unlimited.
  (int?,)? videoLimit;
  int videosUsed = 0;
}

final _p = _DemoM22();

extension DemoM22 on DemoBackend {
  set paymentsOn(bool v) => _p.paymentsOn = v;

  /// verify answers `PAYMENT_SIGNATURE_INVALID`.
  set verifyFails(bool v) => _p.verifyFails = v;

  /// The status orders move to when Razorpay tells the server itself.
  set webhook(String? status) => _p.webhook = status;

  /// Makes the action behind [feature] answer 402.
  void reachLimit(String feature) => _p.reached.add(feature);

  /// `videoPostsPerMonth` of my plan and how many are used.
  void videoPosts({required int? limit, int used = 0}) => _p
    ..videoLimit = (limit,)
    ..videosUsed = used;

  int get orderCount => _p.orders.length;

  /// Puts the account on a paid plan.
  void subscribe(String planId, {String? validUntil}) {
    _p.planId = planId;
    _p.validUntil = validUntil;
  }

  void _seedM22() {
    _p
      ..orders.clear()
      ..usedCoupons.clear()
      ..reached.clear()
      ..videoLimit = null
      ..videosUsed = 0
      ..paymentsOn = false
      ..verifyFails = false
      ..webhook = null
      ..planId = null
      ..validUntil = null;
  }

  static Map<String, dynamic> _plan(String id, String name, String? description, int paise, String period, String audience, int order, Map<String, Object?> limits) => {
        'id': id, 'name': name, 'description': description, 'pricePaise': '$paise', 'currency': 'INR', 'billingPeriod': period, 'audience': audience,
        'entitlements': {...limits, 'creditsIncluded': 0}, 'isFree': paise == 0, 'sortOrder': order,
      };

  static final _plans = [
    _plan('plan-c-free', 'Free', 'Included with every client account.', 0, 'monthly', 'client', 0, {'consultationRequestsPerMonth': 3, 'openRequestsPerMonth': 2, 'storageMb': 200}),
    _plan('plan-c-basic', 'Basic', 'More requests and storage', 19900, 'monthly', 'client', 10, {'consultationRequestsPerMonth': 20, 'openRequestsPerMonth': 10, 'storageMb': null}),
    _plan('plan-a-free', 'Free', 'Included with every advocate account.', 0, 'monthly', 'advocate', 0, {'activeCasesMax': 25, 'storageMb': 500, 'proxyRequestsPerMonth': 5, 'jobPostsPerMonth': 0, 'videoPostsPerMonth': 2}),
    _plan('plan-a-pro', 'Professional', 'For a busy practice', 49900, 'monthly', 'advocate', 10, {'activeCasesMax': null, 'storageMb': 10240, 'proxyRequestsPerMonth': 50, 'jobPostsPerMonth': 5, 'videoPostsPerMonth': 20}),
    _plan('plan-a-year', 'Professional yearly', 'A full year for less', 499900, 'yearly', 'advocate', 20, {'activeCasesMax': null, 'storageMb': null, 'proxyRequestsPerMonth': null, 'jobPostsPerMonth': 60, 'videoPostsPerMonth': null}),
  ];

  List<Map<String, dynamic>> get _myPlans => [for (final p in _plans) if (p['audience'] == (Session.instance.role == Role.client ? 'client' : 'advocate')) p];
  Map<String, dynamic> get _currentPlan {
    final plan = _myPlans.where((p) => p['id'] == _p.planId).firstOrNull ?? _myPlans.first;
    return _p.videoLimit == null ? plan : {...plan, 'entitlements': {...plan['entitlements'] as Map, 'videoPostsPerMonth': _p.videoLimit!.$1}};
  }

  static String get _nextMonth {
    final n = DateTime.now().toUtc();
    return DateTime.utc(n.year, n.month + 1).toIso8601String();
  }

  http.Response? _m22Route(http.Request r, List<String> p) {
    if (p[1] == 'plans') return _plansRoute(r, p);
    if (p[1] == 'payments' && p.length > 2 && p[2] == 'orders') return _ordersRoute(r, p);
    final feature = r.method != 'POST'
        ? null
        : switch (p.skip(1).join('/')) {
            'consultations' => 'consultationRequestsPerMonth',
            'open-requests' => 'openRequestsPerMonth',
            'files/uploads' when _isVideoUpload(r) => 'videoPostsPerMonth',
            'files/uploads' => 'storageMb',
            'cases' => 'activeCasesMax',
            'jobs' => 'jobPostsPerMonth',
            'proxy-requests' => 'proxyRequestsPerMonth',
            _ => null,
          };
    if (feature == 'videoPostsPerMonth') return _videoLimit();
    return feature == null || !_p.reached.contains(feature) ? null : _limitReached(feature);
  }

  bool _isVideoUpload(http.Request r) => _body(r)['purpose'] == 'feed_video';

  /// 402 when my plan has no video posts left.
  http.Response? _videoLimit() {
    final limit = (_currentPlan['entitlements'] as Map)['videoPostsPerMonth'] as int?;
    return limit == null || _p.videosUsed < limit ? null : _limitReached('videoPostsPerMonth', used: _p.videosUsed);
  }

  http.Response _limitReached(String feature, {int? used}) {
    final plan = _currentPlan;
    final limit = (plan['entitlements'] as Map)[feature] ?? 3;
    return _err(402, 'PLAN_LIMIT_REACHED', 'You\'ve reached your plan\'s limit. Upgrade your plan to do more.', details: {
      'feature': feature,
      'limit': limit,
      'used': used ?? limit,
      'resetsAt': feature.endsWith('PerMonth') ? _nextMonth : null,
      'plan': {'id': plan['id'], 'name': plan['name']},
      'upgrade': {'plansPath': '/v1/plans'},
    });
  }

  http.Response _plansRoute(http.Request r, List<String> p) {
    if (p.length == 2 && r.method == 'GET') return _json(200, {'items': _myPlans, 'nextCursor': null});
    if (p.length == 3 && p[2] == 'me' && r.method == 'GET') {
      final plan = _currentPlan;
      return _json(200, {
        'plan': plan,
        'subscription': plan['isFree'] == true ? null : {'id': 'sub-1', 'startsAt': _now(), 'validUntil': _p.validUntil, 'pricePaise': plan['pricePaise'], 'paidPaise': plan['pricePaise']},
        'usage': [
          for (final (i, e) in (plan['entitlements'] as Map).entries.indexed)
            if (e.key != 'creditsIncluded')
              {'feature': e.key, 'label': _labels[e.key], 'limit': e.value, 'used': e.key == 'videoPostsPerMonth' ? _p.videosUsed : (e.value == 0 ? 0 : i + 1), 'resetsAt': '${e.key}'.endsWith('PerMonth') ? _nextMonth : null},
        ],
      });
    }
    if (p.length == 4 && p[3] == 'coupon-check' && r.method == 'POST') {
      final plan = _myPlans.where((x) => x['id'] == p[2]).firstOrNull;
      return plan == null ? _notFound('Plan not found.') : _json(200, _quote(plan, '${_body(r)['code'] ?? ''}'));
    }
    return _notFound();
  }

  static const _labels = {
    'consultationRequestsPerMonth': 'Consultation requests a month',
    'openRequestsPerMonth': 'Open requests a month',
    'storageMb': 'Storage (MB)',
    'activeCasesMax': 'Active cases',
    'jobPostsPerMonth': 'Job posts a month',
    'proxyRequestsPerMonth': 'Proxy requests a month',
    'videoPostsPerMonth': 'Video posts a month',
  };

  Map<String, dynamic> _quote(Map<String, dynamic> plan, String raw) {
    if (plan['isFree'] == true) throw _Bad(_err(422, 'PLAN_NOT_FOR_SALE', 'The Free plan can\'t be bought.'));
    final code = raw.trim().toUpperCase();
    if (code.isEmpty) throw _Bad(_invalid([('code', 'Enter a code.')]));
    final price = int.parse('${plan['pricePaise']}');
    final off = switch (code) { 'LAUNCH20' => price ~/ 5, 'FREEMONTH' => price, _ => null };
    final problem = switch (code) {
      'SOON' => 'COUPON_NOT_STARTED',
      'OLD' => 'COUPON_EXPIRED',
      'OTHERPLAN' => 'COUPON_NOT_FOR_PLAN',
      'GONE' => 'COUPON_USED_UP',
      'MINE' => 'COUPON_ALREADY_USED',
      _ => off == null ? 'COUPON_INVALID' : (_p.usedCoupons.contains(code) ? 'COUPON_ALREADY_USED' : null),
    };
    if (problem != null) throw _Bad(_err(422, problem, 'This coupon can\'t be used.'));
    return {'planId': plan['id'], 'couponCode': code, 'originalPaise': '$price', 'discountPaise': '$off', 'finalPaise': '${price - off!}', 'currency': 'INR'};
  }

  void _grant(Map<String, dynamic> o) {
    o.addAll({'status': 'granted', 'grantedAt': _now()});
    if (o['couponCode'] != null) _p.usedCoupons.add('${o['couponCode']}');
    _p.planId = '${o['planId']}';
    _p.validUntil = DateTime.now().toUtc().add(const Duration(days: 30)).toIso8601String();
  }

  http.Response _ordersRoute(http.Request r, List<String> p) {
    if (p.length == 3 && r.method == 'POST') {
      if (r.headers['Idempotency-Key'] == null) return _invalid([('Idempotency-Key', 'Required')]);
      final b = _body(r);
      final plan = _myPlans.where((x) => x['id'] == b['planId']).firstOrNull;
      if (plan == null) return _notFound('Plan not found.');
      if (plan['isFree'] == true) return _err(422, 'PLAN_NOT_FOR_SALE', 'The Free plan can\'t be bought.');
      if (_currentPlan['isFree'] != true) return _err(409, 'SUBSCRIPTION_ACTIVE', 'You already have an active plan.');
      final q = b['couponCode'] == null ? null : _quote(plan, '${b['couponCode']}');
      final amount = '${q?['finalPaise'] ?? plan['pricePaise']}';
      final free = amount == '0';
      if (!free && !_p.paymentsOn) return _err(422, 'PAYMENTS_NOT_ENABLED', 'Online payments aren\'t available yet.');
      final o = <String, dynamic>{
        'id': _id('order'), 'planId': plan['id'], 'planName': plan['name'], 'status': 'created', 'pricePaise': plan['pricePaise'], 'discountPaise': q?['discountPaise'] ?? '0',
        'amountPaise': amount, 'currency': 'INR', 'couponCode': q?['couponCode'], 'provider': free ? 'none' : 'razorpay',
        'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 30)).toIso8601String(), 'paidAt': null, 'grantedAt': null, 'refundedAt': null, 'createdAt': _now(),
      };
      _p.orders['${o['id']}'] = o;
      if (free) _grant(o);
      return _json(201, {
        'order': o,
        'checkout': free ? null : {'provider': 'razorpay', 'keyId': 'rzp_test_demo', 'orderId': 'rzp-${o['id']}', 'amountPaise': amount, 'currency': 'INR', 'name': 'Advo360', 'description': plan['name']},
      });
    }
    final o = p.length > 3 ? _p.orders[p[3]] : null;
    if (o == null) return _notFound('Order not found.');
    if (p.length == 4 && r.method == 'GET') {
      if (_p.webhook == 'granted') {
        _grant(o);
      } else if (_p.webhook != null) {
        o['status'] = _p.webhook;
      }
      return _json(200, o);
    }
    if (p.length == 5 && p[4] == 'verify' && r.method == 'POST') {
      final b = _body(r);
      final ok = b['razorpayOrderId'] == 'rzp-${o['id']}' && b['razorpayPaymentId'] != null && b['razorpaySignature'] != null;
      if (!ok || _p.verifyFails) return _err(422, 'PAYMENT_SIGNATURE_INVALID', 'We couldn\'t confirm this payment.');
      _grant(o);
      return _json(200, o);
    }
    return _notFound();
  }
}
