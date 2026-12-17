import 'api_client.dart';
import 'demo_backend.dart';
import '../../state/session.dart';

class BarOfficeBearer {
  const BarOfficeBearer({required this.name, required this.role, this.phone});
  final String name;
  final String role;
  final String? phone;

  factory BarOfficeBearer.fromJson(Map<String, dynamic> j) => BarOfficeBearer(
        name: '${j['name'] ?? ''}',
        role: '${j['role'] ?? ''}',
        phone: j['phone'] as String?,
      );
}

class BarAdvocateMember {
  const BarAdvocateMember({
    required this.id,
    required this.name,
    required this.enrolmentNo,
    required this.practiceAreas,
    required this.yearsAtBar,
    required this.chamber,
    this.phone,
    this.available = true,
    this.designation,
  });

  final String id;
  final String name;
  final String enrolmentNo;
  final List<String> practiceAreas;
  final int yearsAtBar;
  final String chamber;
  final String? phone;
  final bool available;
  final String? designation;

  factory BarAdvocateMember.fromJson(Map<String, dynamic> j) => BarAdvocateMember(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        enrolmentNo: '${j['enrolmentNo'] ?? ''}',
        practiceAreas: [for (final x in (j['practiceAreas'] as List? ?? const [])) '$x'],
        yearsAtBar: (j['yearsAtBar'] as num?)?.toInt() ?? 1,
        chamber: '${j['chamber'] ?? ''}',
        phone: j['phone'] as String?,
        available: j['available'] as bool? ?? true,
        designation: j['designation'] as String?,
      );
}

class CourtBarAssociation {
  const CourtBarAssociation({
    required this.courtId,
    required this.courtName,
    required this.associationName,
    required this.city,
    required this.memberCount,
    required this.onAdvo360Count,
    required this.officeBearers,
    required this.advocates,
  });

  final String courtId;
  final String courtName;
  final String associationName;
  final String city;
  final int memberCount;
  final int onAdvo360Count;
  final List<BarOfficeBearer> officeBearers;
  final List<BarAdvocateMember> advocates;

  factory CourtBarAssociation.fromJson(Map<String, dynamic> j) => CourtBarAssociation(
        courtId: '${j['courtId'] ?? ''}',
        courtName: '${j['courtName'] ?? ''}',
        associationName: '${j['associationName'] ?? ''}',
        city: '${j['city'] ?? ''}',
        memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
        onAdvo360Count: (j['onAdvo360Count'] as num?)?.toInt() ?? 0,
        officeBearers: [for (final x in (j['officeBearers'] as List? ?? const [])) BarOfficeBearer.fromJson((x as Map).cast<String, dynamic>())],
        advocates: [for (final x in (j['advocates'] as List? ?? const [])) BarAdvocateMember.fromJson((x as Map).cast<String, dynamic>())],
      );
}

/// Fetches Bar Associations with all courts and their respective advocates
/// (`GET /v1/bar-associations`), with rich mock fallback data.
class BarService {
  BarService._();
  static final instance = BarService._();

  ApiClient? apiOverride;
  ApiClient get api => apiOverride ?? activeApi();

  Future<List<CourtBarAssociation>> list({String? query}) async {
    try {
      if (Session.instance.user != null || apiOverride != null) {
        final j = await api.get('/v1/bar-associations', query: {if (query != null && query.trim().isNotEmpty) 'q': query.trim()});
        final items = j?['items'] as List? ?? const [];
        if (items.isNotEmpty) {
          return [for (final x in items) CourtBarAssociation.fromJson((x as Map).cast<String, dynamic>())];
        }
      }
    } catch (_) {
      // Fallback to mock court bar directory.
    }
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return _mockAssociations;
    return [
      for (final b in _mockAssociations)
        if (b.courtName.toLowerCase().contains(q) ||
            b.associationName.toLowerCase().contains(q) ||
            b.city.toLowerCase().contains(q) ||
            b.advocates.any((a) => a.name.toLowerCase().contains(q) || a.practiceAreas.any((p) => p.toLowerCase().contains(q))))
          b,
    ];
  }

