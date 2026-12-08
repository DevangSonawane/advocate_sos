import 'package:flutter/material.dart' show DateUtils;

import 'models.dart';

/// All mock content for the prototype build. Dates are relative to today so
/// the diary and hearing countdowns always look current.
abstract final class Mock {
  static final today = DateUtils.dateOnly(DateTime.now());
  static DateTime d(int days, [int h = 0, int m = 0]) => today.add(Duration(days: days, hours: h, minutes: m));

  /// Next hearing for the lead matter: 11:00 today if the morning is still
  /// ahead, otherwise 11:00 on the next working day.
  static final nextHearing = () {
    final now = DateTime.now();
    var day = now.hour < 10 ? today : today.add(const Duration(days: 1));
    while (day.weekday == DateTime.sunday) {
      day = day.add(const Duration(days: 1));
    }
    return day.add(const Duration(hours: 11));
  }();

  // ── Signed-in advocate ────────────────────────────────────────────────
  static const me = Advocate(
    id: 'me',
    name: 'Adv. Meera Kulkarni',
    practice: 'Criminal & Civil Litigation',
    court: 'District & Sessions Court, Pune',
    city: 'Shivajinagar, Pune',
    years: 11,
    distanceKm: 0,
    enrolment: 'MAH/2318/2014',
    barAssociation: 'Pune Bar Association',
    areas: ['Criminal', 'Bail', 'Property', 'Civil'],
    bio: 'Practising at the Pune District Court and the Bombay High Court since 2014, with a focus on bail matters, property disputes and cheque bounce cases.',
    cases: 46,
    responded: 9,
  );

  static const advocates = [
    Advocate(
      id: 'a1',
      name: 'Adv. Rohan Deshpande',
      practice: 'Criminal Defence',
      court: 'District & Sessions Court, Pune',
      city: 'Shivajinagar',
      years: 14,
      distanceKm: 0.8,
      enrolment: 'MAH/1104/2011',
      barAssociation: 'Pune Bar Association',
      areas: ['Criminal', 'Bail', 'NDPS'],
      bio: 'Trial advocate with 14 years at the Sessions Court. Handles bail, anticipatory bail and NDPS matters.',
      cases: 120,
      responded: 21,
    ),
    Advocate(
      id: 'a2',
      name: 'Adv. Sana Shaikh',
      practice: 'Family & Matrimonial',
      court: 'Family Court, Pune',
      city: 'Camp',
      years: 8,
      distanceKm: 1.6,
      enrolment: 'MAH/4471/2017',
      barAssociation: 'Pune Bar Association',
      areas: ['Divorce', 'Custody', 'Maintenance'],
      languages: ['English', 'Hindi', 'Urdu', 'Marathi'],
      bio: 'Represents clients in divorce, custody and maintenance proceedings, with a strong mediation practice.',
      cases: 74,
      responded: 6,
    ),
    Advocate(
      id: 'a3',
      name: 'Adv. Vikram Patil',
      practice: 'Property & Civil',
      court: 'Civil Court, Shivajinagar',
      city: 'Deccan Gymkhana',
      years: 19,
      distanceKm: 2.3,
      enrolment: 'MAH/0872/2006',
      barAssociation: 'Pune Bar Association',
      areas: ['Property', 'Partition', 'RERA'],
      bio: 'Senior practitioner in title disputes, partition suits and RERA complaints across Pune district.',
      cases: 210,
      responded: 14,
    ),
    Advocate(
      id: 'a4',
      name: 'Adv. Ananya Iyer',
      practice: 'Consumer & Corporate',
      court: 'District Consumer Commission',
      city: 'Kothrud',
      years: 6,
      distanceKm: 3.9,
      enrolment: 'MAH/6630/2019',
      barAssociation: 'Pune Bar Association',
      areas: ['Consumer', 'Cheque Bounce', 'Contracts'],
      languages: ['English', 'Hindi', 'Tamil'],
      bio: 'Handles consumer complaints and Section 138 NI Act matters for individuals and small businesses.',
      cases: 58,
      responded: 3,
      available: false,
    ),
    Advocate(
      id: 'a5',
      name: 'Adv. Harshad Jadhav',
      practice: 'Labour & Service',
      court: 'Industrial Court, Pune',
      city: 'Yerawada',
      years: 12,
      distanceKm: 5.4,
      enrolment: 'MAH/2990/2013',
      barAssociation: 'Pune Bar Association',
      areas: ['Labour', 'Service', 'Industrial Disputes'],
      bio: 'Labour law practitioner representing workers and unions before the Industrial and Labour Courts.',
      cases: 96,
      responded: 11,
    ),
  ];

