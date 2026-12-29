import 'dart:async';

import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/court_data_service.dart';
import '../../data/api/notification_service.dart';
import 'court_widgets.dart';
import 'link_case.dart';

/// One court order: its text, the certified copy and the AI summary.
class CourtOrderScreen extends StatelessWidget {
  const CourtOrderScreen({super.key, required this.orderId, this.initial});
  final String orderId;

  /// The list item, so the heading shows at once.
  final CourtOrder? initial;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(),
        body: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [CourtDataGate(child: _OrderBody(orderId: orderId, initial: initial))]),
      );
}

class _OrderBody extends StatefulWidget {
  const _OrderBody({required this.orderId, this.initial});
  final String orderId;
  final CourtOrder? initial;
  @override
  State<_OrderBody> createState() => _OrderBodyState();
}

class _OrderBodyState extends State<_OrderBody> {
  CourtOrder? full;
  Object? error;
  bool opening = false;

  /// The copy is being prepared: seconds until it can be asked for again.
  int wait = 0;
  Timer? _tick;

  CourtOrder? get order => full ?? widget.initial;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (error != null) setState(() => error = null);
    try {
      final o = await CourtDataService.instance.order(widget.orderId);
      if (mounted) setState(() => full = o);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _openPdf() async {
    setState(() => opening = true);
    try {
      final p = await CourtDataService.instance.orderPdf(widget.orderId);
      if (mounted) await openExternal(context, p.url);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'COURT_ORDER_PREPARING') _countDown(e.retryAfter ?? 60);
      showApiError(context, e);
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  void _countDown(int seconds) {
    _tick?.cancel();
    setState(() => wait = seconds);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (wait <= 1) t.cancel();
      setState(() => wait--);
    });
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    if (o == null) return error == null ? const LoadingBlock() : ErrorBlock(error: error!, onRetry: _load);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PageHeading(o.title ?? o.kindLabel),
      const SizedBox(height: Space.sm),
      courtPad(Wrap(spacing: 6, runSpacing: 6, children: [
        Pill(o.kindLabel, tone: o.kind == 'judgment' ? Tone.navy : Tone.neutral),
        if (o.date != null) Pill(courtDate(o.date!), icon: LucideIcons.calendar),
      ])),
      const SizedBox(height: Space.sm),
      courtPad(SourceLabel(courtSourceLabel, detail: o.cnr.isEmpty ? null : 'CNR ${o.cnr}')),
      const SizedBox(height: Space.md),
      courtPad(AppButton(
        opening ? 'Getting the copy…' : (wait > 0 ? 'Being prepared · try again in $wait s' : 'Certified copy'),
        icon: LucideIcons.fileCheck,
        onTap: opening || wait > 0 ? null : _openPdf,
      )),
      const SizedBox(height: Space.xs),
      courtPad(SourceLabel(o.pdfLabel, detail: o.pdfSizeBytes == null ? null : Fmt.bytes(o.pdfSizeBytes!), icon: LucideIcons.fileCheck)),
      const SizedBox(height: Space.md),
      _AiSummary(orderId: widget.orderId),
      const SectionHeader('Order text'),
      if (error != null)
        ErrorBlock(error: error!, onRetry: _load)
      else if (full == null)
        const LoadingBlock()
      else if (full!.text == null)
        const EmptyBlock('The court hasn\'t published the text of this order', icon: LucideIcons.fileText, detail: 'Open the certified copy to read it.')
      else
        courtPad(MarkdownText(full!.text!)),
      if (full?.caseId != null) ...[
        const SizedBox(height: Space.lg),
        courtPad(AppButton('Open case', tone: ButtonTone.secondary, icon: LucideIcons.briefcase, onTap: () => openLinkedCase(context, full!.caseId!))),
      ],
    ]);
  }
}

/// 17-8. Hidden while the server has AI summaries switched off.
class _AiSummary extends StatefulWidget {
  const _AiSummary({required this.orderId});
  final String orderId;
  @override
  State<_AiSummary> createState() => _AiSummaryState();
}

