import 'package:flutter/widgets.dart';

import '../data/api/notification_service.dart';
import '../state/session.dart';
import 'push_service.dart';
import 'realtime_service.dart';

/// The signed-in home is on screen: connect the socket, load the bell badge,
/// open a tapped push and, once, explain-then-ask for notifications.
void startLiveUpdates(BuildContext context) {
  if (Session.instance.user == null) return;
  RealtimeService.instance.connect();
  NotificationService.instance.refreshCount();
  PushService.instance.onHomeShown(context);
}

/// App back in the foreground.
void resumeLiveUpdates() {
  if (Session.instance.user == null) return;
  RealtimeService.instance.connect();
  NotificationService.instance.refreshCount();
  PushService.instance.syncToken();
}

/// App in the background: push covers it.
void pauseLiveUpdates() => RealtimeService.instance.disconnect();
