import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/plan_service.dart';
import '../../services/payment_recovery.dart';
import '../../services/payment_sheet.dart';
import '../../state/session.dart';
import 'my_plan_screen.dart';
import 'plan_widgets.dart';

enum _Step {
  /// Price, coupon and the Pay button.
  review,

  /// Money may have moved; waiting for the server.
  confirming,

  /// Still no answer after a minute. No Pay button, so nobody pays twice.
  pending,
  done,
}

/// Buy [plan]: coupon, order, Razorpay Checkout, and the server's
/// confirmation (guide M22 §2.3–2.6). The plan counts as bought only when the
/// server says `granted`.
class PlanCheckoutScreen extends StatefulWidget {
  const PlanCheckoutScreen({super.key, required this.plan});
  final Plan plan;
  @override
  State<PlanCheckoutScreen> createState() => _PlanCheckoutScreenState();
}

class _PlanCheckoutScreenState extends State<PlanCheckoutScreen> {
  final svc = PlanService.instance;
  final recovery = PaymentRecovery.instance;
  final coupon = TextEditingController();
  PlanQuote? quote;
  String? couponError;
  bool checking = false;

  _Step step = _Step.review;
  bool busy = false;

  /// Under the price: why it didn't go through.
  String? note;

  /// Kept, so paying again after a cancel uses the same order.
  PlanOrder? order;
  CheckoutInfo? checkout;

  /// Nothing was paid (a 100% coupon).
  bool free = false;

  Plan get plan => widget.plan;
  int get price => quote?.finalPaise ?? plan.pricePaise;

  @override
  void dispose() {
    coupon.dispose();
    super.dispose();
  }

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  // ---- coupon ----

  Future<bool> _apply() async {
    if (checking || coupon.text.trim().isEmpty) return false;
    FocusScope.of(context).unfocus();
    setState(() {
      checking = true;
      couponError = null;
      note = null;
    });
    try {
      final q = await svc.checkCoupon(plan.id, coupon.text);
      _set(() => quote = q);
      return true;
    } catch (e) {
      if (_gone(e)) return false;
      _set(() => couponError = planErrorText(e));
      return false;
    } finally {
      _set(() => checking = false);
    }
  }

  void _removeCoupon() => setState(() {
        quote = null;
        couponError = null;
        coupon.clear();
      });

  /// The plan was taken off sale: back to the list, which reloads.
  bool _gone(Object e) {
    if (e is! ApiException || (e.code != 'NOT_FOUND' && e.code != 'PLAN_NOT_FOR_SALE')) return false;
    if (mounted) {
      showToast(context, planErrorText(e), icon: LucideIcons.circleAlert);
      Navigator.of(context).pop();
    }
    return true;
  }

  // ---- paying ----

  Future<void> _pay() async {
    if (busy || checking) return;
    // A code typed but not applied: show the new price first.
    if (quote == null && coupon.text.trim().isNotEmpty) {
      if (await _apply() && mounted) showToast(context, 'Coupon applied. Check the price, then pay.');
      return;
    }
    recovery.checkoutOpen = true;
    setState(() {
      busy = true;
      note = null;
    });
    try {
      await _run();
    } catch (e) {
      await _orderFailed(e);
    } finally {
      recovery.checkoutOpen = false;
      _set(() => busy = false);
      // Left before the server answered: follow up in the background.
      if (!mounted) recovery.check();
    }
  }

