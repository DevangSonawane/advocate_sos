import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../data/api/api_error.dart';
import '../data/api/file_service.dart';
import '../data/api/sos_service.dart';
import 'realtime_service.dart';

/// A recorded voice note for an SOS. It starts uploading as soon as it is
/// recorded, so it is often there before the SOS goes out.
class SosVoiceNote extends ChangeNotifier {
  SosVoiceNote({required this.path, required this.sec});
  final String path;
  final int sec;

  /// The finished upload.
  String? fileId;

  /// 0…1 while the bytes are sent.
  double progress = 0;
  bool _discarded = false;
  bool _gone = false;
  Future<String>? _running;

  /// Uploads it, or joins the upload already running. Throws on failure;
  /// calling again starts over.
  Future<String> upload() => fileId != null ? Future.value(fileId!) : _running ??= _upload().whenComplete(() => _running = null);

  Future<String> _upload() async {
    progress = 0;
    _changed();
    final bytes = await File(path).readAsBytes();
    final f = await FileService.instance.upload(
      LocalFile(bytes: bytes, name: 'sos.m4a', mime: 'audio/mp4'),
      'sos_audio',
      durationSec: sec,
      cancelled: () => _discarded,
      onProgress: (p) {
        progress = p;
        _changed();
      },
    );
    fileId = f.id;
    if (_discarded) _deleteUpload();
    _changed();
    return f.id;
  }

  /// The server doesn't know the upload (any more): the next [upload] sends
  /// it again.
  void forgetUpload() => fileId = null;

  void _changed() {
    if (!_gone) notifyListeners();
  }

  void _deleteUpload() {
    final id = fileId;
    if (id != null) FileService.instance.delete(id).catchError((_) {});
  }

  void _deleteLocal() => unawaited(File(path).delete().then<void>((_) {}, onError: (_) {}));

  /// Never sent: stops the upload and removes what is stored.
  void discard() {
    _discarded = true;
    _deleteUpload();
    _deleteLocal();
    dispose();
  }

  /// Sent with an SOS: the phone's copy isn't needed any more.
  void done() {
    _deleteLocal();
    dispose();
  }

  @override
  void dispose() {
    if (_gone) return;
    _gone = true;
    super.dispose();
  }
}

/// The message being written: a text and one recording, both optional.
class SosMessageDraft extends ChangeNotifier {
  SosMessageDraft({String? text}) : text = TextEditingController(text: text);

  /// Tests only.
  static AudioRecorder Function() newRecorder = AudioRecorder.new;
  static Future<String> Function() newPath = () async => '${(await getTemporaryDirectory()).path}/sos_${DateTime.now().millisecondsSinceEpoch}.m4a';

  /// The recording ends by itself just before the 25 MB an upload may have.
  static const maxBytes = 25 * 1024 * 1024 - 256 * 1024;

  final TextEditingController text;
  SosVoiceNote? note;

  AudioRecorder? _rec;
  Timer? _clock;
  String? _path;
  bool _starting = false;
  Completer<void>? _started;
  bool recording = false;
  int sec = 0;

  /// Why there is no recording, in words for the user.
  String? problem;
  bool _gone = false;

  bool get busy => recording || _starting;
  bool get isEmpty => text.text.trim().isEmpty && note == null && !busy;

  void _changed() {
    if (!_gone) notifyListeners();
  }

