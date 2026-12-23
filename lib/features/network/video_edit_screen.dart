import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:video_player/video_player.dart';

import '../../core/media/video_tools.dart';
import '../../core/ui.dart';

/// Trim a picked video to a minute and choose its cover. Pops a [VideoCut].
class VideoEditScreen extends StatefulWidget {
  const VideoEditScreen({super.key, required this.path, required this.info});
  final String path;
  final VideoInfo info;
  @override
  State<VideoEditScreen> createState() => _VideoEditScreenState();
}

class _VideoEditScreenState extends State<VideoEditScreen> {
  static const _covers = 6;

  final tools = VideoTools.instance;
  late final VideoPlayerController player = VideoPlayerController.file(File(widget.path));
  bool previewFailed = false;

  late final int total = widget.info.duration.inMilliseconds;
  final int most = VideoTools.maxCut.inMilliseconds;
  late final int least = min(1000, total);
  late var range = RangeValues(0, min(total, most).toDouble());

  /// Stills across the chosen part; null while they load.
  List<Uint8List>? stills;
  int cover = 0;
  int _run = 0;
  bool busy = false;

  Duration get start => Duration(milliseconds: range.start.round());
  Duration get end => Duration(milliseconds: range.end.round());

  /// Where still [i] is. The first is the first frame.
  Duration _at(int i) => start + (end - start) * (i / _covers);

  @override
  void initState() {
    super.initState();
    player.initialize().then((_) {
      if (mounted) setState(() {});
    }, onError: (_) {
      if (mounted) setState(() => previewFailed = true);
    });
    player.addListener(_loop);
    _loadStills();
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  /// The preview plays only the chosen part.
  void _loop() {
    final v = player.value;
    if (v.isPlaying && v.position >= end) {
      player.pause();
      player.seekTo(start);
    }
  }

  void _play() {
    final v = player.value;
    if (!v.isInitialized) return;
    if (v.isPlaying) {
      player.pause();
      return;
    }
    if (v.position < start || v.position >= end) player.seekTo(start);
    player.play();
  }

  /// Between 1 s and a minute: pushing one end too far takes the other along.
  void _trim(RangeValues v) {
    var (a, b) = (v.start, v.end);
    final movedStart = a != range.start;
    if (b - a > most) movedStart ? b = a + most : a = b - most;
    if (b - a < least) {
      movedStart ? a = max(0, b - least) : b = min(total.toDouble(), a + least);
      if (b - a < least) movedStart ? b = a + least : a = b - least;
    }
    setState(() => range = RangeValues(a, b));
    if (player.value.isPlaying) player.pause();
    player.seekTo(Duration(milliseconds: (movedStart ? a : b).round()));
  }

  Future<void> _loadStills() async {
    final run = ++_run;
    setState(() {
      stills = null;
      cover = 0;
    });
    try {
      final f = await tools.frames(widget.path, [for (var i = 0; i < _covers; i++) _at(i)], side: 240, quality: 70);
      if (mounted && run == _run) setState(() => stills = f);
    } on VideoProblem {
      // The strip stays grey; the first frame is still the cover.
      if (mounted && run == _run) setState(() => stills = const []);
    }
  }

  void _pickCover(int i) {
    setState(() => cover = i);
    if (player.value.isPlaying) player.pause();
    player.seekTo(_at(i));
  }

  Future<void> _done() async {
    if (busy) return;
    if (player.value.isPlaying) unawaited(player.pause());
    setState(() => busy = true);
    try {
      final f = await tools.frames(widget.path, [_at(cover)], side: 1280);
      if (mounted) Navigator.of(context).pop(VideoCut(start: start, end: end, cover: f.single));
    } on VideoProblem catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Edit video'),
        body: Column(children: [
          Expanded(child: _preview()),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('Trim', style: AppText.label.copyWith(color: AppColors.ink2))),
                Text('${Fmt.clock(videoSeconds(end - start))} of ${Fmt.clock((total / 1000).ceil())}', style: AppText.caption),
              ]),
              if (total > least)
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(activeTrackColor: AppColors.navy, inactiveTrackColor: AppColors.line, thumbColor: AppColors.navy, overlayColor: AppColors.navy.withValues(alpha: 0.12)),
                  child: RangeSlider(
                    values: range,
                    max: total.toDouble(),
                    semanticFormatterCallback: (v) => Fmt.clock(v ~/ 1000),
                    onChanged: busy ? null : _trim,
                    onChangeEnd: (_) => _loadStills(),
                  ),
                ),
              if (total > most) Text('Videos can be up to $_maxSec seconds. Drag the ends to choose the part to post.', style: AppText.caption),
              const SizedBox(height: Space.md),
              Text('Cover', style: AppText.label.copyWith(color: AppColors.ink2)),
              const SizedBox(height: 8),
              Row(children: [for (var i = 0; i < _covers; i++) ...[if (i > 0) const SizedBox(width: 6), Expanded(child: _still(i))]]),
            ]),
          ),
        ]),
        bottomNavigationBar: BottomActionBar(child: AppButton(busy ? 'One moment…' : 'Use video', onTap: busy ? null : _done)),
      );

  static final _maxSec = (VideoTools.maxCut.inMilliseconds / 1000).ceil();

  Widget _preview() => ColoredBox(
        color: Colors.black,
        child: ValueListenableBuilder(
          valueListenable: player,
          builder: (context, v, _) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _play,
            child: Stack(fit: StackFit.expand, children: [
              if (v.isInitialized)
                Center(child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(player)))
              else if (previewFailed)
                Center(child: Text('No preview for this video', style: AppText.caption.copyWith(color: Colors.white70)))
              else
                const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
              if (v.isInitialized && !v.isPlaying) const Center(child: VideoPlayBadge()),
            ]),
          ),
        ),
      );

  Widget _still(int i) {
    final s = stills;
    return Semantics(
      button: true,
      selected: i == cover,
      label: 'Cover ${i + 1}',
      child: GestureDetector(
        onTap: s == null || busy ? null : () => _pickCover(i),
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: AppColors.surfaceSunk, borderRadius: Radii.rSm),
            foregroundDecoration: BoxDecoration(borderRadius: Radii.rSm, border: Border.all(color: i == cover ? AppColors.navy : AppColors.line, width: i == cover ? 3 : 1)),
            child: s == null || i >= s.length ? null : Image.memory(s[i], fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink()),
          ),
        ),
      ),
    );
  }
}

/// The round play sign over a still video.
class VideoPlayBadge extends StatelessWidget {
  const VideoPlayBadge({super.key, this.size = 56, this.icon = LucideIcons.play});
  final double size;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle),
        child: Icon(icon, size: size * 0.42, color: Colors.white, semanticLabel: 'Play'),
      );
}
