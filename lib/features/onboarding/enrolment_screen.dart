import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/advocate_service.dart';
import '../../data/api/api_error.dart';
import '../../data/api/file_service.dart';
import '../../data/api/me_service.dart';
import '../../state/session.dart';
import '../profile/digital_id_screen.dart';
import 'auth_flow.dart';
import 'onboarding_widgets.dart';
import 'permissions_screen.dart';

export '../../data/api/advocate_service.dart' show VStep, Verification;

/// The advocate's enrolment, shared by the hub, the four step screens and
/// the status screen. Every step PUT answers with the whole object.
class EnrolmentController extends ChangeNotifier {
  EnrolmentController._();
  static final instance = EnrolmentController._();

  Verification? v;
  ApiException? error;
  bool loading = false;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      v = await AdvocateService.instance.verification();
    } on ApiException catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void set(Verification next) {
    v = next;
    error = null;
    notifyListeners();
  }
}

/// Shows an API error: under a field when it names one, else as a toast.
void showApiError(BuildContext context, Object e) {
  final msg = e is ApiException ? e.message : 'Something went wrong. Try again.';
  showToast(context, msg, icon: LucideIcons.circleAlert);
}

String _fmt(DateTime t) => DateFormat('d MMM y, h:mm a').format(t);

const _stepMeta = {
  VStep.photo: (LucideIcons.scanFace, 'Profile photo', 'A clear photo of your face'),
  VStep.details: (LucideIcons.landmark, 'Bar Council details', 'Name, enrolment number, court'),
  VStep.certificate: (LucideIcons.scrollText, 'Enrolment certificate', 'Photo or PDF'),
  VStep.idCard: (LucideIcons.idCard, 'Bar Council ID card', 'Front and back'),
};

Widget _stepScreen(VStep s, {required bool readOnly}) => switch (s) {
      VStep.photo => PhotoStepScreen(readOnly: readOnly),
      VStep.details => DetailsStepScreen(readOnly: readOnly),
      VStep.certificate => DocumentStepScreen(step: VStep.certificate, readOnly: readOnly),
      VStep.idCard => DocumentStepScreen(step: VStep.idCard, readOnly: readOnly),
    };

// ─────────────────────────────────────────────────────────────────────────
// Hub: "Verify your enrolment" checklist
// ─────────────────────────────────────────────────────────────────────────

class EnrolmentScreen extends StatefulWidget {
  const EnrolmentScreen({super.key, this.initial});

  /// Shown without calling the API (screenshots).
  final Verification? initial;

  @override
  State<EnrolmentScreen> createState() => _EnrolmentScreenState();
}

