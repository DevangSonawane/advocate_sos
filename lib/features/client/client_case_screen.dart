import '../../core/media/open_file.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart' show caseTypeLabel;
import '../../data/api/client_case_service.dart';
import '../../data/api/pager.dart';
import '../chat/chat_screen.dart';
import 'advocate_profile_screen.dart';

/// Navy card with a date tile, used for the next hearing.
class HearingHero extends StatelessWidget {
  const HearingHero({super.key, required this.date, required this.title, this.sub});

  /// `YYYY-MM-DD`
  final String date;
  final String title;
  final String? sub;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.navy,
          borderRadius: BorderRadius.circular(22),
          image: const DecorationImage(image: AssetImage('assets/images/welcome_bg.jpg'), fit: BoxFit.cover),
          boxShadow: [BoxShadow(color: AppColors.navyDeep.withValues(alpha: 0.22), blurRadius: 22, offset: const Offset(0, 10))],
        ),
        child: Row(children: [
          Container(
            width: 52,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text(Fmt.date(date).split(' ')[1].toUpperCase(), style: AppText.overline.copyWith(color: AppColors.oxblood, fontSize: 9.5)),
              const SizedBox(height: 2),
              Text('${Fmt.day(date).day}', style: AppText.h2.copyWith(fontSize: 21, height: 1, color: AppColors.navyDeep)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Next hearing · ${Fmt.relative(date)}', style: AppText.caption.copyWith(color: const Color(0xFFE6CD98), fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(title, style: AppText.titleSm.copyWith(color: Colors.white)),
              if (sub != null && sub!.isNotEmpty) ...[const SizedBox(height: 2), Text(sub!, style: AppText.caption.copyWith(color: Colors.white70))],
            ]),
          ),
        ]),
      );
}

class ClientCaseCard extends StatelessWidget {
  const ClientCaseCard({super.key, required this.c, this.onTap});
  final ClientCase c;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (c.caseType != null) Pill(caseTypeLabel(c.caseType!), tone: Tone.navy),
            if (c.disposed) const Pill('Closed') else if (c.stage != null) Pill(c.stage!),
          ]),
          const SizedBox(height: 10),
          Text(c.title, style: AppText.title),
          const SizedBox(height: 3),
          Text([?c.caseNo, ?c.court].join(' · '), style: AppText.caption),
          if (c.nextHearingOn != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              const Icon(LucideIcons.calendar, size: 14, color: AppColors.navy),
              const SizedBox(width: 6),
              Text('Next hearing · ${Fmt.relative(c.nextHearingOn!)}', style: AppText.label.copyWith(color: AppColors.navy)),
            ]),
          ],
          if (c.advocate != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Avatar(c.advocate!.name, size: 24, photoUrl: c.advocate!.photoUrl),
              const SizedBox(width: 8),
              Expanded(child: Text(c.advocate!.name, style: AppText.bodySm, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
          ],
        ]),
      );
}

class ClientDocRow extends StatelessWidget {
  const ClientDocRow({super.key, required this.d});
  final ClientDocument d;
  @override
  Widget build(BuildContext context) => ListRow(
        leading: IconTile(d.kind == 'image' ? LucideIcons.image : LucideIcons.fileText, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood),
        title: d.name,
        subtitle: [
          if (d.pages != null) '${d.pages} ${d.pages == 1 ? 'page' : 'pages'}',
          if (d.sizeBytes > 0) Fmt.bytes(d.sizeBytes),
          if (d.createdAt != null) Fmt.date(Fmt.ymd(Fmt.toIst(d.createdAt!))),
        ].join(' · '),
        onTap: () => openStoredFile(context, d.fileId),
      );
}

/// My cases: active and closed (`GET /v1/client/cases`).
class ClientCasesScreen extends StatefulWidget {
  const ClientCasesScreen({super.key});
  @override
  State<ClientCasesScreen> createState() => _ClientCasesScreenState();
}

