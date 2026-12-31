import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'api_error.dart';
import 'demo_backend.dart';
import 'json.dart';
import 'updates_service.dart';

/// The `category` filter of `GET /v1/legal-news`, in chip order.
const legalNewsCategories = <String, String>{
  'court': 'Courts',
  'legislation': 'Legislation',
  'profession': 'Profession',
  'sports': 'Sports',
  'politics': 'Politics',
  'policy': 'Policy',
};

String legalNewsCategoryLabel(String? c) => legalNewsCategories[c] ?? 'Legal news';

/// A news article by another publisher. It is always shown with its credit
/// and a way to the original, never as written by Advo360.
class LegalNewsItem {
  const LegalNewsItem({
    required this.id,
    required this.title,
    this.summary,
    this.imageUrl,
    required this.sourceName,
    this.sourceUrl,
    this.originalUrl,
    required this.publishedAt,
    this.category,
    this.bodyAvailable = false,
    this.content,
    this.readMins,
    this.provider,
    required this.creditText,
    this.creditAt,
    this.attribution,
  });
  final String id;
  final String title;

  /// The short text of the card.
  final String? summary;

  /// On the publisher's server; may be gone.
  final String? imageUrl;

  /// Exactly as the publisher writes it: never edited or shortened.
  final String sourceName;
  final String? sourceUrl;

  /// Null when it isn't a web address.
  final String? originalUrl;
  final DateTime publishedAt;
  final String? category;

  /// Always go by the latest answer: bodies can be switched off any time.
  final bool bodyAvailable;

  /// The full article in plain text, paragraphs apart by a blank line. Kept
  /// in memory only.
  final String? content;
  final int? readMins;

  /// gnews, newsdata
  final String? provider;

  /// "Originally published by LiveLaw".
  final String creditText;
  final DateTime? creditAt;

  /// "Powered by GNews": must be shown when there.
  final String? attribution;

  List<String> get paragraphs => !bodyAvailable || content == null
      ? const []
      : [for (final p in content!.replaceAll('\r\n', '\n').split(RegExp(r'\n[ \t]*\n'))) if (p.trim().isNotEmpty) p.trim()];

  factory LegalNewsItem.fromJson(Map<String, dynamic> j) {
    final c = jMap(j['credit']);
    final source = jStr(j['sourceName']) ?? jStr(c?['sourceName']) ?? '';
    return LegalNewsItem(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      summary: jStr(j['summary']),
      imageUrl: jWeb(j['imageUrl']),
      sourceName: source,
      sourceUrl: jWeb(j['sourceUrl']) ?? jWeb(c?['sourceUrl']),
      originalUrl: jWeb(j['originalUrl']) ?? jWeb(c?['originalUrl']),
      publishedAt: jTime(j['publishedAt']) ?? jTime(c?['publishedAt']) ?? DateTime.now(),
      category: jStr(j['category']),
      bodyAvailable: j['bodyAvailable'] == true,
      content: jStr(j['content']),
      readMins: jInt(j['readMins']),
      provider: jStr(j['provider']),
      creditText: jStr(c?['creditText']) ?? (source.isEmpty ? '' : 'Originally published by $source'),
      creditAt: jTime(c?['publishedAt']),
      attribution: jStr(j['attribution']),
    );
  }
}

/// Legal news for any signed-in user. Notifies when an article turns out to
/// be taken down, so every list drops it.
class LegalNewsService extends ChangeNotifier {
  LegalNewsService._();
  static final instance = LegalNewsService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  final _gone = <String>{};
  bool isGone(String id) => _gone.contains(id);

  /// Newest first.
  Future<(List<LegalNewsItem>, String?)> list({String? category, String? cursor, int limit = 20}) async {
    final j = await api.get('/v1/legal-news', query: {'category': category, 'cursor': cursor, 'limit': '$limit'});
    final items = [for (final i in jItems(j)) LegalNewsItem.fromJson(i)];
    for (final i in items) {
      _gone.remove(i.id);
    }
    return (items, j?['nextCursor'] as String?);
  }

  Future<LegalNewsItem> get(String id) async {
    try {
      final n = LegalNewsItem.fromJson((await api.get('/v1/legal-news/$id'))!);
      _gone.remove(id);
      return n;
    } on ApiException catch (e) {
      if (e.code == 'NOT_FOUND' && _gone.add(id)) notifyListeners();
      rethrow;
    }
  }

  /// The article behind a news item of `/v1/updates` (home, saved, search),
  /// or null when it can't be had.
  Future<LegalNewsItem?> find(String id) async {
    try {
      return LegalNewsItem.fromJson((await api.get('/v1/legal-news/$id'))!);
    } catch (_) {
      return null;
    }
  }

  void clear() => _gone.clear();

  /// Bookmarks work as for every other update.
  static bool isSaved(String id) => UpdatesService.instance.isSavedId(id);
}