  static const _mockAssociations = [
    CourtBarAssociation(
      courtId: 'ct-pune',
      courtName: 'District & Sessions Court, Pune',
      associationName: 'Pune Bar Association',
      city: 'Shivajinagar, Pune',
      memberCount: 3412,
      onAdvo360Count: 1206,
      officeBearers: [
        BarOfficeBearer(name: 'Adv. Satish Mulik', role: 'President', phone: '+91 98220 11220'),
        BarOfficeBearer(name: 'Adv. Leena Ghorpade', role: 'Vice President', phone: '+91 98220 11221'),
        BarOfficeBearer(name: 'Adv. Nitin Bhalerao', role: 'Secretary', phone: '+91 98220 11222'),
        BarOfficeBearer(name: 'Adv. Farhan Khan', role: 'Treasurer', phone: '+91 98220 11223'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-a1',
          name: 'Adv. Rohan Deshpande',
          enrolmentNo: 'MAH/1104/2011',
          practiceAreas: ['Criminal', 'Bail', 'NDPS'],
          yearsAtBar: 14,
          chamber: 'Chamber 108, Main Annex, Shivajinagar',
          phone: '+91 98221 44001',
        ),
        BarAdvocateMember(
          id: 'me',
          name: 'Adv. Meera Kulkarni',
          enrolmentNo: 'MAH/2318/2014',
          practiceAreas: ['Criminal', 'Property', 'Civil'],
          yearsAtBar: 11,
          chamber: 'Chamber 214, Bar Room',
          phone: '+91 98220 41187',
        ),
        BarAdvocateMember(
          id: 'adv-p3',
          name: 'Adv. Sameer Chitale',
          enrolmentNo: 'MAH/1892/2012',
          practiceAreas: ['Sessions Trial', 'Criminal'],
          yearsAtBar: 13,
          chamber: 'Chamber 302, New Court Building',
          phone: '+91 98223 55110',
        ),
      ],
    ),
    CourtBarAssociation(
      courtId: 'ct-bhc',
      courtName: 'Bombay High Court',
      associationName: 'Bombay Bar Association & AAWI',
      city: 'Fort, Mumbai',
      memberCount: 6850,
      onAdvo360Count: 2410,
      officeBearers: [
        BarOfficeBearer(name: 'Sr. Adv. Milind Sathe', role: 'President', phone: '+91 98201 20010'),
        BarOfficeBearer(name: 'Adv. Priya Ranade', role: 'Hon. Secretary', phone: '+91 98201 20011'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-bhc1',
          name: 'Adv. Devika Sawant',
          enrolmentNo: 'MAH/0412/2008',
          practiceAreas: ['Writ Petitions', 'Constitutional', 'Appeals'],
          yearsAtBar: 17,
          chamber: 'Room 44, High Court Annex, Fort',
          phone: '+91 98204 88101',
          designation: 'Designated Counsel',
        ),
        BarAdvocateMember(
          id: 'adv-bhc2',
          name: 'Adv. Arjun Gokhale',
          enrolmentNo: 'MAH/3120/2015',
          practiceAreas: ['Commercial', 'Arbitration', 'Company'],
          yearsAtBar: 10,
          chamber: 'Chamber 19, Medows House, Fort',
          phone: '+91 98209 33219',
        ),
      ],
    ),
    CourtBarAssociation(
      courtId: 'ct-civil',
      courtName: 'Civil Judge Senior Division, Pune',
      associationName: 'Pune Civil Court Bar Wing',
      city: 'Shivajinagar, Pune',
      memberCount: 1180,
      onAdvo360Count: 512,
      officeBearers: [
        BarOfficeBearer(name: 'Adv. Prakash Shirke', role: 'Wing Convener', phone: '+91 98225 66001'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-a3',
          name: 'Adv. Vikram Patil',
          enrolmentNo: 'MAH/0872/2006',
          practiceAreas: ['Property', 'Civil', 'RERA'],
          yearsAtBar: 19,
          chamber: 'Chamber 12, Deccan Gymkhana',
          phone: '+91 98220 77881',
        ),
        BarAdvocateMember(
          id: 'adv-c2',
          name: 'Adv. Snehalata Mane',
          enrolmentNo: 'MAH/5110/2018',
          practiceAreas: ['Title Suits', 'Injunctions', 'Revenue'],
          yearsAtBar: 7,
          chamber: 'Chamber 89, Civil Wing',
          phone: '+91 98224 19002',
        ),
      ],
    ),
    CourtBarAssociation(
      courtId: 'ct-family',
      courtName: 'Family Court, Pune',
      associationName: 'Family Court Bar Association, Pune',
      city: 'Bharati Vidyapeeth / Camp, Pune',
      memberCount: 640,
      onAdvo360Count: 294,
      officeBearers: [
        BarOfficeBearer(name: 'Adv. Vaishali Chandratre', role: 'President', phone: '+91 98226 44100'),
        BarOfficeBearer(name: 'Adv. Rohit Oak', role: 'Secretary', phone: '+91 98226 44101'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-a2',
          name: 'Adv. Sana Shaikh',
          enrolmentNo: 'MAH/4471/2017',
          practiceAreas: ['Family', 'Custody', 'Mediation'],
          yearsAtBar: 8,
          chamber: 'Chamber 6, Family Court Block',
          phone: '+91 98222 30112',
        ),
        BarAdvocateMember(
          id: 'adv-f2',
          name: 'Adv. Kavita Marathe',
          enrolmentNo: 'MAH/2740/2013',
          practiceAreas: ['Matrimonial', 'Maintenance', 'DV Act'],
          yearsAtBar: 12,
          chamber: 'Chamber 14, Family Court Block',
          phone: '+91 98228 71009',
        ),
      ],
    ),
    CourtBarAssociation(
      courtId: 'ct-jmfc',
      courtName: 'JMFC Court, Pune',
      associationName: 'Magistrate Court Practitioners Forum',
      city: 'Shivajinagar, Pune',
      memberCount: 920,
      onAdvo360Count: 410,
      officeBearers: [
        BarOfficeBearer(name: 'Adv. Deepak Bhosale', role: 'President', phone: '+91 98227 51001'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-j1',
          name: 'Adv. Nikhil Phadke',
          enrolmentNo: 'MAH/3981/2016',
          practiceAreas: ['NI Act s.138', 'Summary Criminal', 'Traffic'],
          yearsAtBar: 9,
          chamber: 'Chamber 55, JMFC Annex',
          phone: '+91 98221 90876',
        ),
      ],
    ),
    CourtBarAssociation(
      courtId: 'ct-dcdrc',
      courtName: 'District Consumer Commission, Pune',
      associationName: 'Consumer Forum Advocates Association',
      city: 'Camp, Pune',
      memberCount: 380,
      onAdvo360Count: 168,
      officeBearers: [
        BarOfficeBearer(name: 'Adv. Madhuri Tendulkar', role: 'Secretary', phone: '+91 98229 31001'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-a4',
          name: 'Adv. Ananya Iyer',
          enrolmentNo: 'MAH/6630/2019',
          practiceAreas: ['Consumer', 'RERA', 'Corporate'],
          yearsAtBar: 6,
          chamber: 'Office 4, Kothrud',
          phone: '+91 98223 11445',
          available: false,
        ),
      ],
    ),
    CourtBarAssociation(
      courtId: 'ct-sci',
      courtName: 'Supreme Court of India',
      associationName: 'Supreme Court Bar Association (SCBA)',
      city: 'Tilak Marg, New Delhi',
      memberCount: 14200,
      onAdvo360Count: 3150,
      officeBearers: [
        BarOfficeBearer(name: 'Sr. Adv. Kapil Verma', role: 'President', phone: '+91 98110 10001'),
        BarOfficeBearer(name: 'Adv. Ritu Sharma', role: 'Secretary', phone: '+91 98110 10002'),
      ],
      advocates: [
        BarAdvocateMember(
          id: 'adv-sc1',
          name: 'Adv. Siddharth Luthra (AoR)',
          enrolmentNo: 'D/1044/2007',
          practiceAreas: ['SLP', 'Criminal', 'Constitutional'],
          yearsAtBar: 18,
          chamber: 'Chambers Block II, Tilak Marg',
          phone: '+91 98111 45200',
          designation: 'Advocate-on-Record',
        ),
      ],
    ),
  ];
}
