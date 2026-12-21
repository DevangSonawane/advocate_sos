import '../../core/ui.dart';
import '../../data/api/bar_council_service.dart';

class BarBenchScreen extends StatefulWidget {
  const BarBenchScreen({super.key});

  @override
  State<BarBenchScreen> createState() => _BarBenchScreenState();
}

class _BarBenchScreenState extends State<BarBenchScreen> {
  late Future<List<BarMember>> _future = BarCouncilService.instance.bench();

  Future<void> _reload() async {
    setState(() => _future = BarCouncilService.instance.bench());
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
                const PageHeading('Bar bench', subtitle: 'Judges and bench members for your courts.'),
                const SizedBox(height: Space.md),
                if (snap.connectionState != ConnectionState.done && items.isEmpty)
                  const LoadingBlock()
                else if (snap.hasError && items.isEmpty)
                  ErrorBlock(error: snap.error!, onRetry: _reload)
                else if (items.isEmpty)
                  const EmptyBlock('No bench members found', icon: LucideIcons.gavel)
                else
                  for (final m in items)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Avatar(memberName(m), size: 46, photoUrl: m.photoUrl),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(m.name, style: AppText.titleSm),
                                const SizedBox(height: 2),
                                Text(
                                  [m.designation, if ((m.barName ?? '').isNotEmpty) m.barName!].join(' · '),
                                  style: AppText.caption,
                                ),
                              ]),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }

  String memberName(BarMember m) => m.name.isEmpty ? 'Member' : m.name;
}
