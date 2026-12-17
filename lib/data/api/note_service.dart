import 'dart:math';

import 'package:uuid/uuid.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';

Map<String, dynamic>? _map(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<Map<String, dynamic>> _items(Map<String, dynamic>? j, [String key = 'items']) => [for (final x in (j?[key] as List? ?? const [])) (x as Map).cast<String, dynamic>()];
DateTime? _time(Object? v) => v == null ? null : DateTime.tryParse('$v');

const noteTags = <String, String>{
  'general': 'General',
  'arguments': 'Arguments',
  'todo': 'To-do',
  'client_call': 'Client call',
  'court': 'Court',
  'research': 'Research',
};

String noteTagLabel(String t) => noteTags[t] ?? t;

/// Voice notes: AAC in `.m4a`, up to 10 min and 15 MB.
const noteVoiceMaxSec = 600;
const noteVoiceMaxBytes = 15 * 1024 * 1024;
const noteVoiceMimes = {'audio/m4a', 'audio/mp4', 'audio/aac', 'audio/mpeg'};

final _rand = Random();

/// A short id, unique in the note (the app makes checklist ids, ≤ 40 chars).
String newChecklistId() => 'c${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 20).toRadixString(36)}';

class ChecklistItem {
  const ChecklistItem({required this.id, required this.text, this.done = false});
  final String id;
  final String text;
  final bool done;

  ChecklistItem copyWith({String? text, bool? done}) => ChecklistItem(id: id, text: text ?? this.text, done: done ?? this.done);

  factory ChecklistItem.fromJson(Map<String, dynamic> j) => ChecklistItem(id: '${j['id']}', text: '${j['text'] ?? ''}', done: j['done'] == true);
  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'done': done};
}

class NoteVoice {
  const NoteVoice({required this.fileId, this.durationSec = 0, this.sizeBytes = 0, this.mime = 'audio/m4a'});
  final String fileId;
  final int durationSec;
  final int sizeBytes;
  final String mime;

  static NoteVoice? fromJson(Object? v) {
    final j = _map(v);
    if (j == null) return null;
    return NoteVoice(fileId: '${j['fileId']}', durationSec: (j['durationSec'] as num?)?.toInt() ?? 0, sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0, mime: '${j['mime'] ?? 'audio/m4a'}');
  }

  String get length => '${durationSec ~/ 60}:${(durationSec % 60).toString().padLeft(2, '0')}';
}

class NoteCaseRef {
  const NoteCaseRef({required this.id, required this.title, this.caseNo});
  final String id;
  final String title;
  final String? caseNo;

  static NoteCaseRef? fromJson(Object? v) {
    final j = _map(v);
    return j == null ? null : NoteCaseRef(id: '${j['id']}', title: '${j['title'] ?? ''}', caseNo: j['caseNo'] as String?);
  }
}

class Note {
  const Note({
    required this.id,
    this.title = '',
    this.body = '',
    this.tag = 'general',
    this.caseRef,
    this.pinned = false,
    this.checklist = const [],
    this.voice,
    this.reminderAt,
    required this.editedAt,
    this.editedAtRaw,
    this.createdAt,
    this.deletedAt,
  });
  final String id;
  final String title;
  final String body;
  final String tag;

  /// null: not linked, or the case was deleted ("No case").
  final NoteCaseRef? caseRef;
  final bool pinned;
  final List<ChecklistItem> checklist;
  final NoteVoice? voice;
  final DateTime? reminderAt;

  /// The last content edit. Send it back as `ifEditedAt`.
  final DateTime editedAt;
  final DateTime? createdAt;
  final DateTime? deletedAt;

  /// The exact string the server sent, so `ifEditedAt` always matches.
  final String? editedAtRaw;
  String get editedAtWire => editedAtRaw ?? editedAt.toUtc().toIso8601String();

  DateTime? get purgeAt => deletedAt?.add(const Duration(days: 30));

  String get displayTitle => title.trim().isNotEmpty
      ? title.trim()
      : (body.trim().isNotEmpty ? body.trim().split('\n').first : (checklist.isNotEmpty ? checklist.first.text : (voice != null ? 'Voice note' : 'Untitled')));