  // ── Cases ─────────────────────────────────────────────────────────────
  static final cases = [
    CaseRecord(
      id: 'c1',
      title: 'State of Maharashtra v. Kunal Bhosale',
      caseNo: 'Bail Appln. 1187/2025',
      cnr: 'MHPU010011872025',
      court: 'Sessions Court, Pune',
      courtroom: 'Court Hall 12',
      judge: 'Hon. A. R. Joshi, Addl. Sessions Judge',
      type: CaseType.criminal,
      stage: 'Bail hearing',
      client: 'Kunal Bhosale',
      opponent: 'State (APP)',
      act: 'BNSS s.483 · BNS s.318(4)',
      nextHearing: nextHearing,
      filed: d(-34),
      hearings: [
        Hearing(nextHearing, 'Arguments on bail', courtroom: 'Court Hall 12'),
        Hearing(d(-7, 11), 'Say of prosecution', outcome: 'APP sought time to file say. Adjourned.'),
        Hearing(d(-21, 11), 'First listing', outcome: 'Notice issued to the prosecution.'),
      ],
      notes: [
        CaseNote(d(-2), 'Client has no prior record. Obtain employer letter and residence proof before next date.'),
        CaseNote(d(-7), 'APP indicated no objection on surety terms; push for personal bond.', internal: true),
        CaseNote(d(-7), 'Next hearing fixed for bail arguments. Please be present in court by 10:45.', internal: false),
      ],
      fees: [
        FeeEntry(d(-34), 'Professional fee — bail', 25000, received: true),
        FeeEntry(d(-7), 'Appearance', 5000, received: true),
        FeeEntry(d(0), 'Appearance', 5000),
      ],
      docs: [
        CaseDoc('Bail application.pdf', 'pdf', '1.2 MB', d(-34), folder: 'Pleadings', pages: 14, access: DocAccess.client),
        CaseDoc('FIR copy — Shivajinagar PS.pdf', 'pdf', '640 KB', d(-35), folder: 'Pleadings', pages: 6, access: DocAccess.client),
        CaseDoc('Prosecution say.pdf', 'pdf', '880 KB', d(-6), folder: 'Orders', pages: 9),
        CaseDoc('Employer letter.jpg', 'img', '2.1 MB', d(-2), folder: 'Evidence', access: DocAccess.evidence),
      ],
    ),
    CaseRecord(
      id: 'c2',
      title: 'Patwardhan v. Patwardhan',
      caseNo: 'RCS 412/2024',
      cnr: 'MHPU020004122024',
      court: 'Civil Judge Sr. Div., Pune',
      courtroom: 'Court Room 4',
      judge: 'Hon. S. M. Kale',
      type: CaseType.property,
      stage: 'Evidence',
      client: 'Smita Patwardhan',
      opponent: 'Rajesh Patwardhan',
      act: 'Partition suit · CPC O.XX r.18',
      nextHearing: d(2, 14, 30),
      filed: d(-410),
      hearings: [
        Hearing(d(2, 14, 30), 'Cross-examination of PW-2', courtroom: 'Court Room 4'),
        Hearing(d(-26, 14), 'Evidence of PW-1', outcome: 'Examination-in-chief completed.'),
        Hearing(d(-60, 14), 'Framing of issues', outcome: 'Issues framed. Matter fixed for evidence.'),
      ],
      notes: [CaseNote(d(-4), 'Prepare cross on mutation entries of 1998. Get certified 7/12 extract.')],
      fees: [
        FeeEntry(d(-410), 'Retainer', 60000, received: true),
        FeeEntry(d(-26), 'Evidence stage', 15000),
      ],
      docs: [
        CaseDoc('Plaint.pdf', 'pdf', '3.4 MB', d(-410), pages: 32, access: DocAccess.client),
        CaseDoc('7-12 extract 1998.pdf', 'pdf', '410 KB', d(-90), folder: 'Evidence', pages: 2, access: DocAccess.evidence),
        CaseDoc('Written statement.pdf', 'pdf', '2.2 MB', d(-300), pages: 21),
      ],
    ),
    CaseRecord(
      id: 'c3',
      title: 'Joshi Traders v. Sahil Enterprises',
      caseNo: 'SCC 2291/2025',
      cnr: 'MHPU030022912025',
      court: 'JMFC Court, Pune',
      courtroom: 'Court No. 7',
      judge: 'Hon. P. V. Gokhale, JMFC',
      type: CaseType.criminal,
      stage: 'Summons',
      client: 'Joshi Traders',
      opponent: 'Sahil Enterprises',
      act: 'NI Act s.138',
      nextHearing: d(3, 11),
      filed: d(-80),
      hearings: [Hearing(d(3, 11), 'Service of summons')],
      fees: [FeeEntry(d(-80), 'Professional fee', 20000, received: true)],
      docs: [CaseDoc('Complaint u-s 138.pdf', 'pdf', '1.6 MB', d(-80), pages: 11, access: DocAccess.client)],
    ),
    CaseRecord(
      id: 'c4',
      title: 'Nair v. Horizon Realty LLP',
      caseNo: 'CC 118/2025',
      cnr: 'MHPU040001182025',
      court: 'District Consumer Commission, Pune',
      courtroom: 'Bench II',
      judge: 'Hon. President, DCDRC',
      type: CaseType.consumer,
      stage: 'Written arguments',
      client: 'Priya Nair',
      opponent: 'Horizon Realty LLP',
      act: 'Consumer Protection Act, 2019 s.35',
      nextHearing: d(6, 12),
      filed: d(-190),
      fees: [FeeEntry(d(-190), 'Professional fee', 30000, received: true), FeeEntry(d(-30), 'Arguments', 10000)],
    ),
    CaseRecord(
      id: 'c5',
      title: 'Mehta v. Mehta',
      caseNo: 'PA 77/2023',
      cnr: 'MHPU050000772023',
      court: 'Family Court, Pune',
      courtroom: 'Court No. 3',
      judge: 'Hon. R. S. Pawar',
      type: CaseType.family,
      stage: 'Disposed — decree passed',
      client: 'Nisha Mehta',
      opponent: 'Arjun Mehta',
      act: 'HMA s.13B',
      nextHearing: null,
      filed: d(-520),
      disposed: true,
    ),
  ];

