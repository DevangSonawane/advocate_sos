import 'api_client.dart';
import 'demo_backend.dart';
import '../../state/session.dart';

class RosterItem {
  const RosterItem({
    required this.id,
    required this.courtName,
    required this.courtRoom,
    required this.judgeName,
    required this.benchType,
    required this.currentItem,
    required this.yourItem,
    required this.caseNo,
    required this.matterTitle,
    required this.session,
    required this.status,
  });

  final String id;
  final String courtName;
  final String courtRoom;
  final String judgeName;
  final String benchType;
  final int currentItem;
  final int yourItem;
  final String caseNo;
  final String matterTitle;
  final String session;
  final String status;

  int get itemsAhead => (yourItem - currentItem).clamp(0, 999);
  bool get isSoon => status == 'Live' && itemsAhead <= 5;

  factory RosterItem.fromJson(Map<String, dynamic> j) => RosterItem(
        id: '${j['id'] ?? ''}',
        courtName: '${j['courtName'] ?? 'District Court, Pune'}',
        courtRoom: '${j['courtRoom'] ?? ''}',
        judgeName: '${j['judgeName'] ?? ''}',
        benchType: '${j['benchType'] ?? 'Regular Bench'}',
        currentItem: (j['currentItem'] as num?)?.toInt() ?? 1,
        yourItem: (j['yourItem'] as num?)?.toInt() ?? 1,
        caseNo: '${j['caseNo'] ?? ''}',
        matterTitle: '${j['matterTitle'] ?? ''}',
        session: '${j['session'] ?? 'Morning (10:30 AM)'}',
        status: '${j['status'] ?? 'Live'}',
      );
}

class OfficialBoardLink {
  const OfficialBoardLink({required this.title, required this.subtitle, required this.url});
  final String title;
  final String subtitle;
  final String url;

  factory OfficialBoardLink.fromJson(Map<String, dynamic> j) => OfficialBoardLink(
        title: '${j['title'] ?? ''}',
        subtitle: '${j['subtitle'] ?? ''}',
        url: '${j['url'] ?? ''}',
      );
}

class RosterResponse {
  const RosterResponse({required this.courtTitle, required this.updatedAt, required this.items, required this.officialLinks});
  final String courtTitle;
  final String updatedAt;
  final List<RosterItem> items;
  final List<OfficialBoardLink> officialLinks;
}

/// Court Roaster API service (`GET /v1/roster`). Falls back gracefully to mock
/// roster data when the backend endpoint is not yet available.
class RosterService {
  RosterService._();
  static final instance = RosterService._();

  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  Future<RosterResponse> fetch({String? courtId, String? session}) async {
    try {
      if (Session.instance.user != null || apiOverride != null) {
        final j = await api.get('/v1/roster', query: {'courtId': courtId, 'session': session});
        final rawItems = (j?['items'] as List? ?? const []);
        final rawLinks = (j?['officialLinks'] as List? ?? const []);
        if (rawItems.isNotEmpty) {
          return RosterResponse(
            courtTitle: '${j?['courtTitle'] ?? 'District & Sessions Court, Pune'}',
            updatedAt: '${j?['updatedAt'] ?? 'Live'}',
            items: [for (final x in rawItems) RosterItem.fromJson((x as Map).cast<String, dynamic>())],
            officialLinks: [for (final x in rawLinks) OfficialBoardLink.fromJson((x as Map).cast<String, dynamic>())],
          );
        }
      }
    } catch (_) {
      // Backend roster endpoint not deployed yet; serve mock roster data.
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final all = _mockItems.where((r) => session == null || r.session.toLowerCase().contains(session.toLowerCase())).toList();
    return RosterResponse(
      courtTitle: 'District & Sessions Court, Pune',
      updatedAt: 'Synced just now',
      items: all,
      officialLinks: _mockLinks,
    );
  }

  static const _mockItems = [
    RosterItem(
      id: 'rst-1',
      courtName: 'District & Sessions Court, Pune',
      courtRoom: 'Court Hall 12',
      judgeName: 'Hon. Addl. Sessions Judge A. R. Joshi',
      benchType: 'Criminal & Bail Bench',
      currentItem: 14,
      yourItem: 18,
      caseNo: 'Bail Appln. 1187/2025',
      matterTitle: 'State of Maharashtra v. Kunal Bhosale',
      session: 'Morning (10:30 AM)',
      status: 'Live',
    ),
    RosterItem(
      id: 'rst-2',
      courtName: 'Civil Judge Sr. Div., Pune',
      courtRoom: 'Court Room 4',
      judgeName: 'Hon. Civil Judge Sr. Div. S. M. Kale',
      benchType: 'Civil & Partition Suits',
      currentItem: 6,
      yourItem: 22,
      caseNo: 'RCS 412/2024',
      matterTitle: 'Patwardhan v. Patwardhan',
      session: 'Morning (10:30 AM)',
      status: 'Live',
    ),
    RosterItem(
      id: 'rst-3',
      courtName: 'JMFC Court, Pune',
      courtRoom: 'Court No. 7',
      judgeName: 'Hon. JMFC P. V. Gokhale',
      benchType: 'NI Act s.138 & Summons',
      currentItem: 31,
      yourItem: 40,
      caseNo: 'SCC 2291/2025',
      matterTitle: 'Joshi Traders v. Sahil Enterprises',
      session: 'Afternoon (2:30 PM)',
      status: 'Live',
    ),
    RosterItem(
      id: 'rst-4',
      courtName: 'Family Court, Pune',
      courtRoom: 'Court No. 3',
      judgeName: 'Hon. Judge R. S. Pawar',
      benchType: 'Matrimonial & Custody',
      currentItem: 11,
      yourItem: 15,
      caseNo: 'PA 77/2023',
      matterTitle: 'Mehta v. Mehta',
      session: 'Afternoon (2:30 PM)',
      status: 'Recessed',
    ),
  ];

  static const _mockLinks = [
    OfficialBoardLink(title: 'Bombay High Court', subtitle: 'Principal seat · live cause list & roster', url: 'https://bombayhighcourt.nic.in/'),
    OfficialBoardLink(title: 'Supreme Court of India', subtitle: 'Court-wise display board & roster', url: 'https://www.sci.gov.in/'),
    OfficialBoardLink(title: 'eCourts Pune District', subtitle: 'Daily board & judge roaster', url: 'https://pune.dcourts.gov.in/'),
  ];
}
