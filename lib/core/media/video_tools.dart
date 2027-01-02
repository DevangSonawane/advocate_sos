import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_video_editor/pro_video_editor.dart';

import '../../data/api/api_error.dart';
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
    final out = await _render(path, id: id, start: start, end: end, bitrate: bitrate, onProgress: onProgress);
    try {
      final bytes = await out.readAsBytes();
      if (!isPlayableMp4(bytes)) throw const VideoProblem('This video\'s format isn\'t supported. Choose another.');
      final len = (await probe(out.path)).duration;
      return (LocalFile(bytes: bytes, name: 'video.mp4', mime: 'video/mp4'), videoSeconds(len));
    } on VideoProblem {
      rethrow;
    } catch (_) {
      throw const VideoProblem(_failed);
    } finally {
      await out.delete().then<void>((_) {}, onError: (_) {});
    }
  }

  static const _failed = 'This video couldn\'t be prepared. Try again, or choose another.';

  /// A video for an SOS, at most [maxBytes], any length. One every phone
  /// plays goes as it is; others (an iPhone's HEVC) and too big ones are made
  /// smaller first. If that fails, the original goes when it may. A new file
  /// is the caller's to delete ([discard]).
  Future<LocalFile> forSos(String path, {required String id, required Set<String> mimes, required int maxBytes, Duration? duration, void Function(double)? onProgress}) async {
    LocalFile file(String p, int size, String mime) => LocalFile.onDisk(path: p, size: size, name: 'sos.${mime == 'video/quicktime' ? 'mov' : mime == 'video/3gpp' ? '3gp' : 'mp4'}', mime: mime);
    final size = await File(path).length(), mime = LocalFile.mimeFor(path);
    final original = mime != null && mimes.contains(mime) && size <= maxBytes ? file(path, size, mime) : null;
    if (original != null && await Isolate.run(() => isPlayableMp4(File(path).readAsBytesSync()))) return original;
    try {
      final d = duration ?? (await probe(path)).duration;
      // What fits, with some room for the sound.
      final fits = (maxBytes * 0.92 * 8 / max(1, d.inMilliseconds / 1000)).floor() - 128000;
      if (fits < 250000) throw const VideoProblem('Too long');
      final out = await _render(path, id: id, start: Duration.zero, end: d, bitrate: min(bitrate, fits), onProgress: onProgress);
      final n = await out.length();
      if (n > 0 && n <= maxBytes) return file(out.path, n, 'video/mp4');
      await out.delete().then<void>((_) {}, onError: (_) {});
      throw const VideoProblem('Too big');
    } on VideoProblem {
      if (original != null) return original;
      // Say which of the two is wrong with it.
      throw ApiException('VALIDATION_FAILED', '', fields: {size > maxBytes ? 'sizeBytes' : 'mime': ''});
    }
  }

  /// [start]–[end] of the video as a new H.264 file, 720p at most.
  Future<File> _render(String path, {required String id, required Duration start, required Duration end, required int bitrate, void Function(double)? onProgress}) async {
    final info = await probe(path);
    final scale = scaleTo720p(info.size);
    // Even sides: H.264 can't store odd ones.
    int even(double v) => max(2, (v * scale / 2).round() * 2);
    final w = even(info.size.width), h = even(info.size.height);
    final dir = await (await getTemporaryDirectory()).create(recursive: true);
    final out = File('${dir.path}/post_$id.mp4');
    var done = false;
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
      done = true;
      return out;
    } on RenderCanceledException {
      throw const VideoCancelled();
    } catch (_) {
      throw const VideoProblem(_failed);
    } finally {
      unawaited(sub.cancel());
      if (!done) await out.delete().then<void>((_) {}, onError: (_) {});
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