class _ClientCasesScreenState extends State<ClientCasesScreen> with LiveRefresh {
  int tab = 0;
  late final pager = Pager<ClientCase>((c) => ClientCaseService.instance.cases(status: const ['active', 'disposed'][tab], cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
    listenLive(const {'notification:new'}, (_) => pager.load(reset: true));
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<ClientCase>(
          pager: pager,
          empty: tab == 0 ? 'No cases shared with you' : 'No closed cases',
          emptyIcon: LucideIcons.briefcase,
          emptyDetail: tab == 0 ? 'When your advocate shares your case, it appears here.' : null,
          header: [
            const PageHeading('My cases'),
            const SizedBox(height: Space.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Segmented(
                items: const ['Active', 'Closed'],
                index: tab,
                onChanged: (i) {
                  setState(() => tab = i);
                  pager.load(reset: true);
                },
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          builder: (context, c) => ClientCaseCard(c: c, onTap: () => openClientCase(context, c.id, onGone: () => pager.replaceWhere((x) => x.id == c.id, (_) => null))),
        ),
      );
}

/// Opens a case; [onGone] when it is no longer shared (drop it from the list).
Future<void> openClientCase(BuildContext context, String id, {required VoidCallback onGone, int tab = 0}) async {
  if (await push<bool>(context, ClientCaseScreen(caseId: id, initialTab: tab)) == true) onGone();
}

/// Every document shared with me (`GET /v1/client/documents`).
class ClientDocumentsScreen extends StatefulWidget {
  const ClientDocumentsScreen({super.key});
  @override
  State<ClientDocumentsScreen> createState() => _ClientDocumentsScreenState();
}

class _ClientDocumentsScreenState extends State<ClientDocumentsScreen> {
  late final pager = Pager<ClientDocument>((c) => ClientCaseService.instance.documents(cursor: c));

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: PagedList<ClientDocument>(
          pager: pager,
          fullWidth: true,
          empty: 'No documents shared yet',
          emptyIcon: LucideIcons.fileText,
          header: const [PageHeading('Shared documents'), SizedBox(height: Space.sm)],
          builder: (context, d) => ClientDocRow(d: d),
        ),
      );
}

/// A case my advocate shares with me. Only what they share is sent: never
/// internal notes, private documents or unshared fees. Pops `true` when the
/// case is gone (404) or I left it.
class ClientCaseScreen extends StatefulWidget {
  const ClientCaseScreen({super.key, required this.caseId, this.initialTab = 0});
  final String caseId;
  final int initialTab;
  @override
  State<ClientCaseScreen> createState() => _ClientCaseScreenState();
}

class _ClientCaseScreenState extends State<ClientCaseScreen> {
  late int tab = widget.initialTab;
  ClientCase? c;
  String? chatId;
  Object? error;
  late final docs = Pager<ClientDocument>((x) => ClientCaseService.instance.documents(caseId: widget.caseId, cursor: x));

  @override
  void initState() {
    super.initState();
    _load();
    docs.load(reset: true);
  }

  @override
  void dispose() {
    docs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await ClientCaseService.instance.get(widget.caseId);
      if (!mounted) return;
      setState(() => c = r);
      _findChat(r.advocate?.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 404) {
        showToast(context, 'This case isn\'t shared with you any more.', icon: LucideIcons.info);
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => error = e);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  /// The case has no chat id; the home lists my advocates with theirs.
  Future<void> _findChat(String? advocateId) async {
    if (advocateId == null) return;
    try {
      final h = await ClientCaseService.instance.home();
      final id = h.advocates.where((a) => a.id == advocateId).firstOrNull?.chatThreadId;
      if (mounted) setState(() => chatId = id);
    } catch (_) {}
  }

  Future<void> _leave() async {
    final ok = await confirm(
      context,
      title: 'Leave this case?',
      message: 'You won\'t see it in the app any more. Your advocate keeps the case. To get it back you need a new consultation.',
      action: 'Leave case',
    );
    if (!ok || !mounted) return;
    try {
      await ClientCaseService.instance.leave(widget.caseId);
      if (!mounted) return;
      showToast(context, 'You left the case.');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  static Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: w);

  @override
  Widget build(BuildContext context) {
    final x = c;
    if (x == null) return Scaffold(appBar: const TopBar(), body: error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock());
    final tabs = ['Status', 'Hearings', 'Notes', if (x.fees != null) 'Fees', 'Documents'];
    final at = tab.clamp(0, tabs.length - 1);
    final next = x.nextHearingOn == null ? null : x.hearings.where((h) => h.date == x.nextHearingOn).firstOrNull;
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.logOut, onTap: _leave)]),
      body: RefreshIndicator(
        onRefresh: () => Future.wait([_load(), docs.load(reset: true)]),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(bottom: pageBottom(context)),
          children: [
            _pad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: Space.xs),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (x.caseType != null) Pill(caseTypeLabel(x.caseType!), tone: Tone.navy),
                if (x.disposed) const Pill('Closed') else if (x.stage != null) Pill(x.stage!),
              ]),
              const SizedBox(height: 14),
              Text(x.title, style: AppText.h1.copyWith(fontSize: 28)),
              const SizedBox(height: 8),
              Text([?x.caseNo, ?x.court].join(' · '), style: AppText.body),
            ])),
            if (x.nextHearingOn != null) ...[
              const SizedBox(height: Space.lg),
              _pad(HearingHero(date: x.nextHearingOn!, title: next?.purpose ?? 'Listed', sub: [?x.court, ?(next?.courtroom ?? x.courtroom)].join(' · '))),
            ],
            const SizedBox(height: Space.md),
            UnderlineTabs(items: tabs, index: at, onChanged: (i) => setState(() => tab = i)),
            const SizedBox(height: Space.md),
            ...switch (tabs[at]) {
              'Status' => _status(x),
              'Hearings' => _hearings(x),
              'Notes' => _notes(x),
              'Fees' => _fees(x.fees!),
              _ => [_documents()],
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _status(ClientCase x) => [
        if (x.advocate case final a?)
          _pad(AppCard(
            onTap: () => push(context, AdvocateProfileScreen(advocateId: a.id)),
            child: Row(children: [
              Avatar(a.name, size: 46, photoUrl: a.photoUrl, verified: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.name, style: AppText.titleSm), Text('Your advocate', style: AppText.caption)])),
              if (chatId != null) CircleIconButton(LucideIcons.messageCircle, onTap: () => push(context, ChatScreen(threadId: chatId!, title: a.name))),
            ]),
          )),
        const SizedBox(height: Space.sm),
        _pad(AppCard(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
          child: Column(children: [
            if (x.court != null) KeyValue('Court', [x.court!, ?x.courtroom].join(' · ')),
            if (x.judge != null) KeyValue('Judge', x.judge!),
            if (x.opponent != null) KeyValue('Opposite party', x.opponent!),
            if (x.caseNo != null) KeyValue('Case no.', x.caseNo!),
            if (x.cnr != null) KeyValue('CNR', x.cnr!),
            if (x.filedOn != null) KeyValue('Filed on', Fmt.date(x.filedOn!)),
            KeyValue('Documents', '${x.documentCount}'),
          ]),
        )),
        const SizedBox(height: Space.md),
        _pad(const NoteBox('You see what your advocate shares with you.', icon: LucideIcons.lock)),
      ];

  List<Widget> _hearings(ClientCase x) {
    if (x.hearings.isEmpty) return [const EmptyBlock('No hearings yet', icon: LucideIcons.calendar)];
    final today = Fmt.ymd(Fmt.todayIst());
    return [
      for (final h in x.hearings)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
          child: AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(Fmt.dateLong(h.date), style: AppText.label)),
                if (h.outcome == null && h.date.compareTo(today) >= 0) const Pill('Upcoming', tone: Tone.navy),
              ]),
              if (h.purpose != null) ...[const SizedBox(height: 4), Text(h.purpose!, style: AppText.bodySm.copyWith(color: AppColors.ink))],
              if (h.courtroom != null || h.itemNo != null) ...[const SizedBox(height: 4), Text([?h.courtroom, if (h.itemNo != null) 'Item ${h.itemNo}'].join(' · '), style: AppText.caption)],
              if (h.outcome != null) ...[const SizedBox(height: 4), Text(h.outcome!, style: AppText.caption)],
            ]),
          ),
        ),
    ];
  }

  List<Widget> _notes(ClientCase x) => x.notes.isEmpty
      ? [const EmptyBlock('No notes shared yet', icon: LucideIcons.notebookPen)]
      : [
          for (final n in x.notes)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
              child: AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text([?n.author, if (n.createdAt != null) Fmt.when(n.createdAt!)].join(' · '), style: AppText.caption),
                  const SizedBox(height: 6),
                  Text(n.body, style: AppText.body.copyWith(color: AppColors.ink)),
                ]),
              ),
            ),
        ];

  List<Widget> _fees(ClientFees f) => [
        _pad(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Fmt.rupees(f.receivedPaise), style: AppText.numeral(28)),
            const SizedBox(height: 2),
            Text('paid of ${Fmt.rupees(f.totalPaise)}', style: AppText.caption),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: f.totalPaise == 0 ? 0 : (f.receivedPaise / f.totalPaise).clamp(0, 1), minHeight: 6, color: AppColors.green, backgroundColor: AppColors.surfaceSunk),
            ),
          ]),
        )),
        const SizedBox(height: Space.sm),
        if (f.items.isNotEmpty)
          GroupedList(children: [
            for (final i in f.items)
              ListRow(
                title: i.label,
                subtitle: Fmt.date(i.date),
                trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(Fmt.rupees(i.amountPaise), style: AppText.titleSm),
                  const SizedBox(height: 3),
                  i.received ? const Pill('Paid', tone: Tone.green) : const Pill('Due', tone: Tone.amber),
                ]),
              ),
          ]),
      ];

  Widget _documents() => ListenableBuilder(
        listenable: docs,
        builder: (context, _) {
          if (docs.items.isEmpty) {
            if (docs.error != null) return ErrorBlock(error: docs.error!, onRetry: () => docs.load(reset: true));
            if (!docs.loaded) return const LoadingBlock();
            return const EmptyBlock('No documents shared yet', icon: LucideIcons.fileText);
          }
          return Column(children: [
            GroupedList(inset: 68, children: [for (final d in docs.items) ClientDocRow(d: d)]),
            if (docs.hasMore) Padding(padding: const EdgeInsets.all(Space.md), child: AppButton(docs.loading ? 'Loading…' : 'Show more', tone: ButtonTone.secondary, onTap: docs.loading ? null : docs.more)),
          ]);
        },
      );
}