class _AiSummaryState extends State<_AiSummary> {
  OrderAiSummary? s;
  bool checked = false;
  bool busy = false;
  StreamSubscription<void>? _push;
  Timer? _poll;
  int _polls = 0;

  @override
  void initState() {
    super.initState();
    _check();
    // `court.order_ai_ready` arrives as a push or over the socket.
    _push = NotificationService.instance.incoming.listen((_) {
      if (s?.pending ?? false) _check();
    });
  }

  @override
  void dispose() {
    _push?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  void _set(OrderAiSummary x) {
    setState(() => s = x);
    _poll?.cancel();
    // In case the push doesn't arrive: a free look every 20 s, for 5 minutes.
    if (x.pending && _polls++ < 15) _poll = Timer(const Duration(seconds: 20), _check);
  }

  Future<void> _check() async {
    try {
      final x = await CourtDataService.instance.aiSummary(widget.orderId);
      if (mounted) _set(x);
    } catch (_) {
      // The button still works; asking shows what is wrong.
    } finally {
      if (mounted) setState(() => checked = true);
    }
  }

  Future<void> _ask() async {
    setState(() => busy = true);
    try {
      final x = await CourtDataService.instance.askAiSummary(widget.orderId);
      _polls = 0;
      if (mounted) _set(x);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: CourtDataService.instance,
        builder: (context, _) {
          if (!checked || CourtDataService.instance.isOff(CourtFeature.aiSummary)) return const SizedBox.shrink();
          final x = s;
          if (x == null || x.status == 'none') {
            return courtPad(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AppButton(busy ? 'Asking…' : 'AI summary', icon: LucideIcons.sparkles, tone: ButtonTone.secondary, onTap: busy ? null : _ask),
              const SizedBox(height: Space.xs),
              const SourceLabel(orderAiLabel, icon: LucideIcons.triangleAlert),
            ]));
          }
          return courtPad(AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(LucideIcons.sparkles, size: 16, color: AppColors.navy),
                const SizedBox(width: 8),
                Expanded(child: Text('AI summary', style: AppText.titleSm)),
                if (x.pending) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.navy)),
              ]),
              const SizedBox(height: 8),
              WarningBox(x.label),
              const SizedBox(height: Space.sm),
              if (x.pending)
                Text('Being made. It can take a few minutes; you get a notification when it is ready.', style: AppText.bodySm)
              else if (x.ready)
                ..._summary(x)
              else ...[
                Text('The summary couldn\'t be made.', style: AppText.bodySm),
                const SizedBox(height: Space.sm),
                AppButton(busy ? 'Asking…' : 'Try again', compact: true, tone: ButtonTone.secondary, icon: LucideIcons.rotateCw, onTap: busy ? null : _ask),
              ],
            ]),
          ));
        },
      );

  List<Widget> _summary(OrderAiSummary x) {
    List<Widget> part(String title, String? text) => text == null
        ? const []
        : [Text(title, style: AppText.label.copyWith(color: AppColors.ink2)), const SizedBox(height: 4), Text(text, style: AppText.body.copyWith(color: AppColors.ink)), const SizedBox(height: Space.sm)];
    return [
      ...part('Summary', x.executive),
      ...part('In plain words', x.plain),
      ...part('Kind of order', x.orderNature),
      ...part('Outcome', x.outcome),
      if (x.directions.isNotEmpty) ...part('Directions', [for (final d in x.directions) '• $d'].join('\n')),
      ...part('Next date', x.nextHearingDate == null ? null : courtDate(x.nextHearingDate!)),
      if (x.judges.isNotEmpty) ...part('Judges', x.judges.join(', ')),
      if (x.statutes.isNotEmpty) ...part('Acts and sections', [for (final (act, section) in x.statutes) [?act, ?section].join(' ')].join('\n')),
    ];
  }
}
