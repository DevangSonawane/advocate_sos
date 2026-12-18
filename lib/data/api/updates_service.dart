import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'demo_backend.dart';
import 'json.dart';

const updateCategories = <String, String>{
  'judgment': 'Judgments',
  'legislation': 'Legislation',
  'notification': 'Notifications',
  'court_practice': 'Court practice',
  'bar_council': 'Bar Council',
  'other': 'Other',
};

String updateCategoryLabel(String? c) => updateCategories[c] ?? 'Update';

/// A published legal update. The detail adds the body, source link and PDF.
class LegalUpdateItem {
  const LegalUpdateItem({
    required this.id,
    required this.title,
    required this.category,
    required this.source,
    this.excerpt,
    this.court,
    this.readMins = 1,
    required this.publishedAt,
    this.bookmarked = false,
    this.bodyMd,
    this.sourceUrl,
    this.fileId,
    this.fileBytes = 0,
    this.updatedAt,
  });
  final String id;
  final String title;
  final String category;
  final String source;
  final String? excerpt;
  final String? court;
  final int readMins;
  final DateTime publishedAt;
  final bool bookmarked;

  /// Markdown, never HTML.
  final String? bodyMd;
  final String? sourceUrl;
  final String? fileId;
  final int fileBytes;
  final DateTime? updatedAt;

  LegalUpdateItem withBookmark(bool v) => LegalUpdateItem(
        id: id,
        title: title,
        category: category,
        source: source,
        excerpt: excerpt,
        court: court,
        readMins: readMins,
        publishedAt: publishedAt,
        bookmarked: v,
        bodyMd: bodyMd,
        sourceUrl: sourceUrl,
        fileId: fileId,
        fileBytes: fileBytes,
        updatedAt: updatedAt,
      );

  factory LegalUpdateItem.fromJson(Map<String, dynamic> j) {
    final f = jMap(j['file']);
    return LegalUpdateItem(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      category: '${j['category'] ?? 'other'}',
      source: '${j['source'] ?? ''}',
      excerpt: jStr(j['excerpt']),
      court: jStr(j['court']),
      readMins: jInt(j['readMins']) ?? 1,
      publishedAt: jTime(j['publishedAt']) ?? DateTime.now(),
      bookmarked: j['bookmarked'] == true,
      bodyMd: jStr(j['bodyMd']),
      sourceUrl: jStr(j['sourceUrl']),
      fileId: jStr(f?['id']),
      fileBytes: jInt(f?['sizeBytes']) ?? 0,
      updatedAt: jTime(j['updatedAt']),
    );
  }
}

class SavedUpdate {
  const SavedUpdate({required this.id, required this.title, required this.savedAt});
  final String id;
  final String title;
  final DateTime savedAt;
}

/// Module 20a: legal updates and bookmarks. Any signed-in user. Notifies
/// after a bookmark changes, so every open list shows the same mark.
class UpdatesService extends ChangeNotifier {
  UpdatesService._();
  static final instance = UpdatesService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// Marks changed in this session, over what a list loaded earlier says.
  final _marks = <String, bool>{};
  bool isSaved(LegalUpdateItem u) => _marks[u.id] ?? u.bookmarked;

  List<LegalUpdateItem> _items(Map<String, dynamic>? j) => [for (final i in jItems(j)) _seen(LegalUpdateItem.fromJson(i))];

  /// A fresh answer wins over an older local mark.
  LegalUpdateItem _seen(LegalUpdateItem u) {
    _marks.remove(u.id);
    return u;
  }

  Future<(List<LegalUpdateItem>, String?)> list({String? category, String? q, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/updates', query: {'category': category, 'q': searchText(q), 'cursor': cursor, 'limit': '$limit'});
    return (_items(j), j?['nextCursor'] as String?);
  }

  /// The newest three.
  Future<List<LegalUpdateItem>> home() async => _items(await api.get('/v1/updates/home'));

  Future<LegalUpdateItem> get(String id) async => _seen(LegalUpdateItem.fromJson((await api.get('/v1/updates/$id'))!));

  Future<(List<SavedUpdate>, String?)> saved({String? cursor, int limit = 30}) async {
    final j = await api.get('/v1/bookmarks', query: {'targetType': 'legal_update', 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) SavedUpdate(id: '${i['targetId']}', title: '${i['title'] ?? ''}', savedAt: jTime(i['savedAt']) ?? DateTime.now())], j?['nextCursor'] as String?);
  }

  Future<void> setSaved(String id, bool v) async {
    final before = _marks[id];
    _marks[id] = v;
    notifyListeners();
    final body = {'targetType': 'legal_update', 'targetId': id};
    try {
      v ? await api.post('/v1/bookmarks', auth: true, body: body) : await api.delete('/v1/bookmarks', body: body);
    } catch (_) {
      before == null ? _marks.remove(id) : _marks[id] = before;
      notifyListeners();
      rethrow;
    }
  }

  void clear() => _marks.clear();
}