  factory Note.fromJson(Map<String, dynamic> j) => Note(
        id: '${j['id']}',
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        tag: '${j['tag'] ?? 'general'}',
        caseRef: NoteCaseRef.fromJson(j['case']),
        pinned: j['pinned'] == true,
        checklist: [for (final c in _items(j, 'checklist')) ChecklistItem.fromJson(c)],
        voice: NoteVoice.fromJson(j['voice']),
        reminderAt: _time(j['reminderAt']),
        editedAt: _time(j['editedAt']) ?? DateTime.now(),
        editedAtRaw: j['editedAt'] as String?,
        createdAt: _time(j['createdAt']),
        deletedAt: _time(j['deletedAt']),
      );
}

/// 409 `NOTE_CONFLICT`: saved on another device; [latest] is their version.
class NoteConflict implements Exception {
  NoteConflict(this.latest, this.message);
  final Note latest;
  final String message;
}

/// Module 13: My notes. Advocates only (verified or not); each sees only
/// their own.
class NoteService {
  NoteService._();
  static final instance = NoteService._();

  /// Pass as `caseId` to [save] to leave the linked case as it is.
  static const keepCase = _keep;

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Bumped after every change, so lists reload.
  int version = 0;
  T _changed<T>(T v) {
    version++;
    return v;
  }

  /// Pinned first, then newest edit. [q] 1–100 chars, works in English,
  /// Marathi and Hindi (matches word starts).
  Future<(List<Note>, String?)> list({String? q, String? tag, String? caseId, bool? pinned, bool deleted = false, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/notes', query: {
      'q': (q?.trim().isNotEmpty ?? false) ? q!.trim() : null,
      'tag': tag,
      'caseId': caseId,
      'pinned': pinned?.toString(),
      'deleted': deleted ? 'true' : null,
      'cursor': cursor,
      'limit': '$limit',
    });
    return ([for (final i in _items(j)) Note.fromJson(i)], j?['nextCursor'] as String?);
  }

  Future<Note> note(String id) async => Note.fromJson((await api.get('/v1/notes/$id'))!);

  /// Needs a title, some body text or one checklist item. [key]: one per
  /// editor session, so a retried save never makes two notes.
  Future<Note> create({String title = '', String body = '', String tag = 'general', String? caseId, bool pinned = false, List<ChecklistItem> checklist = const [], String? key}) async =>
      _changed(Note.fromJson((await api.create('/v1/notes', key: key ?? const Uuid().v4(), body: {
        'title': title,
        'body': body,
        'tag': tag,
        'caseId': caseId,
        'pinned': pinned,
        'checklist': [for (final c in checklist) c.toJson()],
      }))!));

  /// Content edit (title, body, tag, caseId, checklist) with `ifEditedAt`.
  /// Throws [NoteConflict] on 409.
  Future<Note> save(String id, {required String ifEditedAt, String? title, String? body, String? tag, Object? caseId = _keep, List<ChecklistItem>? checklist}) =>
      _guard(() async => _changed(Note.fromJson((await api.patch('/v1/notes/$id', body: {
            'title': ?title,
            'body': ?body,
            'tag': ?tag,
            if (!identical(caseId, _keep)) 'caseId': caseId,
            if (checklist != null) 'checklist': [for (final c in checklist) c.toJson()],
            'ifEditedAt': ifEditedAt,
          }))!)));

  /// Pin alone: no `ifEditedAt`, `editedAt` stays.
  Future<Note> pin(String id, bool pinned) async => _changed(Note.fromJson((await api.patch('/v1/notes/$id', body: {'pinned': pinned}))!));

  /// [at] future, within a year; null removes. Not a content edit.
  Future<Note> setReminder(String id, String? at) async => _changed(Note.fromJson((await api.post('/v1/notes/$id/reminder', auth: true, body: {'at': at}))!));

  /// Attach / replace ([fileId]) or remove (null) the voice note.
  Future<Note> setVoice(String id, {required String? fileId, required String ifEditedAt}) =>
      _guard(() async => _changed(Note.fromJson((await api.put('/v1/notes/$id/voice', body: {'fileId': fileId, 'ifEditedAt': ifEditedAt}))!)));

  Future<void> delete(String id) async {
    await api.delete('/v1/notes/$id');
    version++;
  }

  Future<Note> restore(String id) async => _changed(Note.fromJson((await api.post('/v1/notes/$id/restore', auth: true))!));

  static Future<Note> _guard(Future<Note> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      final latest = _map(e.details?['note']);
      if (e.code == 'NOTE_CONFLICT' && latest != null) throw NoteConflict(Note.fromJson(latest), e.message);
      rethrow;
    }
  }
}

const _keep = Object();
