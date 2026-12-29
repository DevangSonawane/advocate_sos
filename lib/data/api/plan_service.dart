import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../state/session.dart';
import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import 'json.dart';
import 'submit_keys.dart';

/// Plain words for the limits in `entitlements` (guide M22 §3.2).
const planFeatureLabels = <String, String>{
  'consultationRequestsPerMonth': 'Consultation requests a month',
  'openRequestsPerMonth': 'Open requests a month',
  'storageMb': 'Storage (MB)',
  'activeCasesMax': 'Active cases',
  'jobPostsPerMonth': 'Job posts a month',
  'proxyRequestsPerMonth': 'Proxy requests a month',
  videoPostsFeature: 'Video posts a month',
  // Court data (M17)
  'linkedCourtCasesMax': 'Cases linked to court data',
  'courtRefreshesPerMonth': 'Court data refreshes a month',
  'courtOrderDownloadsPerMonth': 'Court order downloads a month',
  'courtCaseSearchesPerMonth': 'Court case searches a month',
  'actSectionLookupsPerMonth': 'Act section lookups a month',
  'orderAiSummariesPerMonth': 'AI order summaries a month',
  'firPdfDownloadsPerMonth': 'FIR copies a month',
};

const videoPostsFeature = 'videoPostsPerMonth';

/// Always 0: never shown.
const _hiddenFeatures = {'creditsIncluded'};

/// Money comes as a string of paise (`"19900"`).
int _paise(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

/// "someNewLimit" → "Some new limit", for a key this version doesn't know.
String _words(String key) {
  final s = key.replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}').trim();
  return s.isEmpty ? key : s[0].toUpperCase() + s.substring(1);
}

String planFeatureLabel(String key) => planFeatureLabels[key] ?? _words(key);

/// A plan as the admin set it up. Names, prices and limits are never
/// hard-coded in the app.
class Plan {
  const Plan({required this.id, required this.name, this.description, required this.pricePaise, required this.billingPeriod, this.entitlements = const {}, required this.isFree});
  final String id;
  final String name;
  final String? description;
  final int pricePaise;

  /// monthly | yearly | one_time
  final String billingPeriod;

  /// Feature key → limit. null = unlimited, 0 = not included.
  final Map<String, Object?> entitlements;
  final bool isFree;

  /// Its name already says the price.
  bool get namedFree => isFree && name.trim().toLowerCase() == 'free';

  /// "/ month", "/ year", "one-time".
  String get period => switch (billingPeriod) { 'monthly' => '/ month', 'yearly' => '/ year', 'one_time' => 'one-time', _ => '' };

  /// Label and value ("20", "Unlimited", "Not included") of every limit.
  List<(String, String)> get features => [
        for (final e in entitlements.entries)
          if (!_hiddenFeatures.contains(e.key)) (planFeatureLabel(e.key), limitText(e.value)),
      ];

  static String limitText(Object? v) => switch (v) { null => 'Unlimited', 0 || false => 'Not included', true => 'Included', _ => '$v' };

  factory Plan.fromJson(Map<String, dynamic> j) => Plan(
        id: '${j['id']}',
        name: jStr(j['name']) ?? 'Plan',
        description: jStr(j['description']),
        pricePaise: _paise(j['pricePaise']),
        billingPeriod: '${j['billingPeriod'] ?? ''}',
        entitlements: jMap(j['entitlements']) ?? const {},
        isFree: j['isFree'] == true,
      );
}

/// How much of one limit is used.
class PlanUsage {
  const PlanUsage({required this.feature, required this.label, this.limit, required this.used, this.resetsAt});
  final String feature;
  final String label;

  /// null = unlimited.
  final int? limit;
  final int used;

  /// null for limits that don't reset (storage, active cases).
  final DateTime? resetsAt;

  bool get included => limit != 0;
  bool get usedUp => limit != null && used >= limit!;

  factory PlanUsage.fromJson(Map<String, dynamic> j) => PlanUsage(
        feature: '${j['feature']}',
        label: jStr(j['label']) ?? planFeatureLabel('${j['feature']}'),
        limit: jInt(j['limit']),
        used: jInt(j['used']) ?? 0,
        resetsAt: jTime(j['resetsAt']),
      );
}

