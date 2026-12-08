import '../../core/ui.dart';
import '../cases/client_requests_screen.dart';
import '../sos/incoming_sos_screen.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      (LucideIcons.siren, AppColors.oxblood, AppColors.oxbloodSoft, 'SOS nearby · Adv. Harshad Jadhav', 'Category A · Yerawada PS · 1.2 km', '2m', true),
      (LucideIcons.gavel, AppColors.navy, AppColors.navySoft, 'Item 14 now in Court Hall 12', 'Your matter is item 18', '8m', false),
      (LucideIcons.handshake, AppColors.brass, AppColors.brassSoft, 'Proxy request accepted', 'Adv. Sana Shaikh will appear in PA 301/2025', '1h', false),
      (LucideIcons.calculator, AppColors.amber, AppColors.amberSoft, 'Limitation reminder', 'Appeal in Mehta matter due in 15 days', '3h', false),
      (LucideIcons.userPlus, AppColors.ink2, AppColors.surfaceSunk, 'New client request', 'Rahul Gaikwad wants to consult on a property matter', 'Yesterday', false),
      (LucideIcons.newspaper, AppColors.ink2, AppColors.surfaceSunk, 'Legal update', 'Supreme Court on default bail', 'Yesterday', false),
    ];
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Notifications'),
          const SizedBox(height: Space.md),
          for (final n in items) ...[
            Pressable(
              onTap: n.$7
                  ? () => push(context, const IncomingSosScreen(), fullscreen: true)
                  : n.$4 == 'New client request'
                      ? () => push(context, const ClientRequestsScreen())
                      : () {},
              scale: 0.99,
              child: Container(
                color: n.$7 ? AppColors.oxbloodSoft.withValues(alpha: 0.5) : null,
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: 14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  IconTile(n.$1, bg: n.$3, fg: n.$2, size: 40, radius: 20),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.$4, style: AppText.titleSm),
                      const SizedBox(height: 2),
                      Text(n.$5, style: AppText.bodySm),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Text(n.$6, style: AppText.caption),
                ]),
              ),
            ),
            const Hairline(indent: 72),
          ],
        ],
      ),
    );
  }
}
