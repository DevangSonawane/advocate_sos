import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/ui.dart';
import '../../state/session.dart';
import '../advocate/advocate_shell.dart';
import '../client/client_shell.dart';
import 'email_auth_screen.dart';
import 'phone_screen.dart';

/// Official multicolour Google "G".
const googleSvg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
</svg>''';

/// Apple logo (single path), coloured by the caller.
const appleSvg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 814 1000">
<path fill="#FFFFFF" d="M788.1 340.9c-5.8 4.5-108.2 62.2-108.2 190.5 0 148.4 130.3 200.9 134.2 202.2-.6 3.2-20.7 71.9-68.7 141.9-42.8 61.6-87.5 123.1-155.5 123.1s-85.5-39.5-164-39.5c-76.5 0-103.7 40.8-165.9 40.8s-105.6-57-155.5-127C46.7 790.7 0 663 0 541.8c0-194.4 126.4-297.5 250.8-297.5 66.1 0 121.2 43.4 162.7 43.4 39.5 0 101.1-46 176.3-46 28.5 0 130.9 2.6 198.3 99.2zm-234-181.5c31.1-36.9 53.1-88.1 53.1-139.3 0-7.1-.6-14.3-1.9-20.1-50.6 1.9-110.8 33.7-147.1 75.8-28.5 32.4-55.1 83.6-55.1 135.5 0 7.8 1.3 15.6 1.9 18.1 3.2.6 8.4 1.3 13.6 1.3 45.4 0 102.5-30.4 135.5-71.3z"/>
</svg>''';

/// Opens [AuthScreen] with a cross-fade so the navy cloth stays put and only
/// the scales fly (Hero) from the welcome screen into the header.
Future<void> openAuth(BuildContext context, Role role) {
  Session.instance.setRole(role);
  return Navigator.of(context).push(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 650),
    reverseTransitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (_, _, _) => AuthScreen(role: role),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Curves.easeOut), child: child),
  ));
}