/// `GET /v1/plans/me`.
class MyPlan {
  const MyPlan({required this.plan, required this.paid, this.validUntil, this.usage = const []});
  final Plan plan;

  /// There is a subscription; false = on Free.
  final bool paid;

  /// null with [paid] = a one-time plan with no end date.
  final DateTime? validUntil;
  final List<PlanUsage> usage;

  /// Video posts; a plan that doesn't name them doesn't have them.
  PlanUsage get videoPosts =>
      usage.where((u) => u.feature == videoPostsFeature).firstOrNull ?? PlanUsage(feature: videoPostsFeature, label: planFeatureLabel(videoPostsFeature), limit: 0, used: 0);

  factory MyPlan.fromJson(Map<String, dynamic> j) {
    final sub = jMap(j['subscription']);
    return MyPlan(
      plan: Plan.fromJson(jMap(j['plan']) ?? const {}),
      paid: sub != null,
      validUntil: jTime(sub?['validUntil']),
      usage: [
        for (final u in jItems(j, 'usage'))
          if (!_hiddenFeatures.contains(u['feature'])) PlanUsage.fromJson(u),
      ],
    );
  }
}

/// A price worked out by the server for a coupon.
class PlanQuote {
  const PlanQuote({required this.planId, required this.couponCode, required this.originalPaise, required this.discountPaise, required this.finalPaise});
  final String planId;
  final String couponCode;
  final int originalPaise;
  final int discountPaise;
  final int finalPaise;

  factory PlanQuote.fromJson(Map<String, dynamic> j) => PlanQuote(
        planId: '${j['planId']}',
        couponCode: '${j['couponCode']}',
        originalPaise: _paise(j['originalPaise']),
        discountPaise: _paise(j['discountPaise']),
        finalPaise: _paise(j['finalPaise']),
      );
}

class PlanOrder {
  const PlanOrder({required this.id, required this.planId, required this.planName, required this.status, required this.amountPaise, this.couponCode, this.expiresAt});
  final String id;
  final String planId;
  final String planName;

  /// created | paid | granted | failed | expired | refunded
  final String status;
  final int amountPaise;
  final String? couponCode;
  final DateTime? expiresAt;

  /// The plan is active.
  bool get granted => status == 'granted';

  /// Nothing more will happen to it. `failed` isn't final: paying again works.
  bool get isFinal => granted || status == 'expired' || status == 'refunded';

  /// Checkout can be opened (again) for it.
  bool get payable => (status == 'created' || status == 'failed') && (expiresAt == null || expiresAt!.isAfter(DateTime.now()));

  factory PlanOrder.fromJson(Map<String, dynamic> j) => PlanOrder(
        id: '${j['id']}',
        planId: '${j['planId']}',
        planName: jStr(j['planName']) ?? 'Your plan',
        status: '${j['status']}',
        amountPaise: _paise(j['amountPaise']),
        couponCode: jStr(j['couponCode']),
        expiresAt: jTime(j['expiresAt']),
      );
}

/// What Razorpay Checkout opens with. The key is always the server's.
class CheckoutInfo {
  const CheckoutInfo({required this.keyId, required this.orderId, required this.amountPaise, required this.currency, required this.name, required this.description});
  final String keyId;

  /// Razorpay's order id, not ours.
  final String orderId;
  final int amountPaise;
  final String currency;
  final String name;
  final String description;

  static CheckoutInfo? fromJson(Object? v) {
    final j = jMap(v);
    return j == null
        ? null
        : CheckoutInfo(
            keyId: '${j['keyId']}',
            orderId: '${j['orderId']}',
            amountPaise: _paise(j['amountPaise']),
            currency: jStr(j['currency']) ?? 'INR',
            name: jStr(j['name']) ?? 'Advo360',
            description: jStr(j['description']) ?? '',
          );
  }
}

/// An order whose payment isn't settled, kept on the phone so it can be
/// followed up after the app was closed.
class PendingOrder {
  const PendingOrder({required this.orderId, required this.userId, required this.awaiting});
  final String orderId;
  final String userId;

  /// Checkout was opened and no answer came back yet, so money may have moved.
  final bool awaiting;
}