  static CaseRecord caseById(String id) => cases.firstWhere((c) => c.id == id);

  // ── Diary ─────────────────────────────────────────────────────────────
  static final events = [
    DiaryEvent(d(0, 9, 30), 'Conference with Kunal Bhosale\'s family', EventKind.appointment, place: 'Chamber 214, Bar Room', caseId: 'c1'),
    DiaryEvent(nextHearing, 'Bail arguments — State v. Bhosale', EventKind.hearing, place: 'Sessions Court · Hall 12', caseId: 'c1', duration: const Duration(hours: 1)),
    DiaryEvent(d(0, 15), 'File reply in CC 118/2025', EventKind.reminder, caseId: 'c4'),
    DiaryEvent(d(0, 17, 30), 'Pune Bar Association — monthly meet', EventKind.appointment, place: 'Bar Hall, District Court'),
    DiaryEvent(d(1, 10, 30), 'New client consultation — R. Gaikwad', EventKind.appointment, place: 'Office, FC Road'),
    DiaryEvent(d(2, 14, 30), 'Cross of PW-2 — Patwardhan', EventKind.hearing, place: 'Civil Court · Room 4', caseId: 'c2'),
    DiaryEvent(d(3, 11), 'Summons — Joshi Traders', EventKind.hearing, place: 'JMFC · Court 7', caseId: 'c3'),
    DiaryEvent(d(5), 'Court holiday — Second Saturday', EventKind.holiday),
    DiaryEvent(d(6, 12), 'Written arguments — Nair', EventKind.hearing, place: 'DCDRC · Bench II', caseId: 'c4'),
    DiaryEvent(d(9, 10), 'Limitation: appeal in Mehta matter', EventKind.reminder, caseId: 'c5'),
    DiaryEvent(d(12), 'Christmas — courts closed', EventKind.holiday),
  ];

