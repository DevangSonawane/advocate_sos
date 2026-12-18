import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypes;
import '../../data/api/consultation_service.dart' show preferredModes;
import '../../data/api/open_request_service.dart';
import '../../services/location_service.dart';

/// A client's request to the verified advocates nearby
/// (`POST /v1/open-requests`), or an edit until the first advocate accepts
/// (`PATCH`; the urgency stays). Pops the saved [MyOpenRequest].
class CreateLeadScreen extends StatefulWidget {
  const CreateLeadScreen({super.key, this.edit});
  final MyOpenRequest? edit;
  @override
  State<CreateLeadScreen> createState() => _CreateLeadScreenState();
}

class _CreateLeadScreenState extends State<CreateLeadScreen> {
  late String matter = widget.edit?.matterType ?? caseTypes.keys.first;
  late String mode = widget.edit?.preferredMode ?? preferredModes.keys.first;
  late String urgency = widget.edit?.urgency ?? 'this_week';
  late final desc = TextEditingController(text: widget.edit?.description);
  late final area = TextEditingController(text: widget.edit?.areaText);
  Map<String, String> errors = const {};
  bool busy = false;

  @override
  void dispose() {
    desc.dispose();
    area.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final n = desc.text.trim().length, a = area.text.trim().length;
    final e = {
      if (n < 10) 'description': 'Add a few details so advocates can help (at least 10 characters).',
      if (n > 2000) 'description': 'Keep it under 2,000 characters.',
      if (a < 2) 'areaText': 'Enter your area, e.g. Shivajinagar, Pune.',
    };
    setState(() => errors = e);
    if (e.isNotEmpty) return;
    setState(() => busy = true);
    try {
      final svc = OpenRequestService.instance;
      final MyOpenRequest r;
      if (widget.edit != null) {
        r = await svc.update(widget.edit!.id, matterType: matter, description: desc.text, areaText: area.text, preferredMode: mode);
      } else {
        final p = await LocationService.instance.here(ask: true);
        if (!mounted) return;
        if (p == null) {
          final open = await confirm(context, title: 'Turn on location', message: 'Your location finds advocates near you. They only see your area and a rounded distance.', action: 'Open settings', destructive: false);
          if (open) LocationService.instance.openSettings();
          return;
        }
        r = await svc.post(matterType: matter, description: desc.text, areaText: area.text, preferredMode: mode, urgency: urgency, lat: p.lat, lng: p.lng);
      }
      if (!mounted) return;
      showToast(context, widget.edit == null ? 'Request posted' : 'Request updated');
      Navigator.of(context).pop(r);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'CONTACT_IN_TEXT') {
        setState(() => errors = e.fields.isNotEmpty ? e.fields : {'description': apiErrorText(e)});
      } else if (e.fields.isNotEmpty) {
        setState(() => errors = e.fields);
      } else {
        showApiError(context, e);
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.edit != null;
    return Scaffold(
      appBar: TopBar(title: editing ? 'Edit request' : 'Post a request'),
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)),
        children: [
          const NoteBox('Verified advocates near you see your matter, area and rough distance. Your name is shown only to those who accept (3 at most). Your phone and email are never shown.', icon: LucideIcons.shieldCheck),
          const SizedBox(height: Space.lg),
          Text('Type of matter', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in caseTypes.entries) ChoiceChipX(e.value, selected: matter == e.key, onTap: () => setState(() => matter = e.key))]),
          const SizedBox(height: Space.md),
          AppField(label: 'What do you need help with?', controller: desc, maxLines: 5, hint: 'What happened, and any court dates or notices. No phone numbers, emails or links.', error: errors['description']),
          const SizedBox(height: Space.md),
          AppField(label: 'Your area', controller: area, hint: 'e.g. Shivajinagar, Pune', error: errors['areaText']),
          const SizedBox(height: Space.md),
          Text('How would you like to talk?', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final e in preferredModes.entries) ChoiceChipX(e.value, selected: mode == e.key, onTap: () => setState(() => mode = e.key))]),
          if (!editing) ...[
            const SizedBox(height: Space.md),
            Text('When do you need help?', style: AppText.label),
            const SizedBox(height: Space.xs),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final e in requestUrgencies.entries) ChoiceChipX(e.value, selected: urgency == e.key, onTap: () => setState(() => urgency = e.key))]),
            const SizedBox(height: 6),
            Text('Open to advocates for ${requestOpenFor[urgency]}.', style: AppText.caption),
          ],
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton(busy ? (editing ? 'Saving…' : 'Posting…') : (editing ? 'Save' : 'Post request'), icon: editing ? null : LucideIcons.send, onTap: busy ? null : _submit),
      ),
    );
  }
}
