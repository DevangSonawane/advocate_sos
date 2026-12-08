import '../../core/ui.dart';

/// Advocate's inbox of consultation requests sent from the client app.
class ClientRequestsScreen extends StatefulWidget {
  const ClientRequestsScreen({super.key});
  @override
  State<ClientRequestsScreen> createState() => _ClientRequestsScreenState();
}

class _ClientRequestsScreenState extends State<ClientRequestsScreen> {
  final decided = <int, bool>{};

  static const requests = [
    ('Rahul Gaikwad', 'Property dispute', 'My uncle has filed a suit claiming my late father\'s flat in Kothrud. I have received a court summons for next week.', 'In person', '2h ago', '3.1 km'),
    ('Pooja Deshmukh', 'Cheque bounce', 'A client\'s cheque of ₹2.4 lakh was returned unpaid. I want to send a legal notice under Section 138.', 'Phone call', 'Yesterday', '5.6 km'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Client requests', subtitle: 'People who found you on AdvocateSOS and asked for a consultation.'),
          const SizedBox(height: Space.lg),
          for (var i = 0; i < requests.length; i++)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Avatar(requests[i].$1, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(requests[i].$1, style: AppText.titleSm),
                        Text('${requests[i].$5} · ${requests[i].$6} away', style: AppText.caption),
                      ]),
                    ),
                    Pill(requests[i].$2, tone: Tone.navy),
                  ]),
                  const SizedBox(height: 12),
                  Text(requests[i].$3, style: AppText.body.copyWith(color: AppColors.ink)),
                  const SizedBox(height: 10),
                  Row(children: [
                    const Icon(LucideIcons.calendarClock, size: 14, color: AppColors.ink3),
                    const SizedBox(width: 6),
                    Text('Prefers: ${requests[i].$4}', style: AppText.caption),
                  ]),
                  const SizedBox(height: Space.md),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: decided.containsKey(i)
                        ? Row(key: const ValueKey('done'), children: [
                            Icon(decided[i]! ? LucideIcons.circleCheck : LucideIcons.circleX, size: 16, color: decided[i]! ? AppColors.green : AppColors.ink3),
                            const SizedBox(width: 8),
                            Text(decided[i]! ? 'Accepted · chat opened with client' : 'Declined politely', style: AppText.label.copyWith(color: decided[i]! ? AppColors.green : AppColors.ink3)),
                          ])
                        : Row(key: const ValueKey('ask'), children: [
                            Expanded(child: AppButton('Decline', compact: true, tone: ButtonTone.secondary, onTap: () => setState(() => decided[i] = false))),
                            const SizedBox(width: Space.sm),
                            Expanded(child: AppButton('Accept', compact: true, onTap: () => setState(() => decided[i] = true))),
                          ]),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
