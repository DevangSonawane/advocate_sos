import 'api_client.dart';
import 'demo_backend.dart';
import 'json.dart';
import '../../state/session.dart';

class BarMember {
  const BarMember({
    required this.id,
    required this.name,
    required this.designation,
    this.photoUrl,
    this.barName,
    this.phone,
    this.email,
    this.term,
  });

  final String id;
  final String name;
  final String designation;
  final String? photoUrl;
  final String? barName;
  final String? phone;
  final String? email;
  final String? term;

  factory BarMember.fromJson(Map<String, dynamic> j) => BarMember(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        designation: '${j['designation'] ?? j['role'] ?? 'Member'}',
        photoUrl: j['photoUrl'] as String? ?? j['avatarUrl'] as String?,
        barName: j['barName'] as String? ?? j['bar'] as String?,
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        term: j['term'] as String?,
      );
}

/// Elected bar members / office bearers (fetched from API).
class BarCouncilService {
  BarCouncilService._();
  static final instance = BarCouncilService._();

  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  Future<List<BarMember>> elected({String? courtId}) async {
    try {
      if (Session.instance.user != null || apiOverride != null) {
        final j = await api.get('/v1/bar-council/elected', query: {'courtId': courtId});
        return [for (final i in jItems(j)) BarMember.fromJson(jMap(i) ?? const {})];
      }
    } catch (_) {}
    return _mockElected;
  }

  Future<List<BarMember>> bench({String? courtId}) async {
    try {
      if (Session.instance.user != null || apiOverride != null) {
        final j = await api.get('/v1/bar-council/bench', query: {'courtId': courtId});
        return [for (final i in jItems(j)) BarMember.fromJson(jMap(i) ?? const {})];
      }
    } catch (_) {}
    return _mockBench;
  }

  static const _mockElected = [
    BarMember(id: 'be-1', name: 'Adv. Rajendra Patil', designation: 'President', barName: 'Pune District Bar Association', term: '2024–2026'),
    BarMember(id: 'be-2', name: 'Adv. Sunita Deshmukh', designation: 'Vice President', barName: 'Pune District Bar Association', term: '2024–2026'),
    BarMember(id: 'be-3', name: 'Adv. Mahesh Kulkarni', designation: 'Secretary', barName: 'Pune District Bar Association', term: '2024–2026'),
    BarMember(id: 'be-4', name: 'Adv. Priya Jadhav', designation: 'Joint Secretary', barName: 'Pune District Bar Association', term: '2024–2026'),
    BarMember(id: 'be-5', name: 'Adv. Anil Shinde', designation: 'Treasurer', barName: 'Pune District Bar Association', term: '2024–2026'),
  ];

  static const _mockBench = [
    BarMember(id: 'bb-1', name: 'Hon. Justice A. S. Chandurkar', designation: 'Chief Justice', barName: 'Bombay High Court'),
    BarMember(id: 'bb-2', name: 'Hon. Justice Revati Mohite Dere', designation: 'Judge', barName: 'Bombay High Court'),
    BarMember(id: 'bb-3', name: 'Hon. Justice M. S. Karnik', designation: 'Judge', barName: 'Bombay High Court'),
    BarMember(id: 'bb-4', name: 'Hon. Justice N. J. Jamadar', designation: 'Judge', barName: 'Bombay High Court'),
  ];
}
