import 'dart:async';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/sos_message.dart';
import 'sos_media_widgets.dart';

/// 95 → `01:35`, 3700 → `1:01:40`.
String sosClock(int sec) {
  String two(int v) => v.toString().padLeft(2, '0');
  return sec >= 3600 ? '${sec ~/ 3600}:${two(sec % 3600 ~/ 60)}:${two(sec % 60)}' : '${two(sec ~/ 60)}:${two(sec % 60)}';
}

/// The text box and the hold-to-record button of an SOS message, and with
/// [media] its photos and video.
class SosMessageComposer extends StatelessWidget {
  const SosMessageComposer({super.key, required this.draft, this.media = false});
  final SosMessageDraft draft;
  final bool media;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: draft,
        builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ValueListenableBuilder(
            valueListenable: draft.text,
            builder: (context, v, _) => AppField(
              label: 'Message (optional)',
              controller: draft.text,
              hint: 'What\'s happening?',
              maxLines: 3,
              maxLength: sosMessageMaxChars,
              helper: '${v.text.characters.length}/$sosMessageMaxChars · Shown to the advocates who are alerted',
            ),
          ),
          const SizedBox(height: Space.sm),
          if (draft.note case final n?) _NoteRow(note: n, onRemove: draft.removeNote) else _RecordButton(draft: draft),
          if (draft.problem != null) ...[const SizedBox(height: 6), Text(draft.problem!, style: AppText.caption.copyWith(color: AppColors.oxblood))],
          if (media) ...[const SizedBox(height: Space.xs), SosMediaEditor.draft(draft: draft)],
        ]),
      );
}

/// Hold to record and let go to stop, or tap to record hands-free and tap
/// again to stop. No time limit.
class _RecordButton extends StatefulWidget {
  const _RecordButton({required this.draft});
  final SosMessageDraft draft;
  @override
  State<_RecordButton> createState() => _RecordButtonState();
}

class _RecordButtonState extends State<_RecordButton> {
  bool holding = false;
  SosMessageDraft get draft => widget.draft;

  void _tap() {
    if (draft.recording) {
      draft.stop();
    } else if (!draft.busy) {
      HapticFeedback.mediumImpact();
      draft.start();
    }
  }

  void _hold() {
    if (draft.busy) return;
    holding = true;
    HapticFeedback.mediumImpact();
    draft.start();
  }

  void _release() {
    if (!holding) return;
    holding = false;
    HapticFeedback.lightImpact();
    draft.stop();
  }

  @override
  Widget build(BuildContext context) {
    final on = draft.recording;
    return Row(children: [
      Expanded(
        child: Semantics(
          button: true,
          label: on ? 'Stop recording' : 'Record a voice note',
          excludeSemantics: true,
          onTap: _tap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tap,
            onLongPressStart: (_) => _hold(),
            onLongPressEnd: (_) => _release(),
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: on ? AppColors.oxbloodSoft : AppColors.surface,
                borderRadius: Radii.rMd,
                border: Border.all(color: on ? AppColors.oxblood : AppColors.line),
              ),
              child: Row(children: [
                Icon(on ? LucideIcons.square : LucideIcons.mic, size: 18, color: AppColors.oxblood),
                const SizedBox(width: 10),
                Expanded(child: Text(on ? (holding ? 'Recording · let go to stop' : 'Recording · tap to stop') : 'Hold to record a voice note', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label)),
                if (on) Text(sosClock(draft.sec), style: AppText.titleSm.copyWith(color: AppColors.oxblood)),
              ]),
            ),
          ),
        ),
      ),
      if (on && !holding) ...[const SizedBox(width: Space.xs), Semantics(label: 'Delete the recording', button: true, child: CircleIconButton(LucideIcons.trash2, onTap: draft.cancelRecording))],
    ]);
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.note, required this.onRemove});
  final SosVoiceNote note;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) => Container(
        height: 50,
        padding: const EdgeInsets.only(left: 14, right: 5),
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
        child: Row(children: [
          const Icon(LucideIcons.audioLines, size: 18, color: AppColors.oxblood),
          const SizedBox(width: 10),
          Expanded(
            child: ListenableBuilder(
              listenable: note,
              builder: (_, _) => Text(
                'Voice note · ${sosClock(note.sec)}${note.fileId != null ? ' · Ready' : (note.progress > 0 ? ' · ${(note.progress * 100).round()}%' : '')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.label,
              ),
            ),
          ),
          Semantics(label: 'Delete the voice note', button: true, child: CircleIconButton(LucideIcons.trash2, size: 38, filled: false, onTap: onRemove)),
        ]),
      );
}

