import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../data/api/auth_models.dart';
import '../data/api/plan_service.dart';

/// How Razorpay Checkout ended. None of these means "paid": only the server
/// can say that.
sealed class PaymentOutcome {
  const PaymentOutcome();
}

/// The three values for `POST /v1/payments/orders/{id}/verify`.
class PaymentSent extends PaymentOutcome {
  const PaymentSent({required this.orderId, required this.paymentId, required this.signature});
  final String orderId;
  final String paymentId;
  final String signature;
}

class PaymentCancelled extends PaymentOutcome {
  const PaymentCancelled();
}

class PaymentFailed extends PaymentOutcome {
  const PaymentFailed();
}

/// Handed to an external wallet, or an answer without the three values: the
/// server hears from Razorpay itself, so the order has the last word.
class PaymentUnknown extends PaymentOutcome {
  const PaymentUnknown();
}

/// Opens Razorpay Checkout and waits for its answer.
abstract final class PaymentSheet {
  /// Replaced in tests.
  static Future<PaymentOutcome> Function(CheckoutInfo c, AppUser? user) open = _razorpay;
  static const Future<PaymentOutcome> Function(CheckoutInfo c, AppUser? user) razorpay = _razorpay;

  /// Checkout's options. The key and the amount are the server's.
  static Map<String, dynamic> options(CheckoutInfo c, AppUser? user) => {
        'key': c.keyId,
        'order_id': c.orderId,
        'amount': c.amountPaise,
        'currency': c.currency,
        'name': c.name,
        'description': c.description,
        'prefill': {'name': ?user?.fullName, 'email': ?user?.email, 'contact': ?user?.phone},
      };

  static Future<PaymentOutcome> _razorpay(CheckoutInfo c, AppUser? user) async {
    // An answer left over from an earlier checkout (Android had closed the
    // app) must not be taken for this one's.
    try {
      await const MethodChannel('razorpay_flutter').invokeMethod<Object?>('resync');
    } catch (_) {}

    final done = Completer<PaymentOutcome>();
    void finish(PaymentOutcome o) {
      if (!done.isCompleted) done.complete(o);
    }

    // The plugin doesn't hand its own errors back, so catch them here.
    Razorpay? rp;
    runZonedGuarded(() {
      rp = Razorpay()
        ..on(Razorpay.EVENT_PAYMENT_SUCCESS, (PaymentSuccessResponse r) {
          final (order, payment, signature) = (r.orderId, r.paymentId, r.signature);
          finish(order == null || payment == null || signature == null ? const PaymentUnknown() : PaymentSent(orderId: order, paymentId: payment, signature: signature));
        })
        ..on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) => finish(r.code == Razorpay.PAYMENT_CANCELLED ? const PaymentCancelled() : const PaymentFailed()))
        ..on(Razorpay.EVENT_EXTERNAL_WALLET, (ExternalWalletResponse _) => finish(const PaymentUnknown()))
        ..open(options(c, user));
    }, (e, _) {
      debugPrint('Razorpay Checkout: $e');
      finish(const PaymentFailed());
    });
    final o = await done.future;
    rp?.clear();
    return o;
  }
}