class _EnrolmentScreenState extends State<EnrolmentScreen> {
  final c = EnrolmentController.instance;
  bool submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      c.v = widget.initial;
    } else if (Session.instance.user != null) {
      c.load();
    }
  }

  Future<void> _submit() async {
    setState(() => submitting = true);
    try {
      final v = await AdvocateService.instance.submit();
      c.set(v);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const VerificationStatusScreen()));
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      // Open what needs fixing.
      final missing = [for (final m in (e.details?['missingSteps'] as List? ?? const [])) ?VStep.parse(m)];
      final VStep? open = switch (e.code) {
        'VERIFICATION_INCOMPLETE' => missing.firstOrNull,
        'ENROLMENT_NUMBER_IN_USE' || 'ENROLMENT_NUMBER_INVALID' => VStep.details,
        _ => e.fields.containsKey('primaryCourtId') ? VStep.details : null,
      };
      if (open != null) push(context, _stepScreen(open, readOnly: false));
      if (e.code == 'VERIFICATION_PENDING' || e.code == 'ALREADY_VERIFIED') c.load();
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final v = c.v;
        final editable = v?.editable ?? true;
        final count = v?.completedSteps ?? 0;
        final Widget action;
        if (v == null) {
          action = AppButton(c.loading ? 'Loading…' : 'Try again', onTap: c.loading ? null : c.load);
        } else if (!editable) {
          action = AppButton(v.status == 'verified' ? 'View Digital ID' : 'View status', onTap: () => push(context, v.status == 'verified' ? const DigitalIdScreen() : const VerificationStatusScreen()));
        } else {
          action = AppButton(
            submitting ? 'Submitting…' : (v.allDone ? (v.status == 'rejected' ? 'Resubmit for review' : 'Submit for review') : '$count of ${v.totalSteps} complete'),
            onTap: v.allDone && !submitting ? _submit : null,
          );
        }
        return OnboardingFrame(
          step: 1,
          total: 2,
          title: 'Verify your\nenrolment',
          subtitle: 'Four steps, any order · reviewed within 24 hours',
          bottom: BottomActionBar(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              action,
              if (editable && widget.initial == null) ...[
                const SizedBox(height: 4),
                AppButton('Finish later', tone: ButtonTone.ghost, onTap: () => goHome(context)),
              ],
            ]),
          ),
          child: Column(children: [
            if (c.error != null && v == null)
              Padding(padding: const EdgeInsets.only(bottom: Space.md), child: NoteBox(c.error!.message, icon: LucideIcons.circleAlert, tone: AppColors.oxblood)),
            if (v != null) _StatusNote(v),
            for (final (i, s) in VStep.values.indexed)
              Reveal(
                delay: Duration(milliseconds: 160 + i * 60),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _StepCard(
                    index: i + 1,
                    step: s,
                    done: v?.done.contains(s) ?? false,
                    fix: v?.fieldsToFix.contains(s) ?? false,
                    onTap: v == null ? null : () => push(context, _stepScreen(s, readOnly: !editable)),
                  ),
                ),
              ),
            const SizedBox(height: Space.sm),
            Reveal(
              delay: const Duration(milliseconds: 420),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(LucideIcons.lock, size: 13, color: AppColors.ink3),
                const SizedBox(width: 6),
                Flexible(child: Text('Encrypted · seen only by reviewers', textAlign: TextAlign.center, style: AppText.caption)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// Rejection reason, or the read-only notice while under review.
class _StatusNote extends StatelessWidget {
  const _StatusNote(this.v);
  final Verification v;
  @override
  Widget build(BuildContext context) {
    final (String? text, Color tone, IconData icon) = switch (v.status) {
      'rejected' => ('Changes needed: ${v.rejectReason ?? 'see the steps marked below.'}', AppColors.oxblood, LucideIcons.circleAlert),
      'pending' => ('Submitted ${v.submittedAt == null ? '' : 'on ${_fmt(v.submittedAt!)} '}and under review. You can\'t edit it now.', AppColors.ink2, LucideIcons.clock),
      'verified' => ('Your enrolment is verified.', AppColors.green, LucideIcons.badgeCheck),
      'suspended' => ('Your advocate access is suspended. Contact support.', AppColors.oxblood, LucideIcons.ban),
      _ => (null, AppColors.ink2, LucideIcons.info),
    };
    if (text == null) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(bottom: Space.md), child: NoteBox(text, icon: icon, tone: tone));
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.index, required this.step, required this.done, required this.onTap, this.fix = false});
  final int index;
  final VStep step;
  final bool done;
  final bool fix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, title, sub) = _stepMeta[step]!;
    final color = fix ? AppColors.oxblood : (done ? AppColors.green : AppColors.ink);
    return AppCard(
      onTap: onTap,
      borderColor: fix ? AppColors.oxblood.withValues(alpha: 0.5) : null,
      padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: fix ? AppColors.oxblood.withValues(alpha: 0.1) : (done ? AppColors.greenSoft : AppColors.surfaceSunk), shape: BoxShape.circle),
          child: Icon(fix ? LucideIcons.pencil : (done ? LucideIcons.check : icon), size: 20, color: color),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppText.titleSm),
            const SizedBox(height: 3),
            Text(fix ? 'Needs changes' : (done ? 'Done' : sub), style: AppText.caption.copyWith(color: fix || done ? color : AppColors.ink3)),
          ]),
        ),
        Text('0$index', style: AppText.caption.copyWith(color: AppColors.ink4, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(width: 8),
        const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.ink4),
      ]),
    );
  }
}

/// Plain frame for a focused step: back, title, a visual, actions at the bottom.
class _StepFrame extends StatelessWidget {
  const _StepFrame({required this.title, required this.subtitle, required this.child, required this.actions});
  final String title;
  final String subtitle;
  final Widget child;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Column(children: [
        SizedBox(height: top),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
            const Spacer(),
          ]),
        ),
        const SizedBox(height: Space.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Column(children: [
            Reveal(child: Text(title, textAlign: TextAlign.center, style: AppText.h1)),
            const SizedBox(height: 6),
            Reveal(delay: const Duration(milliseconds: 60), child: Text(subtitle, textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.ink3))),
          ]),
        ),
        Expanded(child: child),
        BottomActionBar(child: actions),
      ]),
    );
  }
}

/// "Uploading 40%" / "Saving…" label for a busy button.
String _busyLabel(double? progress) => progress == null ? 'Saving…' : (progress >= 1 ? 'Saving…' : 'Uploading ${(progress * 100).round()}%');

// ─────────────────────────────────────────────────────────────────────────
// Step 1 — photo
// ─────────────────────────────────────────────────────────────────────────