  static List<DiaryEvent> eventsOn(DateTime day) =>
      events.where((e) => DateUtils.isSameDay(e.start, day)).toList()..sort((a, b) => a.start.compareTo(b.start));

  // ── SOS ───────────────────────────────────────────────────────────────
  static const responders = [
    Responder('Adv. Rohan Deshpande', 0.8, ResponderStatus.reached, court: 'Sessions Court'),
    Responder('Adv. Sana Shaikh', 1.6, ResponderStatus.onTheWay, eta: '6 min', court: 'Family Court'),
    Responder('Adv. Vikram Patil', 2.3, ResponderStatus.accepted, eta: '11 min', court: 'Civil Court'),
    Responder('Adv. Harshad Jadhav', 4.1, ResponderStatus.notified, court: 'Industrial Court'),
  ];

  static final incidents = [
    Incident(id: 'SOS-2611', date: d(-12, 19, 42), category: 'A', place: 'Shivajinagar Police Station', outcome: 'Resolved', responders: 4, duration: '42 min'),
    Incident(id: 'SOS-2488', date: d(-48, 13, 5), category: 'B', place: 'District Court parking', outcome: 'Resolved', responders: 2, duration: '1 h 20 min'),
    Incident(id: 'SOS-2301', date: d(-95, 21, 18), category: 'A', place: 'Baner Road', outcome: 'Cancelled in countdown', responders: 0, duration: '—', falseAlert: true),
  ];

  static const trustedContacts = [
    TrustedContact('Aditya Kulkarni', 'Spouse', '+91 98220 41123'),
    TrustedContact('Sunanda Kulkarni', 'Mother', '+91 98901 55210'),
    TrustedContact('Adv. Rohan Deshpande', 'Colleague', '+91 98500 66781', group: 'Colleagues'),
    TrustedContact('Pune Bar Association', 'Office-bearers · 6 members', 'Group alert', group: 'Bar Association'),
    TrustedContact('Criminal Bar — Pune', 'Advocate group · 48 members', 'Group alert', group: 'Advocate groups', sms: false),
  ];

  // ── Network ───────────────────────────────────────────────────────────
  static const posts = [
    Post(
      author: 'Adv. Vikram Patil',
      role: 'Property & Civil · 19 yrs',
      ago: '2h',
      text:
          'Reminder for colleagues at Shivajinagar: the e-filing kiosk on the ground floor will be closed for maintenance on Friday. Physical filing counter in Room 6 will accept urgent matters till 4 pm.',
      tags: ['Civil Court, Pune', 'Pune Bar Association'],
      likes: 48,
      comments: 9,
    ),
    Post(
      author: 'Adv. Sana Shaikh',
      role: 'Family & Matrimonial · 8 yrs',
      ago: '5h',
      text:
          'Short note on the recent Bombay HC ruling on interim maintenance under BNSS s.144 — the court reiterated that income affidavits must be filed at the first hearing itself. Sharing my notes from the order.',
      tags: ['Bombay High Court', 'Family Law'],
      likes: 112,
      comments: 23,
      media: 'Interim maintenance — key takeaways.pdf',
    ),
    Post(
      author: 'Adv. Rohan Deshpande',
      role: 'Criminal Defence · 14 yrs',
      ago: '1d',
      text: 'Thank you to the four colleagues who reached Shivajinagar PS within 15 minutes last night. This is what this network is for.',
      tags: ['Shivajinagar', 'SOS'],
      likes: 236,
      comments: 31,
    ),
    Post(
      author: 'Adv. Ananya Iyer',
      role: 'Consumer & Corporate · 6 yrs',
      ago: '2d',
      text: 'Walkthrough: filing a consumer complaint on e-Daakhil, start to finish, in under ten minutes.',
      tags: ['Consumer Commission'],
      likes: 87,
      comments: 12,
      media: 'e-Daakhil walkthrough · 4:12',
      isVideo: true,
    ),
  ];

