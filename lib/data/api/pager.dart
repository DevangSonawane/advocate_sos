import 'package:flutter/foundation.dart';

/// A cursor-paged list (`{ items, nextCursor }`): call [load] with
/// `reset: true` for a new query, then [more] near the end of the list.
/// Answers to an older query are dropped.
class Pager<T> extends ChangeNotifier {
  Pager(this.fetch);

  /// Fetches one page for a cursor (null = first page) with the current filters.
  Future<(List<T>, String?)> Function(String? cursor) fetch;

  final items = <T>[];
  String? cursor;
  bool loading = false;
  bool loaded = false;
  Object? error;
  int _seq = 0;

  bool get hasMore => cursor != null;

  Future<void> load({bool reset = false}) async {
    final seq = ++_seq;
    loading = true;
    error = null;
    if (reset) {
      items.clear();
      cursor = null;
      loaded = false;
    }
    notifyListeners();
    try {
      final (page, next) = await fetch(reset ? null : cursor);
      if (seq != _seq) return;
      items.addAll(page);
      cursor = next;
      loaded = true;
    } catch (e) {
      if (seq == _seq) error = e;
    } finally {
      if (seq == _seq) {
        loading = false;
        notifyListeners();
      }
    }
  }

  void more() {
    if (hasMore && !loading && error == null) load();
  }

  /// An answer that arrives after the screen closed is dropped.
  @override
  void dispose() {
    _seq++;
    super.dispose();
  }

  /// Shows a new item first without reloading.
  void prepend(T item) {
    items.insert(0, item);
    notifyListeners();
  }

  /// Change one item in place (after an edit) without reloading.
  void replaceWhere(bool Function(T) test, T? Function(T) by) {
    for (var i = items.length - 1; i >= 0; i--) {
      if (test(items[i])) {
        final n = by(items[i]);
        n == null ? items.removeAt(i) : items[i] = n;
      }
    }
    notifyListeners();
  }
}