class PhotoStepScreen extends StatefulWidget {
  const PhotoStepScreen({super.key, this.readOnly = false, this.picked});
  final bool readOnly;

  /// Preselected photo (screenshots).
  final LocalFile? picked;
  @override
  State<PhotoStepScreen> createState() => _PhotoStepScreenState();
}

class _PhotoStepScreenState extends State<PhotoStepScreen> with SingleTickerProviderStateMixin {
  late LocalFile? picked = widget.picked;
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  bool busy = false;
  double? progress;
  String? error;

  String? get savedId => EnrolmentController.instance.v?.photoFileId;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _pick(PickSource src) async {
    final f = await pickLocalFile(context, src, frontCamera: true);
    if (f == null || !mounted) return;
    setState(() {
      picked = f;
      error = FileService.check(f, 'verification');
    });
    if (f.isImage) HapticFeedback.lightImpact();
  }

  Future<void> _save() async {
    final f = picked!;
    setState(() {
      busy = true;
      progress = 0;
      error = null;
    });
    try {
      final stored = await FileService.instance.upload(f, 'verification', onProgress: (p) => mounted ? setState(() => progress = p) : null);
      setState(() => progress = null);
      final v = await AdvocateService.instance.savePhoto(stored.id);
      EnrolmentController.instance.set(v);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      final field = e.fields['fileId'] ?? e.fields['file'] ?? e.fields['mime'] ?? e.fields['sizeBytes'];
      setState(() => error = field);
      if (field == null) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = picked != null || savedId != null;
    final Widget actions;
    if (widget.readOnly) {
      actions = AppButton('Done', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop());
    } else if (picked != null) {
      actions = Row(children: [
        Expanded(child: AppButton('Retake', tone: ButtonTone.secondary, onTap: busy ? null : () => _pick(PickSource.camera))),
        const SizedBox(width: 10),
        Expanded(child: AppButton(busy ? _busyLabel(progress) : 'Use photo', onTap: busy || error != null ? null : _save)),
      ]);
    } else {
      actions = Column(mainAxisSize: MainAxisSize.min, children: [
        AppButton(savedId != null ? 'Take a new photo' : 'Take photo', icon: LucideIcons.camera, onTap: () => _pick(PickSource.camera)),
        const SizedBox(height: 6),
        AppButton('Choose from library', tone: ButtonTone.ghost, onTap: () => _pick(PickSource.library)),
      ]);
    }
    return _StepFrame(
      title: 'Profile photo',
      subtitle: 'Face the camera in good light. A reviewer checks it against your ID.',
      actions: actions,
      child: Center(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 250,
              height: 250,
              child: Stack(alignment: Alignment.center, children: [
                AnimatedBuilder(
                  animation: _spin,
                  builder: (_, _) => Transform.rotate(
                    angle: _spin.value * 2 * math.pi,
                    child: CustomPaint(size: const Size.square(250), painter: _DashedRing(color: hasPhoto ? AppColors.green : AppColors.ink4)),
                  ),
                ),
                ClipOval(
                  child: SizedBox(
                    width: 214,
                    height: 214,
                    child: picked != null
                        ? LocalFilePreview(picked!)
                        : savedId != null
                            ? RemoteFilePreview(savedId!, label: 'Saved photo')
                            : const ColoredBox(color: AppColors.surface, child: Icon(LucideIcons.scanFace, size: 72, color: AppColors.ink4)),
                  ),
                ),
                if (hasPhoto && error == null)
                  Positioned(
                    bottom: 14,
                    right: 22,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: AppColors.green, shape: BoxShape.circle, border: Border.all(color: AppColors.paper, width: 3)),
                      child: const Icon(LucideIcons.check, size: 20, color: Colors.white),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: Space.lg),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: Text(error!, textAlign: TextAlign.center, style: AppText.caption.copyWith(color: AppColors.oxblood)),
              )
            else
              const Wrap(spacing: 8, children: [
                Pill('Good light', icon: LucideIcons.sun),
                Pill('Face centred', icon: LucideIcons.scan),
                Pill('No sunglasses', icon: LucideIcons.glasses),
              ]),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Step 2 — Bar Council details
// ─────────────────────────────────────────────────────────────────────────

class DetailsStepScreen extends StatefulWidget {
  const DetailsStepScreen({super.key, this.readOnly = false});
  final bool readOnly;
  @override
  State<DetailsStepScreen> createState() => _DetailsStepScreenState();
}

class _DetailsStepScreenState extends State<DetailsStepScreen> {
  final d = EnrolmentController.instance.v?.details ?? const VerificationDetails();
  late final roll = TextEditingController(text: d.rollName ?? Session.instance.user?.fullName ?? '');
  late final enrolment = TextEditingController(text: d.enrolmentNo ?? '');
  late final bar = TextEditingController(text: d.barAssociation ?? '');
  late String? council = d.stateBarCouncil;
  late String? courtId = d.primaryCourtId;
  late String? courtName = courtId == null ? null : AdvocateService.instance.courtNames[courtId];
  late final areas = {...d.practiceAreas};
  Map<String, String> errors = {};
  bool busy = false;

  @override
  void initState() {
    super.initState();
    // The verification object only has the court id: look its name up.
    if (courtId != null && courtName == null) {
      AdvocateService.instance.courts(limit: 100).then((_) {
        if (mounted) setState(() => courtName = AdvocateService.instance.courtNames[courtId]);
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    roll.dispose();
    enrolment.dispose();
    bar.dispose();
    super.dispose();
  }

  Map<String, String> _validate() {
    final e = <String, String>{};
    final r = roll.text.trim();
    if (r.length < 2 || r.length > 100) e['rollName'] = 'Enter your name exactly as on the Bar Council roll.';
    if (council == null) e['stateBarCouncil'] = 'Choose your State Bar Council.';
    if (!enrolmentNoValid(enrolment.text)) e['enrolmentNo'] = 'Use the format CODE/NUMBER/YEAR, e.g. MAH/2318/2014.';
    if (courtId == null) e['primaryCourtId'] = 'Pick a court from the list.';
    final b = bar.text.trim();
    if (b.length < 2 || b.length > 150) e['barAssociation'] = 'Enter your Bar Association.';
    if (areas.isEmpty) e['practiceAreas'] = 'Pick at least one practice area.';
    return e;
  }

  Future<void> _save() async {
    final e = _validate();
    setState(() => errors = e);
    if (e.isNotEmpty) return;
    setState(() => busy = true);
    try {
      final v = await AdvocateService.instance.saveDetails(
        rollName: roll.text,
        stateBarCouncil: council!,
        enrolmentNo: enrolment.text,
        primaryCourtId: courtId!,
        barAssociation: bar.text,
        practiceAreas: [for (final k in practiceAreas.keys) if (areas.contains(k)) k],
      );
      EnrolmentController.instance.set(v);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      final f = {...e.fields};
      if (e.code == 'ENROLMENT_NUMBER_IN_USE') f['enrolmentNo'] = e.message;
      setState(() => errors = {for (final x in f.entries) x.key.split('.').first: x.value});
      if (f.isEmpty) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pickCouncil() async {
    final code = await showAppSheet<String>(
      context,
      title: 'State Bar Council',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: GroupedList(children: [
            for (final e in stateBarCouncils.entries)
              ListRow(
                title: e.value,
                trailing: e.key == council ? const Icon(LucideIcons.check, size: 18, color: AppColors.navy) : null,
                chevron: false,
                onTap: () => Navigator.of(context).pop(e.key),
              ),
          ]),
        ),
      ),
    );
    if (code != null) setState(() => council = code);
  }

  Future<void> _pickCourt() async {
    final court = await push<Court>(context, CourtPickerScreen(selectedId: courtId), fullscreen: true);
    if (court != null) {
      setState(() {
        courtId = court.id;
        courtName = court.name;
        errors.remove('primaryCourtId');
      });
    }
  }

  Widget _error(String key) => errors[key] == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors[key]!, style: AppText.caption.copyWith(color: AppColors.oxblood)));

  @override
  Widget build(BuildContext context) {
    final ro = widget.readOnly;
    final cleaned = normaliseEnrolmentNo(enrolment.text);
    final valid = enrolmentNoValid(enrolment.text);
    return Scaffold(
      appBar: const TopBar(title: 'Bar Council details'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xl),
        children: [
          AppField(label: 'Full name as on the roll', controller: roll, enabled: !ro, error: errors['rollName'], textInputAction: TextInputAction.next),
          const SizedBox(height: Space.md),
          SelectField(label: 'State Bar Council', value: council == null ? 'Choose' : stateBarCouncils[council] ?? council!, leading: LucideIcons.landmark, onTap: ro ? null : _pickCouncil),
          _error('stateBarCouncil'),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Enrolment number',
            controller: enrolment,
            hint: 'MAH/2318/2014',
            mono: true,
            enabled: !ro,
            error: errors['enrolmentNo'],
            onChanged: (_) => setState(() => errors.remove('enrolmentNo')),
            helper: 'As on your certificate: CODE/NUMBER/YEAR',
          ),
          if (valid && errors['enrolmentNo'] == null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Pill('Saved as $cleaned', tone: Tone.green, icon: LucideIcons.circleCheck),
            ),
          ],
          const SizedBox(height: Space.xl),
          SelectField(label: 'Primary court', value: courtName ?? (courtId == null ? 'Choose a court' : 'Saved court'), leading: LucideIcons.gavel, onTap: ro ? null : _pickCourt),
          _error('primaryCourtId'),
          const SizedBox(height: Space.md),
          AppField(label: 'Bar Association', controller: bar, hint: 'e.g. Pune Bar Association', enabled: !ro, error: errors['barAssociation']),
          const SizedBox(height: Space.xl),
          Text('Practice areas', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in practiceAreas.entries)
              ChoiceChipX(
                e.value,
                selected: areas.contains(e.key),
                onTap: ro ? null : () => setState(() => areas.contains(e.key) ? areas.remove(e.key) : areas.add(e.key)),
              ),
          ]),
          _error('practiceAreas'),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: ro ? AppButton('Done', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop()) : AppButton(busy ? 'Saving…' : 'Save details', onTap: busy ? null : _save),
      ),
    );
  }
}

/// Searchable list of active courts (`GET /v1/courts`), A→Z, paged.
class CourtPickerScreen extends StatefulWidget {
  const CourtPickerScreen({super.key, this.selectedId});
  final String? selectedId;
  @override
  State<CourtPickerScreen> createState() => _CourtPickerScreenState();
}

class _CourtPickerScreenState extends State<CourtPickerScreen> {
  final q = TextEditingController();
  final scroll = ScrollController();
  final items = <Court>[];
  String? cursor;
  bool loading = false;
  bool more = true;
  ApiException? error;
  Timer? _debounce;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    scroll.addListener(() {
      if (scroll.position.extentAfter < 300 && more && !loading) _load();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _onQuery(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    final seq = ++_seq; // answers to older searches are dropped
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        items.clear();
        cursor = null;
        more = true;
      }
    });
    try {
      final (page, next) = await AdvocateService.instance.courts(q: q.text, cursor: reset ? null : cursor);
      if (!mounted || seq != _seq) return;
      setState(() {
        items.addAll(page);
        cursor = next;
        more = next != null;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => error = e);
    } finally {
      if (mounted && seq == _seq) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(title: 'Primary court'),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.sm),
          child: AppField(label: 'Search', controller: q, hint: 'Court, district or state', onChanged: _onQuery, prefix: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3)),
        ),
        Expanded(
          child: ListView.separated(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
            itemCount: items.length + 1,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              if (i == items.length) {
                if (error != null) return Padding(padding: const EdgeInsets.all(Space.md), child: NoteBox(error!.message, icon: LucideIcons.circleAlert));
                if (loading) return const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))));
                if (items.isEmpty) return Padding(padding: const EdgeInsets.all(Space.lg), child: Text('No courts match "${q.text}".', textAlign: TextAlign.center, style: AppText.bodySm));
                return const SizedBox(height: Space.md);
              }
              final c = items[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(c.name, style: AppText.titleSm),
                subtitle: c.place.isEmpty ? null : Text(c.place, style: AppText.caption),
                trailing: c.id == widget.selectedId ? const Icon(LucideIcons.check, color: AppColors.green, size: 18) : null,
                onTap: () => Navigator.of(context).pop(c),
              );
            },
          ),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Steps 3 & 4 — certificate and ID card
