import '../../core/ui.dart';
import '../../data/api/auth_models.dart';
import '../../data/api/auth_service.dart';
import '../../data/api/me_service.dart';
import '../../state/session.dart';
import '../advocate/advocate_shell.dart';
import '../client/client_shell.dart';
import 'enrolment_screen.dart';
import 'permissions_screen.dart';
import 'welcome_screen.dart';

/// The app's home for a signed-in account.
Widget homeFor(AppUser user) => user.isAdvocate ? const AdvocateShell() : const ClientShell();

/// Opens the screen the server named in `next`, clearing the sign-in screens
/// so Back can't return to them. The account's own role decides the shell,
/// even if the other role was picked on the welcome screen.
void routeAfterAuth(BuildContext context, AuthResult r, {Role? picked}) {
  final Widget page = switch (r.next) {
    NextStep.enrolment => const EnrolmentScreen(),
    NextStep.permissions => const PermissionsScreen(),
    NextStep.home => homeFor(r.user),
  };
  // Records app version and model on this device's session, and loads the
  // badge counts and storage from GET /v1/me.
  AuthService.instance.syncDevice();
  MeService.instance.refreshQuietly();
  if (picked != null && picked != r.user.role) {
    showToast(context, r.user.isAdvocate ? 'Signed in to your advocate account' : 'Signed in to your client account', icon: LucideIcons.info);
  }
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);
}

/// Opens the signed-in home (used after enrolment and permissions).
void goHome(BuildContext context) {
  final u = Session.instance.user;
  final Widget page = u != null ? homeFor(u) : (Session.instance.role == Role.advocate ? const AdvocateShell() : const ClientShell());
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);
}

/// Ends this device's session on the server, clears the stored tokens and
/// returns to the welcome screen.
Future<void> signOut(BuildContext context) async {
  final nav = Navigator.of(context);
  await AuthService.instance.logOut();
  nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
}

/// First screen: resumes a stored session, else shows Welcome.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Future<AppUser?> _restore = AuthService.instance.restore().catchError((_) => null);

  @override
  Widget build(BuildContext context) => FutureBuilder<AppUser?>(
        future: _restore,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            // Same navy as the welcome screen, so there's no flash.
            return const ColoredBox(color: AppColors.navyDeep, child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54))));
          }
          final u = snap.data;
          return u == null ? const WelcomeScreen() : homeFor(u);
        },
      );
}
