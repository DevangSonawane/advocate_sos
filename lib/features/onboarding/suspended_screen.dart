import 'package:url_launcher/url_launcher.dart';

import '../../core/ui.dart';
import '../../data/api/api_config.dart';
import '../../data/api/api_error.dart';
import '../../data/api/auth_service.dart';
import 'welcome_screen.dart';

/// Who was suspended, for the email to support. At sign-in only what was
/// typed is known: the server sends no id with the refusal.
class SuspendedAccount {
  const SuspendedAccount({this.id, this.email, this.phone});
  final String? id;
  final String? email;
  final String? phone;

  static String _last10(String s) {
    final d = s.replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  bool matches(String? otherEmail, String? otherPhone) =>
      (email != null && otherEmail != null && email!.toLowerCase() == otherEmail.toLowerCase()) ||
      (phone != null && otherPhone != null && otherPhone.isNotEmpty && _last10(phone!) == _last10(otherPhone));
}

/// The email "Contact support" opens, with what support needs to find the
/// account.
Uri supportMail(SuspendedAccount? a) {
  String? known(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
  final id = known(a?.id), email = known(a?.email), phone = known(a?.phone);
  final who = id ?? email ?? phone;
  final subject = who == null ? 'Account suspended' : 'Account suspended – $who';
  final body = [
    'Hello Advo360 support,',
    '',
    'My account is suspended. Please review it.',
    '',
    if (id != null) 'User ID: $id',
    if (email != null) 'Registered email: $email',
    if (phone != null) 'Registered phone: $phone',
    '',
    'My message: ',
  ].join('\r\n');
  return Uri.parse('mailto:${ApiConfig.supportEmail}?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}');
}

/// The server's reason for a suspension, written for the user.
String? suspensionReason(ApiException e) {
  final r = e.details?['reason'];
  return r is String && r.trim().isNotEmpty ? r : e.message;
}

/// `403 ACCOUNT_SUSPENDED`: says why and how to get help, in place of every
/// other screen.
void openSuspended(NavigatorState nav, String? reason, [SuspendedAccount? account]) =>
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => AccountSuspendedScreen(reason: reason, account: account)), (_) => false);

/// For the sign-in screens: true when [e] was a suspension and is handled.
/// [email] and [phone] are what the person signed in with.
bool openIfSuspended(BuildContext context, ApiException e, {String? email, String? phone}) {
  if (e.code != 'ACCOUNT_SUSPENDED') return false;
  final last = AuthService.instance.lastSuspended;
  final account = last != null && last.matches(email, phone) ? last : SuspendedAccount(email: email, phone: phone);
  openSuspended(Navigator.of(context), suspensionReason(e), account);
  return true;
}

class AccountSuspendedScreen extends StatelessWidget {
  const AccountSuspendedScreen({super.key, this.reason, this.account});
  final String? reason;
  final SuspendedAccount? account;

  Future<void> _contact(BuildContext context) async {
    final ok = await launchUrl(supportMail(account)).catchError((_) => false);
    if (!ok && context.mounted) showToast(context, 'Email us at ${ApiConfig.supportEmail}', icon: LucideIcons.mail);
  }

  @override
  Widget build(BuildContext context) {
    final why = reason?.trim();
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.gutter),
                child: Column(children: [
                  const IconTile(LucideIcons.ban, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood, size: 64, radius: 20),
                  const SizedBox(height: Space.lg),
                  Text('Account suspended', textAlign: TextAlign.center, style: AppText.h2),
                  const SizedBox(height: Space.xs),
                  Text('You can\'t use Advo360 while your account is suspended.', textAlign: TextAlign.center, style: AppText.body),
                  const SizedBox(height: Space.lg),
                  AppCard(
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Reason', style: AppText.caption),
                        const SizedBox(height: 4),
                        Text(why == null || why.isEmpty ? 'No reason was given. Support can tell you more.' : why, style: AppText.titleSm),
                      ]),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text(
                    'If you think this is a mistake, write to ${ApiConfig.supportEmail}',
                    textAlign: TextAlign.center,
                    style: AppText.bodySm,
                  ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
            child: Column(children: [
              AppButton('Contact support', icon: LucideIcons.mail, onTap: () => _contact(context)),
              const SizedBox(height: 6),
              AppButton(
                'Use another account',
                tone: ButtonTone.ghost,
                onTap: () => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
