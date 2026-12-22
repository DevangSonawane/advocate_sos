import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/sos_runtime.dart';
import '../../state/session.dart';
import 'incident_report_screen.dart';
import 'incoming_sos_screen.dart';
import 'sos_active_screen.dart';
import 'sos_countdown_screen.dart';
import 'sos_widgets.dart';

/// Opens the right SOS screen for an incident id (push tap, deep link, app
/// restart, `SOS_ALREADY_ACTIVE`): `GET /v1/sos/{id}` and route by
/// `myRole` and `status`. An alerted advocate who hasn't accepted gets 404
/// here and sees the brief instead.
class SosIncidentScreen extends StatefulWidget {
  const SosIncidentScreen({super.key, required this.incidentId, this.initial});
  final String incidentId;
  final SosIncident? initial;
  @override
  State<SosIncidentScreen> createState() => _SosIncidentScreenState();
}

class _SosIncidentScreenState extends State<SosIncidentScreen> with SosOnScreen {
  @override
  String get sosId => widget.incidentId;
  late SosIncident? inc = widget.initial;
  Object? error;
  bool brief = false;

  @override
  void initState() {
    super.initState();
    if (inc == null) _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final i = await SosService.instance.incident(widget.incidentId);
      if (mounted) setState(() => inc = i);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_FOUND' && Session.instance.role == Role.advocate) {
        setState(() => brief = true);
      } else {
        setState(() => error = e);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (brief) return IncomingSosScreen(incidentId: widget.incidentId);
    final i = inc;
    if (i == null) {
      return Scaffold(
        appBar: const TopBar(title: 'SOS', actions: [Call112Button(compact: true)]),
        body: error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock(),
      );
    }
    if (i.ended) return IncidentReportScreen(incidentId: i.id);
    return switch (i.myRole) {
      'responder' => IncomingSosScreen(incidentId: i.id),
      'requester' when i.status == 'countdown' => SosCountdownScreen(incident: i),
      _ => SosActiveScreen(incident: i),
    };
  }
}
