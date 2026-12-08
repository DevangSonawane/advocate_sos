import 'dart:async';

import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../state/session.dart';
import '../advocate/advocate_shell.dart';
import '../client/client_shell.dart';
import 'enrolment_screen.dart';
import 'onboarding_widgets.dart';

enum _OtpState { entering, verifying, wrong, verified }

/// OTP entry with animated cells, SMS auto-fill suggestion, resend timer,
/// shake on mismatch and a staggered success state.
class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, this.phone = '+91 98220 41187'});
  final String phone;
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const _code = '482913';
  String value = '';
  _OtpState state = _OtpState.entering;
  int shake = 0;
  int seconds = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    seconds = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (seconds == 0) {
        _timer?.cancel();
      } else {
        setState(() => seconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _type(String d) {
    if (state == _OtpState.verifying || state == _OtpState.verified) return;
    if (value.length >= 6) return;
    setState(() {
      if (state == _OtpState.wrong) value = '';
      state = _OtpState.entering;
      value += d;
    });
    if (value.length == 6) _verify();
  }

  void _delete() {
    if (state == _OtpState.verifying || state == _OtpState.verified || value.isEmpty) return;
    setState(() {
      state = _OtpState.entering;
      value = value.substring(0, value.length - 1);
    });
  }

  Future<void> _autofill() async {
    setState(() {
      value = '';
      state = _OtpState.entering;
    });
    for (final ch in _code.split('')) {
      await Future.delayed(const Duration(milliseconds: 70));
      if (!mounted) return;
      setState(() => value += ch);
    }
    _verify();
  }

  Future<void> _verify() async {
    setState(() => state = _OtpState.verifying);
    await Future.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (value != _code) {
      HapticFeedback.heavyImpact();
      setState(() {
        state = _OtpState.wrong;
        shake++;
      });
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => state = _OtpState.verified);
    await Future.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    if (Session.instance.isLogin && Session.instance.role == Role.advocate) {
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const AdvocateShell()), (_) => false);
    } else if (Session.instance.role == Role.client) {
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ClientShell()), (_) => false);
    } else {
      push(context, const EnrolmentScreen());
    }
  }

  @override
  Widget build(BuildContext context) {
    final advocate = Session.instance.role == Role.advocate;
    return OnboardingFrame(
      step: 2,
      total: Session.instance.isLogin ? 2 : (advocate ? 4 : 2),
      title: 'Enter the\nverification code',
      subtitleSpan: TextSpan(children: [
        const TextSpan(text: 'Sent by SMS to '),
        TextSpan(text: widget.phone, style: AppText.bodyStrong),
        const TextSpan(text: '.'),
      ]),
      scroll: false,
      bottom: Column(children: [
        _AutofillBar(visible: state == _OtpState.entering && value.isEmpty, onTap: _autofill),
        NumberPad(onDigit: _type, onDelete: _delete),
        SizedBox(height: MediaQuery.paddingOf(context).bottom),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Reveal(
          delay: const Duration(milliseconds: 180),
          child: Shake(
            trigger: shake,
            child: Row(children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) SizedBox(width: i == 3 ? 18 : 8),
                Expanded(
                  child: _Cell(
                    digit: i < value.length ? value[i] : '',
                    active: state == _OtpState.entering && i == value.length,
                    state: state,
                    index: i,
                  ),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: Space.lg),
        SizedBox(
          height: 22,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: switch (state) {
              _OtpState.verifying => Row(key: const ValueKey('v'), children: [
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6, color: AppColors.navy)),
                  const SizedBox(width: 10),
                  Text('Verifying…', style: AppText.caption.copyWith(color: AppColors.ink2)),
                ]),
              _OtpState.wrong => Row(key: const ValueKey('w'), children: [
                  const Icon(LucideIcons.circleAlert, size: 14, color: AppColors.oxblood),
                  const SizedBox(width: 8),
                  Text('That code didn\'t match. Try again.', style: AppText.caption.copyWith(color: AppColors.oxblood)),
                ]),
              _OtpState.verified => Row(key: const ValueKey('ok'), children: [
                  const Icon(LucideIcons.circleCheck, size: 14, color: AppColors.green),
                  const SizedBox(width: 8),
                  Text('Number verified', style: AppText.caption.copyWith(color: AppColors.green, fontWeight: FontWeight.w600)),
                ]),
              _OtpState.entering => _Resend(key: const ValueKey('r'), seconds: seconds, onResend: () => setState(_startTimer)),
            },
          ),
        ),
      ]),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.digit, required this.active, required this.state, required this.index});
  final String digit;
  final bool active;
  final _OtpState state;
  final int index;

  @override
  Widget build(BuildContext context) {
    final verified = state == _OtpState.verified;
    final wrong = state == _OtpState.wrong;
    final border = verified
        ? AppColors.green
        : wrong
            ? AppColors.oxblood
            : active
                ? AppColors.ink
                : digit.isNotEmpty
                    ? AppColors.lineStrong
                    : AppColors.line;

    return AspectRatio(
      aspectRatio: 0.82,
      child: TweenAnimationBuilder<double>(
        // Staggered success fill, left to right.
        tween: Tween(begin: 0, end: verified ? 1 : 0),
        duration: Duration(milliseconds: 260 + index * 60),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: Color.lerp(AppColors.surface, AppColors.greenSoft, t),
            borderRadius: Radii.rMd,
            border: Border.all(color: border, width: active || verified || wrong ? 1.5 : 1),
            boxShadow: active ? const [BoxShadow(color: Color(0x1415181F), blurRadius: 10, offset: Offset(0, 3))] : null,
          ),
          alignment: Alignment.center,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, a) => ScaleTransition(
              scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
              child: FadeTransition(opacity: a, child: child),
            ),
            child: digit.isEmpty
                ? (active ? const Caret(key: ValueKey('caret'), height: 24) : const SizedBox(key: ValueKey('e')))
                : Text(digit,
                    key: ValueKey('d$digit$index'),
                    style: AppText.serifNumeral(28, color: verified ? AppColors.green : (wrong ? AppColors.oxblood : AppColors.ink))),
          ),
        ),
      ),
    );
  }
}

class _Resend extends StatelessWidget {
  const _Resend({super.key, required this.seconds, required this.onResend});
  final int seconds;
  final VoidCallback onResend;
  @override
  Widget build(BuildContext context) {
    if (seconds == 0) {
      return Row(children: [
        Text('Didn\'t receive it?', style: AppText.caption),
        const SizedBox(width: 8),
        TextLink('Resend code', onTap: onResend),
      ]);
    }
    return Row(children: [
      SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(value: seconds / 30, strokeWidth: 1.6, color: AppColors.ink3, backgroundColor: AppColors.line),
      ),
      const SizedBox(width: 10),
      Text('Resend in 0:${seconds.toString().padLeft(2, '0')}', style: AppText.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
    ]);
  }
}

/// Mimics the iOS QuickType "From Messages" suggestion.
class _AutofillBar extends StatelessWidget {
  const _AutofillBar({required this.visible, required this.onTap});
  final bool visible;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: IgnorePointer(
          ignoring: !visible,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, 4),
            child: Pressable(
              onTap: onTap,
              child: Container(
                height: 44,
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.line)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(LucideIcons.messageSquare, size: 15, color: AppColors.ink3),
                  const SizedBox(width: 8),
                  Text('From Messages', style: AppText.caption),
                  const SizedBox(width: 8),
                  Text('482 913', style: AppText.label.copyWith(letterSpacing: 1)),
                ]),
              ),
            ),
          ),
        ),
      );
}
