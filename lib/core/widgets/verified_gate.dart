import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../state/session.dart';
import 'scaffolds.dart';

const verifiedOnly = 'Available once verified';

/// True when I may act; otherwise says why not.
bool requireVerified(BuildContext context) {
  if (Session.instance.verifiedAdvocate) return true;
  showToast(context, verifiedOnly, icon: LucideIcons.badgeCheck);
  return false;
}

/// Greys [child] out until my enrolment is verified; a tap says why.
class VerifiedGate extends StatelessWidget {
  const VerifiedGate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Session.instance,
        builder: (context, _) => Session.instance.verifiedAdvocate
            ? child
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => requireVerified(context),
                child: AbsorbPointer(child: Opacity(opacity: 0.4, child: child)),
              ),
      );
}