// ─────────────────────────────────────────────────────────────────────────

class DocumentStepScreen extends StatefulWidget {
  const DocumentStepScreen({super.key, required this.step, this.readOnly = false});
  final VStep step;
  final bool readOnly;
  @override
  State<DocumentStepScreen> createState() => _DocumentStepScreenState();
}

class _DocumentStepScreenState extends State<DocumentStepScreen> {
  bool get cert => widget.step == VStep.certificate;
  Verification? get v => EnrolmentController.instance.v;

  // Slot 0: certificate or ID front; slot 1: ID back.
  final picked = <int, LocalFile>{};
  final errors = <int, String>{};
  bool busy = false;
  double? progress;

  String? saved(int slot) => cert ? v?.certificateFileId : (slot == 0 ? v?.idFrontFileId : v?.idBackFileId);
  bool has(int slot) => picked[slot] != null || saved(slot) != null;
  int get slots => cert ? 1 : 2;
  bool get changed => picked.isNotEmpty;
  bool get ready => [for (var i = 0; i < slots; i++) has(i)].every((x) => x) && errors.isEmpty;

  Future<void> _pick(int slot) async {
    final label = cert ? 'Enrolment certificate' : (slot == 0 ? 'ID card · front' : 'ID card · back');
    final f = await pickFileSheet(context, title: label, allowPdf: true);
    if (f == null || !mounted) return;
    setState(() {
      picked[slot] = f;
      final problem = FileService.check(f, 'verification');
      problem == null ? errors.remove(slot) : errors[slot] = problem;
    });
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      progress = 0;
    });
    try {
      final ids = <int, String>{};
      for (var i = 0; i < slots; i++) {
        final f = picked[i];
        if (f == null) {
          ids[i] = saved(i)!;
          continue;
        }
        final stored = await FileService.instance.upload(f, 'verification', onProgress: (p) => mounted ? setState(() => progress = (i + p) / slots) : null);
        ids[i] = stored.id;
        picked.remove(i); // uploaded: a retry won't send it twice
      }
      setState(() => progress = null);
      final next = cert ? await AdvocateService.instance.saveCertificate(ids[0]!) : await AdvocateService.instance.saveIdCard(frontFileId: ids[0]!, backFileId: ids[1]!);
      EnrolmentController.instance.set(next);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      final f = e.fields;
      setState(() {
        if (f['backFileId'] != null) errors[1] = f['backFileId']!;
        if (f['frontFileId'] != null || f['fileId'] != null) errors[0] = (f['frontFileId'] ?? f['fileId'])!;
        if (f['file'] != null || f['mime'] != null || f['sizeBytes'] != null) errors[0] = (f['file'] ?? f['mime'] ?? f['sizeBytes'])!;
      });
      if (f.isEmpty) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _slot(int slot, String label) {
    final f = picked[slot];
    final id = saved(slot);
    final err = errors[slot];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: AppText.label.copyWith(color: AppColors.ink2)),
      const SizedBox(height: 8),
      Pressable(
        onTap: widget.readOnly || busy ? null : () => _pick(slot),
        scale: 0.99,
        child: AspectRatio(
          aspectRatio: cert ? 0.78 : 1.58,
          child: Stack(fit: StackFit.expand, children: [
            CustomPaint(painter: _Brackets(color: err != null ? AppColors.oxblood : (f != null || id != null ? AppColors.green : AppColors.ink))),
            Padding(
              padding: const EdgeInsets.all(12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: f != null
                    ? LocalFilePreview(f, fit: BoxFit.contain)
                    : id != null
                        ? RemoteFilePreview(id, fit: BoxFit.contain, label: 'Saved document')
                        : ColoredBox(
                            color: AppColors.surfaceSunk,
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Icon(cert ? LucideIcons.scrollText : LucideIcons.idCard, size: 34, color: AppColors.ink4),
                              const SizedBox(height: 10),
                              Text(widget.readOnly ? 'Not added' : 'Tap to add a photo or PDF', style: AppText.caption),
                            ]),
                          ),
              ),
            ),
          ]),
        ),
      ),
      if (err != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err, style: AppText.caption.copyWith(color: AppColors.oxblood))),
      if (err == null && (f != null || id != null) && !widget.readOnly)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(f != null ? 'Tap to choose another' : 'Saved · tap to replace', style: AppText.caption)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final Widget actions = widget.readOnly
        ? AppButton('Done', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop())
        : AppButton(busy ? _busyLabel(progress) : (cert ? 'Save certificate' : 'Save ID card'), onTap: busy || !ready || !changed ? null : _save);
    return _StepFrame(
      title: cert ? 'Enrolment certificate' : 'Bar Council ID',
      subtitle: cert ? 'A clear photo of the whole page, or a PDF · up to 10 MB' : 'Front and back as two separate photos or PDFs',
      actions: actions,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(34, Space.lg, 34, Space.lg),
        children: [
          if (cert)
            _slot(0, 'Certificate')
          else ...[
            _slot(0, 'Front'),
            const SizedBox(height: Space.lg),
            _slot(1, 'Back'),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Status: under review / changes needed / verified
// ─────────────────────────────────────────────────────────────────────────

class VerificationStatusScreen extends StatefulWidget {
  const VerificationStatusScreen({super.key, this.initial});

  /// Shown without calling the API (screenshots).
  final Verification? initial;
  @override
  State<VerificationStatusScreen> createState() => _VerificationStatusScreenState();
}

class _VerificationStatusScreenState extends State<VerificationStatusScreen> {
  final c = EnrolmentController.instance;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      c.v = widget.initial;
    } else if (Session.instance.user != null) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    await c.load();
    // Keep GET /v1/me in step so banners everywhere update too.
    if (c.v != null && Session.instance.user?.advocateStatus != c.v!.status) {
      await MeService.instance.refreshQuietly();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final v = c.v;
        final status = v?.status ?? 'pending';
        final (title, body) = switch (status) {
          'verified' => ('You\'re verified', 'Your Digital Advocate ID is ready.'),
          'rejected' => ('Changes needed', v?.rejectReason ?? 'The review asked for changes.'),
          'suspended' => ('Access suspended', 'Your advocate access is suspended. Contact support.'),
          'not_started' => ('Not submitted yet', 'Finish the four steps and submit for review.'),
          _ => ('Under review', 'Usually within 24 hours. Check back here; we\'ll also show it on Home.'),
        };
        // First timeline item not reached yet is "in progress" while under review.
        final timeline = v?.timeline ?? const <TimelineItem>[];
        final current = status == 'pending' ? timeline.indexWhere((t) => t.at == null) : -1;
        return Scaffold(
          body: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + 56, Space.gutter, Space.xl),
              children: [
                const Center(child: Reveal(offset: 0, duration: Duration(milliseconds: 900), child: _ReviewBadge())),
                const SizedBox(height: Space.xl),
                Reveal(delay: const Duration(milliseconds: 200), child: Text(title, textAlign: TextAlign.center, style: AppText.serifTitle)),
                const SizedBox(height: 8),
                Reveal(delay: const Duration(milliseconds: 260), child: Text(body, textAlign: TextAlign.center, style: AppText.body.copyWith(color: status == 'rejected' ? AppColors.oxblood : AppColors.ink3))),
                if (v?.lastDecisionAt != null) ...[
                  const SizedBox(height: 6),
                  Text('Reviewed on ${DateFormat('d MMM y').format(v!.lastDecisionAt!)}', textAlign: TextAlign.center, style: AppText.caption),
                ],
                const SizedBox(height: 36),
                if (c.loading && v == null) const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
                if (c.error != null && v == null) NoteBox(c.error!.message, icon: LucideIcons.circleAlert),
                if (timeline.isNotEmpty)
                  Reveal(
                    delay: const Duration(milliseconds: 340),
                    child: AppCard(
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 6),
                      child: Column(children: [
                        for (final (i, t) in timeline.indexed)
                          _Step(t.label, at: t.at, state: t.at != null ? 2 : (i == current ? 1 : 0), last: i == timeline.length - 1),
                      ]),
                    ),
                  ),
              ],
            ),
          ),
          bottomNavigationBar: BottomActionBar(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              switch (status) {
                'verified' => AppButton('See your Digital ID', trailingIcon: LucideIcons.arrowRight, onTap: () => push(context, const VerifiedScreen())),
                'rejected' || 'not_started' => AppButton('Fix and resubmit', onTap: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const EnrolmentScreen()))),
                _ => AppButton(c.loading ? 'Checking…' : 'Refresh status', icon: LucideIcons.refreshCw, tone: ButtonTone.secondary, onTap: c.loading ? null : _refresh),
              },
              const SizedBox(height: 6),
              AppButton('Go to Home', tone: ButtonTone.ghost, onTap: () => goHome(context)),
            ]),
          ),
        );
      },
    );
  }
}