/// Module 22: plans, coupons and payments.
class PlanService extends ChangeNotifier {
  PlanService._();
  static final instance = PlanService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  static const _orders = '/v1/payments/orders';
  static const _storage = FlutterSecureStorage();
  static const _kPending = 'plans.pendingOrder';
  final _keys = SubmitKeys();

  /// The latest `GET /v1/plans/me`; null until the first answer.
  MyPlan? mine;

  /// Sign-out: the next account must not see this plan.
  void clear() {
    mine = null;
    notifyListeners();
  }

  /// Active plans for my role, in the admin's order. No pages.
  Future<List<Plan>> plans() async => [for (final i in jItems(await api.get('/v1/plans'))) Plan.fromJson(i)];

  Future<MyPlan> loadMine() async {
    final m = mine = MyPlan.fromJson((await api.get('/v1/plans/me'))!);
    notifyListeners();
    return m;
  }

  Future<void> refreshQuietly() async {
    try {
      await loadMine();
    } catch (_) {}
  }

  /// Uses nothing up. 422 `COUPON_*`.
  Future<PlanQuote> checkCoupon(String planId, String code) async => PlanQuote.fromJson((await api.post('/v1/plans/$planId/coupon-check', auth: true, body: {'code': code.trim()}))!);

  /// A new `Idempotency-Key` per tap; a tap that got no answer keeps its key,
  /// so trying again can't make a second order. `PAYMENT_PROVIDER_ERROR` is
  /// an answer: trying again starts afresh.
  Future<({PlanOrder order, CheckoutInfo? checkout})> createOrder(String planId, {String? couponCode}) {
    final body = {'planId': planId, 'couponCode': ?trimmed(couponCode)};
    return _keys.run('order', body, endsOn: const {'PAYMENT_PROVIDER_ERROR'}, (k) async {
      final j = (await api.create(_orders, body: body, key: k))!;
      return (order: PlanOrder.fromJson(jMap(j['order'])!), checkout: CheckoutInfo.fromJson(j['checkout']));
    });
  }

  Future<PlanOrder> order(String id) async => PlanOrder.fromJson((await api.get('$_orders/$id'))!);

  /// [id] is our order's id. The three values are all the app ever sends
  /// about a payment.
  Future<PlanOrder> verify(String id, {required String orderId, required String paymentId, required String signature}) async =>
      PlanOrder.fromJson((await api.post('$_orders/$id/verify', auth: true, body: {'razorpayOrderId': orderId, 'razorpayPaymentId': paymentId, 'razorpaySignature': signature}))!);

  /// Asks for the order every 3 s for up to 60 s, until it is settled.
  /// Returns the last answer, or null when there was none. Stops early once
  /// [stop] says so.
  Future<PlanOrder?> poll(String id, {bool Function()? stop}) async {
    PlanOrder? last;
    var over = false;
    final limit = Timer(const Duration(seconds: 60), () => over = true);
    try {
      while (!over && !(stop?.call() ?? false)) {
        try {
          last = await order(id);
          if (last.isFinal) break;
        } on ApiException catch (e) {
          // Not mine, or signed out: asking again won't help.
          if (e.status == 404 || e.status == 401 || e.status == 403) break;
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    } finally {
      limit.cancel();
    }
    return last;
  }

  // ---- the unsettled order, kept on the phone ----

  static String get _me => Session.instance.user?.id ?? '';

  Future<void> savePending(String orderId, {required bool awaiting}) async {
    try {
      await _storage.write(key: _kPending, value: jsonEncode({'orderId': orderId, 'userId': _me, 'awaiting': awaiting}));
    } catch (_) {}
  }

  /// Mine only; another account's order is left alone.
  Future<PendingOrder?> pending() async {
    try {
      final j = jMap(jsonDecode(await _storage.read(key: _kPending) ?? 'null'));
      if (j == null || j['userId'] != _me) return null;
      return PendingOrder(orderId: '${j['orderId']}', userId: _me, awaiting: j['awaiting'] == true);
    } catch (_) {
      return null;
    }
  }

  /// Forgets [orderId]; a newer order stays.
  Future<void> clearPending(String orderId) async {
    try {
      if ((await pending())?.orderId == orderId) await _storage.delete(key: _kPending);
    } catch (_) {}
  }
}
