import '../../core/ui.dart';
import '../../data/api/bar_council_service.dart';

class BarElectedScreen extends StatefulWidget {
  const BarElectedScreen({super.key});

  @override
  State<BarElectedScreen> createState() => _BarElectedScreenState();
}

class _BarElectedScreenState extends State<BarElectedScreen> {
  late Future<List<BarMember>> _future = BarCouncilService.instance.elected();

  Future<void> _reload() async {
    setState(() => _future = BarCouncilService.instance.elected());
    await _future.catchError((_) => const <BarMember>[]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<BarMember>>(
          future: _future,
          builder: (context, snap) {
            final items = snap.data ?? const <BarMember>[];
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                const PageHeading('Bar elected', subtitle: 'Elected office bearers of your bar association.'),
                const SizedBox(height: Space.md),
                if (snap.connectionState != ConnectionState.done && items.isEmpty)
                  const LoadingBlock()
                else if (snap.hasError && items.isEmpty)
                  ErrorBlock(error: snap.error!, onRetry: _reload)
                else if (items.isEmpty)
                  const EmptyBlock('No elected members found', icon: LucideIcons.users)
                else
                  for (final m in items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: _MemberCard(member: m),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member});
  final BarMember member;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Avatar(member.name, size: 46, photoUrl: member.photoUrl),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(member.name, style: AppText.titleSm),
              const SizedBox(height: 2),
              Text(
                [member.designation, if ((member.barName ?? '').isNotEmpty) member.barName!].join(' · '),
                style: AppText.caption,
              ),
              if ((member.term ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Pill(member.term!, tone: Tone.navy),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}
