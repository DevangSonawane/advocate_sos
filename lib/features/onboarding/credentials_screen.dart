import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/auth_service.dart';
import '../../state/session.dart';
import 'auth_flow.dart';
import 'forgot_password_screen.dart';
import 'suspended_screen.dart';

/// Sign up (name, email, mobile, password) or log in (email or mobile +
/// password) against the API.
class CredentialsScreen extends StatefulWidget {
  const CredentialsScreen({super.key, required this.login, this.prefill});
  final bool login;

  /// Email or phone to start with (e.g. after "Log in instead").
  final String? prefill;
  @override
  State<CredentialsScreen> createState() => _CredentialsScreenState();
}

class _CredentialsScreenState extends State<CredentialsScreen> {
  late final name = TextEditingController();
  late final email = TextEditingController(text: widget.login ? null : widget.prefill);
  late final phone = TextEditingController();
  late final identifier = TextEditingController(text: widget.login ? widget.prefill : null);
  late final password = TextEditingController();

  bool hide = true;
  bool busy = false;
  Map<String, String> errors = {};

  /// Problem that isn't about one field, with an optional action.
  String? banner;
  (String, VoidCallback)? bannerAction;

  bool get login => widget.login;
  bool get advocate => Session.instance.role == Role.advocate;

  @override
  void dispose() {
    for (final c in [name, email, phone, identifier, password]) {
      c.dispose();
    }
    super.dispose();
  }

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _phone = RegExp(r'^[6-9]\d{9}$');

  /// Same rules as the server, so most mistakes show before a round trip.
  Map<String, String> _validate() {
    final e = <String, String>{};
    if (login) {
      final id = identifier.text.trim();
      if (id.isEmpty) {
        e['identifier'] = 'Enter your email or mobile number.';
      } else if (!id.contains('@') && !_phone.hasMatch(_digits(id))) {
        e['identifier'] = 'Enter a valid email or 10-digit mobile number.';
      }
      if (password.text.isEmpty) e['password'] = 'Enter your password.';
    } else {
      final n = name.text.trim();
      if (n.length < 2) e['fullName'] = 'Enter your full name.';
      if (!_email.hasMatch(email.text.trim())) e['email'] = 'Enter a valid email address.';
      if (!_phone.hasMatch(phone.text)) e['phone'] = 'Enter a 10-digit mobile number starting with 6, 7, 8 or 9.';
      if (password.text.length < 8) e['password'] = 'Use at least 8 characters.';
    }
    return e;
  }

  /// Login tolerates +91 / 0 prefixes; send the plain 10 digits.
  static String _digits(String s) {
    var d = s.replaceAll(RegExp(r'\D'), '');
    if (d.length == 12 && d.startsWith('91')) d = d.substring(2);
    if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
    return d;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final e = _validate();
    setState(() {
      errors = e;
      banner = null;
      bannerAction = null;
    });
    if (e.isNotEmpty) return;

    setState(() => busy = true);
    try {
      final auth = AuthService.instance;
      final r = login
          ? await auth.logIn(identifier: identifier.text.contains('@') ? identifier.text.trim() : _digits(identifier.text), password: password.text)
          : await auth.signUp(fullName: name.text, email: email.text, phone: phone.text, password: password.text, role: Session.instance.role);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      routeAfterAuth(context, r, picked: Session.instance.role);
    } on ApiException catch (x) {
      if (!mounted) return;
      final id = identifier.text.trim();
      final suspended = login
          ? openIfSuspended(context, x, email: id.contains('@') ? id : null, phone: id.contains('@') ? null : _digits(id))
          : openIfSuspended(context, x, email: email.text.trim(), phone: phone.text);
      if (suspended) return;
      _show(x);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _show(ApiException x) {
    setState(() {
      switch (x.code) {
        case 'VALIDATION_FAILED':
          errors = {...x.fields};
          if (login && errors.containsKey('identifier') == false && errors.isEmpty) banner = x.message;
          if (errors.isEmpty) banner = x.message;
        case 'ACCOUNT_EXISTS':
          final methods = (x.details?['methods'] as List?)?.cast<String>() ?? const [];
          if (methods.length == 1 && methods.first == 'google') {
            banner = 'This email already signs in with Google. Use "Continue with Google".';
            bannerAction = ('Back to sign-in options', () => Navigator.of(context).pop());
          } else {
            banner = 'You already have an account with this email.';
            bannerAction = (
              'Log in instead',
              () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CredentialsScreen(login: true, prefill: email.text.trim()))),
            );
          }
        case 'PHONE_IN_USE':
          errors = {'phone': x.message};
        case 'PASSWORD_BREACHED':
          errors = {'password': x.message};
        case 'RATE_LIMITED':
          banner = x.retryAfter == null ? x.message : 'Too many attempts. Try again in ${_wait(x.retryAfter!)}.';
        default:
          banner = x.message;
      }
    });
  }

  static String _wait(int s) => s < 60 ? '$s seconds' : '${(s / 60).ceil()} minutes';

