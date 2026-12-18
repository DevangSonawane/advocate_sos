import 'dart:async';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../ui.dart';

/// Records AAC into an .m4a file; stops by itself at [maxSec]. Pops
/// (path, seconds).
class VoiceRecorder extends StatefulWidget {
  const VoiceRecorder({super.key, this.maxSec = 600, this.action = 'Stop & save'});
  final int maxSec;
  final String action;
  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> {
  final rec = AudioRecorder();
  Timer? _t;
  int sec = 0;
  bool started = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      if (!await rec.hasPermission()) {
        setState(() => problem = 'Allow the microphone in Settings to record.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: path);
      if (!mounted) return;
      setState(() => started = true);
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => sec++);
        if (sec >= widget.maxSec) _stop();
      });
    } catch (e) {
      if (mounted) setState(() => problem = 'Couldn\'t start recording.');
    }
  }

  Future<void> _stop() async {
    _t?.cancel();
    final path = await rec.stop();
    if (!mounted) return;
    Navigator.of(context).pop(path == null || sec < 1 ? null : (path, sec));
  }

  @override
  void dispose() {
    _t?.cancel();
    rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (problem != null) ...[
            NoteBox(problem!, icon: LucideIcons.micOff),
            const SizedBox(height: Space.md),
            AppButton('Close', tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop()),
          ] else ...[
            Text('${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}', style: AppText.serifNumeral(48)),
            const SizedBox(height: 4),
            Text(started ? 'Recording · stops at ${widget.maxSec ~/ 60}:00' : 'Starting…', style: AppText.caption),
            const SizedBox(height: Space.lg),
            Row(children: [
              Expanded(child: AppButton('Cancel', tone: ButtonTone.secondary, onTap: () async {
                _t?.cancel();
                await rec.cancel();
                if (context.mounted) Navigator.of(context).pop();
              })),
              const SizedBox(width: Space.sm),
              Expanded(child: AppButton(widget.action, tone: ButtonTone.danger, icon: LucideIcons.square, onTap: started ? _stop : null)),
            ]),
          ],
        ]),
      );
}
