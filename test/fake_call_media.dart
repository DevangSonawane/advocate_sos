import 'package:advocate_sos/data/api/sos_service.dart' show CallAccess;
import 'package:advocate_sos/services/call_media.dart';
import 'package:flutter/material.dart';

/// A call without a camera, microphone or server. [last] is the one the
/// newest call screen uses.
class FakeCallMedia extends CallMedia {
  FakeCallMedia() {
    last = this;
  }
  static late FakeCallMedia last;

  /// Refuse the next connects, as with an expired token.
  static int failNext = 0;

  final tokens = <String>[];
  int prepared = 0;
  int rings = 0;
  bool closed = false;
  bool showRemote = true;

  void changed() => notifyListeners();
  void to(MediaPhase p, {bool? peer}) {
    phase = p;
    peerHere = peer ?? peerHere;
    notifyListeners();
  }

  @override
  Widget? get remoteVideo => phase == MediaPhase.connected && showRemote ? const _FakeVideo('Their video', Color(0xFF3E5C76)) : null;
  @override
  Widget? get localVideo => cameraOn && !closed ? const _FakeVideo('You', Color(0xFF5B7553)) : null;

  @override
  Future<void> startRinging() async => rings++;
  @override
  Future<void> stopRinging() async {}
  @override
  Future<void> prepare() async => prepared++;
  @override
  Future<void> connect(CallAccess access) async {
    tokens.add(access.token);
    if (failNext > 0) {
      failNext--;
      return to(MediaPhase.lost, peer: false);
    }
    to(MediaPhase.connected, peer: true);
  }

  @override
  Future<void> setMic(bool on) async {
    micOn = on;
    changed();
  }

  @override
  Future<void> setCamera(bool on) async {
    cameraOn = speakerOn = on;
    changed();
  }

  @override
  Future<void> flipCamera() async {}
  @override
  Future<void> setSpeaker(bool on) async {
    speakerOn = on;
    changed();
  }

  @override
  Future<void> close() async => closed = true;
}

class _FakeVideo extends StatelessWidget {
  const _FakeVideo(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => ColoredBox(
        color: color,
        child: Center(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13))),
      );
}