class _DashedRing extends CustomPainter {
  _DashedRing({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2 - 1;
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const n = 48;
    for (var i = 0; i < n; i++) {
      final a = i / n * 2 * math.pi;
      canvas.drawArc(Rect.fromCircle(center: size.center(Offset.zero), radius: r), a, math.pi / n, false, p);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRing old) => old.color != color;
}


/// Four corner brackets, like a camera document guide.
class _Brackets extends CustomPainter {
  _Brackets({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    const l = 28.0;
    final p = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [(0.0, 0.0, 1.0, 1.0), (w, 0.0, -1.0, 1.0), (0.0, h, 1.0, -1.0), (w, h, -1.0, -1.0)]) {
      final path = Path()
        ..moveTo(x, y + dy * l)
        ..lineTo(x, y + dy * 8)
        ..quadraticBezierTo(x, y, x + dx * 8, y)
        ..lineTo(x + dx * l, y);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _Brackets old) => old.color != color;
}


/// Scales on navy cloth inside a slowly orbiting arc.
class _ReviewBadge extends StatefulWidget {
  const _ReviewBadge();
  @override
  State<_ReviewBadge> createState() => _ReviewBadgeState();
}

class _ReviewBadgeState extends State<_ReviewBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 150,
        height: 150,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            width: 124,
            height: 124,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.3), blurRadius: 30, offset: const Offset(0, 14))],
            ),
            child: Stack(fit: StackFit.expand, children: [
              Image.asset('assets/images/welcome_bg.jpg', fit: BoxFit.cover),
              const Padding(padding: EdgeInsets.all(20), child: Center(child: Monogram())),
            ]),
          ),
          AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(size: const Size.square(150), painter: _Arc(_c.value)),
          ),
        ]),
      );
}

