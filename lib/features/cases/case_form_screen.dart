import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/court_service.dart';
import '../courts/court_picker.dart';
import 'case_detail_screen.dart';

/// Add a case (`POST /v1/cases`) or edit one (`PATCH /v1/cases/{id}`, only
/// the changed fields; an emptied field is sent as `null` to clear it).
class CaseFormScreen extends StatefulWidget {
  const CaseFormScreen({
    super.key,
    this.edit,
    this.initialTitle,
    this.initialCaseNo,
    this.initialCnr,
    this.initialType,
    this.initialAct,
    this.initialStage,
    this.initialOpponent,
  });
  final CaseInfo? edit;
  final String? initialTitle;
  final String? initialCaseNo;
  final String? initialCnr;
  final String? initialType;
  final String? initialAct;
  final String? initialStage;
  final String? initialOpponent;
  @override
  State<CaseFormScreen> createState() => _CaseFormScreenState();
}

class _CaseFormScreenState extends State<CaseFormScreen> {
  CaseInfo? get e => widget.edit;
  bool get editing => e != null;

  late String? type = e?.type ?? widget.initialType;
  late final title = TextEditingController(text: e?.title ?? widget.initialTitle);
  late final caseNo = TextEditingController(text: e?.caseNo ?? widget.initialCaseNo);
  late final cnr = TextEditingController(text: e?.cnr ?? widget.initialCnr);
  late final courtroom = TextEditingController(text: e?.courtroom);
  late final judge = TextEditingController(text: e?.judge);
  late final act = TextEditingController(text: e?.act ?? widget.initialAct);
  late final stage = TextEditingController(text: e?.stage ?? widget.initialStage);
  late final opponent = TextEditingController(text: e?.opponent ?? widget.initialOpponent);
  late final clientName = TextEditingController(text: e?.client?.name);
  late final clientPhone = TextEditingController(text: e?.client?.phone?.replaceFirst('+91', ''));
  late Court? court = e?.court;
  late String? filedOn = e?.filedOn;
  String? nextHearingOn;
  bool invite = false;
  late bool shared = e?.sharedWithClient ?? true;
  late bool feesShared = e?.feesSharedWithClient ?? false;

  Map<String, String> errors = {};
  bool busy = false;
  CaseInfo? clash;

