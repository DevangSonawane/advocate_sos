import 'package:flutter/services.dart';

import '../../core/ui.dart';
import '../../data/api/auth_service.dart';
import 'auth_flow.dart';

/// Explains each permission before iOS asks for it. Location sharing is
/// limited to active SOS sessions and nearby discovery.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});
  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  final granted = <int>{};

  static const items = [
    (LucideIcons.navigation, 'Location', 'Only during an SOS and to find advocates near you.', true),
    (LucideIcons.bellRing, 'Critical Alerts', 'A nearby SOS rings even on silent.', true),
    (LucideIcons.mic, 'Microphone & camera', 'Only when you record during an SOS.', false),
    (LucideIcons.contact, 'Contacts', 'Pick trusted contacts quickly.', false),
  ];

  void _toggle(int i) {
    HapticFeedback.selectionClick();
    setState(() => granted.contains(i) ? granted.remove(i) : granted.add(i));
  }

  /// Tells the server what this device allows (PUT /v1/me/devices/{id}),
  /// without waiting for it.
  void _finish() {
    AuthService.instance.syncDevice(
      locationPermission: granted.contains(0) ? 'while_in_use' : 'denied',
      criticalAlertsGranted: granted.contains(1),
    );
    goHome(context);
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final ready = granted.contains(0);
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + Space.xl, Space.gutter, Space.xl),
        children: [
          Reveal(delay: const Duration(milliseconds: 60), child: Text('Ready when\nyou need it', style: AppText.serifTitle)),
          const SizedBox(height: 10),
          Reveal(
            delay: const Duration(milliseconds: 120),
            child: Text('A few permissions keep SOS working.', style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.xl),
          for (var i = 0; i < items.length; i++)
            Reveal(
              delay: Duration(milliseconds: 180 + i * 60),
              child: Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: _PermissionCard(
                  icon: items[i].$1,
                  title: items[i].$2,
                  body: items[i].$3,
                  required: items[i].$4,
                  granted: granted.contains(i),
                  onTap: () => _toggle(i),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        border: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton(
            ready ? 'Continue' : 'Allow location to continue',
            onTap: ready ? _finish : null,
          ),
          const SizedBox(height: 6),
          AppButton(
            'Set up later',
            tone: ButtonTone.ghost,
            onTap: _finish,
          ),
        ]),
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.icon, required this.title, required this.body, required this.required, required this.granted, required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final bool required;
  final bool granted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: Radii.rLg,
        border: Border.all(color: granted ? AppColors.green.withValues(alpha: 0.5) : AppColors.line),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: granted ? AppColors.greenSoft : AppColors.surfaceSunk, borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, size: 18, color: granted ? AppColors.green : AppColors.ink),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(title, style: AppText.titleSm),
              if (required) const Pill('Needed for SOS', tone: Tone.red),
            ]),
            const SizedBox(height: 4),
            Text(body, style: AppText.bodySm),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: granted
                  ? Row(key: const ValueKey('on'), children: [
                      const Icon(LucideIcons.circleCheck, size: 15, color: AppColors.green),
                      const SizedBox(width: 6),
                      Text('Allowed', style: AppText.label.copyWith(color: AppColors.green)),
                    ])
                  : AppButton('Allow', key: const ValueKey('off'), compact: true, expand: false, tone: ButtonTone.secondary, onTap: onTap),
            ),
          ]),
        ),
      ]),
    );
  }
}
