// Module 22: plans, coupons, Razorpay and plan limits, against the demo
// backend and a stand-in for Razorpay Checkout.
import 'dart:convert';
import 'dart:io';

import 'package:advocate_sos/core/ui.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/demo_backend.dart';
import 'package:advocate_sos/data/api/plan_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/features/cases/case_form_screen.dart';
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/plans/my_plan_screen.dart';
import 'package:advocate_sos/features/plans/plan_checkout_screen.dart';
import 'package:advocate_sos/features/plans/plan_limit_sheet.dart';
import 'package:advocate_sos/features/plans/plan_widgets.dart';
import 'package:advocate_sos/features/plans/plans_screen.dart';
import 'package:advocate_sos/services/payment_recovery.dart';
import 'package:advocate_sos/services/payment_sheet.dart';
import 'package:advocate_sos/state/nav.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final demo = DemoBackend.instance;
final svc = PlanService.instance;

Matcher apiError(String code) => throwsA(isA<ApiException>().having((e) => e.code, 'code', code));

Future<void> settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Lets toasts run out, so no timer is left at the end of a test.
Future<void> drain(WidgetTester t) async {
  await t.pump(const Duration(seconds: 8));
  await t.pump(const Duration(seconds: 1));
}

Widget app(Widget home) => MaterialApp(navigatorKey: navigatorKey, home: home);

Future<Plan> basic() async => (await svc.plans()).firstWhere((p) => p.id == 'plan-c-basic');

int posts(String path) => demo.log.where((l) => l == 'POST $path').length;
int orderGets() => demo.log.where((l) => l.startsWith('GET /v1/payments/orders/')).length;

