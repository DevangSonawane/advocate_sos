import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import '../../data/api/feed_service.dart' show postMaxVideoSec;
import '../../data/api/file_service.dart';
import 'mp4.dart';

/// Words for the user when a video can't be read or converted.
class VideoProblem implements Exception {
  const VideoProblem(this.message);
  final String message;
  @override
  String toString() => 'VideoProblem($message)';
}

/// [VideoTools.cancel] stopped it.
class VideoCancelled implements Exception {
  const VideoCancelled();
}

class VideoInfo {
  const VideoInfo({required this.duration, required this.size});
  final Duration duration;

  /// As shown, after rotation.
  final Size size;
}

/// The part of a video to post, and its cover (JPEG).
class VideoCut {
  const VideoCut({required this.start, required this.end, required this.cover});
  final Duration start;
  final Duration end;
  final Uint8List cover;
  Duration get length => end - start;
}

/// How much to shrink [s] to fit 720p, standing or lying: 1 when it does.
double scaleTo720p(Size s) => s.isEmpty ? 1 : min(1, min(1280 / s.longestSide, 720 / s.shortestSide));

/// Whole seconds, rounded up, as the server wants them (1–60).
int videoSeconds(Duration d) => (d.inMilliseconds / 1000).ceil().clamp(1, postMaxVideoSec);

/// Reads, trims and compresses videos on the phone: the server stores them as
/// they come. Replaced by a fake in tests.
class VideoTools {
  static VideoTools instance = VideoTools();

  static const bitrate = 3000000;

  /// A hair under a minute: the last frame may run past the cut, and 60.03 s
  /// would count as 61.
  static const maxCut = Duration(milliseconds: postMaxVideoSec * 1000 - 100);

  ProVideoEditor get _editor => ProVideoEditor.instance;

  Future<VideoInfo> probe(String path) async {
    try {
      final m = await _editor.getMetadata(EditorVideo.file(File(path)));
      if (m.duration > Duration.zero && !m.resolution.isEmpty) return VideoInfo(duration: m.duration, size: m.resolution);
    } catch (_) {}
    throw const VideoProblem('This video can\'t be opened. Choose another.');
  }

  /// JPEG stills at [at], each fitting a square of [side] pixels.
  Future<List<Uint8List>> frames(String path, List<Duration> at, {required double side, int quality = 85}) async {
    try {
      final f = await _editor.getThumbnails(ThumbnailConfigs(video: EditorVideo.file(File(path)), timestamps: at, outputSize: Size.square(side), boxFit: ThumbnailBoxFit.contain, jpegQuality: quality));
      if (f.length == at.length && f.every((x) => x.isNotEmpty)) return f;
    } catch (_) {}
    throw const VideoProblem('Couldn\'t take a picture from this video.');
  }

  /// [start]–[end] of the video as MP4 (H.264 + AAC, 720p, 3 Mbps), and its
  /// length in seconds. [id] is for [cancel].
  Future<(LocalFile, int)> compress(String path, {required String id, required Duration start, required Duration end, void Function(double)? onProgress}) async {
    final info = await probe(path);
    final scale = scaleTo720p(info.size);
    // Even sides: H.264 can't store odd ones.
    int even(double v) => max(2, (v * scale / 2).round() * 2);
    final w = even(info.size.width), h = even(info.size.height);
    final dir = await (await getTemporaryDirectory()).create(recursive: true);
    final out = File('${dir.path}/post_$id.mp4');
    final sub = _editor.progressStreamById(id).listen((p) => onProgress?.call(p.progress.clamp(0, 1)));
    try {
      await _editor.renderVideoToFile(
        out.path,
        VideoRenderData(
          id: id,
          // Always cut, even a whole video: iOS copies an untouched one as it
          // is, and iPhones record in HEVC.
          videoSegments: [VideoSegment(video: EditorVideo.file(File(path)), startTime: start, endTime: end)],
          transform: ExportTransform(scaleX: w / info.size.width, scaleY: h / info.size.height),
          bitrate: bitrate,
          maxFrameRate: 30,
          toneMapHdrToSdr: true,
          shouldOptimizeForNetworkUse: true,
        ),
      );
      final bytes = await out.readAsBytes();
      if (!isPlayableMp4(bytes)) throw const VideoProblem('This video\'s format isn\'t supported. Choose another.');
      final len = (await probe(out.path)).duration;
      return (LocalFile(bytes: bytes, name: 'video.mp4', mime: 'video/mp4'), videoSeconds(len));
    } on RenderCanceledException {
      throw const VideoCancelled();
    } on VideoProblem {
      rethrow;
    } catch (_) {
      throw const VideoProblem('This video couldn\'t be prepared. Try again, or choose another.');
    } finally {
      unawaited(sub.cancel());
      await out.delete().then<void>((_) {}, onError: (_) {});
    }
  }

  Future<void> cancel(String id) async {
    try {
      await _editor.cancel(id);
    } catch (_) {
      // Already done, or not started.
    }
  }

  /// The picker's copy, once it isn't needed. Only ever files in the app's own
  /// temporary folders.
  Future<void> discard(String path) async {
    try {
      final own = [(await getTemporaryDirectory()).path, Directory.systemTemp.path];
      if (own.any(path.startsWith)) await File(path).delete();
    } catch (_) {}
  }
}
