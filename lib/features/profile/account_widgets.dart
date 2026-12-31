import '../../core/ui.dart';
import '../../data/api/advocate_service.dart';
import '../../state/session.dart';
import '../onboarding/enrolment_screen.dart';

/// The signed-in person's photo (or initials), kept current with the session.
class MyAvatar extends StatelessWidget {
  const MyAvatar({super.key, this.size = 44, this.fallbackName = 'Advo360', this.showVerified = true, this.hue});
  final double size;
  final String fallbackName;
  final bool showVerified;
  final int? hue;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) {
          final u = Session.instance.user;
          return Avatar(
            u?.fullName ?? fallbackName,
            size: size,
            hue: hue,
            photoUrl: u?.avatarUrl,
            photoCacheKey: u?.avatarCacheKey,
            verified: showVerified && (u == null ? true : u.isVerifiedAdvocate),
          );
        },
      );
}

/// Enrolment status banner for advocates who aren't verified yet. Hidden
/// for clients, verified advocates and the signed-out demo.
class EnrolmentBanner extends StatefulWidget {
  const EnrolmentBanner({super.key, this.padding = const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md), this.status});
  final EdgeInsets padding;

  /// Override for screenshots; defaults to the signed-in user's status.
  final String? status;
  @override
  State<EnrolmentBanner> createState() => _EnrolmentBannerState();
}

class _EnrolmentBannerState extends State<EnrolmentBanner> {
  Verification? _v;
  String? _loadedFor;

  void _load(String status) {
    if (_loadedFor == status || widget.status != null) return;
    _loadedFor = status;
    // "2 of 4 done" and the rejection reason come from the enrolment itself.
    if (status == 'not_started' || status == 'rejected') {
      AdvocateService.instance.verification().then((v) {
        if (mounted) setState(() => _v = v);
      }, onError: (_) {});
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) {
          final u = Session.instance.user;
          final status = widget.status ?? (u != null && u.isAdvocate ? u.advocateStatus : null);
          if (status == null || status == 'verified') return const SizedBox.shrink();
          _load(status);
          final v = _v;
          final (tone, icon, title, body) = switch (status) {
            'pending' => (Tone.amber, LucideIcons.clock, 'Your enrolment is under review', 'Usually within 24 hours. SOS and cases open once you\'re verified.'),
            'rejected' => (Tone.red, LucideIcons.circleAlert, 'Changes needed', v?.rejectReason ?? 'The review asked for changes to your enrolment.'),
            'suspended' => (Tone.red, LucideIcons.ban, 'Your account is suspended', 'Contact support to restore advocate access.'),
            _ => (
                Tone.brass,
                LucideIcons.badgeCheck,
                'Verify your enrolment to start taking clients',
                v == null ? 'Four quick steps, reviewed within 24 hours.' : '${v.completedSteps} of ${v.totalSteps} steps done',
              ),
          };
          final (bg, fg) = toneColors(tone);
          return Padding(
            padding: widget.padding,
            child: AppCard(
              color: bg,
              borderColor: fg.withValues(alpha: 0.18),
              shadow: false,
              onTap: status == 'suspended'
                  ? null
                  : () => push(context, status == 'pending' ? const VerificationStatusScreen() : const EnrolmentScreen()).then((_) {
                        _loadedFor = null;
                        if (mounted) setState(() {});
                      }),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 20, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: AppText.titleSm.copyWith(color: fg)),
                    const SizedBox(height: 3),
                    Text(body, style: AppText.caption.copyWith(color: AppColors.ink2)),
                  ]),
                ),
                if (status != 'suspended') ...[const SizedBox(width: 8), Icon(LucideIcons.chevronRight, size: 18, color: fg)],
              ]),
            ),
          );
        },
      );
}

/// Small credit line at the very bottom of the account pages.
class DevelopedBy extends StatelessWidget {
  const DevelopedBy({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Developed by Asynk',
    excludeSemantics: true,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('Developed by Asynk', style: AppText.caption.copyWith(fontSize: 10)),
        const SizedBox(width: 4),
        const Icon(Icons.favorite, size: 10, color: Color(0xFFE5384F)),
      ],
    ),
  );
}
