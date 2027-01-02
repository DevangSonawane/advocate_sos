import 'dart:async';

import 'package:video_player/video_player.dart';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/feed_service.dart';
import 'post_widgets.dart' show PostPhoto;
import 'video_edit_screen.dart' show VideoPlayBadge;

/// The video of a post: its cover, a play sign and the length. Nothing of
/// the video itself is loaded until it is tapped.
class PostVideoCover extends StatelessWidget {
  const PostVideoCover({super.key, required this.p});
  final FeedPost p;

  @override
  Widget build(BuildContext context) {
    final v = p.video!;
    return Semantics(
      button: true,
      label: 'Play video${v.durationSec == null ? '' : ', ${v.durationSec} seconds'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => push(context, VideoViewer(post: p), fullscreen: true),
        child: ClipRRect(
          borderRadius: Radii.rMd,
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(fit: StackFit.expand, children: [
              v.thumbnail == null ? const ColoredBox(color: AppColors.surfaceSunk) : PostPhoto(p: p, m: v.thumbnail!),
              const Center(child: VideoPlayBadge()),
              if (v.durationSec != null)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(6)),
                    child: Text(Fmt.clock(v.durationSec!), style: AppText.caption.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Plays a post's video full screen. A link that has lapsed or fails is
/// replaced by a fresh one, once, before saying anything.
class VideoViewer extends StatefulWidget {
  const VideoViewer({super.key, required this.post});
  final FeedPost post;
  @override
  State<VideoViewer> createState() => _VideoViewerState();
}

class _VideoViewerState extends State<VideoViewer> {
  late FeedPost p = widget.post;
  VideoPlayerController? player;
  Object? error;

  /// The post was removed.
  bool gone = false;

  /// A fresh link was already asked for since the last tap on Try again.
  bool _renewed = false;
  Duration _reached = Duration.zero;
  int _run = 0;
  late final StreamSubscription<PostChange> _sub;

  @override
  void initState() {
    super.initState();
    _sub = FeedService.instance.changes.listen((c) {
      if (!mounted) return;
      if (c.blocked == null ? c.id != p.id : c.blocked != p.author.id) return;
      if (c.post == null) {
        _run++;
        _drop();
        setState(() => gone = true);
      } else {
        // `video` can't change; a new link is used when the old one fails.
        p = c.post!;
      }
    });
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Something came on top (an SOS alert, a call): no sound under it.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) player?.pause();
  }

  @override
  void dispose() {
    _run++;
    _sub.cancel();
    _drop();
    super.dispose();
  }

  void _drop() {
    player?.removeListener(_watch);
    player?.dispose();
    player = null;
  }

  Future<void> _open() async {
    final run = ++_run;
    bool stale() => !mounted || run != _run;
    _drop();
    setState(() => error = null);
    try {
      final v = p.video;
      var url = v?.url;
      if (url == null || v!.expired || _renewed) {
        _renewed = true;
        url = await FeedService.instance.freshVideoUrl(widget.post);
        if (stale()) return;
      }
      final c = player = VideoPlayerController.networkUrl(Uri.parse(url));
      await c.initialize();
      if (stale()) return;
      if (_reached > Duration.zero) await c.seekTo(_reached);
      if (!mounted || run != _run) return;
      c.addListener(_watch);
      setState(() {});
      if (ModalRoute.of(context)?.isCurrent ?? true) await c.play();
    } catch (e) {
      if (stale()) return;
      _failed(e);
    }
  }

  void _watch() {
    final c = player;
    if (c == null) return;
    final v = c.value;
    if (v.hasError) {
      c.removeListener(_watch);
      // Not from inside its own notification: the player is thrown away.
      scheduleMicrotask(() {
        if (mounted && identical(player, c)) _failed(v.errorDescription ?? 'error');
      });
    } else if (v.position > Duration.zero) {
      _reached = v.isCompleted ? Duration.zero : v.position;
    }
  }

  void _failed(Object e) {
    if (e is! ApiException && !_renewed) {
      _renewed = true;
      _open();
      return;
    }
    _drop();
    setState(() => error = e);
  }

  static ApiException _problem(Object e) => e is ApiException ? e : ApiException('VIDEO_FAILED', 'This video couldn\'t be played. Check your connection and try again.');

  @override
  Widget build(BuildContext context) {
    final c = player;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: const TopBar(background: Colors.black, foreground: Colors.white),
      body: SafeArea(
        top: false,
        child: gone
            ? _message('This post isn\'t available any more.')
            : error != null
                ? _message(
                    apiErrorText(_problem(error!)),
                    onRetry: () {
                      // Any failure may have been the link's.
                      _renewed = true;
                      _open();
                    },
                  )
                : c == null || !c.value.isInitialized
                    ? Stack(fit: StackFit.expand, children: [
                        if (p.video?.thumbnail case final PostMedia t) Opacity(opacity: 0.5, child: PostPhoto(p: p, m: t, fit: BoxFit.contain)),
                        const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
                      ])
                    : VideoSurface(c),
      ),
    );
  }

  Widget _message(String text, {VoidCallback? onRetry}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(LucideIcons.videoOff, size: 30, color: Colors.white70),
            const SizedBox(height: Space.md),
            Text(text, textAlign: TextAlign.center, style: AppText.body.copyWith(color: Colors.white)),
            if (onRetry != null) ...[const SizedBox(height: Space.lg), AppButton('Try again', tone: ButtonTone.secondary, expand: false, onTap: onRetry)],
          ]),
        ),
      );
}

/// A playing video with its controls; tap it to pause.
class VideoSurface extends StatelessWidget {
  const VideoSurface(this.c, {super.key});
  final VideoPlayerController c;

  void _toggle() => c.value.isPlaying ? c.pause() : c.play();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: c,
        builder: (context, v, _) => Column(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: Stack(fit: StackFit.expand, children: [
                Center(child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(c))),
                if (v.isBuffering && v.isPlaying)
                  const Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)))
                else if (!v.isPlaying)
                  Center(child: VideoPlayBadge(size: 64, icon: v.isCompleted ? LucideIcons.rotateCcw : LucideIcons.play)),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xs, 4, Space.gutter, Space.sm),
            child: Row(children: [
              IconButton(
                onPressed: _toggle,
                tooltip: v.isPlaying ? 'Pause' : 'Play',
                icon: Icon(v.isPlaying ? LucideIcons.pause : LucideIcons.play, size: 20, color: Colors.white),
              ),
              Expanded(
                child: VideoProgressIndicator(
                  c,
                  allowScrubbing: true,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  colors: const VideoProgressColors(playedColor: Colors.white, bufferedColor: Colors.white38, backgroundColor: Colors.white24),
                ),
              ),
              const SizedBox(width: 12),
              Text('${Fmt.clock(v.position.inSeconds)} / ${Fmt.clock((v.duration.inMilliseconds / 1000).ceil())}', style: AppText.caption.copyWith(color: Colors.white)),
            ]),
          ),
        ]),
      );
}
