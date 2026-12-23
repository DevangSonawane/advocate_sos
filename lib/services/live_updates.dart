import 'package:flutter/widgets.dart';

import '../data/api/notification_service.dart';
import '../state/session.dart';
import 'availability_tracker.dart';
import 'payment_recovery.dart';
import 'push_service.dart';
import 'realtime_service.dart';
import 'sos_runtime.dart';

/// The signed-in home is on screen: connect the socket, load the bell badge,
/// open a tapped push and, once, explain-then-ask for notifications.
void startLiveUpdates(BuildContext context) {
  if (Session.instance.user == null) return;
  RealtimeService.instance.connect();
  NotificationService.instance.refreshCount();
  PushService.instance.onHomeShown(context);
  // Open SOS restored, alerts and calls routed (M11); Available heartbeat (M14).
  SosRuntime.instance.start();
  AvailabilityTracker.instance.start();
  // A payment cut short when the app was closed (M22).
  PaymentRecovery.instance.check();
}

/// App back in the foreground.
void resumeLiveUpdates() {
  if (Session.instance.user == null) return;
  RealtimeService.instance.connect();
  NotificationService.instance.refreshCount();
  PushService.instance.syncToken();
  AvailabilityTracker.instance.resume();
  PaymentRecovery.instance.check();
}

/// App in the background: push covers it.
void pauseLiveUpdates() {
  RealtimeService.instance.disconnect();
  AvailabilityTracker.instance.pause();
}