  void _clear(String key) {
    if (errors.containsKey(key) || banner != null) {
      setState(() {
        errors = {...errors}..remove(key);
        banner = null;
        bannerAction = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: const TopBar(),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xl),
          children: [
            Reveal(child: Text(login ? 'Log in' : 'Create your\naccount', style: AppText.serifTitle)),
            const SizedBox(height: 8),
            Reveal(
              delay: const Duration(milliseconds: 60),
              child: Text(
                login ? 'Use your email or mobile number.' : (advocate ? 'Your mobile is used for SOS alerts. Use the one registered with your Bar Council.' : 'Your mobile is used for SOS alerts and is never shown publicly.'),
                style: AppText.body.copyWith(color: AppColors.ink3),
              ),
            ),
            const SizedBox(height: Space.xl),
            if (banner != null) ...[
              _Banner(text: banner!, action: bannerAction),
              const SizedBox(height: Space.md),
            ],
            if (login) ...[
              AppField(
                label: 'Email or mobile number',
                hint: 'name@example.com or 98XXXXXXXX',
                controller: identifier,
                keyboard: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username, AutofillHints.email, AutofillHints.telephoneNumberNational],
                textInputAction: TextInputAction.next,
                prefix: const Icon(LucideIcons.atSign, size: 18, color: AppColors.ink3),
                error: errors['identifier'],
                onChanged: (_) => _clear('identifier'),
                enabled: !busy,
              ),
            ] else ...[
              AppField(
                label: 'Full name',
                hint: advocate ? 'As on the Bar Council roll' : 'Your name',
                controller: name,
                autofillHints: const [AutofillHints.name],
                textInputAction: TextInputAction.next,
                error: errors['fullName'],
                onChanged: (_) => _clear('fullName'),
                enabled: !busy,
              ),
              const SizedBox(height: Space.md),
              AppField(
                label: 'Email',
                hint: 'name@example.com',
                controller: email,
                keyboard: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                prefix: const Icon(LucideIcons.mail, size: 18, color: AppColors.ink3),
                error: errors['email'],
                onChanged: (_) => _clear('email'),
                enabled: !busy,
              ),
              const SizedBox(height: Space.md),
              _PhoneField(controller: phone, error: errors['phone'], onChanged: (_) => _clear('phone'), enabled: !busy),
            ],
            const SizedBox(height: Space.md),
            AppField(
              label: 'Password',
              hint: login ? 'Your password' : 'At least 8 characters',
              controller: password,
              obscure: hide,
              autofillHints: [login ? AutofillHints.password : AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              prefix: const Icon(LucideIcons.lock, size: 18, color: AppColors.ink3),
              suffix: GestureDetector(
                onTap: () => setState(() => hide = !hide),
                child: Icon(hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 18, color: AppColors.ink3),
              ),
              error: errors['password'],
              helper: login ? null : 'Avoid common passwords. Mix words, numbers and symbols.',
              onChanged: (_) => _clear('password'),
              enabled: !busy,
            ),
            const SizedBox(height: Space.sm),
            if (login)
              Align(
                alignment: Alignment.centerRight,
                child: Pressable(
                  onTap: busy ? null : () => push(context, ForgotPasswordScreen(prefill: identifier.text.trim())),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text('Forgot password?', style: AppText.label.copyWith(color: AppColors.navy)),
                  ),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm + (pad.bottom < 8 ? 8 : pad.bottom) + MediaQuery.viewInsetsOf(context).bottom),
        child: AppButton(busy ? 'Please wait…' : (login ? 'Log in' : 'Create account'), onTap: busy ? null : _submit),
      ),
    );
  }
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({required this.controller, this.error, this.onChanged, this.enabled = true});
  final TextEditingController controller;
  final String? error;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Mobile number', style: AppText.label.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: error != null ? AppColors.oxblood : AppColors.line)),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
            Text('+91', style: AppText.bodyStrong),
            Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 12), color: AppColors.line),
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                textInputAction: TextInputAction.next,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                onChanged: onChanged,
                style: AppText.bodyStrong.copyWith(fontWeight: FontWeight.w400, letterSpacing: 0.6),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '98XXXXXXXX',
                  hintStyle: AppText.body.copyWith(color: AppColors.ink4),
                  contentPadding: const EdgeInsets.symmetric(vertical: 15),
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 6),
        Text(error ?? '10 digits, without +91.', style: AppText.caption.copyWith(color: error != null ? AppColors.oxblood : null)),
      ]);
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, this.action});
  final String text;
  final (String, VoidCallback)? action;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(Space.sm + 2),
        decoration: BoxDecoration(color: AppColors.oxbloodSoft, borderRadius: Radii.rMd),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: Icon(LucideIcons.circleAlert, size: 16, color: AppColors.oxblood)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text, style: AppText.bodySm.copyWith(color: AppColors.oxblood, fontWeight: FontWeight.w500)),
              if (action != null) ...[
                const SizedBox(height: 6),
                TextLink(action!.$1, onTap: action!.$2, color: AppColors.oxblood, icon: LucideIcons.arrowRight),
              ],
            ]),
          ),
        ]),
      );
}