  @override
  void dispose() {
    for (final c in [title, caseNo, cnr, courtroom, judge, act, stage, opponent, clientName, clientPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Checks done in the app before sending (the server checks again).
  Map<String, String> _localErrors() => {
        if (title.text.trim().isEmpty) 'title': 'Title is required.',
        if (type == null) 'type': 'Choose the case type.',
        if (cnr.text.trim().isNotEmpty && !cnrValid(cnr.text)) 'cnr': 'A CNR is 16 letters and digits, e.g. MHPU010011872025.',
        if (clientPhone.text.trim().isNotEmpty && !RegExp(r'^[6-9]\d{9}$').hasMatch(clientPhone.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^91(?=\d{10}$)'), ''))) 'client.phone': 'Enter a 10-digit mobile number.',
        if (clientPhone.text.trim().isNotEmpty && clientName.text.trim().isEmpty) 'client.name': 'Add the client\'s name.',
        if (invite && clientPhone.text.trim().isEmpty) 'client.phone': 'Add the client\'s mobile number to invite them.',
      };

  Map<String, Object?> _body() {
    final i = CaseInput();
    i.put('title', title.text);
    i.put('type', type);
    i.put('caseNo', caseNo.text);
    i.put('cnr', cnr.text.trim().isEmpty ? null : normaliseCnr(cnr.text));
    i.put('courtId', court?.id);
    i.put('courtroom', courtroom.text);
    i.put('judge', judge.text);
    i.put('act', act.text);
    i.put('stage', stage.text);
    i.put('opponent', opponent.text);
    i.put('filedOn', filedOn);
    final phone = clientPhone.text.replaceAll(RegExp(r'\D'), '');
    final hasClient = clientName.text.trim().isNotEmpty || phone.isNotEmpty;
    i.set['client'] = hasClient ? {'name': clientName.text.trim(), if (phone.isNotEmpty) 'phone': phone.substring(phone.length > 10 ? phone.length - 10 : 0)} : null;
    i.set['sharedWithClient'] = shared;
    i.set['feesSharedWithClient'] = feesShared;
    if (nextHearingOn != null) i.set['nextHearingOn'] = nextHearingOn;
    if (invite) i.set['inviteClient'] = true;
    if (!editing) {
      // On create, leave out empty fields instead of sending nulls.
      i.set.removeWhere((k, v) => v == null);
      return i.set;
    }
    // On edit, send only what changed.
    final old = <String, Object?>{
      'title': e!.title, 'type': e!.type, 'caseNo': e!.caseNo, 'cnr': e!.cnr, 'courtId': e!.court?.id, 'courtroom': e!.courtroom, 'judge': e!.judge,
      'act': e!.act, 'stage': e!.stage, 'opponent': e!.opponent, 'filedOn': e!.filedOn, 'sharedWithClient': e!.sharedWithClient, 'feesSharedWithClient': e!.feesSharedWithClient,
    };
    final out = <String, Object?>{};
    for (final x in i.set.entries) {
      if (x.key == 'client') {
        final was = e!.client;
        final now = x.value as Map?;
        final same = (was == null && now == null) || (was != null && now != null && was.name == now['name'] && (was.phone ?? '').endsWith('${now['phone'] ?? ''}') && (was.phone == null) == (now['phone'] == null));
        if (!same) out['client'] = now;
      } else if (!old.containsKey(x.key) || old[x.key] != x.value) {
        out[x.key] = x.value;
      }
    }
    return out;
  }

  Future<void> _save() async {
    setState(() {
      errors = _localErrors();
      clash = null;
    });
    if (errors.isNotEmpty) return;
    final body = _body();
    if (editing && body.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => busy = true);
    try {
      final saved = editing ? await CaseService.instance.update(e!.id, body) : await CaseService.instance.create(CaseInput()..set.addAll(body));
      if (!mounted) return;
      showToast(context, editing ? 'Case updated' : 'Case added');
      if (editing) {
        Navigator.of(context).pop(saved);
      } else {
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CaseDetailScreen(caseId: saved.id, initial: saved)));
      }
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() => errors = {...err.fields});
      if (err.code == 'CASE_CNR_EXISTS') {
        setState(() => errors['cnr'] = err.message);
        _findClash();
      } else if (err.code == 'CASE_DISPOSED') {
        setState(() => errors['nextHearingOn'] = 'Reopen the case first.');
      } else {
        showApiError(context, err);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Offer to open the other case with the same CNR.
  Future<void> _findClash() async {
    try {
      final p = await CaseService.instance.list(status: 'all', q: normaliseCnr(cnr.text), limit: 5);
      final hit = p.items.where((c) => c.cnr == normaliseCnr(cnr.text) && c.id != e?.id).firstOrNull;
      if (mounted) setState(() => clash = hit);
    } catch (_) {}
  }

  Widget _gap() => const SizedBox(height: Space.md);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TopBar(
        title: editing ? 'Edit case' : 'New case',
        showBack: false,
        actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
        children: [
          Text('Type', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in caseTypes.entries) ChoiceChipX(t.value, selected: t.key == type, onTap: () => setState(() => type = t.key)),
          ]),
          if (errors['type'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors['type']!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
          const SizedBox(height: Space.lg),
          AppField(label: 'Case title', controller: title, hint: 'e.g. Sharma v. Patil', error: errors['title']),
          _gap(),
          AppField(label: 'Case no.', controller: caseNo, hint: 'RCS 120/2026', error: errors['caseNo']),
          _gap(),
          AppField(
            label: 'CNR',
            controller: cnr,
            hint: 'MHPU010011872025',
            mono: true,
            error: errors['cnr'],
            helper: '16 letters and digits. Dashes and spaces are removed.',
            onChanged: (_) {
              if (errors.containsKey('cnr')) setState(() => errors.remove('cnr'));
            },
          ),
          if (clash != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AppButton('Open "${clash!.title}"', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.externalLink, onTap: () => push(context, CaseDetailScreen(caseId: clash!.id, initial: clash))),
            ),
          _gap(),
          SelectField(
            label: 'Court',
            value: court?.name ?? 'Choose court',
            leading: LucideIcons.landmark,
            onTap: () async {
              final c = await showPageSheet<Court>(context, CourtPickerScreen(title: 'Court', selectedId: court?.id, allowNone: true));
              if (c != null) setState(() => court = c.id.isEmpty ? null : c);
            },
          ),
          if (errors['courtId'] != null) Text(errors['courtId']!, style: AppText.caption.copyWith(color: AppColors.oxblood)),
          _gap(),
          Row(children: [
            Expanded(child: AppField(label: 'Courtroom', controller: courtroom, hint: '4', error: errors['courtroom'])),
            const SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Stage', controller: stage, hint: 'Evidence', error: errors['stage'])),
          ]),
          _gap(),
          AppField(label: 'Judge', controller: judge, hint: 'Hon. A. B. Joshi', error: errors['judge']),
          _gap(),
          AppField(label: 'Act / provisions', controller: act, hint: 'Specific Relief Act, 1963', error: errors['act']),
          _gap(),
          AppField(label: 'Opposite party', controller: opponent, hint: 'Patil', error: errors['opponent']),
          _gap(),
          Row(children: [
            Expanded(
              child: SelectField(
                label: 'Filed on',
                value: filedOn == null ? 'Pick date' : Fmt.date(filedOn!),
                icon: LucideIcons.calendar,
                onTap: () async {
                  final d = await pickDay(context, initial: filedOn == null ? null : Fmt.day(filedOn!), last: DateTime.now());
                  if (d != null) setState(() => filedOn = Fmt.ymd(d));
                },
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: SelectField(
                label: editing ? 'Add hearing on' : 'Next hearing',
                value: nextHearingOn == null ? 'Pick date' : Fmt.date(nextHearingOn!),
                icon: LucideIcons.calendarPlus,
                onTap: () async {
                  final d = await pickDay(context, initial: nextHearingOn == null ? null : Fmt.day(nextHearingOn!));
                  if (d != null) setState(() => nextHearingOn = Fmt.ymd(d));
                },
              ),
            ),
          ]),
          if (errors['nextHearingOn'] != null || errors['filedOn'] != null)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors['nextHearingOn'] ?? errors['filedOn']!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
          const SizedBox(height: Space.xl),
          Text('Client', style: AppText.title),
          const SizedBox(height: Space.md),
          AppField(label: 'Client name', controller: clientName, hint: 'Full name', error: errors['client.name'] ?? errors['client']),
          _gap(),
          AppField(label: 'Mobile', controller: clientPhone, hint: '98765 43210', keyboard: TextInputType.phone, prefix: Text('+91', style: AppText.body), error: errors['client.phone']),
          _gap(),
          AppCard(
            padding: const EdgeInsets.fromLTRB(Space.md, 6, 6, 6),
            child: Column(children: [
              if (!(e?.client?.invitedAt != null))
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Invite client to Advo360', style: AppText.titleSm),
                      Text('Records the invite. SMS invites come later.', style: AppText.caption),
                    ]),
                  ),
                  AppSwitch(value: invite, onChanged: (v) => setState(() => invite = v)),
                ]),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Share case with client', style: AppText.titleSm),
                    Text('Takes effect when client access launches', style: AppText.caption),
                  ]),
                ),
                AppSwitch(value: shared, onChanged: (v) => setState(() => shared = v)),
              ]),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Share fees with client', style: AppText.titleSm),
                    Text('Off by default', style: AppText.caption),
                  ]),
                ),
                AppSwitch(value: feesShared, onChanged: (v) => setState(() => feesShared = v)),
              ]),
            ]),
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(child: AppButton(busy ? 'Saving…' : (editing ? 'Save changes' : 'Save case'), onTap: busy ? null : _save)),
    );
  }
}