class _Arc extends CustomPainter {
  _Arc(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: size.width / 2 - 2);
    canvas.drawCircle(
      r.center,
      r.width / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.line,
    );
    canvas.drawArc(
      r,
      t * 2 * math.pi - math.pi / 2,
      math.pi / 2.4,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = AppColors.brass,
    );
  }

  @override
  bool shouldRepaint(covariant _Arc old) => old.t != t;
}

class _Step extends StatelessWidget {
  const _Step(this.title, {required this.state, this.last = false, this.at});
  final String title;
  final DateTime? at;
  final int state; // 0 pending, 1 current, 2 done
  final bool last;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) { 2 => AppColors.green, 1 => AppColors.brass, _ => AppColors.ink4 };
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: state == 2 ? color : AppColors.surface, shape: BoxShape.circle, border: Border.all(color: color, width: 1.6)),
            child: state == 2 ? const Icon(LucideIcons.check, size: 13, color: Colors.white) : (state == 1 ? const Center(child: _PulseDot()) : null),
          ),
          if (!last)
            Expanded(child: Container(width: 1.5, color: state == 2 ? AppColors.green.withValues(alpha: 0.35) : AppColors.line, margin: const EdgeInsets.symmetric(vertical: 4))),
        ]),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 14 : 20, top: 1),
            child: Row(children: [
              Expanded(
                child: Text(title, style: AppText.titleSm.copyWith(color: state == 0 ? AppColors.ink3 : AppColors.ink, fontWeight: state == 0 ? FontWeight.w500 : FontWeight.w600)),
              ),
              if (state == 1) Text('In progress', style: AppText.caption.copyWith(color: AppColors.brass, fontWeight: FontWeight.w600)),
              if (state == 2 && at != null) Text(DateFormat('d MMM, h:mm a').format(at!), style: AppText.caption),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
        child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.brass, shape: BoxShape.circle)),
      );
}


