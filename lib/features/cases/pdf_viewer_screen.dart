import '../../core/ui.dart';
import '../../data/models.dart';

/// Mock PDF viewer with an annotation toolbar.
class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({super.key, required this.doc});
  final CaseDoc doc;
  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  int tool = 1;
  static const tools = [
    (LucideIcons.mousePointer2, 'Select'),
    (LucideIcons.highlighter, 'Highlight'),
    (LucideIcons.underline, 'Underline'),
    (LucideIcons.penLine, 'Draw'),
    (LucideIcons.stickyNote, 'Note'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceSunk,
      appBar: TopBar(
        title: widget.doc.name,
        background: AppColors.surfaceSunk,
        actions: [CircleIconButton(LucideIcons.share, onTap: () => showAccessSheet(context, widget.doc))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.xs, Space.lg, 120),
        children: [
          Center(child: Text('Page 1 of ${widget.doc.pages}', style: AppText.caption)),
          const SizedBox(height: Space.sm),
          const _Page(),
          const SizedBox(height: Space.md),
          const _Page(second: true),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(18), boxShadow: Shadows.lifted),
          child: Row(
            children: [
              for (var i = 0; i < tools.length; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => tool = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 48,
                      decoration: BoxDecoration(color: i == tool ? Colors.white.withValues(alpha: 0.14) : Colors.transparent, borderRadius: BorderRadius.circular(13)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(tools[i].$1, size: 18, color: i == 1 && tool == 1 ? const Color(0xFFF2D06B) : Colors.white),
                          const SizedBox(height: 3),
                          Text(tools[i].$2, style: AppText.caption.copyWith(color: Colors.white70, fontSize: 10)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({this.second = false});
  final bool second;

  @override
  Widget build(BuildContext context) {
    final serif = AppText.body.copyWith(fontFamily: AppText.h3.fontFamily, color: AppColors.ink, fontSize: 12.5, height: 1.6);
    Widget hl(String t) => Container(
      color: const Color(0x66F2D06B),
      child: Text(t, style: serif),
    );
    // A page: laid out at A4 proportions and scaled to the screen.
    return AspectRatio(
      aspectRatio: 0.707,
      child: FittedBox(
        child: SizedBox(
          width: 360,
          height: 360 / 0.707,
          // A document's type doesn't follow the phone's text size.
          child: MediaQuery.withNoTextScaling(
            child: Container(
              padding: const EdgeInsets.fromLTRB(26, 30, 26, 22),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), boxShadow: Shadows.soft),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!second) ...[
                    Center(
                      child: Text(
                        'IN THE COURT OF THE ADDITIONAL SESSIONS JUDGE, PUNE',
                        textAlign: TextAlign.center,
                        style: serif.copyWith(fontWeight: FontWeight.w700, fontSize: 11.5),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: Text('Bail Application No. 1187 of 2025', style: serif.copyWith(fontStyle: FontStyle.italic)),
                    ),
                    const SizedBox(height: 14),
                    Text('Kunal Bhosale … Applicant', style: serif),
                    Text('versus', style: serif.copyWith(fontStyle: FontStyle.italic)),
                    Text('State of Maharashtra … Respondent', style: serif),
                    const SizedBox(height: 14),
                    Text('APPLICATION UNDER SECTION 483 OF THE BNSS, 2023', style: serif.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    Text('1. The applicant is a permanent resident of Pune and is employed with a reputed firm since 2019.', style: serif),
                    const SizedBox(height: 6),
                    hl('2. The applicant has no criminal antecedents and has cooperated fully with the investigation.'),
                    const SizedBox(height: 6),
                    Text('3. The offence alleged is not punishable with death or imprisonment for life, and the chargesheet has been filed.', style: serif),
                  ] else ...[
                    Text('4. The applicant undertakes to abide by any conditions this Hon\'ble Court may impose, including surrender of passport.', style: serif),
                    const SizedBox(height: 6),
                    hl('5. Continued detention would serve no purpose as the investigation is complete.'),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.brassSoft,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.brass.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(LucideIcons.stickyNote, size: 14, color: AppColors.brass),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text('Cite the default bail ruling (6 Dec) if APP raises custody point.', style: AppText.caption.copyWith(color: AppColors.ink2)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Text(second ? '2' : '1', style: serif.copyWith(color: AppColors.ink3)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Controlled sharing: who can see a document.
void showAccessSheet(BuildContext context, CaseDoc doc) {
  showAppSheet(
    context,
    title: 'Who can see this',
    subtitle: doc.name,
    child: _AccessPicker(initial: doc.access),
  );
}

class _AccessPicker extends StatefulWidget {
  const _AccessPicker({required this.initial});
  final DocAccess initial;
  @override
  State<_AccessPicker> createState() => _AccessPickerState();
}

class _AccessPickerState extends State<_AccessPicker> {
  late DocAccess v = widget.initial;
  bool colleague = false;

  @override
  Widget build(BuildContext context) {
    Widget opt(DocAccess a, IconData icon, String t, String sub) => ListRow(
      leading: IconTile(icon, size: 36),
      title: t,
      subtitle: sub,
      chevron: false,
      trailing: Icon(v == a ? LucideIcons.circleCheck : LucideIcons.circle, size: 20, color: v == a ? AppColors.navy : AppColors.ink4),
      onTap: () => setState(() => v = a),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GroupedList(
            inset: 64,
            children: [
              opt(DocAccess.private, LucideIcons.lock, 'Only me', 'Private to your diary'),
              opt(DocAccess.client, LucideIcons.eye, 'Client can view', 'Appears in the client app, view only'),
              opt(DocAccess.evidence, LucideIcons.shieldCheck, 'Evidence', 'Restricted; access is logged'),
            ],
          ),
          const SizedBox(height: Space.sm),
          GroupedList(
            children: [
              ListRow(
                title: 'Share with a colleague',
                subtitle: 'Time-limited link, expires in 7 days',
                trailing: AppSwitch(value: colleague, onChanged: (x) => setState(() => colleague = x)),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppButton(
              'Save',
              onTap: () {
                Navigator.of(context).pop();
                showToast(context, 'Access updated');
              },
            ),
          ),
        ],
      ),
    );
  }
}