  static final proxyRequests = [
    ProxyRequest(
      by: 'Adv. Harshad Jadhav',
      court: 'Sessions Court, Pune · Hall 9',
      when: d(1, 11),
      matter: 'Cri. Appeal 212/2024',
      purpose: 'Seek adjournment — counsel in High Court',
      distanceKm: 1.2,
      item: 'Item 34',
    ),
    ProxyRequest(
      by: 'Adv. Ananya Iyer',
      court: 'DCDRC Pune · Bench I',
      when: d(2, 12),
      matter: 'CC 341/2024',
      purpose: 'Pass-over and mention for next date',
      distanceKm: 3.9,
      fee: 1500,
      item: 'Item 12',
    ),
    ProxyRequest(
      by: 'Adv. Sana Shaikh',
      court: 'Family Court · Court 2',
      when: d(4, 11, 30),
      matter: 'PA 301/2025',
      purpose: 'Appearance for filing of reply',
      distanceKm: 1.6,
      fee: 2500,
      status: ProxyStatus.accepted,
    ),
  ];

  static const jobs = [
    Job(
      title: 'Junior Associate — Litigation',
      org: 'Patil & Associates',
      location: 'Deccan, Pune',
      kind: 'Full-time',
      pay: '₹35k–45k / month',
      posted: '2d ago',
      experience: '1–3 yrs',
      tags: ['Civil', 'Property'],
      applicants: 18,
      description:
          'Draft pleadings, attend Civil Court and RERA matters, and manage client documentation. Good Marathi drafting is essential.',
    ),
    Job(
      title: 'Legal Intern — Criminal Practice',
      org: 'Chambers of Adv. R. Deshpande',
      location: 'Shivajinagar, Pune',
      kind: 'Internship',
      pay: '₹8,000 stipend',
      posted: '4d ago',
      experience: 'LL.B. 3rd year+',
      tags: ['Criminal', 'Bail'],
      applicants: 41,
      description: 'Three-month internship. Court attendance, research on bail jurisprudence and drafting of applications.',
    ),
    Job(
      title: 'Associate — Consumer Disputes',
      org: 'Iyer Legal',
      location: 'Kothrud, Pune',
      kind: 'Associate',
      pay: '₹50k–60k / month',
      posted: '1w ago',
      experience: '3–5 yrs',
      tags: ['Consumer', 'NI Act'],
      applicants: 9,
      description: 'Independently handle consumer complaints and cheque bounce matters across Pune commissions.',
    ),
  ];

  // ── Messages ──────────────────────────────────────────────────────────
  static const threads = [
    ChatThread('SOS-2611 · Responders', 'Rohan: Reached the station, speaking to the PI now.', '12 Dec', group: true, sos: true, subtitle: '5 participants'),
    ChatThread('Kunal Bhosale', 'Thank you ma\'am, we will be there by 10:30.', '9:12', unread: 2, subtitle: 'Client · Bail Appln. 1187/2025'),
    ChatThread('Adv. Rohan Deshpande', 'Can you take my matter in Hall 9 tomorrow?', 'Yesterday', unread: 1),
    ChatThread('Criminal Bar — Pune', 'Sana: Circular on new cause list timings attached', 'Yesterday', group: true, subtitle: '48 members'),
    ChatThread('Smita Patwardhan', 'I have sent the 7/12 extract on WhatsApp too.', 'Mon'),
  ];

