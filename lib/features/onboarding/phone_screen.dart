import '../../core/ui.dart';
import '../../state/session.dart';
import 'onboarding_widgets.dart';
import 'otp_screen.dart';

class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});
  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  String digits = '9822041187';

  String get formatted {
    if (digits.length <= 5) return digits;
    return '${digits.substring(0, 5)} ${digits.substring(5)}';
  }

  @override
  Widget build(BuildContext context) {
    final advocate = Session.instance.role == Role.advocate;
    final valid = digits.length == 10;
    final login = Session.instance.isLogin;
    return OnboardingFrame(
      step: 1,
      total: login ? 2 : (advocate ? 4 : 2),
      title: login ? 'Log in with\nyour mobile' : 'Your mobile\nnumber',
      subtitle: 'We\'ll text you a 6-digit code.',
      scroll: false,
      bottom: Column(children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: AppButton('Send code', onTap: valid ? () => push(context, OtpScreen(phone: '+91 $formatted')) : null),
        ),
        const SizedBox(height: Space.xs),
        NumberPad(
          onDigit: (d) => setState(() => digits = digits.length < 10 ? digits + d : digits),
          onDelete: () => setState(() => digits = digits.isEmpty ? digits : digits.substring(0, digits.length - 1)),
        ),
        SizedBox(height: MediaQuery.paddingOf(context).bottom),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Reveal(
          delay: const Duration(milliseconds: 180),
          child: Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: valid ? AppColors.ink : AppColors.lineStrong, width: 1.2))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.line)),
                child: Row(children: [
                  Text('IN', style: AppText.caption.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 6),
                  Text('+91', style: AppText.bodyStrong),
                ]),
              ),
              const SizedBox(width: 14),
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(formatted, style: AppText.serifNumeral(32, w: FontWeight.w400)))),
              const SizedBox(width: 3),
              if (!valid) const Caret(height: 28),
              const Spacer(),
              AnimatedScale(
                scale: valid ? 1 : 0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: const Icon(LucideIcons.circleCheck, size: 20, color: AppColors.green),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Reveal(
          delay: const Duration(milliseconds: 240),
          child: Row(children: [
            const Icon(LucideIcons.shieldCheck, size: 14, color: AppColors.ink3),
            const SizedBox(width: 6),
            Expanded(child: Text(advocate ? 'Use the number registered with your Bar Council.' : 'Your number is never shown publicly.', style: AppText.caption)),
          ]),
        ),
      ]),
    );
  }
}
