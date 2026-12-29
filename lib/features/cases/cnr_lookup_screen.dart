import '../../core/ui.dart';
import '../courtdata/court_widgets.dart';
import '../courtdata/find_cases.dart';
import '../courtdata/link_case.dart';
import 'case_form_screen.dart';

/// Add a case from court (M17): by its CNR, or find my cases by advocate or
/// party name.
class CnrLookupScreen extends StatefulWidget {
  const CnrLookupScreen({super.key, this.initialTab = 0});

  /// 0 by CNR, 1 find my cases
  final int initialTab;
  @override
  State<CnrLookupScreen> createState() => _CnrLookupScreenState();
}

class _CnrLookupScreenState extends State<CnrLookupScreen> {
  late int tab = widget.initialTab;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: ListView(
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            const PageHeading('Add case from court'),
            const SizedBox(height: Space.md),
            courtPad(Segmented(items: const ['By CNR', 'Find my cases'], index: tab, onChanged: (i) => setState(() => tab = i))),
            const SizedBox(height: Space.md),
            CourtDataGate(
              child: tab == 0
                  ? Column(children: [
                      CnrForm(onLinked: (id) => openLinkedCase(context, id)),
                      const SizedBox(height: Space.md),
                      courtPad(const NoteBox('The CNR is printed on court orders, notices and the eCourts site.')),
                    ])
                  : const FindCasesForm(),
            ),
            const SizedBox(height: Space.md),
            courtPad(AppButton('Add a case by hand', icon: LucideIcons.pencil, tone: ButtonTone.ghost, onTap: () => push(context, const CaseFormScreen(), fullscreen: true))),
          ],
        ),
      );
}
