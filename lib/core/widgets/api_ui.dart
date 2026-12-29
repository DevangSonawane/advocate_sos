import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/api/api_error.dart';
import '../../features/plans/plan_limit_sheet.dart';
import '../../state/session.dart';
import '../format.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'buttons.dart';
import 'scaffolds.dart';
import 'surfaces.dart';

/// What to tell the user for an API error (guide M5–M8 §6). Field errors
/// (`VALIDATION_FAILED`) belong under their fields; this is the toast text.
String apiErrorText(ApiException e) => switch (e.code) {
      'NETWORK' || 'TIMEOUT' => e.message,
      'FORBIDDEN' => Session.instance.role == Role.client ? 'This is for advocates only.' : 'Your account can\'t do this.',
      'ADVOCATE_NOT_VERIFIED' => 'Available once verified.',
      'CONSULTATION_ALREADY_OPEN' => 'You already have an open request with this advocate.',
      'CONSULTATION_STATE_CONFLICT' || 'OPEN_REQUEST_STATE_CONFLICT' || 'JOB_STATE_CONFLICT' || 'APPLICATION_STATE_CONFLICT' => 'This has changed meanwhile. The latest is shown now.',
      'CONSULTATION_STARTED' => 'The consultation has already started.',
      'CONSULTATION_NOT_STARTED' => 'You can do this once the consultation has started.',
      'CONSULTATION_RESCHEDULE_PENDING' => 'A new time is already waiting for an answer.',
      'CONSULTATION_RESCHEDULE_OWN' => 'The other person needs to answer the time you proposed.',
      'CONSULTATION_RESCHEDULE_PAST' => 'The proposed time has passed. Propose another.',
      'CONSULTATION_NO_RESCHEDULE' => 'There is no new time to answer any more.',
      'LEAD_HAS_CONSULTATION' => 'End the consultation with this client first, then refer the lead.',
      'COURT_REQUEST_EXISTS' => 'This court is already requested and waiting for review.',
      'CHAT_READ_ONLY' => 'You can\'t send messages in this chat any more.',
      'CHAT_WAIT_FOR_REPLY' => 'You can send more once they reply.',
      'CHAT_LIMIT_REACHED' => 'You\'ve started many chats today. Try again tomorrow.',
      'GROUP_ROLE_REQUIRED' => 'Only the group owner or an admin can do this.',
      'MEMBERS_NOT_AVAILABLE' => 'Some people can\'t be added. They are marked in the list.',
      'GROUP_FULL' => 'A group can have at most 50 members.',
      'CANNOT_CHANGE_OWNER' => 'The owner\'s role can\'t be changed.',
      'GROUP_LIMIT_REACHED' => switch (DateTime.tryParse('${e.details?['retryAt']}')) {
          final DateTime at => 'You can create 5 groups a day. Try again ${Fmt.when(at)}.',
          _ => 'You can create 5 groups a day. Try again tomorrow.',
        },
      'MESSAGE_EDIT_EXPIRED' => 'Messages can be edited for 15 minutes.',
      'MESSAGE_DELETE_EXPIRED' => 'Messages can be deleted for everyone for 1 hour.',
      'MESSAGE_NOT_EDITABLE' => 'Only text messages can be edited.',
      'FILE_ALREADY_USED' => 'This file was already sent. Attach it again.',
      'RESUME_REQUIRED' => 'Add your résumé first.',
      'ALREADY_APPLIED' => 'You have already applied to this listing.',
      'JOB_CLOSED' => 'This listing is closed.',
      'CREDITS_INSUFFICIENT' => 'You don\'t have enough credits.',
      'OPEN_REQUEST_FULL' => 'Other advocates already accepted this request. No credits were used.',
      'PRICE_CHANGED' => 'The credits needed have changed. Check and accept again.',
      'ALREADY_IN_CONTACT' => 'You\'re already in contact with this client.',
      'OPEN_REQUEST_LOCKED' => 'An advocate has accepted, so this can\'t be changed now.',
      'CONTACT_IN_TEXT' => 'Remove phone numbers, emails and links. Advocates contact you in chat.',
      'NOT_FOUND' => 'Not found. It may have been deleted.',
      'CASE_DISPOSED' => 'Reopen the case first.',
      'DOCUMENT_NEEDS_CASE' => 'Link it to a case first.',
      'SOS_OWN_ACTIVE' => e.message.isEmpty ? 'You have your own open SOS. End it before accepting another.' : e.message,
      // ---- Plans and payments (M22) ----
      'COUPON_INVALID' => 'This coupon code isn\'t valid.',
      'COUPON_NOT_STARTED' => 'This coupon can\'t be used yet.',
      'COUPON_EXPIRED' => 'This coupon has expired.',
      'COUPON_NOT_FOR_PLAN' => 'This coupon doesn\'t apply to this plan.',
      'COUPON_USED_UP' => 'This coupon has been fully used.',
      'COUPON_ALREADY_USED' => 'You\'ve already used this coupon.',
      'PAYMENTS_NOT_ENABLED' => 'Payments coming soon',
      'PAYMENT_SIGNATURE_INVALID' => 'We couldn\'t confirm this payment. If money was taken, it is refunded automatically.',
      'PAYMENT_PROVIDER_ERROR' => 'Payment service busy, try again.',
      'STORAGE_TEMPORARILY_UNAVAILABLE' => 'Video uploads are paused for a while. Please try again later.',
      'STORAGE_QUOTA_EXCEEDED' => 'Storage full. Delete some documents.',
      'FILE_IN_USE' => 'This file belongs to a document. Delete the document instead.',
      'UPLOAD_MISMATCH' || 'UPLOAD_NOT_FOUND' || 'UPLOAD_NOT_COMPLETE' => 'The upload didn\'t finish. Try again.',
      'IDEMPOTENCY_IN_PROGRESS' => 'Still saving. Try again in a moment.',
      'CONFLICT' || 'REFERENCE_NOT_FOUND' => 'Something changed meanwhile. Reload and try again.',
      'RATE_LIMITED' => e.retryAfter == null ? 'Too many requests. Wait a moment.' : 'Too many requests. Try again in ${_wait(e.retryAfter!)}.',
      'RECENTLY_DECLINED' => switch (DateTime.tryParse('${e.details?['retryAt']}')) {
          final DateTime at => 'They declined recently. You can ask again ${Fmt.when(at)}.',
          _ => 'They declined recently. You can ask again later.',
        },
      'INTERNAL' => e.requestId == null ? 'Something went wrong.' : 'Something went wrong. Ref ${e.requestId}',
      // ---- Court data (M17) ----
      'COURT_DATA_NOT_ENABLED' => 'Court data is not available right now.',
      'COURT_DATA_BUDGET_REACHED' => switch (DateTime.tryParse('${e.details?['resetsAt']}')) {
          final DateTime at => 'Live court data is paused for today. It is back ${Fmt.when(at)}. Saved data still shows.',
          _ => 'Live court data is paused for today. Saved data still shows.',
        },
      'COURT_DATA_BUSY' => 'The court service is busy. Please try again in a minute.',
      'COURT_DATA_PROVIDER_ERROR' => 'Could not reach the court service. Try again later.',
      'CNR_NOT_FOUND' => 'No case found for this CNR.',
      'COURT_MATCH_NEEDED' => 'Choose the court this case is in.',
      'CASE_CNR_EXISTS' => 'This case is already in your list.',
      'COURT_LINK_EXISTS' => 'This case is already linked, or it has a different CNR.',
      'COURT_ORDER_PREPARING' => 'The certified copy is being prepared. Try again in ${_wait(e.retryAfter ?? 60)}.',
      'COURT_ORDER_UNAVAILABLE' => 'The court hasn\'t published a copy yet.',
      'FIR_NOT_IN_CASE' => 'The court record of this case has no FIR.',
      'FIR_UNAVAILABLE' => 'The police portal has no copy of this FIR.',
      'AMBIGUOUS_STATION' => 'More than one police station matches. Choose the right one.',
      'UNKNOWN_STATION' => 'This police station wasn\'t found. Choose or enter the right one.',
      'FIR_DAILY_LIMIT' => 'No more FIR copies can be fetched today. Try again tomorrow.',
      'VALIDATION_FAILED' || 'VALIDATION_ERROR' => e.fields.isEmpty ? e.message : 'Check the highlighted fields.',
      _ => e.message,
    };