// ─────────────────────────────────────────────────────────────────────────
// Approved — ID reveal
// ─────────────────────────────────────────────────────────────────────────

class VerifiedScreen extends StatefulWidget {
  const VerifiedScreen({super.key, this.demo});

  /// Card shown without calling the API (screenshots).
  final DigitalIdData? demo;
  @override
  State<VerifiedScreen> createState() => _VerifiedScreenState();
}

class _VerifiedScreenState extends State<VerifiedScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  late Future<DigitalIdData> _card = widget.demo != null ? Future.value(widget.demo) : DigitalIdData.load();

  @override
  void initState() {
    super.initState();
    _card.then((_) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      _c.forward();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final card = CurvedAnimation(parent: _c, curve: const Interval(0.1, 1, curve: Curves.easeOutCubic));
    return Scaffold(
      body: Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, pad.top + Space.xl, Space.gutter, 0),
        child: Column(children: [
          const Reveal(child: Pill('Verified', tone: Tone.green, icon: LucideIcons.badgeCheck)),
          const SizedBox(height: 14),
          Reveal(delay: const Duration(milliseconds: 80), child: Text('Welcome to the Bar', textAlign: TextAlign.center, style: AppText.serifTitle)),
          const SizedBox(height: 6),
          Reveal(
            delay: const Duration(milliseconds: 140),
            child: Text('Your Digital Advocate ID is ready', textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.ink3)),
          ),
          const SizedBox(height: Space.lg),
          Expanded(
            child: FutureBuilder<DigitalIdData>(
              future: _card,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      NoteBox(digitalIdErrorText(snap.error), icon: LucideIcons.info),
                      const SizedBox(height: Space.md),
                      AppButton('Try again', tone: ButtonTone.secondary, expand: false, onTap: () => setState(() {
                        _card = DigitalIdData.load();
                        _card.then((_) => _c.forward(), onError: (_) {});
                      })),
                    ]),
                  );
                }
                if (!snap.hasData) return const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)));
                return AnimatedBuilder(
                  animation: card,
                  builder: (_, child) => Opacity(
                    opacity: card.value.clamp(0, 1),
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..translateByDouble(0, 60 * (1 - card.value), 0, 1)
                        ..rotateX(0.5 * (1 - card.value)),
                      child: child,
                    ),
                  ),
                  child: Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 26), child: DigitalIdCard(data: snap.data!))),
                );
              },
            ),
          ),
          const SizedBox(height: Space.md),
        ]),
      ),
      bottomNavigationBar: BottomActionBar(
        child: Reveal(
          delay: const Duration(milliseconds: 800),
          child: AppButton('Continue', trailingIcon: LucideIcons.arrowRight, onTap: () => push(context, const PermissionsScreen())),
        ),
      ),
    );
  }
}
