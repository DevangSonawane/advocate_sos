class Advocate {
  const Advocate({
    required this.id,
    required this.name,
    required this.practice,
    required this.court,
    required this.city,
    required this.years,
    required this.distanceKm,
    required this.enrolment,
    required this.barAssociation,
    this.areas = const [],
    this.languages = const ['English', 'Hindi', 'Marathi'],
    this.bio = '',
    this.cases = 0,
    this.responded = 0,
    this.available = true,
  });
  final String id;
  final String name;
  final String practice;
  final String court;
  final String city;
  final int years;
  final double distanceKm;
  final String enrolment;
  final String barAssociation;
  final List<String> areas;
  final List<String> languages;
  final String bio;
  final int cases;
  final int responded;
  final bool available;
}

enum CaseType { civil, criminal, family, property, consumer, labour }

extension CaseTypeX on CaseType {
  String get label => switch (this) {
        CaseType.civil => 'Civil',
        CaseType.criminal => 'Criminal',
        CaseType.family => 'Family',
        CaseType.property => 'Property',
        CaseType.consumer => 'Consumer',
        CaseType.labour => 'Labour',
      };
}

class Hearing {
  const Hearing(this.date, this.purpose, {this.outcome, this.courtroom});
  final DateTime date;
  final String purpose;
  final String? outcome;
  final String? courtroom;
}

class CaseNote {
  const CaseNote(this.date, this.text, {this.internal = true});
  final DateTime date;
  final String text;
  final bool internal;
}

class FeeEntry {
  const FeeEntry(this.date, this.label, this.amount, {this.received = false});
  final DateTime date;
  final String label;
  final int amount;
  final bool received;
}

enum DocAccess { private, client, evidence }

class CaseDoc {
  const CaseDoc(this.name, this.kind, this.size, this.date, {this.access = DocAccess.private, this.folder = 'Pleadings', this.pages = 1});
  final String name;
  final String kind; // pdf, img, docx, audio
  final String size;
  final DateTime date;
  final DocAccess access;
  final String folder;
  final int pages;
}

class CaseRecord {
  const CaseRecord({
    required this.id,
    required this.title,
    required this.caseNo,
    required this.cnr,
    required this.court,
    required this.courtroom,
    required this.judge,
    required this.type,
    required this.stage,
    required this.client,
    required this.opponent,
    required this.nextHearing,
    required this.filed,
    this.disposed = false,
    this.hearings = const [],
    this.notes = const [],
    this.fees = const [],
    this.docs = const [],
    this.sharedWithClient = true,
    this.act = '',
  });
  final String id;
  final String title;
  final String caseNo;
  final String cnr;
  final String court;
  final String courtroom;
  final String judge;
  final CaseType type;
  final String stage;
  final String client;
  final String opponent;
  final DateTime? nextHearing;
  final DateTime filed;
  final bool disposed;
  final List<Hearing> hearings;
  final List<CaseNote> notes;
  final List<FeeEntry> fees;
  final List<CaseDoc> docs;
  final bool sharedWithClient;
  final String act;

  int get feeTotal => fees.fold(0, (a, f) => a + f.amount);
  int get feeReceived => fees.where((f) => f.received).fold(0, (a, f) => a + f.amount);
}

enum EventKind { hearing, appointment, reminder, holiday }

class DiaryEvent {
  const DiaryEvent(this.start, this.title, this.kind, {this.place, this.caseId, this.duration = const Duration(minutes: 30), this.note});
  final DateTime start;
  final String title;
  final EventKind kind;
  final String? place;
  final String? caseId;
  final Duration duration;
  final String? note;
}

class Post {
  const Post({
    required this.author,
    required this.role,
    required this.ago,
    required this.text,
    this.tags = const [],
    this.likes = 0,
    this.comments = 0,
    this.media,
    this.verified = true,
    this.isVideo = false,
  });
  final String author;
  final String role;
  final String ago;
  final String text;
  final List<String> tags;
  final int likes;
  final int comments;
  final String? media; // caption for a media block
  final bool verified;
  final bool isVideo;
}

enum ProxyStatus { open, accepted, completed }

class ProxyRequest {
  const ProxyRequest({
    required this.by,
    required this.court,
    required this.when,
    required this.matter,
    required this.purpose,
    required this.distanceKm,
    this.fee,
    this.status = ProxyStatus.open,
    this.item,
  });
  final String by;
  final String court;
  final DateTime when;
  final String matter;
  final String purpose;
  final double distanceKm;
  final int? fee; // null = mutual favour
  final ProxyStatus status;
  final String? item;
}

class Job {
  const Job({
    required this.title,
    required this.org,
    required this.location,
    required this.kind,
    required this.pay,
    required this.posted,
    required this.experience,
    this.tags = const [],
    this.applicants = 0,
    this.description = '',
  });
  final String title;
  final String org;
  final String location;
  final String kind; // Full-time, Internship, Associate
  final String pay;
  final String posted;
  final String experience;
  final List<String> tags;
  final int applicants;
  final String description;
}

enum ResponderStatus { notified, accepted, onTheWay, reached }

class Responder {
  const Responder(this.name, this.distanceKm, this.status, {this.eta, this.court = ''});
  final String name;
  final double distanceKm;
  final ResponderStatus status;
  final String? eta;
  final String court;
}

class Incident {
  const Incident({
    required this.id,
    required this.date,
    required this.category,
    required this.place,
    required this.outcome,
    required this.responders,
    required this.duration,
    this.falseAlert = false,
  });
  final String id;
  final DateTime date;
  final String category; // A or B
  final String place;
  final String outcome;
  final int responders;
  final String duration;
  final bool falseAlert;
}

class TrustedContact {
  const TrustedContact(this.name, this.relation, this.phone, {this.group = 'Family', this.sms = true});
  final String name;
  final String relation;
  final String phone;
  final String group;
  final bool sms;
}

class ChatThread {
  const ChatThread(this.name, this.last, this.time, {this.unread = 0, this.group = false, this.subtitle, this.sos = false});
  final String name;
  final String last;
  final String time;
  final int unread;
  final bool group;
  final String? subtitle;
  final bool sos;
}

class Message {
  const Message(this.text, this.time, {this.me = false, this.author, this.kind = 'text'});
  final String text;
  final String time;
  final bool me;
  final String? author;
  final String kind; // text, voice, location, file, system
}

class LegalUpdate {
  const LegalUpdate(this.title, this.category, this.date, this.readMins, this.excerpt, {this.source = 'AdvocateSOS Editorial'});
  final String title;
  final String category;
  final String date;
  final int readMins;
  final String excerpt;
  final String source;
}

class BareAct {
  const BareAct(this.name, this.year, this.short, this.sections, {this.isNew = false, this.replaces});
  final String name;
  final int year;
  final String short;
  final int sections;
  final bool isNew;
  final String? replaces;
}
