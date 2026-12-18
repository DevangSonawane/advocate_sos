import 'api_client.dart';
import 'court_service.dart';
import 'demo_backend.dart';
import 'json.dart';
import 'nearby_service.dart' show AdvocateCard;

/// A court in the bar directory and how many app-verified advocates have it
/// as their primary court.
class BarCourt {
  const BarCourt({required this.court, required this.advocateCount, this.isMine = false});
  final Court court;
  final int advocateCount;
  final bool isMine;
}

/// Public card only: never phone, email or enrolment number.
class BarAdvocate {
  const BarAdvocate({required this.card, this.isMe = false});
  final AdvocateCard card;
  final bool isMe;
}

/// Module 20b: the bar directory by court. Advocates only (clients → 403).
class BarService {
  BarService._();
  static final instance = BarService._();

  /// Tests only.
  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  /// My own court first, then A → Z.
  Future<(List<BarCourt>, String?)> courts({String? q, String? state, String? district, String? cursor, int limit = 30}) async {
    final j = await api.get('/v1/bar-directory/courts', query: {'q': searchText(q), 'state': state, 'district': district, 'cursor': cursor, 'limit': '$limit'});
    return (
      [for (final i in jItems(j)) BarCourt(court: Court.fromJson(jMap(i['court']) ?? const {}), advocateCount: jInt(i['advocateCount']) ?? 0, isMine: i['isMine'] == true)],
      j?['nextCursor'] as String?,
    );
  }

  Future<(List<BarAdvocate>, String?)> advocates(String courtId, {String? q, String? cursor, int limit = 30}) async {
    final j = await api.get('/v1/bar-directory/courts/$courtId/advocates', query: {'q': searchText(q), 'cursor': cursor, 'limit': '$limit'});
    return ([for (final i in jItems(j)) BarAdvocate(card: AdvocateCard.fromJson(i), isMe: i['isMe'] == true)], j?['nextCursor'] as String?);
  }
}
