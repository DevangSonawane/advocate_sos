import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../core/media/video_tools.dart';
import '../data/api/api_error.dart';
import '../data/api/file_service.dart';
import '../data/api/sos_service.dart';

/// A photo or the video of an SOS message, from the moment it is picked. It
/// uploads in the background at once; the SOS never waits for it.
class SosMediaItem extends ChangeNotifier {
  SosMediaItem.photo(LocalFile this.photo) : path = null;
  SosMediaItem.video(String this.path) : photo = null;

  final LocalFile? photo;

  /// The picked video.
  final String? path;
  bool get isVideo => path != null;

  /// A video's still image (JPEG), once it is made.
  Uint8List? still;
  int? durationSec;

  /// The finished uploads.
  String? fileId, stillId;

  /// 0…1 of what is being done now.
  double progress = 0;

  /// The video is being made ready; nothing is sent yet.
  bool preparing = false;

  /// On its way into the message: too late to take it out.
  bool attaching = false;

  /// Why it stopped. Null while it is running.
  Object? error;

  final _task = const Uuid().v4();
  LocalFile? _file;
  bool _prepared = false, _discarded = false, _gone = false;
  Future<void>? _running;

  bool get uploaded => fileId != null;

  void _changed() {
    if (!_gone) notifyListeners();
  }

  void _show(double p, {bool preparing = false}) {
    // Whole percents: a video is sent in thousands of pieces.
    final same = (p * 100).round() == (progress * 100).round() && preparing == this.preparing;
    progress = p;
    this.preparing = preparing;
    if (!same) _changed();
  }

  /// Uploads it, or joins the upload already running. Throws on failure, and
  /// says why in [error]; calling again goes on from there.
  Future<void> upload() => uploaded ? Future.value() : _running ??= _upload().whenComplete(() => _running = null);

  Future<void> _upload() async {
    error = null;
    _show(0, preparing: isVideo && _file == null);
    _changed();
    try {
      if (isVideo) {
        await _video();
      } else {
        fileId = await _send(photo!, 'sos_image');
      }
      if (_discarded) {
        _deleteUploads();
        throw ApiException.cancelled();
      }
      _changed();
    } catch (e) {
      error = e;
      preparing = false;
      _changed();
      rethrow;
    }
  }

  Future<String> _send(LocalFile f, String purpose, {int? durationSec, bool quiet = false}) async {
    final rule = uploadRules[purpose]!;
    if (f.size > rule.maxBytes) throw ApiException('VALIDATION_FAILED', '', fields: const {'sizeBytes': ''});
    if (!rule.mimes.contains(f.mime)) throw ApiException('VALIDATION_FAILED', '', fields: const {'mime': ''});
    return (await FileService.instance.upload(f, purpose, durationSec: durationSec, cancelled: () => _discarded, onProgress: quiet ? null : _show)).id;
  }

  Future<void> _video() async {
    final tools = VideoTools.instance, rule = uploadRules['sos_video']!;
    if (!_prepared) {
      // Neither is needed: a video that can't be read here may still go.
      Duration? length;
      try {
        length = (await tools.probe(path!)).duration;
        durationSec = (length.inMilliseconds / 1000).ceil();
      } catch (_) {}
      try {
        still = (await tools.frames(path!, const [Duration.zero], side: 720)).first;
        _changed();
      } catch (_) {}
      if (_discarded) throw ApiException.cancelled();
      _file = await tools.forSos(path!, id: _task, mimes: rule.mimes, maxBytes: rule.maxBytes, duration: length, onProgress: (p) => _show(p, preparing: true));
      _prepared = true;
    }
    if (_discarded) throw ApiException.cancelled();
    _show(0);
    final id = await _send(_file!, 'sos_video', durationSec: durationSec);
    final image = still;
    if (image != null && !_discarded) {
      try {
        stillId = await _send(LocalFile(bytes: image, name: 'still.jpg', mime: 'image/jpeg'), 'sos_video_thumb', quiet: true);
      } catch (_) {
        // The video matters more than its picture.
      }
    }
    fileId = id;
  }

  /// The server doesn't know the upload (any more): the next [upload] sends
  /// it again.
  void forgetUpload() => fileId = stillId = null;

  void _deleteUploads() {
    for (final id in [fileId, stillId]) {
      if (id != null) FileService.instance.delete(id).catchError((_) {});
    }
  }

  void _deleteLocal() {
    if (!isVideo) return;
    final made = _file?.path;
    if (made != null && made != path) unawaited(VideoTools.instance.discard(made));
    unawaited(VideoTools.instance.discard(path!));
  }

  /// Not wanted: stops what is running and removes what is stored.
  void discard() {
    if (_discarded) return;
    _discarded = true;
    if (isVideo) unawaited(VideoTools.instance.cancel(_task));
    if (!attaching) _deleteUploads();
    // Files still being read go once that has stopped.
    final running = _running;
    running == null ? _deleteLocal() : unawaited(running.then<void>((_) {}, onError: (_) {}).whenComplete(_deleteLocal));
    dispose();
  }