/// "40 s", "25 min", "6 h": daily limits can be hours away.
String _wait(int s) => s < 120 ? '$s s' : (s < 7200 ? '${(s / 60).ceil()} min' : '${(s / 3600).ceil()} h');

/// Shows [e] as a toast, or the upgrade sheet when a plan limit is reached.
/// `NOT_FOUND` also leaves the screen when [popOnNotFound].
void showApiError(BuildContext context, Object e, {bool popOnNotFound = false}) {
  if (e is! ApiException) {
    showToast(context, 'Something went wrong. Try again.', icon: LucideIcons.circleAlert);
    return;
  }
  if (e.code == 'PLAN_LIMIT_REACHED') {
    showPlanLimit(context, e);
    return;
  }
  showToast(context, apiErrorText(e), icon: e.isNetwork ? LucideIcons.wifiOff : LucideIcons.circleAlert);
  if (popOnNotFound && e.code == 'NOT_FOUND' && Navigator.of(context).canPop()) Navigator.of(context).pop();
}

/// Field path → message, for `VALIDATION_FAILED` (paths may be nested, e.g.
/// `client.phone`, `custom.days`).
Map<String, String> fieldErrors(Object e) => e is ApiException ? e.fields : const {};

/// Opens an official link in the external browser.
Future<void> openExternal(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
  if (!ok && context.mounted) showToast(context, 'Couldn\'t open the link.', icon: LucideIcons.circleAlert);
}

