import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/widgets/toast.dart';
import '../data/api/api_error.dart';
import '../data/api/me_service.dart';
import '../data/api/plan_service.dart';
import '../state/nav.dart';
import '../state/session.dart';
import 'sos_runtime.dart';

/// Follows up a payment the app didn't see the end of: it was closed during
/// checkout, or the server hadn't confirmed yet (guide M22 §6).
class PaymentRecovery {
  PaymentRecovery._();
  static final instance = PaymentRecovery._();

  /// The checkout screen is following its own order.
  bool checkoutOpen = false;
  bool _running = false;

  /// On start and on every return to the app.
  Future<void> check() async {
    if (_running || checkoutOpen) return;
    _running = true;
    try {
      final svc = PlanService.instance;
      final p = await svc.pending();
      if (p == null) return;
      PlanOrder? o;
      if (!p.awaiting) {
        try {
          o = await svc.order(p.orderId);
        } on ApiException catch (e) {
          if (e.status == 404) await svc.clearPending(p.orderId);
          return;
        }
      }
      if (o == null || o.status == 'paid') o = await svc.poll(p.orderId, stop: () => checkoutOpen) ?? o;
      // The checkout screen took over.
      if (o == null || checkoutOpen) return;
      await settle(o);
      final ctx = navigatorKey.currentContext;
      if (o.granted && ctx != null && ctx.mounted && !SosRuntime.instance.sosOnScreen) {
        showToast(ctx, 'Payment successful. ${o.planName} is active.', icon: LucideIcons.circleCheck);
      }
    } finally {
      _running = false;
    }
  }

  /// Forgets an order that is over and, when it was granted, reloads the plan
  /// and what depends on it (storage).
  Future<void> settle(PlanOrder o) async {
    if (o.isFinal) await PlanService.instance.clearPending(o.id);
    if (!o.granted) return;
    await PlanService.instance.refreshQuietly();
    if (Session.instance.user != null) MeService.instance.refreshQuietly();
  }
}
