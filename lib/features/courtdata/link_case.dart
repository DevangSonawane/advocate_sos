import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show normaliseCnr;
import '../../data/api/court_data_service.dart';
import '../cases/case_detail_screen.dart';
import 'court_widgets.dart';

/// Opens a case at its "From court" tab.
Future<void> openLinkedCase(BuildContext context, String caseId) => push(context, CaseDetailScreen(caseId: caseId, initialTab: CaseDetailScreen.courtTab));

/// Looks [cnr] up and shows the preview; returns the id of the case that was
/// linked, or null. A new case is made unless [caseId] is given. Lookup
/// errors are thrown for the caller to show.
Future<String?> lookupAndLink(BuildContext context, String cnr, {String? caseId, bool caseHasCourt = false}) async {
  final found = await CourtDataService.instance.lookup(cnr);
  if (!context.mounted) return null;
  return push<String>(context, LinkPreviewScreen(found: found, caseId: caseId, caseHasCourt: caseHasCourt));
}

/// CNR field with "Look up": 4 letters + 12 digits.
class CnrForm extends StatefulWidget {
  const CnrForm({super.key, this.initial, this.caseId, this.caseHasCourt = false, required this.onLinked});
  final String? initial;
  final String? caseId;
  final bool caseHasCourt;
  final ValueChanged<String> onLinked;
  @override
  State<CnrForm> createState() => _CnrFormState();
}

class _CnrFormState extends State<CnrForm> {
  late final cnr = TextEditingController(text: widget.initial);
  String? error;
  bool busy = false;

  @override
  void dispose() {
    cnr.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (busy) return;
    if (!courtCnrValid(cnr.text)) {
      setState(() => error = 'A CNR is 4 letters and 12 digits, e.g. DLND020047882015.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await lookupAndLink(context, cnr.text, caseId: widget.caseId, caseHasCourt: widget.caseHasCourt);
      if (id != null && mounted) widget.onLinked(id);
    } on ApiException catch (e) {
      if (!mounted) return;
      final own = e.fields['cnr'] ?? (e.code == 'CNR_NOT_FOUND' ? apiErrorText(e) : null);
      own == null ? showApiError(context, e) : setState(() => error = own);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => courtPad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppField(
          label: 'CNR number',
          controller: cnr,
          hint: 'DLND020047882015',
          mono: true,
          error: error,
          helper: '4 letters and 12 digits. Spaces and dashes are removed.',
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _go(),
          onChanged: (_) {
            if (error != null) setState(() => error = null);
          },
        ),
        const SizedBox(height: Space.md),
        AppButton(busy ? 'Looking up…' : 'Look up', icon: LucideIcons.search, onTap: busy ? null : _go),
      ]));
}

/// The court record before linking. Pops the linked case's id.
class LinkPreviewScreen extends StatefulWidget {
  const LinkPreviewScreen({super.key, required this.found, this.caseId, this.caseHasCourt = false});
  final CourtLookup found;

  /// Link this case; null = make a new one.
  final String? caseId;

  /// The case keeps its own court, so none has to be picked.
  final bool caseHasCourt;
  @override
  State<LinkPreviewScreen> createState() => _LinkPreviewScreenState();
}

class _LinkPreviewScreenState extends State<LinkPreviewScreen> {
  late List<CourtCandidate> candidates = widget.found.matchNeeded && !widget.caseHasCourt && _other == null ? widget.found.candidates : const [];
  late bool needCourt = widget.found.matchNeeded && !widget.caseHasCourt && _other == null;
  String? courtId;
  bool busy = false;

  CourtRecord get rec => widget.found.data.record;

  /// Another case of mine that already has this CNR.
  String? get _other => widget.found.existingCaseId == widget.caseId ? null : widget.found.existingCaseId;

