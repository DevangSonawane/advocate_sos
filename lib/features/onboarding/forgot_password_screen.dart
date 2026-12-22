import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/auth_service.dart';
import 'suspended_screen.dart';

/// Step 1 of reset: find the account by email or phone.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.prefill});
  final String? prefill;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final id = TextEditingController(text: widget.prefill);
  bool busy = false;
  String? error;

  @override
  void dispose() {
    id.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final v = id.text.trim();
    if (v.isEmpty) {
      setState(() => error = 'Enter your email or mobile number.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final token = await AuthService.instance.forgotPassword(v);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => NewPasswordScreen(resetToken: token, identifier: v)));
    } on ApiException catch (x) {
      if (!mounted) return;
      if (openIfSuspended(context, x, email: v.contains('@') ? v : null, phone: v.contains('@') ? null : v)) return;
      setState(() => error = x.code == 'ACCOUNT_NOT_FOUND' ? 'No account found with this email or phone number.' : (x.fields['identifier'] ?? x.message));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xl),
        children: [
          Reveal(child: Text('Reset your\npassword', style: AppText.serifTitle)),
          const SizedBox(height: 8),
          Reveal(
            delay: const Duration(milliseconds: 60),
            child: Text('Enter the email or mobile number on your account.', style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.xl),
          AppField(
            label: 'Email or mobile number',
            hint: 'name@example.com or 98XXXXXXXX',
            controller: id,
            keyboard: TextInputType.emailAddress,
            prefix: const Icon(LucideIcons.atSign, size: 18, color: AppColors.ink3),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) => error == null ? null : setState(() => error = null),
            error: error,
            enabled: !busy,
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm + (pad.bottom < 8 ? 8 : pad.bottom) + MediaQuery.viewInsetsOf(context).bottom),
        child: AppButton(busy ? 'Please wait…' : 'Continue', onTap: busy ? null : _submit),
      ),
    );
  }
}

/// Step 2 of reset: the reset token lives 10 minutes and works once.
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.resetToken, required this.identifier});
  final String resetToken;
  final String identifier;
  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final pw = TextEditingController();
  final confirm = TextEditingController();
  bool hide = true;
  bool busy = false;
  String? pwError;
  String? confirmError;
  String? banner;

  @override
  void dispose() {
    pw.dispose();
    confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      pwError = pw.text.length < 8 ? 'Use at least 8 characters.' : null;
      confirmError = confirm.text != pw.text ? 'Passwords don\'t match.' : null;
      banner = null;
    });
    if (pwError != null || confirmError != null) return;
    setState(() => busy = true);
    try {
      await AuthService.instance.resetPassword(resetToken: widget.resetToken, newPassword: pw.text);
      if (!mounted) return;
      showToast(context, 'Password changed. Log in with your new password.', icon: LucideIcons.circleCheck);
      Navigator.of(context).pop();
    } on ApiException catch (x) {
      if (!mounted) return;
      if (openIfSuspended(context, x, email: widget.identifier.contains('@') ? widget.identifier : null, phone: widget.identifier.contains('@') ? null : widget.identifier)) return;
      setState(() {
        switch (x.code) {
          case 'PASSWORD_BREACHED':
            pwError = x.message;
          case 'VALIDATION_FAILED':
            pwError = x.fields['newPassword'] ?? x.message;
          case 'TOKEN_INVALID':
            banner = 'This reset has expired. Start again to get a new one.';
          default:
            banner = x.message;
        }
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final expired = banner != null && banner!.startsWith('This reset has expired');
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xl),
        children: [
          Reveal(child: Text('Choose a new\npassword', style: AppText.serifTitle)),
          const SizedBox(height: 8),
          Reveal(
            delay: const Duration(milliseconds: 60),
            child: Text('For ${widget.identifier}. You\'ll be logged out on every device.', style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.xl),
          if (banner != null) ...[
            NoteBox(banner!, icon: LucideIcons.circleAlert, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft),
            const SizedBox(height: Space.md),
          ],
          AppField(
            label: 'New password',
            hint: 'At least 8 characters',
            controller: pw,
            obscure: hide,
            autofillHints: const [AutofillHints.newPassword],
            prefix: const Icon(LucideIcons.lock, size: 18, color: AppColors.ink3),
            suffix: GestureDetector(
              onTap: () => setState(() => hide = !hide),
              child: Icon(hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 18, color: AppColors.ink3),
            ),
            error: pwError,
            onChanged: (_) => pwError == null ? null : setState(() => pwError = null),
            enabled: !busy,
          ),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Confirm password',
            hint: 'Type it again',
            controller: confirm,
            obscure: hide,
            autofillHints: const [AutofillHints.newPassword],
            prefix: const Icon(LucideIcons.lock, size: 18, color: AppColors.ink3),
            error: confirmError,
            onSubmitted: (_) => _submit(),
            onChanged: (_) => confirmError == null ? null : setState(() => confirmError = null),
            enabled: !busy,
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm + (pad.bottom < 8 ? 8 : pad.bottom) + MediaQuery.viewInsetsOf(context).bottom),
        child: expired
            ? AppButton('Start again', onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(prefill: widget.identifier))))
            : AppButton(busy ? 'Please wait…' : 'Change password', onTap: busy ? null : _submit),
      ),
    );
  }
}
