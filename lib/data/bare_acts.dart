/// A central act shown as a card in Bare Acts. Its text always comes from
/// India Code; [often] is only a shortcut to the sections opened most.
class BareAct {
  const BareAct(this.name, this.year, this.short, {this.replaces, this.often = const []});
  final String name;
  final int year;
  final String short;

  /// The old code it took over from on 1 July 2024.
  final String? replaces;
  final List<(String number, String about)> often;

  bool get isNew => replaces != null;
  String get title => '$name, $year';
}

const bareActs = [
  BareAct('Bharatiya Nyaya Sanhita', 2023, 'BNS', replaces: 'IPC, 1860', often: [
    ('64', 'Rape: punishment'),
    ('80', 'Dowry death'),
    ('85', 'Cruelty by husband or his relatives'),
    ('103', 'Murder: punishment'),
    ('106', 'Death by negligence'),
    ('109', 'Attempt to murder'),
    ('303', 'Theft'),
    ('316', 'Criminal breach of trust'),
    ('318', 'Cheating'),
    ('351', 'Criminal intimidation'),
  ]),
  BareAct('Bharatiya Nagarik Suraksha Sanhita', 2023, 'BNSS', replaces: 'CrPC, 1973', often: [
    ('35', 'Arrest without warrant'),
    ('144', 'Maintenance of wives, children and parents'),
    ('173', 'Information in cognizable cases (FIR)'),
    ('183', 'Confessions and statements before a Magistrate'),
    ('187', 'Remand and default bail'),
    ('193', 'Police report after investigation'),
    ('480', 'Bail in non-bailable offences'),
    ('482', 'Anticipatory bail'),
    ('483', 'Bail: High Court and Court of Session'),
    ('528', 'Inherent powers of the High Court'),
  ]),
  BareAct('Bharatiya Sakshya Adhiniyam', 2023, 'BSA', replaces: 'Evidence Act, 1872', often: [
    ('23', 'Confession to a police officer'),
    ('39', 'Opinions of experts'),
    ('57', 'Primary evidence'),
    ('61', 'Electronic or digital record'),
    ('63', 'Admissibility of electronic records'),
  ]),
  BareAct('Code of Civil Procedure', 1908, 'CPC', often: [
    ('9', 'Courts to try all civil suits unless barred'),
    ('10', 'Stay of suit'),
    ('11', 'Res judicata'),
    ('80', 'Notice before suing the Government'),
    ('89', 'Settlement of disputes outside the court'),
    ('96', 'Appeal from original decree'),
    ('100', 'Second appeal'),
    ('115', 'Revision'),
    ('151', 'Inherent powers of court'),
  ]),
  BareAct('Negotiable Instruments Act', 1881, 'NI Act', often: [
    ('138', 'Dishonour of cheque'),
    ('139', 'Presumption in favour of holder'),
    ('141', 'Offences by companies'),
    ('142', 'Cognizance of offences'),
    ('143A', 'Interim compensation'),
    ('148', 'Deposit pending appeal'),
  ]),
  BareAct('Consumer Protection Act', 2019, 'CPA', often: [
    ('2', 'Definitions'),
    ('34', 'Jurisdiction of District Commission'),
    ('35', 'How a complaint is made'),
    ('41', 'Appeal against District Commission'),
    ('69', 'Limitation period'),
  ]),
  BareAct('Limitation Act', 1963, 'LA', often: [
    ('3', 'Bar of limitation'),
    ('5', 'Condonation of delay'),
    ('12', 'Exclusion of time in legal proceedings'),
    ('14', 'Time spent in a court without jurisdiction'),
    ('18', 'Acknowledgment in writing'),
  ]),
  BareAct('Hindu Marriage Act', 1955, 'HMA', often: [
    ('5', 'Conditions for a Hindu marriage'),
    ('9', 'Restitution of conjugal rights'),
    ('10', 'Judicial separation'),
    ('13', 'Divorce'),
    ('13B', 'Divorce by mutual consent'),
    ('24', 'Maintenance during the case'),
    ('25', 'Permanent alimony and maintenance'),
    ('26', 'Custody of children'),
  ]),
];

/// The old code's section, the act that has it now, its number there and
/// what it is about.
const oldToNew = [
  ('IPC s.302', 'BNS', '103', 'Punishment for murder'),
  ('IPC s.304A', 'BNS', '106', 'Causing death by negligence'),
  ('IPC s.307', 'BNS', '109', 'Attempt to murder'),
  ('IPC s.376', 'BNS', '64', 'Punishment for rape'),
  ('IPC s.420', 'BNS', '318(4)', 'Cheating and dishonestly inducing delivery of property'),
  ('IPC s.498A', 'BNS', '85', 'Cruelty by husband or his relatives'),
  ('IPC s.506', 'BNS', '351', 'Criminal intimidation'),
  ('CrPC s.125', 'BNSS', '144', 'Maintenance of wives, children and parents'),
  ('CrPC s.154', 'BNSS', '173', 'Information in cognizable cases (FIR)'),
  ('CrPC s.167(2)', 'BNSS', '187', 'Remand and default bail'),
  ('CrPC s.205', 'BNSS', '228', 'Personal attendance of accused may be dispensed with'),
  ('CrPC s.438', 'BNSS', '482', 'Anticipatory bail'),
  ('CrPC s.439', 'BNSS', '483', 'Bail: High Court and Court of Session'),
  ('CrPC s.482', 'BNSS', '528', 'Inherent powers of the High Court'),
  ('Evidence Act s.65B', 'BSA', '63', 'Admissibility of electronic records'),
];
