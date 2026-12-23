import '../../core/ui.dart';
import 'responder_hub_screen.dart';
import 'sos_screen.dart';

/// The advocate's SOS tab (guide 11a §a): the same SOS button clients have,
/// and responding to others. The button comes first, so it is one tap away
/// for every advocate, verified or not.
class AdvocateSosTab extends StatefulWidget {
  const AdvocateSosTab({super.key, this.initial = 0});

  /// 0 get help, 1 respond.
  final int initial;
  @override
  State<AdvocateSosTab> createState() => _AdvocateSosTabState();
}

class _AdvocateSosTabState extends State<AdvocateSosTab> {
  late int index = widget.initial;
  int alerts = 0;

  @override
  Widget build(BuildContext context) {
    final pick = Segmented(
      items: ['Get help', alerts == 0 ? 'Respond' : 'Respond · $alerts'],
      index: index,
      onChanged: (i) => setState(() => index = i),
    );
    return IndexedStack(index: index, children: [
      TickerMode(enabled: index == 0, child: SosScreen(header: pick)),
      ResponderHubScreen(
        header: pick,
        onAlerts: (n) {
          if (mounted && n != alerts) setState(() => alerts = n);
        },
      ),
    ]);
  }
}