/// Answers like a payment that went through.
Future<PaymentOutcome> paid(CheckoutInfo c, AppUser? u) async => PaymentSent(orderId: c.orderId, paymentId: 'pay_1', signature: 'sig');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    demo.reset();
    svc.clear();
    svc.apiOverride = null;
    PaymentSheet.open = paid;
    PaymentRecovery.instance.checkoutOpen = false;
    Session.instance.setRole(Role.client);
  });
  tearDown(() {
    PaymentSheet.open = PaymentSheet.razorpay;
    Session.instance.setRole(Role.advocate);
  });

  Future<void> openCheckout(WidgetTester t) async {
    await t.pumpWidget(app(PlanCheckoutScreen(plan: await basic())));
    await settle(t, 3);
  }

  Future<void> coupon(WidgetTester t, String code) async {
    await t.enterText(find.byType(TextFormField), code);
    await t.tap(find.text('Apply'));
    await settle(t, 4);
  }

  group('The guide\'s JSON', () {
    /// Answers every call with [body]; remembers the requests.
    (ApiClient, List<http.Request>) fake(Object Function(http.Request r) body, {int status = 200}) {
      final seen = <http.Request>[];
      final api = ApiClient(
        tokens: TokenStore()
          ..accessToken = 'a'
          ..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://x',
        client: MockClient((r) async {
          seen.add(r);
          return http.Response(jsonEncode(body(r)), status, headers: {'content-type': 'application/json'});
        }),
      );
      return (api, seen);
    }

    final order = {
      'id': 'o1', 'planId': 'p2', 'planName': 'Basic', 'status': 'created', 'pricePaise': '19900', 'discountPaise': '3980', 'amountPaise': '15920', 'currency': 'INR', 'couponCode': 'LAUNCH20',
      'provider': 'razorpay', 'expiresAt': '2099-12-22T10:30:00.000Z', 'paidAt': null, 'grantedAt': null, 'refundedAt': null, 'createdAt': '2026-12-22T10:00:00.000Z',
    };

    test('plan: paise strings, periods, unlimited, not included, credits hidden', () {
      Plan plan(String period) => Plan.fromJson({
            'id': 'p', 'name': 'Basic', 'pricePaise': '19900', 'billingPeriod': period, 'isFree': false,
            'entitlements': {'consultationRequestsPerMonth': 20, 'openRequestsPerMonth': 0, 'storageMb': null, 'creditsIncluded': 0},
          });
      expect(planPrice(plan('monthly')), '₹199');
      expect([for (final x in ['monthly', 'yearly', 'one_time']) plan(x).period], ['/ month', '/ year', 'one-time']);
      expect(plan('monthly').features, [('Consultation requests a month', '20'), ('Open requests a month', 'Not included'), ('Storage (MB)', 'Unlimited')]);
      expect(Fmt.price(15920), '₹159.20');
    });

    test('create order sends the plan, the coupon and a UUID key; checkout comes from the server', () async {
      final (api, seen) = fake((_) => {
            'order': order,
            'checkout': {'provider': 'razorpay', 'keyId': 'rzp_test_EXAMPLEKEY', 'orderId': 'order_ExampleOrder01', 'amountPaise': '15920', 'currency': 'INR', 'name': 'Advo360', 'description': 'Basic'},
          }, status: 201);
      svc.apiOverride = api;
      final r = await svc.createOrder('p2', couponCode: 'LAUNCH20');
      expect(jsonDecode(seen.single.body), {'planId': 'p2', 'couponCode': 'LAUNCH20'});
      expect(seen.single.headers['Idempotency-Key'], matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(r.order.payable, isTrue);
      const user = AppUser(id: 'u', role: Role.client, fullName: 'Kunal', email: 'k@example.com', phone: '+919822041187');
      expect(PaymentSheet.options(r.checkout!, user), {
        'key': 'rzp_test_EXAMPLEKEY', 'order_id': 'order_ExampleOrder01', 'amount': 15920, 'currency': 'INR', 'name': 'Advo360', 'description': 'Basic',
        'prefill': {'name': 'Kunal', 'email': 'k@example.com', 'contact': '+919822041187'},
      });
    });

    test('verify sends exactly the three values to our order id', () async {
      final (api, seen) = fake((_) => {...order, 'status': 'granted'});
      svc.apiOverride = api;
      expect((await svc.verify('o1', orderId: 'order_1', paymentId: 'pay_1', signature: 's')).granted, isTrue);
      expect(seen.single.url.path, '/v1/payments/orders/o1/verify');
      expect(jsonDecode(seen.single.body), {'razorpayOrderId': 'order_1', 'razorpayPaymentId': 'pay_1', 'razorpaySignature': 's'});
    });

    test('a tap that got no answer keeps its key; a definite answer ends it', () async {
      final keys = <String?>[];
      var mode = 'offline';
      svc.apiOverride = ApiClient(
        tokens: TokenStore()
          ..accessToken = 'a'
          ..accessExpiresAt = DateTime(2100),
        baseUrl: 'https://x',
        client: MockClient((r) async {
          keys.add(r.headers['Idempotency-Key']);
          if (mode == 'offline') throw const SocketException('offline');
          if (mode == 'busy') return http.Response('{"error":{"code":"PAYMENT_PROVIDER_ERROR","message":"x"}}', 502);
          return http.Response(jsonEncode({'order': order, 'checkout': null}), 201);
        }),
      );
      await expectLater(svc.createOrder('p2'), apiError('NETWORK'));
      mode = 'busy';
      await expectLater(svc.createOrder('p2'), apiError('PAYMENT_PROVIDER_ERROR'));
      expect(keys.toSet(), hasLength(1), reason: 'the same tap, tried again');
      mode = 'ok';
      await svc.createOrder('p2');
      await svc.createOrder('p2');
      expect(keys.toSet(), hasLength(3), reason: 'a new key for each new tap');
    });

    test('replaying a key on the server makes one order', () async {
      demo.paymentsOn = true;
      await demo.api.create('/v1/payments/orders', body: {'planId': 'plan-c-basic'}, key: 'k');
      await demo.api.create('/v1/payments/orders', body: {'planId': 'plan-c-basic'}, key: 'k');
      expect(demo.orderCount, 1);
    });

    test('every error of the guide has its text', () {
      String text(String code, {int status = 422, Map<String, dynamic>? details}) => planErrorText(ApiException(code, 'server', status: status, details: details));
      expect({for (final c in ['COUPON_INVALID', 'COUPON_NOT_STARTED', 'COUPON_EXPIRED', 'COUPON_NOT_FOR_PLAN', 'COUPON_USED_UP', 'COUPON_ALREADY_USED', 'PAYMENTS_NOT_ENABLED', 'PAYMENT_SIGNATURE_INVALID', 'PAYMENT_PROVIDER_ERROR', 'RATE_LIMITED']) c: text(c)}, {
        'COUPON_INVALID': 'This coupon code isn\'t valid.',
        'COUPON_NOT_STARTED': 'This coupon can\'t be used yet.',
        'COUPON_EXPIRED': 'This coupon has expired.',
        'COUPON_NOT_FOR_PLAN': 'This coupon doesn\'t apply to this plan.',
        'COUPON_USED_UP': 'This coupon has been fully used.',
        'COUPON_ALREADY_USED': 'You\'ve already used this coupon.',
        'PAYMENTS_NOT_ENABLED': 'Payments coming soon',
        'PAYMENT_SIGNATURE_INVALID': 'We couldn\'t confirm this payment. If money was taken, it is refunded automatically.',
        'PAYMENT_PROVIDER_ERROR': 'Payment service busy, try again.',
        'RATE_LIMITED': 'Please wait a moment.',
      });
      expect(text('SUBSCRIPTION_ACTIVE', status: 409, details: {'validUntil': '2027-01-22T10:00:00.000Z'}), 'You already have an active plan until 22 Jan 2027.');
      expect(text('FORBIDDEN', status: 403), 'Something went wrong. Try again.');
    });
  });

  group('Plans screen', () {
    testWidgets('only my role\'s plans, in order; no Buy on Free', (t) async {
      await t.pumpWidget(app(const PlansScreen()));
      await settle(t);
      expect(find.text('Basic'), findsOneWidget);
      expect(find.text('Professional'), findsNothing);
      expect(t.getTopLeft(find.text('Basic')).dy, greaterThan(t.getTopLeft(find.text('Free').first).dy));
      expect(find.text('₹199 / month', findRichText: true), findsOneWidget);
      expect(find.text('Unlimited'), findsOneWidget);
      expect(find.textContaining('redits'), findsNothing);
      expect(find.text('Your plan'), findsOneWidget);
      expect(find.text('Buy'), findsOneWidget);
    });

    testWidgets('no Buy on the plan I have; 0 is "Not included"', (t) async {
      Session.instance.setRole(Role.advocate);
      demo.subscribe('plan-a-pro', validUntil: '2027-01-22T10:00:00.000Z');
      t.view.physicalSize = const Size(1200, 6000);
      addTearDown(t.view.reset);
      await t.pumpWidget(app(const PlansScreen()));
      await settle(t);
      expect(find.text('Not included'), findsOneWidget);
      expect(find.text('Buy'), findsOneWidget, reason: 'only the yearly plan');
    });
  });

  group('My plan', () {
    testWidgets('Free', (t) async {
      await t.pumpWidget(app(const MyPlanScreen()));
      await settle(t);
      expect(find.text('Included with your account'), findsOneWidget);
      expect(find.textContaining('Valid until'), findsNothing);
      expect(find.textContaining(RegExp(r'^1 of 3 used · resets 1 [A-Z][a-z]{2}$')), findsOneWidget);
      expect(find.text('3 of 200 used'), findsOneWidget);
    });

    testWidgets('a row without a bar lines up with the others', (t) async {
      Session.instance.setRole(Role.advocate);
      await t.pumpWidget(app(const MyPlanScreen()));
      await settle(t);
      expect(find.text('Not included'), findsOneWidget);
      expect(t.getTopLeft(find.text('Job posts a month')).dx, t.getTopLeft(find.text('Active cases')).dx);
      expect(find.text('Free'), findsOneWidget, reason: 'not once as the name and again as the price');
    });

    testWidgets('paid, with an end date and an unlimited row', (t) async {
      demo.subscribe('plan-c-basic', validUntil: '2027-01-22T10:00:00.000Z');
      await t.pumpWidget(app(const MyPlanScreen()));
      await settle(t);
      expect(find.text('Valid until 22 Jan 2027'), findsOneWidget);
      expect(find.text('Unlimited'), findsOneWidget);
    });

    testWidgets('one-time plan has no end date', (t) async {
      demo.subscribe('plan-c-basic');
      await t.pumpWidget(app(const MyPlanScreen()));
      await settle(t);
      expect(find.text('No end date'), findsOneWidget);
    });
  });

  group('Coupon', () {
    testWidgets('lower case works and shows the saving; Remove goes back', (t) async {
      await openCheckout(t);
      await coupon(t, 'launch20');
      expect(find.text('₹159.20'), findsOneWidget);
      expect(find.text('₹199'), findsOneWidget);
      expect(find.text('You save ₹39.80'), findsOneWidget);
      expect(find.text('Pay ₹159.20'), findsOneWidget);
      await t.tap(find.text('Remove'));
      await settle(t, 3);
      expect(find.text('Pay ₹199'), findsOneWidget);
    });

    testWidgets('each refusal shows its text at the field', (t) async {
      await openCheckout(t);
      for (final (code, text) in [
        ('NOPE', 'This coupon code isn\'t valid.'),
        ('SOON', 'This coupon can\'t be used yet.'),
        ('OLD', 'This coupon has expired.'),
        ('OTHERPLAN', 'This coupon doesn\'t apply to this plan.'),
        ('GONE', 'This coupon has been fully used.'),
        ('MINE', 'You\'ve already used this coupon.'),
      ]) {
        await coupon(t, code);
        expect(find.text(text), findsOneWidget, reason: code);
      }
    });

    testWidgets('a typed code is applied before paying, not skipped', (t) async {
      demo.paymentsOn = true;
      await openCheckout(t);
      await t.enterText(find.byType(TextFormField), 'LAUNCH20');
      await t.pump();
      await t.tap(find.text('Pay ₹199'));
      await settle(t, 4);
      expect(demo.orderCount, 0);
      expect(find.text('Pay ₹159.20'), findsOneWidget);
      await drain(t);
    });

    testWidgets('100% off never opens Razorpay', (t) async {
      PaymentSheet.open = (_, _) => fail('Razorpay opened');
      await openCheckout(t);
      await coupon(t, 'FREEMONTH');
      await t.tap(find.text('Activate plan'));
      await settle(t);
      expect(find.text('Plan activated'), findsOneWidget);
      expect(svc.mine!.plan.name, 'Basic');
    });
  });

  group('Paying', () {
    testWidgets('payments off: "Payments coming soon"', (t) async {
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(find.text('Payments coming soon'), findsOneWidget);
    });

    testWidgets('success is shown only after the server grants', (t) async {
      demo.paymentsOn = true;
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(demo.log.where((l) => l.endsWith('/verify')), hasLength(1));
      expect(find.text('Payment successful'), findsOneWidget);
      expect(svc.mine!.paid, isTrue);
      expect(await svc.pending(), isNull);
    });

    testWidgets('verify refused: says so, polls every 3 s for a minute, then waits without a Pay button', (t) async {
      demo
        ..paymentsOn = true
        ..verifyFails = true;
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t, 5);
      expect(find.textContaining('We couldn\'t confirm this payment.'), findsOneWidget);
      expect(find.text('Payment successful'), findsNothing);
      for (var i = 0; i < 62; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      expect(orderGets(), inInclusiveRange(19, 21));
      expect(find.text('Not confirmed yet'), findsOneWidget);
      expect(find.textContaining('Pay ₹'), findsNothing);
      // Razorpay tells the server meanwhile.
      demo.webhook = 'granted';
      await t.tap(find.text('Check again'));
      await settle(t);
      expect(find.text('Payment successful'), findsOneWidget);
    });

    testWidgets('cancelled, then paid with the same order', (t) async {
      demo.paymentsOn = true;
      PaymentSheet.open = (_, _) async => const PaymentCancelled();
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(find.text('Payment cancelled.'), findsOneWidget);
      PaymentSheet.open = paid;
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(find.text('Payment successful'), findsOneWidget);
      expect(demo.orderCount, 1);
    });

    testWidgets('failed shows the failure text and Pay stays', (t) async {
      demo.paymentsOn = true;
      PaymentSheet.open = (_, _) async => const PaymentFailed();
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(find.text('Payment failed. No money was taken; if it was, it is refunded by your bank automatically.'), findsOneWidget);
      expect(find.text('Pay ₹199'), findsOneWidget);
    });

    testWidgets('an expired order starts a new one', (t) async {
      demo.paymentsOn = true;
      PaymentSheet.open = (_, _) async => const PaymentCancelled();
      demo.webhook = 'expired';
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      demo.webhook = null;
      PaymentSheet.open = paid;
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(demo.orderCount, 2);
      expect(find.text('Payment successful'), findsOneWidget);
    });

    testWidgets('already on a paid plan', (t) async {
      demo
        ..paymentsOn = true
        ..subscribe('plan-c-basic', validUntil: '2027-01-22T10:00:00.000Z');
      await openCheckout(t);
      await t.tap(find.text('Pay ₹199'));
      await settle(t);
      expect(find.text('You already have an active plan until 22 Jan 2027.'), findsOneWidget);
    });
  });

  group('App closed during payment', () {
    Future<String> cutShort() async {
      demo.paymentsOn = true;
      final r = await svc.createOrder('plan-c-basic');
      await svc.savePending(r.order.id, awaiting: true);
      return r.order.id;
    }

    testWidgets('on return the order is polled until granted and the plan shows', (t) async {
      await t.pumpWidget(app(const MyPlanScreen()));
      await settle(t);
      await cutShort();
      PaymentRecovery.instance.check();
      await settle(t, 40);
      expect(orderGets(), greaterThan(1));
      demo.webhook = 'granted';
      await settle(t, 40);
      expect(find.text('Payment successful. Basic is active.'), findsOneWidget);
      expect(find.text('Basic'), findsOneWidget);
      expect(await svc.pending(), isNull);
      await drain(t);
    });

    testWidgets('stays out of the way while checkout is open, and of other accounts', (t) async {
      final id = await cutShort();
      PaymentRecovery.instance.checkoutOpen = true;
      await PaymentRecovery.instance.check();
      PaymentRecovery.instance.checkoutOpen = false;
      expect(orderGets(), 0);
      Session.instance.setUser(const AppUser(id: 'someone', role: Role.client, fullName: 'Else'));
      addTearDown(() => Session.instance.setUser(null));
      expect(await svc.pending(), isNull);
      Session.instance.setUser(null);
      expect((await svc.pending())!.orderId, id);
    });
  });

  group('Razorpay plugin', () {
    const channel = MethodChannel('razorpay_flutter');
    const info = CheckoutInfo(keyId: 'rzp_test_x', orderId: 'order_1', amountPaise: 19900, currency: 'INR', name: 'Advo360', description: 'Basic');
    void answer(Object? Function(MethodCall c) f) {
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      m.setMockMethodCallHandler(channel, (c) async => f(c));
      addTearDown(() => m.setMockMethodCallHandler(channel, null));
    }

    test('success, cancel, failure and wallet are told apart', () async {
      Future<PaymentOutcome> run(Map<String, Object?> reply) {
        answer((c) => c.method == 'open' ? reply : null);
        return PaymentSheet.razorpay(info, null);
      }

      final ok = await run({'type': 0, 'data': {'razorpay_payment_id': 'pay_1', 'razorpay_order_id': 'order_1', 'razorpay_signature': 's'}});
      expect(ok, isA<PaymentSent>().having((s) => (s.orderId, s.paymentId, s.signature), 'values', ('order_1', 'pay_1', 's')));
      expect(await run({'type': 1, 'data': {'code': 2, 'message': 'x'}}), isA<PaymentCancelled>());
      expect(await run({'type': 1, 'data': {'code': 0, 'message': 'x'}}), isA<PaymentFailed>());
      expect(await run({'type': 2, 'data': {'external_wallet': 'paytm'}}), isA<PaymentUnknown>());
    });

    test('a left-over answer is not taken for this payment; a plugin error ends it', () async {
      var stale = true;
      answer((c) {
        if (c.method == 'open') return {'type': 1, 'data': {'code': 2, 'message': 'x'}};
        final r = stale ? {'type': 0, 'data': {'razorpay_payment_id': 'old', 'razorpay_order_id': 'old', 'razorpay_signature': 'old'}} : null;
        stale = false;
        return r;
      });
      expect(await PaymentSheet.razorpay(info, null), isA<PaymentCancelled>());
      answer((c) => c.method == 'open' ? throw PlatformException(code: 'x') : null);
      expect(await PaymentSheet.razorpay(info, null), isA<PaymentFailed>());
    });
  });

  group('Plan limits', () {
    test('all six actions answer 402 and get a sentence', () async {
      final want = {
        'consultationRequestsPerMonth': ('/v1/consultations', 'You\'ve used 3 of 3 consultation requests this month'),
        'openRequestsPerMonth': ('/v1/open-requests', 'You\'ve used 2 of 2 open requests this month'),
        'storageMb': ('/v1/files/uploads', 'You\'ve used 200 of 200 MB of storage'),
        'activeCasesMax': ('/v1/cases', 'You have 25 of 25 active cases'),
        'jobPostsPerMonth': ('/v1/jobs', 'Job posts aren\'t included in your plan'),
        'proxyRequestsPerMonth': ('/v1/proxy-requests', 'You\'ve used 5 of 5 proxy requests this month'),
      };
      for (final e in want.entries) {
        Session.instance.setRole(['consultationRequestsPerMonth', 'openRequestsPerMonth', 'storageMb'].contains(e.key) ? Role.client : Role.advocate);
        demo.reachLimit(e.key);
        try {
          await demo.api.post(e.value.$1, auth: true, body: const {});
          fail('no limit on ${e.key}');
        } on ApiException catch (x) {
          expect((x.status, x.code), (402, 'PLAN_LIMIT_REACHED'));
          expect(planLimitText(x), e.value.$2);
        }
      }
    });

    testWidgets('adding a case over the limit opens the sheet, and See plans the plans', (t) async {
      Session.instance.setRole(Role.advocate);
      demo.reachLimit('activeCasesMax');
      await t.pumpWidget(app(const CaseFormScreen()));
      await settle(t);
      await t.enterText(find.byType(TextFormField).first, 'State v. Pawar');
      await t.tap(find.text('Criminal').first);
      await t.pump();
      await t.tap(find.text('Save case'));
      await settle(t);
      expect(find.text('You have 25 of 25 active cases'), findsOneWidget);
      await t.tap(find.text('See plans'));
      await settle(t);
      expect(find.byType(PlansScreen), findsOneWidget);
      expect(posts('/v1/cases'), 1);
    });

    testWidgets('the sheet says when a monthly limit resets', (t) async {
      await t.pumpWidget(app(const Scaffold()));
      showApiError(
        t.element(find.byType(Scaffold)),
        ApiException('PLAN_LIMIT_REACHED', 'x', status: 402, details: {'feature': 'consultationRequestsPerMonth', 'limit': 3, 'used': 3, 'resetsAt': '2027-01-01T00:00:00.000Z', 'plan': {'id': 'p', 'name': 'Free'}}),
      );
      await settle(t);
      expect(find.text('You\'ve used 3 of 3 consultation requests this month'), findsOneWidget);
      expect(find.text('Resets on 1 Jan · Your plan: Free'), findsOneWidget);
    });
  });

  test('no SOS screen mentions plans, prices or upgrades', () {
    for (final f in Directory('lib/features/sos').listSync().whereType<File>()) {
      expect(f.readAsStringSync(), isNot(matches(RegExp('PlansScreen|MyPlan|PlanLimit|plans/|Premium'))), reason: f.path);
    }
  });

  test('nothing in the app hard-codes a Razorpay key', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => !f.path.contains('/demo_'))) {
      expect(f.readAsStringSync(), isNot(contains('rzp_')), reason: f.path);
    }
  });

  testWidgets('a chat still opens (its SOS branch has no upgrade sheet)', (t) async {
    Session.instance.setRole(Role.advocate);
    await t.pumpWidget(app(const ChatScreen(threadId: 'th-dir')));
    await settle(t);
    expect(find.byType(ChatScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await drain(t);
  });
}
