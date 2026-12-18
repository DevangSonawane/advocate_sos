import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_service.dart';
import '../../data/api/pager.dart';

/// "Court not listed" (`POST /v1/court-requests`). Pops the [CourtRequest].
class CourtRequestScreen extends StatefulWidget {
  const CourtRequestScreen({super.key, this.name});
  final String? name;
  @override
  State<CourtRequestScreen> createState() => _CourtRequestScreenState();
}

class _CourtRequestScreenState extends State<CourtRequestScreen> {
  late final name = TextEditingController(text: widget.name);
  final state = TextEditingController(), district = TextEditingController(), city = TextEditingController(), note = TextEditingController();
  Map<String, String> errors = const {};
  bool busy = false;

  @override
  void dispose() {
    for (final c in [name, state, district, city, note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    final e = {
      if (name.text.trim().length < 3) 'name': 'Enter the court\'s full name.',
      if (state.text.trim().length < 2) 'state': 'Enter the state.',
      if (note.text.trim().length > 500) 'note': 'Keep it under 500 characters.',
    };
    setState(() => errors = e);
    if (e.isNotEmpty) return;
    setState(() => busy = true);
    try {
      final r = await CourtService.instance.requestCourt(name: name.text, state: state.text, district: district.text, city: city.text, note: note.text);
      if (!mounted) return;
      showToast(context, 'Request sent');
      Navigator.of(context).pop(r);
    } on ApiException catch (x) {
      if (!mounted) return;
      x.fields.isNotEmpty ? setState(() => errors = x.fields) : showApiError(context, x);
    } catch (x) {
      if (mounted) showApiError(context, x);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Court not listed'),
        body: ListView(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl), children: [
          AppField(label: 'Court name', controller: name, hint: 'e.g. Civil Court, Baramati', error: errors['name']),
          const SizedBox(height: Space.md),
          AppField(label: 'State', controller: state, hint: 'e.g. Maharashtra', error: errors['state']),
          const SizedBox(height: Space.md),
          AppField(label: 'District (optional)', controller: district, error: errors['district']),
          const SizedBox(height: Space.md),
          AppField(label: 'City or town (optional)', controller: city, error: errors['city']),
          const SizedBox(height: Space.md),
          AppField(label: 'Note (optional)', controller: note, maxLines: 3, hint: 'Anything that helps us find it', error: errors['note']),
          const SizedBox(height: Space.md),
          const NoteBox('We check it and add it to the list. See the answer in My court requests.', icon: LucideIcons.info),
        ]),
        bottomNavigationBar: BottomActionBar(child: AppButton(busy ? 'Sending…' : 'Send request', onTap: busy ? null : _send)),
      );
}

/// My court requests. No push says when one is decided, so it reloads each
/// time it opens. Pops the [Court] to use from an approved or merged one.
class MyCourtRequestsScreen extends StatefulWidget {
  const MyCourtRequestsScreen({super.key, this.pick = false});

  /// Opened from a court picker: an added court can be picked.
  final bool pick;
  @override
  State<MyCourtRequestsScreen> createState() => _MyCourtRequestsScreenState();
}

class _MyCourtRequestsScreenState extends State<MyCourtRequestsScreen> {
  late final pager = Pager<CourtRequest>((c) => CourtService.instance.myRequests(cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(actions: [
          CircleIconButton(LucideIcons.plus, onTap: () async {
            if (await push<CourtRequest>(context, const CourtRequestScreen()) != null && mounted) pager.load(reset: true);
          }),
        ]),
        body: PagedList<CourtRequest>(
          pager: pager,
          empty: 'No court requests',
          emptyIcon: LucideIcons.landmark,
          header: const [PageHeading('My court requests'), SizedBox(height: Space.md)],
          builder: (context, r) => AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.name, style: AppText.titleSm),
                    const SizedBox(height: 2),
                    Text([?r.city, ?r.district, r.state].join(', '), style: AppText.caption),
                  ]),
                ),
                switch (r.status) {
                  'approved' || 'merged' => const Pill('Added', tone: Tone.green),
                  'rejected' => const Pill('Not added', tone: Tone.red),
                  _ => const Pill('In review', tone: Tone.amber),
                },
              ]),
              if (r.rejectReason != null) ...[const SizedBox(height: 10), NoteBox(r.rejectReason!, icon: LucideIcons.info)],
              if (r.court != null) ...[
                const SizedBox(height: 10),
                Text('Listed as ${r.court!.name}', style: AppText.bodySm),
                if (widget.pick) ...[const SizedBox(height: 10), AppButton('Use this court', compact: true, onTap: () => Navigator.of(context).pop(r.court))],
              ],
            ]),
          ),
        ),
      );
}