/// A message still on its way to an SOS: progress, or what went wrong and
/// **Try again**. Nothing when there is none.
class SosMessageProgress extends StatelessWidget {
  const SosMessageProgress({super.key, required this.incidentId, this.padding = EdgeInsets.zero});
  final String incidentId;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SosMessageOutbox.instance,
        builder: (context, _) {
          final s = SosMessageOutbox.instance.sending(incidentId);
          if (s == null) return const SizedBox.shrink();
          final n = s.note, uploading = n != null && n.fileId == null;
          return Padding(
            padding: padding,
            child: AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(
                  s.error != null
                      ? 'Your message didn\'t go through'
                      : uploading
                          ? 'Sending your voice note · ${(n.progress * 100).round()}%'
                          : 'Sending your message…',
                  style: AppText.titleSm,
                ),
                const SizedBox(height: 2),
                Text(s.error != null ? s.error is ApiException ? apiErrorText(s.error! as ApiException) : 'The voice note couldn\'t be read.' : 'Your SOS isn\'t waiting for it.', style: AppText.caption),
                if (s.error == null) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: uploading && n.progress > 0 ? n.progress : null, minHeight: 4, borderRadius: BorderRadius.circular(2), color: AppColors.oxblood, backgroundColor: AppColors.line),
                ] else
                  Row(children: [
                    TextLink('Try again', icon: LucideIcons.rotateCw, onTap: () => SosMessageOutbox.instance.retry(incidentId)),
                    const SizedBox(width: Space.md),
                    TextLink('Discard', color: AppColors.ink2, onTap: () => SosMessageOutbox.instance.dismiss(incidentId)),
                  ]),
              ]),
            ),
          );
        },
      );
}

/// Write or replace the text and voice note of an open SOS. With [media]
/// photos and a video can be added here too; they go in by themselves.
Future<void> editSosMessage(BuildContext context, {required String incidentId, SosMessage? current, bool media = false}) => showAppSheet<void>(
      context,
      title: !(current?.hasWords ?? false) ? 'Add a message' : 'Replace your message',
      subtitle: !(current?.hasWords ?? false)
          ? 'The advocates who are alerted see it.'
          : current!.audio == null
              ? 'The new message replaces the old one.'
              : 'The new message replaces the old one, including its voice note.',
      child: _MessageSheet(incidentId: incidentId, current: current, media: media),
    );

class _MessageSheet extends StatefulWidget {
  const _MessageSheet({required this.incidentId, this.current, this.media = false});
  final bool media;
  final String incidentId;
  final SosMessage? current;
  @override
  State<_MessageSheet> createState() => _MessageSheetState();
}

class _MessageSheetState extends State<_MessageSheet> {
  late final draft = SosMessageDraft(text: widget.current?.text);
  bool sending = false;

  @override
  void dispose() {
    draft.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (sending) return;
    setState(() => sending = true);
    final note = await draft.stop();
    if (!mounted) return;
    final text = draft.text.text;
    if (note == null && text.trim().isEmpty) return setState(() => sending = false);
    SosMessageOutbox.instance.send(widget.incidentId, text: text, note: note);
    draft.handOver();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SosMessageComposer(draft: draft),
          if (widget.media) ...[
            const SizedBox(height: Space.xs),
            SosMediaEditor.live(incidentId: widget.incidentId, message: widget.current),
            const SizedBox(height: 6),
            Text('Photos and video are added by themselves. Send is for the text and voice note.', style: AppText.caption),
          ],
          const SizedBox(height: Space.md),
          ListenableBuilder(
            listenable: Listenable.merge([draft, draft.text]),
            builder: (_, _) => AppButton(sending ? 'Sending…' : (draft.recording ? 'Stop and send' : 'Send'), icon: LucideIcons.send, onTap: draft.isEmpty || sending ? null : _send),
          ),
        ]),
      );
}

/// The message itself: text, a player for the voice note, its photos and
/// video. Without those where the requester can edit it ([SosMediaEditor]).
class SosMessageCard extends StatelessWidget {
  const SosMessageCard({super.key, required this.incidentId, required this.message, required this.title, this.onEdit, this.folded = false, this.onFold});
  final String incidentId;
  final SosMessage message;
  final String title;

  /// The requester can replace it.
  final VoidCallback? onEdit;

  /// Only the title shows (pinned in the chat, to make room for it).
  final bool folded;
  final VoidCallback? onFold;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.oxbloodSoft, borderRadius: Radii.rMd),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onFold,
            child: Row(children: [
            const Icon(LucideIcons.messageSquareText, size: 16, color: AppColors.oxblood),
            const SizedBox(width: 8),
            Expanded(child: Text([title, if (message.updatedAt != null) Fmt.ago(message.updatedAt!)].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label.copyWith(color: AppColors.oxblood))),
            if (onEdit != null) TextLink('Replace', onTap: onEdit),
            if (onFold != null) Icon(folded ? LucideIcons.chevronDown : LucideIcons.chevronUp, size: 18, color: AppColors.oxblood, semanticLabel: folded ? 'Show the message' : 'Fold the message'),
          ]),
          ),
          // Kept while folded, so a voice note plays on.
          Visibility(
            visible: !folded,
            maintainState: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (message.text != null) ...[const SizedBox(height: 8), Text(message.text!, style: AppText.body.copyWith(color: AppColors.ink))],
          if (message.audio != null) ...[
            const SizedBox(height: 10),
            // A replaced message starts a new player; a fresh link doesn't.
            SosAudioPlayer(key: ValueKey(message.updatedAt), incidentId: incidentId, audio: message.audio!),
          ],
          if (onEdit == null && message.hasMedia) ...[const SizedBox(height: 10), SosMediaTiles(incidentId: incidentId, message: message)],
            ]),
          ),
        ]),
      );
}

