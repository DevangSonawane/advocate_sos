import '../../core/ui.dart';
import '../../state/session.dart';
import '../advocate/advocate_shell.dart';
import '../client/client_shell.dart';
import 'phone_screen.dart';

/// Email + password, for log in or sign up.
class EmailAuthScreen extends StatefulWidget {
  const EmailAuthScreen({super.key, required this.login});
  final bool login;
  @override
  State<EmailAuthScreen> createState() => _EmailAuthScreenState();
}

class _EmailAuthScreenState extends State<EmailAuthScreen> {
  bool hide = true;
  bool busy = false;

  Future<void> _continue() async {
    setState(() => busy = true);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => busy = false);
    if (widget.login) {
      final advocate = Session.instance.role == Role.advocate;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => advocate ? const AdvocateShell() : const ClientShell()),
        (_) => false,
      );
    } else {
      // Mobile is still needed: SOS alerts fall back to SMS.
      Session.instance.isLogin = false;
      push(context, const PhoneScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final login = widget.login;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xl),
        children: [
          Reveal(child: Text(login ? 'Log in with\nemail' : 'Sign up with\nemail', style: AppText.serifTitle)),
          const SizedBox(height: 8),
          Reveal(
            delay: const Duration(milliseconds: 60),
            child: Text(login ? 'Use the email you signed up with.' : 'You\'ll add your mobile next, for SOS alerts.', style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.xl),
          if (!login) ...[
            const Reveal(delay: Duration(milliseconds: 100), child: AppField(label: 'Full name', hint: 'As on the Bar Council roll')),
            const SizedBox(height: Space.md),
          ],
          const Reveal(
            delay: Duration(milliseconds: 140),
            child: AppField(label: 'Email', hint: 'name@example.com', keyboard: TextInputType.emailAddress, prefix: Icon(LucideIcons.mail, size: 18, color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.md),
          Reveal(
            delay: const Duration(milliseconds: 180),
            child: AppField(
              label: 'Password',
              hint: login ? 'Your password' : 'At least 8 characters',
              obscure: hide,
              prefix: const Icon(LucideIcons.lock, size: 18, color: AppColors.ink3),
              suffix: GestureDetector(
                onTap: () => setState(() => hide = !hide),
                child: Icon(hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 18, color: AppColors.ink3),
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
          if (login)
            Align(
              alignment: Alignment.centerRight,
              child: Pressable(
                onTap: () => showToast(context, 'Reset link sent to your email', icon: LucideIcons.mail),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text('Forgot password?', style: AppText.label.copyWith(color: AppColors.navy)),
                ),
              ),
            )
          else
            Text('Use 8+ characters with a number.', style: AppText.caption),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm + (pad.bottom < 8 ? 8 : pad.bottom) + MediaQuery.viewInsetsOf(context).bottom),
        child: AppButton(busy ? 'Please wait…' : (login ? 'Log in' : 'Create account'), onTap: busy ? null : _continue),
      ),
    );
  }
}
