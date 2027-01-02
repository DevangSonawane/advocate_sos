import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';

/// A file chosen by the user, ready to upload. Hash and size are taken from
/// these exact bytes (after any crop or compression).
class LocalFile {
  LocalFile({required this.bytes, required this.name, required this.mime})
      : path = null,
        size = bytes.length;

  /// A file too big to hold in memory (a video): it is read from [path] while
  /// it is sent. [bytes] is empty.
  LocalFile.onDisk({required String this.path, required this.size, required this.name, required this.mime}) : bytes = Uint8List(0);
  final Uint8List bytes;
  final String? path;
  final int size;
  final String name;
  final String mime;

  bool get isPdf => mime == 'application/pdf';
  bool get isImage => mime.startsWith('image/');

  /// Type from the file name; null when it isn't one the API accepts.
  static String? mimeFor(String name) => switch (name.split('.').last.toLowerCase()) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        'heic' || 'heif' => 'image/heic',
        'pdf' => 'application/pdf',
        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'm4a' => 'audio/m4a',
        'aac' => 'audio/aac',
        'ogg' => 'audio/ogg',
        'mp3' => 'audio/mpeg',
        'mp4' => 'video/mp4',
        'mov' => 'video/quicktime',
        '3gp' => 'video/3gpp',
        _ => null,
      };
}

/// A stored file, from `POST /v1/files/{id}/complete`.
class StoredFile {
  const StoredFile({required this.id, required this.purpose, required this.mime, required this.sizeBytes, required this.uploadStatus});
  final String id;
  final String purpose;
  final String mime;
  final int sizeBytes;
  final String uploadStatus;

  factory StoredFile.fromJson(Map<String, dynamic> j) => StoredFile(
        id: '${j['id']}',
        purpose: '${j['purpose']}',
        mime: '${j['mime']}',
        sizeBytes: (j['sizeBytes'] as num).toInt(),
        uploadStatus: '${j['uploadStatus']}',
      );
}

/// What each purpose accepts (API guide §5, "Purposes"). Checked in the app
/// before step 1 to save a round trip; the server checks again.
class UploadRule {
  const UploadRule(this.mimes, this.maxBytes, this.label);
  final Set<String> mimes;
  final int maxBytes;
  final String label;
}

const _images = {'image/jpeg', 'image/png', 'image/webp', 'image/heic'};
const _mb = 1024 * 1024;