  /// In the message now: the phone's copy isn't needed any more.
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

  /// Trying the same file again can help.
  bool get canRetry => switch (error) {
        ApiException(code: 'VALIDATION_FAILED' || 'IMAGE_INVALID' || 'SOS_MESSAGE_IMAGE_LIMIT') => false,
        _ => true,
      };

  /// [error] in words for the user. [live]: the SOS is out.
  String problem({required bool live}) => switch (error) {
        ApiException(code: 'SOS_MEDIA_STORAGE_LOW') => live ? 'Video can\'t be added right now. Your SOS is active.' : 'Video can\'t be added right now. Your SOS works without it.',
        ApiException(code: 'IMAGE_INVALID') => 'This photo can\'t be used',
        ApiException(code: 'SOS_MESSAGE_IMAGE_LIMIT') => 'You can add up to $sosMaxPhotos photos',
        ApiException(code: 'VALIDATION_FAILED', :final fields) when fields.containsKey('sizeBytes') => isVideo ? 'Video must be under 100 MB' : 'Photo must be under 15 MB',
        ApiException(code: 'VALIDATION_FAILED', :final fields) when fields.containsKey('mime') => 'This file type isn\'t supported',
        ApiException(:final isNetwork) when isNetwork => 'No connection. It goes out once you\'re back online.',
        _ => isVideo ? 'The video didn\'t go through' : 'The photo didn\'t go through',
      };
}

/// Photos and video of SOS messages on this phone: photos in memory only,
/// the video in a temporary file. Their links work for 5 minutes, so an
/// expired or refused one is renewed (`GET /v1/sos/{id}/message`).
class SosMediaStore {
  SosMediaStore._();
  static final instance = SosMediaStore._();

  /// Tests only.
  static Future<Directory> Function() tempDir = getTemporaryDirectory;

  final _bytes = <String, Uint8List>{};
  final _loading = <String, Future<Uint8List>>{};
  final _renewing = <String, Future<SosMessage?>>{};

  Uint8List? cached(String fileId) => _bytes[fileId];

  void put(String fileId, Uint8List bytes) {
    _bytes[fileId] = bytes;
    while (_bytes.length > 12) {
      _bytes.remove(_bytes.keys.first);
    }
  }

  /// Signed out.
  void clear() => _bytes.clear();

  /// Five photos whose links ran out together ask once.
  Future<SosMessage> _renew(String incidentId) async {
    final m = await (_renewing[incidentId] ??= SosService.instance.message(incidentId).whenComplete(() {
          // No arrow: it would return this very future, and wait for itself.
          _renewing.remove(incidentId);
        }));
    return m ?? const SosMessage();
  }

  static ApiException _removed() => ApiException('NOT_FOUND', 'It was removed from the message.');

  /// Runs [get] with the link, and once more with a fresh one.
  Future<T> _withLink<T>(String incidentId, ({String url, bool expired}) link, String? Function(SosMessage) fresh, Future<T> Function(String url) get) async {
    Future<T> again() async => get(fresh(await _renew(incidentId)) ?? (throw _removed()));
    if (link.expired) return again();
    try {
      return await get(link.url);
    } on ApiException catch (e) {
      if (e.code != 'LINK_INVALID') rethrow;
      return again();
    }
  }

  /// A photo, or a video's still image.
  Future<Uint8List> image(String incidentId, SosImage i) {
    final had = _bytes[i.fileId];
    if (had != null) return Future.value(had);
    return _loading[i.fileId] ??= _withLink(
      incidentId,
      (url: i.url, expired: i.expired),
      (m) => [...m.images, ?m.video?.thumbnail].where((x) => x.fileId == i.fileId).firstOrNull?.url,
      SosService.instance.api.getBytes,
    ).then((b) {
      put(i.fileId, b);
      return b;
    }).whenComplete(() {
      _loading.remove(i.fileId);
    });
  }

  /// Downloads the video to a temporary file, which the caller deletes.
  Future<File> video(String incidentId, SosVideo v, {void Function(double)? onProgress, bool Function()? cancelled}) async {
    final dir = Directory('${(await tempDir()).path}/sos_video');
    // What a crash left behind.
    if (await dir.exists()) await dir.delete(recursive: true).then<void>((_) {}, onError: (_) {});
    await dir.create(recursive: true);
    // Players go by the name.
    final ext = switch (v.mime) { 'video/quicktime' => 'mov', 'video/3gpp' => '3gp', _ => 'mp4' };
    final to = File('${dir.path}/${const Uuid().v4()}.$ext');
    await _withLink(
      incidentId,
      (url: v.url, expired: v.expired),
      (m) => m.video?.fileId == v.fileId ? m.video!.url : null,
      (url) => SosService.instance.api.download(url, to, size: v.sizeBytes, onProgress: onProgress, cancelled: cancelled),
    );
    return to;
  }
}
