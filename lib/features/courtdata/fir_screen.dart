import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_data_service.dart';
import '../../data/api/notification_service.dart';
import 'court_widgets.dart';

/// 17-9: checks for the FIR copy (free), then opens it. Pops true when the
/// court record has no FIR after all, so its entry is hidden.
class FirScreen extends StatefulWidget {
  const FirScreen({super.key, required this.caseId, required this.fir});
  final String caseId;
  final FirDetails fir;
  @override
  State<FirScreen> createState() => _FirScreenState();
}

class _FirScreenState extends State<FirScreen> {
  FirCopy? copy;
  Object? error;
  bool busy = false;
  List<FirStation> stations = const [];

  /// Correct the police station by hand.
  bool fixing = false;
  final station = TextEditingController(), district = TextEditingController();
  StreamSubscription<void>? _push;

  @override
  void initState() {
    super.initState();
    if (courtDataAllowed) _check();
    // `court.fir_ready` arrives as a push or over the socket.
    _push = NotificationService.instance.incoming.listen((_) {
      if ((copy?.fetching ?? false) && !busy) _check();
    });
  }

  @override
  void dispose() {
    _push?.cancel();
    station.dispose();
    district.dispose();
    super.dispose();
  }

  Future<void> _run(Future<FirCopy> Function() send, {bool open = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final c = await send();
      if (!mounted) return;
      setState(() {
        copy = c;
        stations = const [];
        fixing = false;
      });
      if (open && c.pdf != null) await openExternal(context, c.pdf!.url);
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'FIR_NOT_IN_CASE':
          showApiError(context, e);
          Navigator.of(context).pop(true);
        case 'COURT_DATA_NOT_ENABLED':
          showToast(context, 'FIR copies are not available right now.', icon: LucideIcons.circleAlert);
          Navigator.of(context).pop();
        case 'AMBIGUOUS_STATION' || 'UNKNOWN_STATION':
          setState(() {
            stations = FirStation.of(e);
            fixing = stations.isEmpty;
            error = e;
          });
        default:
          setState(() => error = e);
          if (e.code == 'PLAN_LIMIT_REACHED') showApiError(context, e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _check({String? name, String? code, String? inDistrict}) => _run(() => CourtDataService.instance.firLookup(widget.caseId, station: name, stationCode: code, district: inDistrict));
  Future<void> _open() => _run(() => CourtDataService.instance.firPdf(widget.caseId), open: true);

  void _sendStation() {
    if (station.text.trim().length < 2 && district.text.trim().length < 2) {
      showToast(context, 'Enter the police station or district.', icon: LucideIcons.circleAlert);
      return;
    }
    _check(name: station.text, inDistrict: district.text);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fir, c = copy;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
        const PageHeading('FIR copy'),
        const SizedBox(height: Space.md),
        CourtDataGate(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            courtPad(AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (f.caseNumber != null) KeyValue('FIR no.', f.caseNumber!),
                if (f.year != null) KeyValue('Year', f.year!),
                if (f.policeStation != null) KeyValue('Police station', f.policeStation!),
                const SizedBox(height: Space.xs),
                const SourceLabel(courtSourceLabel),
              ]),
            )),
            const SizedBox(height: Space.sm),
            if (c != null) ...[
              courtPad(AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.statusText, style: AppText.titleSm),
                  if (c.fetching) ...[const SizedBox(height: 4), Text('You get a notification when it is ready.', style: AppText.bodySm)],
                  if (c.error != null) ...[const SizedBox(height: 4), Text(c.error!, style: AppText.bodySm)],
                  for (final (k, v) in c.details) KeyValue(k, v),
                  const SizedBox(height: Space.xs),
                  SourceLabel(c.label, icon: LucideIcons.fileCheck),
                ]),
              )),
              const SizedBox(height: Space.md),
              if (!c.unavailable)
                courtPad(AppButton(
                  busy ? 'Please wait…' : (c.fetching ? 'Check again' : (c.stored ? 'Open FIR copy' : 'Get FIR copy')),
                  icon: c.fetching ? LucideIcons.rotateCw : LucideIcons.fileText,
                  onTap: busy ? null : _open,
                )),
            ],
            if (error != null) ErrorBlock(error: error!, onRetry: stations.isEmpty && !fixing ? _check : null),
            if (busy && c == null) const LoadingBlock(),
            if (stations.isNotEmpty) ...[
              const SectionHeader('Which police station?'),
              GroupedList(children: [
                for (final s in stations) ListRow(title: s.name, subtitle: s.district, onTap: busy ? null : () => s.code == null ? _check(name: s.name, inDistrict: s.district) : _check(code: s.code)),
              ]),
            ],
            if (fixing) ...[
              const SectionHeader('Correct the police station'),
              courtPad(Column(children: [
                AppField(label: 'Police station', controller: station, hint: f.policeStation ?? 'Shivajinagar'),
                const SizedBox(height: Space.md),
                AppField(label: 'District', controller: district, hint: 'Pune'),
                const SizedBox(height: Space.md),
                AppButton('Check again', tone: ButtonTone.secondary, onTap: busy ? null : _sendStation),
              ])),
            ] else if (!busy && (c == null || !c.stored)) ...[
              const SizedBox(height: Space.xs),
              courtPad(AppButton('Wrong police station?', tone: ButtonTone.ghost, onTap: () => setState(() => fixing = true))),
            ],
          ]),
        ),
      ]),
    );
  }
}