  Future<void> _run() async {
    final code = quote?.couponCode;
    var o = order, c = checkout;
    if (o == null || c == null || !o.payable || o.couponCode != code) {
      var r = await svc.createOrder(plan.id, couponCode: code);
      // The answer to a tap from a while ago, whose order has lapsed since.
      if (!r.order.granted && !r.order.payable) r = await svc.createOrder(plan.id, couponCode: code);
      o = order = r.order;
      c = checkout = r.checkout;
    }
    if (o.granted) return _finish(o, free: c == null);
    if (c == null) return _confirm(o);
    if (!mounted) return;
    // The admin changed the price meanwhile.
    if (c.amountPaise != price && !await confirm(context, title: 'The price has changed', message: 'You\'ll pay ${Fmt.price(c.amountPaise)}.', action: 'Continue', destructive: false)) return;

    await svc.savePending(o.id, awaiting: true);
    final out = await PaymentSheet.open(c, Session.instance.user);
    switch (out) {
      case PaymentSent():
        await _confirm(o, sent: out);
      case PaymentUnknown():
        await _confirm(o);
      case PaymentCancelled():
        await _notPaid(o, 'Payment cancelled.');
      case PaymentFailed():
        await _notPaid(o, 'Payment failed. No money was taken; if it was, it is refunded by your bank automatically.');
    }
  }

  /// Checkout says it wasn't paid. The server may know better, so ask it once
  /// before Pay can be tapped again.
  Future<void> _notPaid(PlanOrder o, String text) async {
    _set(() => note = text);
    await svc.savePending(o.id, awaiting: false);
    try {
      final now = order = await svc.order(o.id).timeout(const Duration(seconds: 5));
      if (now.granted) return await _finish(now);
      if (now.status == 'paid') return await _confirm(now);
    } catch (_) {}
  }

  Future<void> _confirm(PlanOrder o, {PaymentSent? sent}) async {
    _set(() {
      step = _Step.confirming;
      note = null;
    });
    PlanOrder? now;
    String? problem;
    if (sent != null) {
      try {
        now = await svc.verify(o.id, orderId: sent.orderId, paymentId: sent.paymentId, signature: sent.signature);
      } catch (e) {
        // Timed out or refused: the order itself has the last word.
        if (e is ApiException && e.code == 'PAYMENT_SIGNATURE_INVALID') problem = planErrorText(e);
        _set(() => note = problem);
      }
    }
    if (now == null || !now.isFinal) now = await svc.poll(o.id, stop: () => !mounted) ?? now;
    if (now != null && now.granted) return _finish(now);
    if (now != null && now.isFinal) {
      await recovery.settle(now);
      final refunded = now.status == 'refunded';
      return _set(() {
        order = checkout = null;
        step = _Step.review;
        note = refunded ? 'This payment was refunded.' : 'This order has expired. Tap Pay to start a new one. If money was taken, it is refunded automatically.';
      });
    }
    _set(() {
      step = _Step.pending;
      note = problem;
    });
  }

  Future<void> _checkAgain() async {
    recovery.checkoutOpen = true;
    try {
      await _confirm(order!);
    } finally {
      recovery.checkoutOpen = false;
      if (!mounted) recovery.check();
    }
  }

  Future<void> _finish(PlanOrder o, {bool free = false}) async {
    await recovery.settle(o);
    _set(() {
      order = o;
      this.free = free;
      note = null;
      step = _Step.done;
    });
  }

  Future<void> _orderFailed(Object e) async {
    if (_gone(e)) return;
    if (e is ApiException && e.code.startsWith('COUPON_')) {
      return _set(() {
        quote = null;
        couponError = planErrorText(e);
      });
    }
    // For the date it is active until.
    if (e is ApiException && e.code == 'SUBSCRIPTION_ACTIVE') await svc.refreshQuietly();
    _set(() => note = planErrorText(e));
  }

  // ---- screen ----

