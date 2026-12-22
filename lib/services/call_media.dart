import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide ConnectionState;
import 'package:just_audio/just_audio.dart' hide AudioSource;
import 'package:livekit_client/livekit_client.dart';
import 'package:record/record.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/api/sos_service.dart' show CallAccess;

/// idle → connecting → connected (⇄ reconnecting). [lost] needs a fresh
/// token; [replaced] means the same person joined from another device.
enum MediaPhase { idle, connecting, connected, reconnecting, lost, replaced }

/// Audio and video of one SOS call (guide 11v §1b, §1g). The call screen only
/// talks to this, so tests and screenshots run without a camera or a server.
abstract class CallMedia extends ChangeNotifier {
  static CallMedia Function() create = LiveKitCallMedia.new;

  MediaPhase phase = MediaPhase.idle;
  bool micOn = true;
  bool cameraOn = true;
  bool speakerOn = true;

  /// Refused by the user: the call goes on without it.
  bool micDenied = false;
  bool cameraDenied = false;

  /// My own connection is poor.
  bool weakNetwork = false;

  /// The other person is in the room.
  bool peerHere = false;

  /// The other person's video and mine, or null while there is none.
  Widget? get remoteVideo;
  Widget? get localVideo;

  Future<void> startRinging();
  Future<void> stopRinging();

  /// Asks for the microphone and, unless audio-only, the camera.
  Future<void> prepare();
  Future<void> connect(CallAccess access);
  Future<void> setMic(bool on);
  Future<void> setCamera(bool on);
  Future<void> flipCamera();
  Future<void> setSpeaker(bool on);

  /// Leaves the room and turns everything off. Safe to call twice.
  Future<void> close();
}

class LiveKitCallMedia extends CallMedia {
  static const _native = MethodChannel('advo360/calls');

  Room? _room;
  EventsListener<RoomEvent>? _events;

  /// My camera before it is published (own preview while ringing).
  LocalVideoTrack? _preview;
  AudioPlayer? _ring;
  Future<void>? _preparing;
  bool _closed = false;
  bool _front = true;

  /// The user picked speaker or earpiece: stop following the camera.
  bool _speakerPicked = false;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  // ---- Ringing ----

  @override
  Future<void> startRinging() async {
    try {
      final p = _ring ??= AudioPlayer();
      await p.setAsset('assets/audio/ring.wav');
      await p.setLoopMode(LoopMode.one);
      if (_ring == p && !_closed) unawaited(p.play());
    } catch (_) {
      // No sound: the screen and vibration still show the call.
    }
  }

  @override
  Future<void> stopRinging() async {
    final p = _ring;
    _ring = null;
    try {
      await p?.dispose();
    } catch (_) {}
  }

  // ---- Permissions ----

  @override
  Future<void> prepare() => _preparing ??= _prepare().whenComplete(() => _preparing = null);