  /// Starts a new recording; an earlier one goes.
  Future<void> start() async {
    if (busy || _gone) return;
    _starting = true;
    final started = _started = Completer<void>();
    problem = null;
    sec = 0;
    _changed();
    try {
      final rec = _rec ??= newRecorder();
      if (!await rec.hasPermission()) {
        problem = 'Allow the microphone in Settings to record.';
        return;
      }
      final path = _path = await newPath();
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: path);
      note?.discard();
      note = null;
      recording = true;
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } catch (_) {
      problem = 'Couldn\'t start recording.';
    } finally {
      _starting = false;
      started.complete();
      _changed();
    }
  }

  Future<void> _tick() async {
    sec++;
    _changed();
    if (sec % 5 != 0 || _path == null) return;
    final size = await File(_path!).length().catchError((_) => 0);
    if (size >= maxBytes && recording) {
      problem = 'The voice note reached 25 MB, so it stopped here.';
      await stop();
    }
  }

  /// Ends the recording and starts uploading it. Null when there is none, or
  /// it was shorter than a second.
  Future<SosVoiceNote?> stop() async {
    if (_starting) await _started?.future;
    if (!recording) return note;
    recording = false;
    _clock?.cancel();
    String? path;
    try {
      path = await _rec!.stop();
    } catch (_) {}
    if (path == null || sec < 1) {
      problem ??= path == null ? 'The recording couldn\'t be saved.' : 'Too short. Hold to record.';
      if (path != null) unawaited(File(path).delete().then<void>((_) {}, onError: (_) {}));
      _changed();
      return null;
    }
    final n = SosVoiceNote(path: path, sec: sec);
    if (_gone) {
      n.discard();
      return null;
    }
    note = n;
    _changed();
    // A failure shows when it is sent, which tries again.
    n.upload().then<void>((_) {}, onError: (_) {});
    return n;
  }

  Future<void> cancelRecording() async {
    if (_starting) await _started?.future;
    if (!recording) return;
    recording = false;
    _clock?.cancel();
    sec = 0;
    try {
      await _rec!.cancel();
    } catch (_) {}
    _changed();
  }

  void removeNote() {
    note?.discard();
    note = null;
    _changed();
  }

  /// The screen closes while the SOS is going out: what is recorded goes
  /// with it instead of being deleted.
  void letGo() => note = null;

  /// The message was sent or is on its way: the recording now belongs to the
  /// [SosMessageOutbox], and the draft starts empty.
  void handOver() {
    note = null;
    problem = null;
    text.clear();
    _changed();
  }

  @override
  void dispose() {
    if (_gone) return;
    _gone = true;
    _clock?.cancel();
    note?.discard();
    text.dispose();
    final rec = _rec;
    if (rec != null) {
      final end = recording ? rec.cancel() : Future<void>.value();
      unawaited(end.catchError((_) {}).whenComplete(() => rec.dispose().catchError((_) {})));
    }
    recording = false;
    super.dispose();
  }
}

/// A message on its way to an SOS.
class SosSending {
  SosSending._(this.text, this.note);
  final String? text;
  final SosVoiceNote? note;

  /// Null while it is being sent.
  Object? error;
}

/// Adds messages to an SOS that is already out (`POST /v1/sos/{id}/message`),
/// so the SOS never waits for a slow upload. Lives outside the screens: the
/// countdown, the live screen and a chat may come and go meanwhile. A newer
/// message replaces one that is still on its way.
class SosMessageOutbox extends ChangeNotifier {
  SosMessageOutbox._() {
    // Back online: send what couldn't go.
    RealtimeService.instance.on('connect').listen((_) {
      for (final e in [..._sending.entries]) {
        final err = e.value.error;
        if (err is ApiException && err.isNetwork) retry(e.key);
      }
    });
  }
  static final instance = SosMessageOutbox._();

  final _sending = <String, SosSending>{};
  final _sent = <String, SosMessage>{};

  SosSending? sending(String incidentId) => _sending[incidentId];

  /// The message as the server last returned it.
  SosMessage? sent(String incidentId) => _sent[incidentId];

  Future<void> send(String incidentId, {String? text, SosVoiceNote? note}) {
    final t = text?.trim() ?? '';
    if (t.isEmpty && note == null) return Future.value();
    _sending.remove(incidentId)?.note?.discard();
    final s = _sending[incidentId] = SosSending._(t.isEmpty ? null : t, note);
    note?.addListener(notifyListeners);
    return _run(incidentId, s);
  }

  Future<void> retry(String incidentId) async {
    final s = _sending[incidentId];
    if (s != null && s.error != null) await _run(incidentId, s);
  }

  /// Not wanted any more: cancelled, or the SOS ended.
  void dismiss(String incidentId) {
    if (!_sending.containsKey(incidentId)) return;
    _sending.remove(incidentId)?.note?.discard();
    notifyListeners();
  }

  Future<void> _run(String id, SosSending s) async {
    bool current() => identical(_sending[id], s);
    s.error = null;
    notifyListeners();
    for (var again = true;; again = false) {
      try {
        final fileId = await s.note?.upload();
        if (!current()) return;
        final m = await SosService.instance.setMessage(id, text: s.text, fileId: fileId);
        if (!current()) return;
        if (m != null) _sent[id] = m;
        _sending.remove(id);
        s.note?.done();
        notifyListeners();
        return;
      } catch (e) {
        if (!current()) return;
        // The upload got lost: once more from the start.
        if (again && e is ApiException && s.note?.fileId != null && const {'UPLOAD_NOT_COMPLETE', 'NOT_FOUND'}.contains(e.code)) {
          s.note!.forgetUpload();
          continue;
        }
        // The SOS has ended: nobody is waiting for it any more.
        if (e is ApiException && e.code == 'SOS_STATE_CONFLICT') return dismiss(id);
        s.error = e;
        notifyListeners();
        return;
      }
    }
  }

  /// Signed out.
  void clear() {
    for (final s in _sending.values) {
      s.note?.discard();
    }
    _sending.clear();
    _sent.clear();
    notifyListeners();
  }
}
