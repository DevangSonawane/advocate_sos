import 'package:flutter/services.dart';

import '../../core/ui.dart';

class _CourtFormItem {
  const _CourtFormItem({
    required this.title,
    required this.court,
    required this.format,
    required this.category,
    required this.template,
  });

  final String title;
  final String court;
  final String format;
  final String category;
  final String template;
}

/// Searchable court and practice forms with copyable draft templates.
class FormsScreen extends StatefulWidget {
  const FormsScreen({super.key, this.initialQuery = ''});
  final String initialQuery;

  /// (title, court, category) of every form, for the app-wide search.
  static List<(String, String, String)> get index => [for (final f in _forms) (f.title, f.court, f.category)];

  @override
  State<FormsScreen> createState() => _FormsScreenState();
}

class _FormsScreenState extends State<FormsScreen> {
  static const _categories = ['All', 'Criminal', 'Civil', 'Court & Bar'];
  int cat = 0;
  late final q = TextEditingController(text: widget.initialQuery);
  late String query = widget.initialQuery;

  @override
  void dispose() {
    q.dispose();
    super.dispose();
  }

  List<_CourtFormItem> get _filtered {
    final c = _categories[cat];
    final s = query.trim().toLowerCase();
    return [
      for (final f in _forms)
        if ((c == 'All' || f.category == c) &&
            (s.isEmpty || f.title.toLowerCase().contains(s) || f.court.toLowerCase().contains(s) || f.category.toLowerCase().contains(s)))
          f,
    ];
  }

  void _preview(_CourtFormItem f) {
    showAppSheet<void>(
      context,
      title: f.title,
      subtitle: '${f.court} · ${f.format}',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.65),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                child: AppCard(
                  color: AppColors.surfaceSunk,
                  shadow: false,
                  padding: const EdgeInsets.all(Space.md),
                  child: SelectableText(
                    f.template,
                    style: AppText.bodySm.copyWith(color: AppColors.ink, height: 1.55),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
              child: Row(children: [
                Expanded(
                  child: AppButton(
                    'Copy draft',
                    icon: LucideIcons.copy,
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: f.template));
                      if (!mounted) return;
                      Navigator.of(context).pop();
                      showToast(context, 'Form draft copied to clipboard');
                    },
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _filtered;
    return Scaffold(
      appBar: const TopBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: pageBottom(context)),
        children: [
          const PageHeading('Forms', subtitle: 'Court templates, applications & Bar forms'),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: SearchField(
              hint: 'Search Vakalatnama, Bail bond, Certified copy…',
              controller: q,
              onChanged: (v) => setState(() => query = v),
            ),
          ),
          const SizedBox(height: Space.md),
          ChipRow(
            labels: _categories,
            selected: cat,
            onSelect: (i) => setState(() => cat = i),
          ),
          const SizedBox(height: Space.md),
          if (items.isEmpty)
            const EmptyBlock('No matching forms', icon: LucideIcons.fileText)
          else
            GroupedList(inset: 68, children: [
              for (final f in items)
                ListRow(
                  leading: const IconTile(LucideIcons.fileText, bg: AppColors.navySoft, fg: AppColors.navy),
                  title: f.title,
                  subtitle: '${f.court} · ${f.format}',
                  onTap: () => _preview(f),
                ),
            ]),
        ],
      ),
    );
  }
}