  @override
  Widget build(BuildContext context) => switch (step) {
        _Step.review => _review(context),
        _Step.confirming => _message(
            icon: const SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.navy)),
            title: 'Confirming your payment',
            text: 'This can take up to a minute. Your plan starts as soon as it\'s confirmed.',
          ),
        _Step.pending => _message(
            icon: const IconTile(LucideIcons.clock, size: 64, radius: 32, bg: AppColors.amberSoft, fg: AppColors.amber),
            title: 'Not confirmed yet',
            text: 'Please don\'t pay again. We\'ll check again whenever you open the app, and your plan starts as soon as the payment is confirmed.',
            actions: [AppButton('Check again', onTap: _checkAgain), AppButton('Close', tone: ButtonTone.ghost, onTap: () => Navigator.of(context).pop())],
          ),
        _Step.done => _message(
            icon: const IconTile(LucideIcons.check, size: 64, radius: 32, bg: AppColors.greenSoft, fg: AppColors.green),
            title: free ? 'Plan activated' : 'Payment successful',
            text: switch (svc.mine?.validUntil) {
              final DateTime d when svc.mine!.plan.id == plan.id => '${order!.planName} is active until ${planDate(d)}.',
              _ => '${order!.planName} is active.',
            },
            actions: [
              AppButton('See my plan', onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const MyPlanScreen()))),
              AppButton('Done', tone: ButtonTone.ghost, onTap: () => Navigator.of(context).pop()),
            ],
          ),
      };

  Widget _message({required Widget icon, required String title, required String text, List<Widget> actions = const []}) => Scaffold(
        appBar: const TopBar(),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              icon,
              const SizedBox(height: Space.lg),
              Text(title, textAlign: TextAlign.center, style: AppText.h2),
              const SizedBox(height: 8),
              Text(text, textAlign: TextAlign.center, style: AppText.body),
              if (note != null) ...[const SizedBox(height: Space.lg), _note(note!)],
            ]),
          ),
        ),
        bottomNavigationBar: actions.isEmpty ? null : BottomActionBar(child: Column(mainAxisSize: MainAxisSize.min, children: actions)),
      );

  Widget _note(String t) => NoteBox(t, icon: LucideIcons.circleAlert, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft);

  Widget _review(BuildContext context) {
    final q = quote;
    return Scaffold(
      appBar: const TopBar(title: 'Buy a plan'),
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)),
        children: [
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(plan.name, style: AppText.title),
              const SizedBox(height: 6),
              PlanPrice(plan),
              if (plan.description != null) ...[const SizedBox(height: 6), Text(plan.description!, style: AppText.bodySm)],
              if (plan.features.isNotEmpty) ...[const SizedBox(height: Space.sm), const Divider(), const SizedBox(height: Space.xs), PlanFeatures(plan)],
            ]),
          ),
          const SizedBox(height: Space.lg),
          AppField(
            label: 'Coupon code (optional)',
            controller: coupon,
            enabled: q == null && !busy,
            error: couponError,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => couponError = null),
            onSubmitted: (_) => _apply(),
            suffix: q != null
                ? TextLink('Remove', onTap: busy ? null : _removeCoupon)
                : TextLink(checking ? 'Checking…' : 'Apply', onTap: busy ? null : _apply),
          ),
          const SizedBox(height: Space.lg),
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: Text('Total', style: AppText.title)),
            if (q != null && q.discountPaise > 0) ...[
              Text(Fmt.price(q.originalPaise), style: AppText.body.copyWith(color: AppColors.ink3, decoration: TextDecoration.lineThrough)),
              const SizedBox(width: 8),
            ],
            Text(Fmt.price(price), style: AppText.h2),
          ]),
          if (q != null && q.discountPaise > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('You save ${Fmt.price(q.discountPaise)}', textAlign: TextAlign.right, style: AppText.label.copyWith(color: AppColors.green)),
            ),
          if (note != null) ...[const SizedBox(height: Space.md), _note(note!)],
          const SizedBox(height: Space.md),
          Text(
            price == 0 ? 'Nothing to pay with this coupon.' : 'You pay through Razorpay. The plan doesn\'t renew by itself.',
            style: AppText.caption,
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton(busy ? 'Please wait…' : (price == 0 ? 'Activate plan' : 'Pay ${Fmt.price(price)}'), onTap: busy || checking ? null : _pay),
      ),
    );
  }
}
