import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import 'json.dart';

const updateCategories = <String, String>{
  'judgment': 'Judgments',
  'legislation': 'Legislation',
  'notification': 'Notifications',
  'court_practice': 'Court practice',
  'bar_council': 'Bar Council',
  'supreme_court': 'Supreme Court',
  'high_courts': 'High Courts',
  'amendments': 'Amendments',
  'legal_news': 'Legal news',
  'other': 'Other',
};

String updateCategoryLabel(String? c) => updateCategories[c] ?? 'Legal news';

/// A published legal update: our own editorial, or imported news that links
/// out to its publisher. The detail adds the body, source link and PDF.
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
    this.isNews = false,
    this.originalUrl,
    this.imageUrl,
    this.attribution,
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

  /// `sourceType: news`: there is no body to show.
  final bool isNews;

  /// News: the article on the publisher's site (http / https only).
  final String? originalUrl;
  final String? imageUrl;

  /// Must be shown with the news (data licence).
  final String? attribution;

  /// Markdown, never HTML. Null for news.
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
        isNews: isNews,
        originalUrl: originalUrl,
        imageUrl: imageUrl,
        attribution: attribution,
      );

  factory LegalUpdateItem.fromJson(Map<String, dynamic> j) {
    final f = jMap(j['file']);
    return LegalUpdateItem(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      category: '${j['category'] ?? 'other'}',
      source: jStr(j['publisher']) ?? jStr(j['source']) ?? '',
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
      isNews: j['sourceType'] == 'news',
      originalUrl: _web(j['originalUrl']),
      imageUrl: _web(j['imageUrl']),
      attribution: jStr(j['attribution']),
    );
  }
}

/// Links from outside publishers: anything but a web address is dropped.
String? _web(Object? v) {
  final s = jStr(v), u = s == null ? null : Uri.tryParse(s);
  return u != null && (u.scheme == 'https' || u.scheme == 'http') && u.host.isNotEmpty ? s : null;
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

  /// Unpublished since a list was loaded (404): every list drops them.
  final _gone = <String>{};
  bool isGone(String id) => _gone.contains(id);

  List<LegalUpdateItem> _items(Map<String, dynamic>? j) => [for (final i in jItems(j)) _seen(LegalUpdateItem.fromJson(i))];

  /// A fresh answer wins over an older local mark.
  LegalUpdateItem _seen(LegalUpdateItem u) {
    _marks.remove(u.id);
    return u;
  }

  Future<(List<LegalUpdateItem>, String?)> list({String? category, String? q, String? cursor, int limit = 20}) async {
    final text = searchText(q);
    final j = await api.get('/v1/updates', query: {'category': category, 'q': text != null && text.length > 80 ? text.substring(0, 80) : text, 'cursor': cursor, 'limit': '$limit'});
    return (_items(j), j?['nextCursor'] as String?);
  }

  /// The newest three; from the main list if the home one fails or is empty.
  Future<List<LegalUpdateItem>> home() async {
    try {
      final r = _items(await api.get('/v1/updates/home'));
      if (r.isNotEmpty) return r;
    } on ApiException catch (e) {
      if (e.isNetwork || e.status == 401 || e.status == 403) rethrow;
    }
    return (await list(limit: 3)).$1;
  }

  Future<LegalUpdateItem> get(String id) async {
    try {
      final u = _seen(LegalUpdateItem.fromJson((await api.get('/v1/updates/$id'))!));
      _gone.remove(id);
      return u;
    } on ApiException catch (e) {
      if (e.code == 'NOT_FOUND' && _gone.add(id)) notifyListeners();
      rethrow;
    }
  }

  Future<(List<SavedUpdate>, String?)> saved({String? cursor, int limit = 30}) async {
    final j = await api.get('/v1/bookmarks', query: {'targetType': 'legal_update', 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) if (!isGone('${i['targetId']}')) SavedUpdate(id: '${i['targetId']}', title: '${i['title'] ?? ''}', savedAt: jTime(i['savedAt']) ?? DateTime.now())], j?['nextCursor'] as String?);
  }

  Future<void> setSaved(String id, bool v) async {
    final before = _marks[id];
    _marks[id] = v;
    notifyListeners();
    final body = {'targetType': 'legal_update', 'targetId': id};
    try {
      v ? await api.post('/v1/bookmarks', auth: true, body: body) : await api.delete('/v1/bookmarks', body: body);
    } catch (e) {
      // Removing one that wasn't saved any more: it is where we want it.
      if (!v && e is ApiException && e.code == 'NOT_FOUND') return;
      before == null ? _marks.remove(id) : _marks[id] = before;
      notifyListeners();
      rethrow;
    }
  }

  void clear() {
    _marks.clear();
    _gone.clear();
  }
}