const uploadRules = <String, UploadRule>{
  'avatar': UploadRule(_images, 5 * _mb, 'JPEG, PNG, WebP or HEIC'),
  'verification': UploadRule({'image/jpeg', 'image/png', 'image/heic', 'application/pdf'}, 10 * _mb, 'JPEG, PNG, HEIC or PDF'),
  // Case documents and the vault (M6 guide §2.10).
  'document': UploadRule({..._images, 'application/pdf', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'}, 25 * _mb, 'JPEG, PNG, WebP, HEIC, PDF or DOCX'),
  // Chat attachments and voice messages (16b).
  'chat': UploadRule({..._images, 'application/pdf', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'}, 25 * _mb, 'JPEG, PNG, WebP, HEIC, PDF or DOCX'),
  'chat_voice': UploadRule({'audio/m4a', 'audio/mp4', 'audio/aac', 'audio/mpeg'}, 15 * _mb, 'M4A, AAC or MP3'),
  // The voice note of an SOS message: no time limit.
  'sos_audio': UploadRule({'audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/ogg', 'audio/mpeg'}, 25 * _mb, 'M4A, AAC, OGG or MP3'),
  // Photos, video and its still image in an SOS message. No time limit.
  'sos_image': UploadRule(_images, 15 * _mb, 'JPEG, PNG, WebP or HEIC'),
  'sos_video': UploadRule({'video/mp4', 'video/quicktime', 'video/3gpp'}, 100 * _mb, 'MP4, MOV or 3GP'),
  'sos_video_thumb': UploadRule({'image/jpeg', 'image/png', 'image/webp'}, 5 * _mb, 'JPEG, PNG or WebP'),
  // Group photo (16c): no HEIC.
  'chat_group_photo': UploadRule({'image/jpeg', 'image/png', 'image/webp'}, 5 * _mb, 'JPEG, PNG or WebP'),
  // Photos in a post (18b).
  'post_media': UploadRule(_images, 25 * _mb, 'JPEG, PNG, WebP or HEIC'),
  // A video post: the video (1–60 s) and its cover. No HEIC.
  'feed_video': UploadRule({'video/mp4'}, 50 * _mb, 'MP4'),
  'feed_video_thumb': UploadRule({'image/jpeg', 'image/png', 'image/webp'}, 5 * _mb, 'JPEG, PNG or WebP'),
  // Careers résumé (19b).
  'resume': UploadRule({'application/pdf', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'}, 10 * _mb, 'PDF or DOCX'),
  // My notes voice recording (M13 §13.d): AAC/m4a or mp3, ≤ 15 MB, ≤ 10 min.
  'note_voice': UploadRule({'audio/m4a', 'audio/mp4', 'audio/aac', 'audio/mpeg'}, 15 * _mb, 'M4A, AAC or MP3'),
};

/// Module 2: upload → PUT bytes → complete, with the retry rules from the
/// API guide (§5, "Retry advice for bad mobile networks").
class FileService {
  FileService._();
  static final instance = FileService._();

  /// Set in tests to use a fake client.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Problem with [f] for [purpose], or null if it may be uploaded.
  static String? check(LocalFile f, String purpose) {
    final rule = uploadRules[purpose];
    if (rule == null) return null;
    if (!rule.mimes.contains(f.mime)) return 'This file type isn\'t allowed here. Use ${rule.label}.';
    if (f.size > rule.maxBytes) return 'This file is too large. The limit is ${rule.maxBytes ~/ _mb} MB.';
    if (f.size == 0) return 'This file is empty. Choose another.';
    return null;
  }

  /// Uploads [f] and returns the completed file. [onProgress] gets 0…1 while
  /// the bytes are sent.
  /// [durationSec] is required for audio (`note_voice`, `chat_voice`, max
  /// 600 s; optional and without a limit for `sos_audio` and `sos_video`) and for `feed_video` (max 60 s). [cancelled] stops the upload with
  /// a `CANCELLED` error; what was sent is deleted again.
  Future<StoredFile> upload(LocalFile f, String purpose, {void Function(double)? onProgress, int? durationSec, bool Function()? cancelled}) async {
    final problem = check(f, purpose);
    if (problem != null) throw ApiException('VALIDATION_FAILED', problem, fields: {'file': problem});
    // Hashing a video takes long enough to freeze the screen.
    final hash = await _hash(f);
    final body = {'purpose': purpose, 'mime': f.mime, 'sizeBytes': f.size, 'sha256': hash, 'durationSec': ?durationSec};

    // A link lasts 10 minutes; if it lapses, start again once with a new key.
    for (var attempt = 0;; attempt++) {
      final key = const Uuid().v4();
      // 1. Ask for a link. Same key on retry → same fileId and link back.
      final ticket = (await _retry(() => api.post('/v1/files/uploads', body: body, auth: true, headers: {'Idempotency-Key': key})))!;
      final fileId = '${ticket['fileId']}';
      final url = '${ticket['uploadUrl']}';
      final headers = {for (final e in (ticket['headers'] as Map).entries) '${e.key}': '${e.value}'};
      try {
        // 2. Send the bytes (safe to repeat until /complete).
        await _retry(() => api.putBytes(url, headers, f.bytes, path: f.path, length: f.size, onProgress: onProgress, cancelled: cancelled), alsoOn: const {'UPLOAD_MISMATCH'});
        // 3. Confirm (safe to repeat). If the bytes never arrived, send them again.
        final done = await _retry(() async {
          try {
            return await api.post('/v1/files/$fileId/complete', auth: true);
          } on ApiException catch (e) {
            if (e.code != 'UPLOAD_NOT_FOUND') rethrow;
            await api.putBytes(url, headers, f.bytes, path: f.path, length: f.size, onProgress: onProgress, cancelled: cancelled);
            return api.post('/v1/files/$fileId/complete', auth: true);
          }
        });
        return StoredFile.fromJson(done!);
      } on ApiException catch (e) {
        if (e.code == 'CANCELLED') unawaited(delete(fileId).catchError((_) {}));
        if (e.code == 'LINK_INVALID' && attempt == 0) continue;
        rethrow;
      }
    }
  }

  static Future<String> _hash(LocalFile f) async {
    final path = f.path, bytes = f.bytes;
    if (path != null) return Isolate.run(() async => (await sha256.bind(File(path).openRead()).first).toString());
    return bytes.length > 2 * _mb ? Isolate.run(() => sha256.convert(bytes).toString()) : sha256.convert(bytes).toString();
  }

  /// Runs [call] up to 3 times on network trouble (and on [alsoOn] codes),
  /// waiting a second when the same request is still running on the server.
  static Future<T> _retry<T>(Future<T> Function() call, {Set<String> alsoOn = const {}}) async {
    for (var i = 0;; i++) {
      try {
        return await call();
      } on ApiException catch (e) {
        final again = e.isNetwork || e.code == 'IDEMPOTENCY_IN_PROGRESS' || alsoOn.contains(e.code);
        if (!again || i >= 2) rethrow;
        await Future<void>.delayed(Duration(milliseconds: e.code == 'IDEMPOTENCY_IN_PROGRESS' ? 1000 : 600 * (i + 1)));
      }
    }
  }

  final _urls = <String, (String, DateTime)>{};

  /// A short-lived download link (5 min; photos about an hour). Open it with
  /// a plain GET and no Authorization header. [fresh]: the last one failed.
  Future<String> url(String fileId, {bool fresh = false}) async {
    final hit = fresh ? null : _urls[fileId];
    if (hit != null && DateTime.now().isBefore(hit.$2.subtract(const Duration(seconds: 30)))) return hit.$1;
    final j = (await api.get('/v1/files/$fileId/url'))!;
    final link = '${j['url']}';
    _urls[fileId] = (link, DateTime.tryParse('${j['expiresAt']}')?.toLocal() ?? DateTime.now().add(const Duration(minutes: 4)));
    return link;
  }

  /// 409 `FILE_IN_USE` while the file is still a photo or enrolment document.
  Future<void> delete(String fileId) => api.delete('/v1/files/$fileId');
}