/// Plays the voice note. Its link works for 5 minutes: an expired or refused
/// one is replaced (`GET /v1/sos/{id}/message`) and playing goes on from the
/// same place.
class SosAudioPlayer extends StatefulWidget {
  const SosAudioPlayer({super.key, required this.incidentId, required this.audio});
  final String incidentId;
  final SosAudio audio;

  /// Tests only.
  static AudioPlayer Function() newPlayer = AudioPlayer.new;
  @override
  State<SosAudioPlayer> createState() => _SosAudioPlayerState();
}

class _SosAudioPlayerState extends State<SosAudioPlayer> {
  late SosAudio audio = widget.audio;
  AudioPlayer? _p;
  final _subs = <StreamSubscription<Object?>>[];
  bool ready = false, playing = false, loading = false;
  Duration at = Duration.zero;
  Duration? length;

  Duration get total => length ?? Duration(seconds: audio.durationSec ?? 0);

  @override
  void didUpdateWidget(SosAudioPlayer old) {
    super.didUpdateWidget(old);
    // A newer link to the same recording, for the next load.
    if (old.audio.url != widget.audio.url) audio = widget.audio;
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _p?.dispose();
    super.dispose();
  }

  AudioPlayer _player() {
    final had = _p;
    if (had != null) return had;
    final p = _p = SosAudioPlayer.newPlayer();
    _subs
      ..add(p.playerStateStream.listen((s) {
        if (!mounted) return;
        final done = s.processingState == ProcessingState.completed;
        setState(() {
          playing = s.playing && !done;
          if (done) at = Duration.zero;
        });
        if (done) {
          p.pause();
          p.seek(Duration.zero);
        }
      }, onError: (_) {}))
      ..add(p.positionStream.listen((d) {
        if (mounted && ready) setState(() => at = d);
      }))
      ..add(p.errorStream.listen((_) => _broken()));
    return p;
  }

  Future<void> _renew() async {
    final m = await SosService.instance.message(widget.incidentId);
    final a = m?.audio;
    if (a == null) throw StateError('no audio');
    audio = a;
  }

  Future<void> _start({Duration? from}) async {
    if (loading) return;
    setState(() => loading = true);
    try {
      final p = _player();
      var fresh = false;
      if (audio.expired) {
        await _renew();
        fresh = true;
      }
      try {
        length = await p.setUrl(audio.url, initialPosition: from) ?? length;
      } catch (_) {
        if (fresh) rethrow;
        await _renew();
        length = await p.setUrl(audio.url, initialPosition: from) ?? length;
      }
      if (!mounted) return;
      ready = true;
      unawaited(p.play());
    } catch (_) {
      ready = false;
      if (mounted) showToast(context, 'Couldn\'t play the voice note. Try again.', icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// The link ran out while a long one was playing.
  void _broken() {
    if (!mounted || loading || !ready) return;
    ready = false;
    if (audio.expired) {
      _start(from: at);
    } else {
      _p?.pause();
      showToast(context, 'Couldn\'t play the voice note. Try again.', icon: LucideIcons.circleAlert);
    }
  }

  void _toggle() {
    if (loading) return;
    if (playing) {
      _p!.pause();
    } else if (ready) {
      _p!.play();
    } else {
      _start(from: at);
    }
  }

  @override
  Widget build(BuildContext context) {
    final max = total.inMilliseconds.toDouble();
    return Row(children: [
      Semantics(
        button: true,
        label: playing ? 'Pause the voice note' : 'Play the voice note',
        child: loading
            ? const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.oxblood)))
            : CircleIconButton(playing ? LucideIcons.pause : LucideIcons.play, color: AppColors.oxblood, onTap: _toggle),
      ),
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: 3, activeTrackColor: AppColors.oxblood, inactiveTrackColor: AppColors.line, thumbColor: AppColors.oxblood, overlayShape: const RoundSliderOverlayShape(overlayRadius: 14), thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6)),
          child: Slider(
            value: max <= 0 ? 0 : at.inMilliseconds.toDouble().clamp(0, max),
            max: max <= 0 ? 1 : max,
            onChanged: ready && max > 0
                ? (v) {
                    setState(() => at = Duration(milliseconds: v.round()));
                    _p?.seek(at);
                  }
                : null,
          ),
        ),
      ),
      Text(sosClock(playing || at > Duration.zero ? at.inSeconds : total.inSeconds), style: AppText.caption),
    ]);
  }
}
