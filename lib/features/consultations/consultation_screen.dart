import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/consultation_service.dart';
import '../../data/api/lead_service.dart' show consultationModes;
import '../../state/session.dart';
import '../chat/chat_screen.dart';
import '../client/advocate_profile_screen.dart';
import '../diary/lead_detail_screen.dart';
import '../diary/leads_screen.dart' show matterLabel;
import 'consultations_screen.dart' show consultationTone;
import 'slot_form.dart';

/// One consultation, either side (`GET /v1/consultations/{id}`). The buttons
/// follow its status and who is looking. Refreshes on the socket's
/// `consultation:updated`; a 409 state conflict shows the latest.
class ConsultationDetailScreen extends StatefulWidget {
  const ConsultationDetailScreen({super.key, required this.id, this.initial});
  final String id;
  final Consultation? initial;
  @override
  State<ConsultationDetailScreen> createState() => _ConsultationDetailScreenState();
}

class _ConsultationDetailScreenState extends State<ConsultationDetailScreen> with LiveRefresh {
  late Consultation? c = widget.initial;
  Object? error;
  bool busy = false;
  Timer? _tick;

  final svc = ConsultationService.instance;
  bool get client => Session.instance.role == Role.client;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'consultation:updated', 'connect'}, (e) {
      if (e.name == 'connect' || e.data['consultationId'] == widget.id) _load();
    });
    // The buttons change when the start time passes.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await svc.get(widget.id);
      if (mounted) {
        setState(() {
          c = r;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && c == null) setState(() => error = e);
    }
  }

  Future<void> _run(Future<Consultation> Function() f, {String? done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = await f();
      if (!mounted) return;
      setState(() => c = r);
      if (done != null) showToast(context, done);
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      if (e.status == 409 || e.status == 404) await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Slot? get _booked => c?.startsAt == null ? null : (startsAt: c!.startsAt!, durationMin: c!.durationMin ?? 30, mode: c!.mode ?? 'in_person', place: c!.place);

  // ---- advocate ----

  Future<void> _accept() async {
    final withTime = await showAppSheet<bool>(
      context,
      title: 'Accept this request?',
      subtitle: 'A chat with ${c!.client.name} opens when you accept.',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppButton('Accept and book a time', icon: LucideIcons.calendarPlus, onTap: () => Navigator.of(ctx).pop(true)),
            const SizedBox(height: Space.xs),
            AppButton('Accept, agree the time in chat', tone: ButtonTone.secondary, onTap: () => Navigator.of(ctx).pop(false)),
          ]),
        ),
      ),
    );
    if (withTime == null || !mounted) return;
    if (!withTime) return _run(() => svc.accept(widget.id), done: 'Accepted. You can chat now.');
    final s = await askSlot(context, title: 'Book the consultation', action: 'Accept and book', mode: c!.preferredMode, suggested: c!.preferredAt);
    if (s != null) _run(() => svc.accept(widget.id, startsAt: s.startsAt, durationMin: s.durationMin, mode: s.mode, place: s.place), done: 'Booked. It\'s in your diary.');
  }

  Future<void> _propose() async {
    final s = await askSlot(context, title: 'Propose a time', subtitle: 'The client confirms it or withdraws.', action: 'Send', mode: c!.preferredMode, suggested: c!.preferredAt, initial: c!.proposed ? _booked : null);
    if (s != null) _run(() => svc.propose(widget.id, startsAt: s.startsAt, durationMin: s.durationMin, mode: s.mode, place: s.place), done: 'Time sent to the client.');
  }

  Future<void> _decline() async {
    final r = await askReason(context, title: 'Decline this request?', subtitle: 'The client sees your reason in the app.', action: 'Decline');
    if (r != null) _run(() => svc.decline(widget.id, reason: r), done: 'Declined.');
  }

  Future<void> _end(bool done) async {
    final ok = await confirm(
      context,
      title: done ? 'Mark as completed?' : 'Client didn\'t come?',
      message: done ? 'The client is told the consultation is completed.' : 'The client is told the consultation was missed.',
      action: done ? 'Completed' : 'Mark as missed',
      destructive: !done,
    );
    if (ok) _run(() => done ? svc.complete(widget.id) : svc.noShow(widget.id), done: done ? 'Completed.' : 'Marked as missed.');
  }

  // ---- client ----

  Future<void> _withdraw() async {
    final r = await askReason(context, title: 'Withdraw your request?', subtitle: 'The advocate sees your reason in the app.', action: 'Withdraw');
    if (r != null) _run(() => svc.withdraw(widget.id, reason: r), done: 'Request withdrawn.');
  }

  // ---- both ----

  Future<void> _reschedule() async {
    final s = await askSlot(context, title: 'Change the time', subtitle: 'The booked time stays until the other person confirms.', action: 'Propose new time', initial: _booked);
    if (s != null) _run(() => svc.reschedule(widget.id, startsAt: s.startsAt, durationMin: s.durationMin, mode: s.mode, place: s.place), done: 'New time sent.');
  }

  Future<void> _cancel() async {
    final r = await askReason(context, title: 'Cancel the consultation?', subtitle: 'The other person sees your reason in the app.', action: 'Cancel consultation');
    if (r != null) _run(() => svc.cancel(widget.id, reason: r), done: 'Consultation cancelled.');
  }

  void _chat() => push(context, ChatScreen(threadId: c!.chatThreadId!, title: client ? c!.advocate.name : c!.client.name));

  @override
  Widget build(BuildContext context) {
    final x = c;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.of(context).pop(c);
      },
      child: Scaffold(
        appBar: TopBar(actions: [if (x != null && !client && x.leadId != null) CircleIconButton(LucideIcons.contact, onTap: () => push(context, LeadDetailScreen(leadId: x.leadId!)))]),
        body: x == null ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock()) : RefreshIndicator(onRefresh: _load, child: _body(x)),
        bottomNavigationBar: x == null ? null : _actions(x),
      ),
    );
  }

  Widget _body(Consultation x) {
    final other = client ? x.advocate : x.client;
    final r = x.reschedule;
    final mineToAnswer = r != null && r.byAdvocate == client;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, pageBottom(context)),
      children: [
        Wrap(spacing: 6, runSpacing: 6, children: [Pill(consultationStatusLabel(x.status), tone: consultationTone(x.status)), Pill(matterLabel(x.matterType), tone: Tone.navy)]),
        const SizedBox(height: Space.md),
        Text('Consultation', style: AppText.h1),
        const SizedBox(height: Space.md),
        AppCard(
          onTap: client && x.advocate.id != null ? () => push(context, AdvocateProfileScreen(advocateId: x.advocate.id!)) : null,
          child: Row(children: [
            Avatar(other.name, size: 48, photoUrl: other.photoUrl, verified: client && other.id != null),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(other.name, style: AppText.titleSm),
                Text(
                  [client ? (other.area ?? 'Advocate') : 'Client', if (!client && x.distanceKm != null) '${x.distanceKm!.toStringAsFixed(x.distanceKm! % 1 == 0 ? 0 : 1)} km away'].join(' · '),
                  style: AppText.caption,
                ),
              ]),
            ),
            if (x.chatThreadId != null) CircleIconButton(LucideIcons.messageCircle, onTap: _chat),
          ]),
        ),
        if (_statusLine(x) case final String line) ...[
          const SizedBox(height: Space.sm),
          NoteBox(line, icon: x.open ? LucideIcons.clock : LucideIcons.info),
        ],
        if (r != null) ...[
          const SizedBox(height: Space.sm),
          AppCard(
            color: AppColors.amberSoft,
            borderColor: AppColors.amber.withValues(alpha: 0.3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(mineToAnswer ? '${other.name} proposed a new time' : 'You proposed a new time', style: AppText.titleSm),
              const SizedBox(height: 4),
              Text('${Fmt.when(r.startsAt)} · ${r.durationMin} min · ${consultationModes[r.mode] ?? r.mode}', style: AppText.body.copyWith(color: AppColors.ink)),
              if (r.place != null) Text(r.place!, style: AppText.caption),
              const SizedBox(height: 4),
              Text('The booked time stays until it is confirmed.', style: AppText.caption),
              if (mineToAnswer) ...[
                const SizedBox(height: Space.sm),
                Row(children: [
                  Expanded(child: AppButton('Keep old time', compact: true, tone: ButtonTone.secondary, onTap: busy ? null : () => _run(() => svc.rejectReschedule(widget.id), done: 'The old time stays.'))),
                  const SizedBox(width: Space.sm),
                  Expanded(child: AppButton('Confirm', compact: true, onTap: busy ? null : () => _run(() => svc.confirmReschedule(widget.id), done: 'New time confirmed.'))),
                ]),
              ],
            ]),
          ),
        ],
        const SizedBox(height: Space.sm),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
          child: Column(children: [
            if (x.startsAt != null) KeyValue(x.proposed ? 'Proposed time' : 'Time', '${Fmt.when(x.startsAt!)}${x.durationMin == null ? '' : ' · ${x.durationMin} min'}'),
            if (x.mode != null) KeyValue('Mode', consultationModes[x.mode] ?? x.mode!),
            if (x.place != null) KeyValue('Place', x.place!),
            if (x.startsAt == null) ...[
              KeyValue('Preferred', preferredModeLabel(x.preferredMode)),
              if (x.preferredAt != null) KeyValue('Preferred time', Fmt.when(x.preferredAt!)),
            ],
            KeyValue('Sent', Fmt.when(x.createdAt)),
          ]),
        ),
        if (x.description != null) ...[
          const SectionHeader('About the matter', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          Text(x.description!, style: AppText.body.copyWith(color: AppColors.ink)),
        ],
      ],
    );
  }

  String? _statusLine(Consultation x) {
    final by = x.endedBy == 'system' ? null : (x.endedBy == (client ? 'client' : 'advocate') ? 'you' : (client ? 'the advocate' : 'the client'));
    final reason = x.declineReason ?? x.endReason;
    final until = Fmt.left(x.expiresAt);
    return switch (x.status) {
      'pending' => client ? 'Waiting for the advocate to answer.${until == null ? '' : ' $until.'}' : (until == null ? null : 'Answer soon: $until.'),
      'proposed' => client ? 'Confirm the proposed time, or withdraw.' : 'Waiting for the client to confirm your time.',
      'accepted' => x.startsAt == null ? 'Accepted. Agree the time in chat.' : (x.started ? (client ? 'The consultation time has started.' : 'Mark it completed, or missed if the client didn\'t come.') : null),
      'declined' => 'Declined${reason == null ? '.' : ': $reason'}',
      'withdrawn' => 'The request was withdrawn${reason == null ? '.' : ': $reason'}',
      'cancelled' => 'Cancelled${by == null ? '' : ' by $by'}${reason == null ? '.' : ': $reason'}',
      'expired' => 'Nobody answered in time, so this request ended.',
      'no_show' => client ? 'The advocate marked this as missed.' : 'You marked this as missed.',
      _ => null,
    };
  }

  Widget? _actions(Consultation x) {
    AppButton b(String l, VoidCallback f, {ButtonTone tone = ButtonTone.primary, IconData? icon}) => AppButton(l, tone: tone, icon: icon, onTap: busy ? null : f);
    const quiet = ButtonTone.secondary;
    final rows = <List<Widget>>[];
    if (x.pending && client) rows.add([b('Withdraw request', _withdraw, tone: quiet)]);
    if (x.pending && !client) {
      rows.add([b('Decline', _decline, tone: quiet), b('Propose time', _propose, tone: quiet)]);
      rows.add([b('Accept', _accept)]);
    }
    if (x.proposed && client) rows.add([b('Withdraw', _withdraw, tone: quiet), b('Confirm time', () => _run(() => svc.confirm(widget.id), done: 'Confirmed. We\'ll remind you.'))]);
    if (x.proposed && !client) rows.add([b('Decline', _decline, tone: quiet)]);
    if (x.accepted) {
      if (x.booked && !x.started) {
        rows.add([b('Cancel', _cancel, tone: quiet), if (x.reschedule == null) b('Change time', _reschedule, tone: quiet)]);
      } else if (x.booked && !client) {
        rows.add([b('Missed', () => _end(false), tone: quiet), b('Completed', () => _end(true))]);
      } else if (!x.booked) {
        rows.add([b('Cancel', _cancel, tone: quiet)]);
      }
      if (x.chatThreadId != null && !(x.started && !client)) rows.add([b('Chat', _chat, icon: LucideIcons.messageCircle)]);
    }
    if (rows.isEmpty) return null;
    return BottomActionBar(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: Space.xs),
          Row(children: [
            for (final (k, w) in r.indexed) ...[if (k > 0) const SizedBox(width: Space.sm), Expanded(child: w)],
          ]),
        ],
      ]),
    );
  }
}
