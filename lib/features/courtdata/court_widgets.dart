import '../../core/ui.dart';
import '../../data/api/court_data_service.dart';
import '../../state/session.dart';

/// Verified advocates only; clients never see court data (guide M17).
bool get courtDataAllowed => Session.instance.verifiedAdvocate;

Widget courtPad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: w);

/// "20 Jan 2027" for `2027-01-20…`; any other form as the court wrote it.
String courtDate(String d) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])-([0-2]\d|3[01])').hasMatch(d) ? Fmt.date(d.substring(0, 10)) : d;

/// "ARGUMENTS" → "Arguments".
String courtWords(String s) => s == s.toUpperCase() && s.length > 1 ? s[0] + s.substring(1).toLowerCase() : s;

/// Where the data on screen comes from: always shown with court data.
class SourceLabel extends StatelessWidget {
  const SourceLabel(this.label, {super.key, this.detail, this.icon = LucideIcons.landmark});
  final String label;
  final String? detail;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 13, color: AppColors.ink3)),
        const SizedBox(width: 6),
        Expanded(child: Text([label, ?detail].join(' · '), style: AppText.caption)),
      ]);
}

/// Shows [child] only where court data can be used; otherwise says why not.
class CourtDataGate extends StatelessWidget {
  const CourtDataGate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Session.instance, CourtDataService.instance]),
        builder: (context, _) {
          if (Session.instance.role == Role.client) return const _Closed('This is for advocates only.', LucideIcons.lock);
          if (!courtDataAllowed) return const _Closed(verifiedOnly, LucideIcons.badgeCheck);
          if (CourtDataService.instance.isOff(CourtFeature.data)) return _Closed('Court data is not available right now', LucideIcons.cloudOff, onRetry: CourtDataService.instance.clear);
          return child;
        },
      );
}

class _Closed extends StatelessWidget {
  const _Closed(this.text, this.icon, {this.onRetry});
  final String text;
  final IconData icon;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          EmptyBlock(text, icon: icon),
          if (onRetry != null) ...[const SizedBox(height: Space.sm), courtPad(AppButton('Try again', tone: ButtonTone.secondary, icon: LucideIcons.rotateCw, onTap: onRetry))],
        ]),
      );
}

/// Loads something once and shows it, with loading, error and pull to refresh.
class CourtPage<T> extends StatefulWidget {
  const CourtPage({super.key, required this.title, required this.load, required this.builder});
  final String title;
  final Future<T> Function() load;
  final List<Widget> Function(BuildContext context, T data) builder;
  @override
  State<CourtPage<T>> createState() => _CourtPageState<T>();
}

class _CourtPageState<T> extends State<CourtPage<T>> {
  T? data;
  Object? error;

  @override
  void initState() {
    super.initState();
    if (courtDataAllowed) _load();
  }

  Future<void> _load() async {
    if (error != null) setState(() => error = null);
    try {
      final d = await widget.load();
      if (mounted) setState(() => data = d);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Scaffold(
      appBar: const TopBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            PageHeading(widget.title),
            const SizedBox(height: Space.md),
            CourtDataGate(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (error != null) ErrorBlock(error: error!, onRetry: _load),
                if (d != null) ...widget.builder(context, d) else if (error == null) const LoadingBlock(),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