  static const sosMessages = [
    Message('SOS raised · Category A · Shivajinagar Police Station', '19:42', kind: 'system'),
    Message('I\'ve been detained at the station while accompanying my client. Need a colleague here urgently.', '19:42', me: true),
    Message('Accepted. Leaving the court complex now, 5 mins away.', '19:43', author: 'Adv. Rohan Deshpande'),
    Message('On my way too. Informed the Bar Association secretary.', '19:44', author: 'Adv. Sana Shaikh'),
    Message('Live location', '19:44', me: true, kind: 'location'),
    Message('Voice note · 0:24', '19:46', me: true, kind: 'voice'),
    Message('Reached the station, speaking to the PI now.', '19:49', author: 'Adv. Rohan Deshpande'),
  ];

  static const clientMessages = [
    Message('Good morning ma\'am. Is the hearing still at 11?', '8:58'),
    Message('Yes. It is listed as item 18 in Hall 12. Please reach by 10:45 and bring the employer letter in original.', '9:04', me: true),
    Message('Bail application.pdf', '9:05', me: true, kind: 'file'),
    Message('Thank you ma\'am, we will be there by 10:30.', '9:12'),
  ];

  // ── Library ───────────────────────────────────────────────────────────
  static const updates = [
    LegalUpdate(
      'Supreme Court on default bail: the clock starts from the date of remand',
      'Supreme Court',
      '6 Dec 2026',
      5,
      'A three-judge bench clarified how the period for default bail is computed under BNSS s.187, resolving a split among High Courts.',
    ),
    LegalUpdate(
      'Bombay HC issues new e-filing guidelines for district courts',
      'Practice',
      '4 Dec 2026',
      3,
      'District courts across Maharashtra will accept scanned vakalatnamas with e-signatures from 1 January.',
      source: 'Pune Bar Association',
    ),
    LegalUpdate(
      'BNS, BNSS and BSA — a practitioner\'s mapping table',
      'New Criminal Laws',
      '28 Nov 2026',
      9,
      'Section-by-section correspondence with the IPC, CrPC and Evidence Act, with notes on substantive changes.',
    ),
  ];

  static const bareActs = [
    BareAct('Bharatiya Nyaya Sanhita', 2023, 'BNS', 358, isNew: true, replaces: 'IPC, 1860'),
    BareAct('Bharatiya Nagarik Suraksha Sanhita', 2023, 'BNSS', 531, isNew: true, replaces: 'CrPC, 1973'),
    BareAct('Bharatiya Sakshya Adhiniyam', 2023, 'BSA', 170, isNew: true, replaces: 'Evidence Act, 1872'),
    BareAct('Code of Civil Procedure', 1908, 'CPC', 158),
    BareAct('Negotiable Instruments Act', 1881, 'NI Act', 147),
    BareAct('Consumer Protection Act', 2019, 'CPA', 107),
    BareAct('Limitation Act', 1963, 'LA', 32),
    BareAct('Hindu Marriage Act', 1955, 'HMA', 30),
  ];

  static const forms = [
    ('Vakalatnama', 'District Court, Pune', 'PDF · 1 page'),
    ('Bail bond (Form 45)', 'BNSS', 'PDF · 2 pages'),
    ('Certified copy application', 'All courts', 'PDF · 1 page'),
    ('Affidavit of service', 'Civil courts', 'DOCX · 1 page'),
    ('Bar Association membership renewal', 'Pune Bar Association', 'PDF · 2 pages'),
  ];

  static const courts = [
    ('Supreme Court of India', 'New Delhi', 'sci.gov.in'),
    ('Bombay High Court', 'Mumbai · Nagpur · Aurangabad · Goa', 'bombayhighcourt.nic.in'),
    ('District & Sessions Court, Pune', 'Shivajinagar', 'pune.dcourts.gov.in'),
    ('Family Court, Pune', 'Camp', 'pune.dcourts.gov.in'),
    ('District Consumer Commission, Pune', 'Bund Garden', 'confonet.nic.in'),
  ];
}

String inr(int v) {
  final s = v.toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '₹${parts.join(',')},$last3';
}