  Future<void> _prepare() async {
    await _askMic();
    if (cameraOn && _preview == null && _room == null) await _openPreview();
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Headsets only: the call works without it.
      await _native.invokeMethod<bool>('askBluetooth').catchError((_) => false);
    }
    _changed();
  }

  Future<void> _askMic() async {
    final rec = AudioRecorder();
    try {
      micDenied = !await rec.hasPermission();
    } catch (_) {
      micDenied = true;
    } finally {
      await rec.dispose();
    }
    if (micDenied) micOn = false;
  }

  Future<void> _openPreview() async {
    try {
      final t = await LocalVideoTrack.createCameraTrack(_cameraOptions);
      if (_closed || !cameraOn) {
        await t.stop();
        await t.dispose();
        return;
      }
      _preview = t;
      cameraDenied = false;
    } catch (_) {
      // Refused, or no camera: go on with audio only.
      cameraDenied = true;
      cameraOn = false;
    }
  }

  CameraCaptureOptions get _cameraOptions => CameraCaptureOptions(cameraPosition: _front ? CameraPosition.front : CameraPosition.back);

  // ---- Room ----

  @override
  Future<void> connect(CallAccess access) async {
    if (_closed || phase == MediaPhase.connecting || phase == MediaPhase.connected || phase == MediaPhase.reconnecting) return;
    phase = MediaPhase.connecting;
    _changed();
    await stopRinging();
    await prepare();
    await _leave();
    if (_closed) return;
    final room = _room = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
    _events = room.createListener()
      ..on<RoomReconnectingEvent>((_) => _to(MediaPhase.reconnecting))
      ..on<RoomResumingEvent>((_) => _to(MediaPhase.reconnecting))
      ..on<RoomReconnectedEvent>((_) => _to(MediaPhase.connected))
      ..on<RoomDisconnectedEvent>((e) => _to(e.reason == DisconnectReason.duplicateIdentity ? MediaPhase.replaced : MediaPhase.lost))
      ..on<ParticipantConnectionQualityUpdatedEvent>((e) {
        if (e.participant is! LocalParticipant) return;
        weakNetwork = e.connectionQuality == ConnectionQuality.poor || e.connectionQuality == ConnectionQuality.lost;
        _changed();
      });
    room.addListener(_onRoom);
    try {
      await room.connect(access.url, access.token);
      if (_closed || _room != room) return;
      unawaited(WakelockPlus.enable().catchError((_) {}));
      await _publish(room);
      if (_closed || _room != room || phase != MediaPhase.connecting) return;
      _to(MediaPhase.connected);
      await _route();
    } catch (_) {
      // Token too old, server unreachable…: the screen asks for a fresh one.
      if (!_closed && _room == room) _to(MediaPhase.lost);
    }
  }

  /// A device that can't record or film must not end the call.
  Future<void> _publish(Room room) async {
    if (micOn) {
      try {
        await room.localParticipant?.setMicrophoneEnabled(true);
      } catch (_) {
        micOn = false;
        micDenied = true;
      }
    }
    final p = _preview;
    if (!cameraOn) return;
    try {
      if (p != null) {
        await room.localParticipant?.publishVideoTrack(p);
        // The room owns it now, and stops it when we leave.
        _preview = null;
      } else {
        await room.localParticipant?.setCameraEnabled(true, cameraCaptureOptions: _cameraOptions);
      }
    } catch (_) {
      cameraOn = false;
      cameraDenied = true;
    }
  }

  void _onRoom() {
    final r = _room;
    if (r == null) return;
    peerHere = r.remoteParticipants.isNotEmpty;
    _changed();
  }

  void _to(MediaPhase p) {
    if (_closed) return;
    phase = p;
    if (p == MediaPhase.lost || p == MediaPhase.replaced) peerHere = false;
    _changed();
  }

  // ---- Controls ----

  @override
  Future<void> setMic(bool on) async {
    if (on) {
      await _askMic();
      if (micDenied || _closed) return _changed();
    }
    micOn = on;
    _changed();
    try {
      await _room?.localParticipant?.setMicrophoneEnabled(on);
    } catch (_) {
      micOn = !on;
      _changed();
    }
  }

  @override
  Future<void> setCamera(bool on) async {
    cameraOn = on;
    _changed();
    final me = phase == MediaPhase.connected || phase == MediaPhase.reconnecting ? _room?.localParticipant : null;
    if (me != null) {
      try {
        await me.setCameraEnabled(on, cameraCaptureOptions: _cameraOptions);
        cameraDenied = false;
      } catch (_) {
        cameraOn = false;
        cameraDenied = on;
      }
    } else if (on) {
      if (_preview == null) await _openPreview();
    } else {
      await _dropPreview();
    }
    await _route();
    _changed();
  }

  @override
  Future<void> flipCamera() async {
    final pub = _room?.localParticipant?.videoTrackPublications.firstOrNull;
    final t = pub?.track ?? _preview;
    if (t == null || !cameraOn) return;
    _front = !_front;
    try {
      await t.setCameraPosition(_front ? CameraPosition.front : CameraPosition.back);
    } catch (_) {
      _front = !_front;
    }
    _changed();
  }

  @override
  Future<void> setSpeaker(bool on) async {
    _speakerPicked = true;
    speakerOn = on;
    _changed();
    await _route();
  }

  /// Speaker for video, earpiece for audio only, until the user picks one.
  /// A connected headset always wins.
  Future<void> _route() async {
    if (!_speakerPicked) speakerOn = cameraOn;
    if (_room == null || _closed) return;
    try {
      await AudioManager.instance.setSpeakerOutputPreferred(speakerOn);
    } catch (_) {}
    _changed();
  }

  // ---- Video ----

  @override
  Widget? get remoteVideo {
    for (final p in _room?.remoteParticipants.values ?? const <RemoteParticipant>[]) {
      for (final v in p.videoTrackPublications) {
        final t = v.track;
        if (t != null && v.subscribed && !v.muted) return VideoTrackRenderer(t, key: ValueKey(t.sid), fit: VideoViewFit.cover);
      }
    }
    return null;
  }

  @override
  Widget? get localVideo {
    if (!cameraOn) return null;
    final pub = _room?.localParticipant?.videoTrackPublications.firstOrNull;
    final t = pub != null && !pub.muted ? pub.track : _preview;
    return t == null ? null : VideoTrackRenderer(t, key: ObjectKey(t), fit: VideoViewFit.cover);
  }

  // ---- Leaving ----

  Future<void> _dropPreview() async {
    final p = _preview;
    _preview = null;
    try {
      await p?.stop();
      await p?.dispose();
    } catch (_) {}
  }

  Future<void> _leave() async {
    final r = _room, e = _events;
    _room = null;
    _events = null;
    if (r == null) return;
    r.removeListener(_onRoom);
    try {
      await e?.dispose();
      await r.disconnect();
      await r.dispose();
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    peerHere = false;
    await stopRinging();
    await _dropPreview();
    await _leave();
    await WakelockPlus.disable().catchError((_) {});
  }
}