/// Sign up / Log in, for advocates and for people who need one.
/// Google, Apple, mobile number (OTP) or email.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.role, this.login = false});
  final Role role;
  final bool login;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late bool login = widget.login;
  String? busy; // which provider is spinning

  bool get advocate => widget.role == Role.advocate;

  String get title => login ? 'Welcome back' : (advocate ? 'Join the Bar\'s\nSOS network' : 'Get legal help,\nfast');
  String get subtitle => switch ((login, advocate)) {
        (true, true) => 'Log in to your advocate account.',
        (true, false) => 'Log in to see your cases and advocate.',
        (false, true) => 'For enrolled advocates. We verify you against the roll.',
        (false, false) => 'Find verified advocates near you, any time.',
      };

  Future<void> _provider(String name) async {
    HapticFeedback.selectionClick();
    setState(() => busy = name);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => busy = null);
    if (login) {
      _toShell();
    } else {
      // A mobile number is still required: SOS alerts fall back to SMS.
      Session.instance.isLogin = false;
      showToast(context, 'Signed in with $name · add your mobile for SOS');
      push(context, const PhoneScreen());
    }
  }

  void _toShell() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => advocate ? const AdvocateShell() : const ClientShell()),
      (_) => false,
    );
  }

  void _phone() {
    Session.instance.isLogin = login;
    push(context, const PhoneScreen());
  }

  void _email() {
    Session.instance.isLogin = login;
    push(context, EmailAuthScreen(login: login));
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final h = MediaQuery.sizeOf(context).height;
    final headerH = math.max(h * 0.27, pad.top + 150);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appOverlayStyle.copyWith(statusBarIconBrightness: Brightness.light, statusBarBrightness: Brightness.dark),
      child: Scaffold(
        backgroundColor: const Color(0xFF061C35),
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          Positioned.fill(child: Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover)),
          // Header: back, mark and the scales (flown in from Welcome).
          Positioned(
            top: pad.top + 6,
            left: 12,
            right: 12,
            child: Row(children: [
              _GlassButton(icon: LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
              const Spacer(),
              Text.rich(TextSpan(children: [
                TextSpan(text: 'ADVOCATE', style: AppText.overline.copyWith(color: Colors.white.withValues(alpha: 0.82), letterSpacing: 4, fontSize: 11)),
                TextSpan(text: '  SOS', style: AppText.overline.copyWith(color: const Color(0xFFD2B47A), letterSpacing: 4, fontSize: 11)),
              ])),
              const Spacer(),
              const SizedBox(width: 44),
            ]),
          ),
          Positioned(
            top: pad.top + 56,
            left: 0,
            right: 0,
            height: headerH - pad.top - 56 + 20,
            child: Center(
              child: Hero(
                tag: 'scales',
                child: Image.asset('assets/images/scales.png', height: math.min(110, headerH - pad.top - 70), filterQuality: FilterQuality.high),
              ),
            ),
          ),
          // Sheet
          Positioned.fill(
            top: headerH,
            child: Reveal(
              offset: 60,
              duration: const Duration(milliseconds: 650),
              child: ClipPath(
                clipper: _ArcClipper(),
                child: Container(
                  color: AppColors.paper,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(24, 46, 24, pad.bottom + 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Center(child: _ModeSwitch(login: login, onChanged: (v) => setState(() => login = v))),
                      const SizedBox(height: 24),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 320),
                        switchInCurve: Curves.easeOutCubic,
                        transitionBuilder: (c, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(a), child: c),
                        ),
                        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                        child: Column(
                          key: ValueKey(login),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: AppText.serifTitle.copyWith(fontSize: 30)),
                            const SizedBox(height: 8),
                            Text(subtitle, style: AppText.body.copyWith(color: AppColors.ink3)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      Reveal(
                        delay: const Duration(milliseconds: 220),
                        child: _ProviderButton(
                          label: 'Continue with Google',
                          logo: SvgPicture.string(googleSvg, width: 20, height: 20),
                          busy: busy == 'Google',
                          onTap: busy == null ? () => _provider('Google') : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Reveal(
                        delay: const Duration(milliseconds: 290),
                        child: _ProviderButton(
                          label: 'Continue with Apple',
                          logo: SvgPicture.string(appleSvg, width: 18, height: 20),
                          dark: true,
                          busy: busy == 'Apple',
                          onTap: busy == null ? () => _provider('Apple') : null,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Reveal(
                        delay: const Duration(milliseconds: 340),
                        child: Row(children: [
                          const Expanded(child: Divider(color: AppColors.line, height: 1)),
                          Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('or', style: AppText.caption)),
                          const Expanded(child: Divider(color: AppColors.line, height: 1)),
                        ]),
                      ),
                      const SizedBox(height: 22),
                      Reveal(
                        delay: const Duration(milliseconds: 390),
                        child: Row(children: [
                          Expanded(child: _OptionButton(icon: LucideIcons.smartphone, label: 'Mobile', onTap: _phone)),
                          const SizedBox(width: 12),
                          Expanded(child: _OptionButton(icon: LucideIcons.mail, label: 'Email', onTap: _email)),
                        ]),
                      ),
                      const SizedBox(height: 24),
                      Text.rich(
                        TextSpan(children: [
                          const TextSpan(text: 'By continuing you agree to our '),
                          TextSpan(text: 'Terms', style: AppText.caption.copyWith(color: AppColors.ink2, decoration: TextDecoration.underline)),
                          const TextSpan(text: ' and '),
                          TextSpan(text: 'Privacy Policy', style: AppText.caption.copyWith(color: AppColors.ink2, decoration: TextDecoration.underline)),
                          const TextSpan(text: '.'),
                        ]),
                        textAlign: TextAlign.center,
                        style: AppText.caption,
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      );
}

/// Sign up | Log in pill with a sliding thumb.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.login, required this.onChanged});
  final bool login;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    const w = 236.0;
    return Container(
      width: w,
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(999)),
      child: Stack(children: [
        AnimatedAlign(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: login ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: (w - 8) / 2,
            decoration: BoxDecoration(
              color: AppColors.navyDeep,
              borderRadius: BorderRadius.circular(999),
              boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.25), blurRadius: 10, offset: const Offset(0, 4))],
            ),
          ),
        ),
        Row(children: [
          for (final (i, label) in const [(false, 'Sign up'), (true, 'Log in')])
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onChanged(i);
                },
                child: Center(
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 240),
                    style: AppText.label.copyWith(fontSize: 14, color: login == i ? Colors.white : AppColors.ink3),
                    child: Text(label),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _ProviderButton extends StatelessWidget {
  const _ProviderButton({required this.label, required this.logo, required this.onTap, this.dark = false, this.busy = false});
  final String label;
  final Widget logo;
  final VoidCallback? onTap;
  final bool dark;
  final bool busy;
  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : AppColors.ink;
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: dark ? Colors.black : AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: dark ? null : Border.all(color: AppColors.lineStrong),
          boxShadow: dark ? [const BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))] : Shadows.soft,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: busy
              ? SizedBox(key: const ValueKey('b'), width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: fg))
              : Row(key: const ValueKey('l'), mainAxisAlignment: MainAxisAlignment.center, children: [
                  logo,
                  const SizedBox(width: 12),
                  Text(label, style: AppText.button.copyWith(color: fg, fontSize: 15.5)),
                ]),
        ),
      ),
    );
  }
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: AppColors.navy),
            const SizedBox(width: 8),
            Text(label, style: AppText.button.copyWith(color: AppColors.ink, fontSize: 15)),
          ]),
        ),
      );
}

class _ArcClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(0, 30)
    ..quadraticBezierTo(size.width / 2, -6, size.width, 30)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