const _forms = <_CourtFormItem>[
  _CourtFormItem(
    title: 'Vakalatnama',
    court: 'District & High Courts',
    format: 'PDF · 1 page',
    category: 'Court & Bar',
    template: '''IN THE COURT OF ________________________
Case No. __________ of 20__

__________________________ … Plaintiff / Applicant
VERSUS
__________________________ … Defendant / Respondent

VAKALATNAMA
I/We, the undersigned ________________________, do hereby appoint and retain Adv. ________________________ (Enrolment No. __________) to appear, act and plead for me/us in the above matter, to sign pleadings, applications, compromise or withdraw proceedings, and receive certified copies/refunds as permitted by law.

Executed on this ____ day of __________, 20__.
Signature of Client(s): ________________
Accepted by Advocate: ________________''',
  ),
  _CourtFormItem(
    title: 'Bail Bond (Form 45 / BNSS)',
    court: 'Criminal Courts · BNSS',
    format: 'PDF · 2 pages',
    category: 'Criminal',
    template: '''FORM NO. 45 — BOND AND BAIL-BOND AFTER ARREST UNDER A WARRANT
In the Court of the ________________________
Case / FIR No. __________ | Police Station: __________

I, ________________________ (Accused), having been brought before the Court and required to give security for my attendance, do bind myself to attend the said Court on every hearing date until the conclusion of the trial, and in case of default bind myself to forfeit to Government the sum of Rs. __________.

I, ________________________ (Surety), hereby declare myself surety for the above-named accused and bind myself to forfeit Rs. __________ in case of default.''',
  ),
  _CourtFormItem(
    title: 'Exemption from Personal Appearance',
    court: 'BNSS s.228 / CrPC s.205',
    format: 'DOCX · 1 page',
    category: 'Criminal',
    template: '''IN THE COURT OF ________________________
CC / Case No. __________ of 20__

APPLICATION FOR EXEMPTION FROM PERSONAL APPEARANCE
MOST RESPECTFULLY SHOWETH:
1. That the above matter is fixed today for __________.
2. That the Applicant/Accused is unable to attend personally today due to __________.
3. That the Applicant undertakes not to dispute identity and is duly represented by Counsel today.

PRAYER: It is prayed that this Hon'ble Court be pleased to exempt the personal appearance of the Applicant for today only in the interest of justice.''',
  ),
  _CourtFormItem(
    title: 'Certified Copy Application',
    court: 'All Courts',
    format: 'PDF · 1 page',
    category: 'Court & Bar',
    template: '''IN THE COURT OF ________________________
APPLICATION FOR CERTIFIED COPY (URGENT / ORDINARY)
Case No.: __________ | Title: __________ v. __________
Date of Order / Judgment: __________

Kindly grant certified copy of:
[ ] Order / Judgment dated __________
[ ] Plaint / Charge-sheet / Exhibit __________

Applicant / Advocate Name: ________________________
Enrolment No.: __________ | Date: __________''',
  ),
  _CourtFormItem(
    title: 'Affidavit of Service',
    court: 'Civil Courts · CPC',
    format: 'DOCX · 1 page',
    category: 'Civil',
    template: '''IN THE COURT OF ________________________
Suit / Petition No. __________ of 20__

AFFIDAVIT OF SERVICE
I, ________________________, aged ____ years, residing at ________________________, do hereby solemnly affirm and state on oath as follows:
1. That I served notice/summons along with copy of plaint/application upon the Respondent by Speed Post / Courier / Hand Delivery on __________.
2. That the tracking report / postal receipt / acknowledgment card is annexed hereto as Exhibit A.

DEPONENT
Solemnly affirmed before me on this ____ day of __________, 20__.''',
  ),
  _CourtFormItem(
    title: 'Adjournment Application',
    court: 'Civil & Criminal Courts',
    format: 'DOCX · 1 page',
    category: 'Civil',
    template: '''IN THE COURT OF ________________________
Case No. __________ of 20__

APPLICATION FOR ADJOURNMENT
1. That the above matter is listed today for __________.
2. That for the bona fide reason that ________________________, the Applicant / Counsel seeks a short accommodation.
3. No prejudice will be caused to the opposite side.

PRAYER: Kindly adjourn the matter to any convenient date.''',
  ),
  _CourtFormItem(
    title: 'Bar Association Membership Renewal',
    court: 'Bar Association',
    format: 'PDF · 2 pages',
    category: 'Court & Bar',
    template: '''BAR ASSOCIATION MEMBERSHIP RENEWAL FORM
Name of Advocate: ________________________
State Bar Council Enrolment No.: __________
Year of Enrolment: __________ | Chamber / Office Address: ________________________
Mobile: __________ | Email: __________
Renewal Period: 20__ – 20__ | Receipt / UTR No.: __________''',
  ),
];