  Future<void> _link(String? caseId) async {
    if (needCourt && courtId == null) {
      showToast(context, 'Choose the court this case is in.', icon: LucideIcons.landmark);
      return;
    }
    setState(() => busy = true);
    try {
      final s = CourtDataService.instance;
      final id = caseId == null ? await s.linkNew(rec.cnr, courtId: courtId) : await s.linkCase(caseId, rec.cnr, courtId: courtId);
      if (!mounted) return;
      showToast(context, caseId == null ? 'Case added from court' : 'Linked to court data');
      Navigator.of(context).pop(id);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'COURT_MATCH_NEEDED') {
        setState(() {
          candidates = CourtCandidate.of(e);
          needCourt = true;
          courtId = null;
        });
      }
      showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final other = _other;
    final linkable = other != null && widget.caseId == null && !widget.found.linked;
    return Scaffold(
      appBar: const TopBar(title: 'Case from court'),
      body: ListView(
        padding: EdgeInsets.only(top: Space.sm, bottom: pageBottom(context)),
        children: [
          CourtRecordView(record: rec, data: widget.found.data),
          if (widget.found.matched != null && other == null && !widget.caseHasCourt) ...[
            const SectionHeader('Court'),
            GroupedList(children: [ListRow(leading: const IconTile(LucideIcons.landmark), title: widget.found.matched!.name, subtitle: widget.found.matched!.place, chevron: false)]),
          ],
          if (needCourt) ...[
            const SectionHeader('Which court is it in?'),
            if (candidates.isEmpty)
              courtPad(const NoteBox('No matching court was found. Add the case by hand and choose its court there, then link it.'))
            else
              GroupedList(children: [
                for (final c in candidates)
                  ListRow(
                    title: c.name,
                    subtitle: c.place,
                    chevron: false,
                    trailing: Icon(courtId == c.id ? LucideIcons.circleCheck : LucideIcons.circle, size: 20, color: courtId == c.id ? AppColors.navy : AppColors.ink4),
                    onTap: () => setState(() => courtId = c.id),
                  ),
              ]),
          ],
          const SizedBox(height: Space.lg),
          if (other != null) ...[
            courtPad(const NoteBox('This case is already in your list.', icon: LucideIcons.circleCheck)),
            const SizedBox(height: Space.sm),
            if (linkable) ...[
              courtPad(AppButton(busy ? 'Linking…' : 'Link it to court data', icon: LucideIcons.link, onTap: busy ? null : () => _link(other))),
              const SizedBox(height: Space.xs),
            ],
            courtPad(AppButton('Open case', tone: linkable ? ButtonTone.secondary : ButtonTone.primary, onTap: () => push(context, CaseDetailScreen(caseId: other)))),
          ] else ...[
            courtPad(AppButton(
              busy ? 'Linking…' : (widget.caseId == null ? 'Add to my cases' : 'Link to this case'),
              icon: widget.caseId == null ? LucideIcons.plus : LucideIcons.link,
              onTap: busy || (needCourt && candidates.isEmpty) ? null : () => _link(widget.caseId),
            )),
            const SizedBox(height: Space.sm),
            courtPad(NoteBox(widget.caseId == null
                ? 'The next court date is added to your diary with reminders, and the case is kept up to date.'
                : 'Only empty fields are filled. Nothing you typed changes. The next court date is added to your diary with reminders.')),
          ],
        ],
      ),
    );
  }
}

/// What the court says about a case, with its source label.
class CourtRecordView extends StatelessWidget {
  const CourtRecordView({super.key, required this.record, required this.data});
  final CourtRecord record;
  final CourtData data;

  @override
  Widget build(BuildContext context) {
    final r = record;
    Widget? date(String k, String? v) => v == null ? null : KeyValue(k, courtDate(v));
    Widget? text(String k, String? v) => v == null ? null : KeyValue(k, v);
    Widget? names(String k, List<String> v) => v.isEmpty ? null : KeyValue(k, v.join(', '));
    return courtPad(AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (r.status != null) Pill(courtWords(r.status!), tone: Tone.amber, dot: true),
          if (r.stage != null) Pill(courtWords(r.stage!)),
        ]),
        const SizedBox(height: 12),
        Text(r.title, style: AppText.h3),
        const SizedBox(height: Space.xs),
        date('Next date', r.nextHearingDate) ?? const KeyValue('Next date', 'Not given'),
        KeyValue('CNR', normaliseCnr(r.cnr), mono: true),
        ?text('Case type', r.caseType),
        ?text('Registration no.', r.registrationNumber),
        ?date('Registered on', r.registrationDate),
        ?text('Filing no.', r.filingNumber),
        ?date('Filed on', r.filingDate),
        ?text('Court', r.courtName),
        ?text('Court no.', r.courtNo),
        if (r.district != null || r.state != null) KeyValue('Place', [?r.district, ?r.state].join(', ')),
        ?names('Judges', r.judges),
        ?names('Petitioners', r.petitioners),
        ?names('Their advocates', r.petitionerAdvocates),
        ?names('Respondents', r.respondents),
        ?names('Their advocates', r.respondentAdvocates),
        ?text('Acts and sections', r.actsAndSections),
        ?date('First hearing', r.firstHearingDate),
        ?date('Last hearing', r.lastHearingDate),
        ?date('Decided on', r.decisionDate),
        ?text('Disposal', r.disposalType),
        const SizedBox(height: Space.sm),
        SourceLabel(data.source, detail: data.lastSyncedAt == null ? null : 'Updated ${Fmt.ago(data.lastSyncedAt!)}'),
      ]),
    ));
  }
}