/// Opens a web page inside the app (a browser sheet with a close button).
Future<void> openInApp(BuildContext context, String url) async {
  final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView).catchError((_) => false);
  if (!ok && context.mounted) await openExternal(context, url);
}

class LoadingBlock extends StatelessWidget {
  const LoadingBlock({super.key, this.padding = const EdgeInsets.all(Space.xl)});
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: padding, child: const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.navy))));
}

/// An error in place of content, with a retry.
class ErrorBlock extends StatelessWidget {
  const ErrorBlock({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    final e = error;
    final limit = e is ApiException && e.code == 'PLAN_LIMIT_REACHED' ? e : null;
    final text = limit != null ? planLimitText(limit) : (e is ApiException ? apiErrorText(e) : 'Something went wrong.');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.md),
      child: Column(children: [
        NoteBox(text, icon: e is ApiException && e.isNetwork ? LucideIcons.wifiOff : LucideIcons.circleAlert, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft),
        if (limit != null) ...[const SizedBox(height: Space.sm), AppButton('Upgrade plan', onTap: () => showPlanLimit(context, limit))],
        if (onRetry != null) ...[const SizedBox(height: Space.sm), AppButton('Try again', tone: ButtonTone.secondary, icon: LucideIcons.rotateCw, onTap: onRetry)],
      ]),
    );
  }
}

/// A quiet empty state.
class EmptyBlock extends StatelessWidget {
  const EmptyBlock(this.text, {super.key, this.icon = LucideIcons.inbox, this.detail});
  final String text;
  final String? detail;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: AppCard(
          padding: const EdgeInsets.symmetric(vertical: Space.xl, horizontal: Space.md),
          child: Center(
            child: Column(children: [
              Icon(icon, size: 22, color: AppColors.ink4),
              const SizedBox(height: 8),
              Text(text, textAlign: TextAlign.center, style: AppText.bodySm.copyWith(color: AppColors.ink2)),
              if (detail != null) ...[const SizedBox(height: 4), Text(detail!, textAlign: TextAlign.center, style: AppText.caption)],
            ]),
          ),
        ),
      );
}

/// Yellow warning box (limitation warnings).
class WarningBox extends StatelessWidget {
  const WarningBox(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => NoteBox(text, icon: LucideIcons.triangleAlert, tone: AppColors.amber, bg: AppColors.amberSoft);
}

/// Checkbox with a label; the whole row toggles.
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.value, required this.label, required this.onChanged});
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => onChanged(!value),
        scale: 0.99,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? AppColors.navy : AppColors.surface,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: value ? AppColors.navy : AppColors.lineStrong, width: 1.4),
              ),
              child: value ? const Icon(LucideIcons.check, size: 13, color: Colors.white) : null,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: AppText.bodySm.copyWith(color: AppColors.ink))),
          ]),
        ),
      );
}

/// A day picker; returns a date-only `DateTime` or null.
Future<DateTime?> pickDay(BuildContext context, {DateTime? initial, DateTime? first, DateTime? last}) {
  final now = DateTime.now();
  final f = first ?? DateTime(now.year - 30);
  final l = last ?? DateTime(now.year + 10);
  var init = initial ?? now;
  if (init.isBefore(f)) init = f;
  if (init.isAfter(l)) init = l;
  return showDatePicker(context: context, initialDate: init, firstDate: f, lastDate: l);
}

Future<TimeOfDay?> pickTime(BuildContext context, {TimeOfDay? initial}) => showTimePicker(context: context, initialTime: initial ?? const TimeOfDay(hour: 10, minute: 30));

/// Yes/no confirmation; true when confirmed.
Future<bool> confirm(BuildContext context, {required String title, required String message, String action = 'Delete', bool destructive = true}) async {
  final r = await showAppSheet<bool>(
    context,
    title: title,
    subtitle: message,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Builder(builder: (ctx) => AppButton(action, tone: destructive ? ButtonTone.danger : ButtonTone.primary, onTap: () => Navigator.of(ctx).pop(true))),
        const SizedBox(height: Space.xs),
        Builder(builder: (ctx) => AppButton('Cancel', tone: ButtonTone.ghost, onTap: () => Navigator.of(ctx).pop(false))),
      ]),
    ),
  );
  return r == true;
}
