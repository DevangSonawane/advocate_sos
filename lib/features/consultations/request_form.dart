import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypes;
import '../../data/api/consultation_service.dart';
import '../../data/api/sos_service.dart' show GeoPoint;
import 'consultation_screen.dart';
import 'slot_form.dart';

/// A client's "Request consultation" (`POST /v1/consultations`). Opens the
/// new request, or the one already open with this advocate.
Future<void> requestConsultation(BuildContext context, {required String advocateId, required String name, GeoPoint? near}) async {
  final c = await showAppSheet<Consultation>(
    context,
    title: 'Request a consultation',
    subtitle: '$name can accept, suggest a time or decline.',
    child: _RequestForm(advocateId: advocateId, near: near),
  );
  if (c != null && context.mounted) push(context, ConsultationDetailScreen(id: c.id, initial: c));
}

class _RequestForm extends StatefulWidget {
  const _RequestForm({required this.advocateId, this.near});
  final String advocateId;
  final GeoPoint? near;
  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final text = TextEditingController();
  String matter = caseTypes.keys.first;
  String mode = 'in_person';
  DateTime? preferredAt;
  Map<String, String> errors = const {};
  bool busy = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final n = text.text.trim().length;
    if (n < 10 || n > 2000) return setState(() => errors = {'description': n < 10 ? 'Add a little more (at least 10 characters).' : 'Keep it under 2,000 characters.'});
    setState(() {
      busy = true;
      errors = const {};
    });
    try {
      final c = await ConsultationService.instance.request(
        advocateId: widget.advocateId,
        matterType: matter,
        description: text.text,
        preferredMode: mode,
        preferredAt: preferredAt,
        lat: widget.near?.lat,
        lng: widget.near?.lng,
      );
      if (!mounted) return;
      showToast(context, 'Request sent');
      Navigator.of(context).pop(c);
    } on ApiException catch (e) {
      if (!mounted) return;
      final open = e.details?['consultation'];
      if (e.code == 'CONSULTATION_ALREADY_OPEN' && open is Map && open['createdAt'] != null) {
        showToast(context, apiErrorText(e), icon: LucideIcons.info);
        Navigator.of(context).pop(Consultation.fromJson(open.cast<String, dynamic>()));
        return;
      }
      setState(() {
        busy = false;
        errors = e.fields;
      });
      if (e.fields.isEmpty) showApiError(context, e);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Type of matter', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: matter == e.key, onTap: () => setState(() => matter = e.key))]),
          const SizedBox(height: Space.md),
          AppField(label: 'Briefly describe your issue', controller: text, maxLines: 3, hint: 'What happened, and what help do you need?', error: errors['description']),
          const SizedBox(height: Space.md),
          Text('How would you like to talk?', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in preferredModes.entries) ChoiceChipX(e.value, selected: mode == e.key, onTap: () => setState(() => mode = e.key))]),
          const SizedBox(height: Space.md),
          SelectField(
            label: 'Preferred time (optional)',
            value: preferredAt == null ? 'Any time' : Fmt.when(preferredAt!),
            icon: LucideIcons.calendar,
            onTap: () async {
              final w = await pickFuture(context, initial: preferredAt);
              if (w != null && mounted) setState(() => preferredAt = w);
            },
          ),
          if (errors['preferredAt'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(errors['preferredAt']!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
          const SizedBox(height: Space.lg),
          AppButton(busy ? 'Sending…' : 'Send request', onTap: busy ? null : _send),
        ]),
      );
}
