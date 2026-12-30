import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api/pager.dart';
import '../../services/realtime_service.dart';
import '../theme/tokens.dart';
import 'api_ui.dart';
import 'scaffolds.dart';

import 'dart:async';

/// A pull-to-refresh list over a [Pager]: loads more near the end and shows
/// the loading, error and empty states. [header] scrolls with the list.
class PagedList<T> extends StatelessWidget {
  const PagedList({
    super.key,
    required this.pager,
    required this.builder,
    required this.empty,
    this.emptyIcon = LucideIcons.inbox,
    this.emptyDetail,
    this.header = const [],
    this.footer = const [],
    this.onRefresh,
    this.fullWidth = false,
    this.bottom,
  });
  final Pager<T> pager;
  final Widget Function(BuildContext context, T item) builder;
  final String empty;
  final IconData emptyIcon;
  final String? emptyDetail;
  final List<Widget> header;
  final List<Widget> footer;

  /// Before the pager reloads (e.g. a summary in the header).
  final Future<void> Function()? onRefresh;

  /// Rows bring their own padding (cards get the page gutter otherwise).
  final bool fullWidth;
  final double? bottom;

  Future<void> _refresh() async {
    await Future.wait([pager.load(reset: true), if (onRefresh != null) onRefresh!()]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: pager,
        builder: (context, _) => RefreshIndicator(
          onRefresh: _refresh,
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400) pager.more();
              return false;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: bottom ?? pageBottom(context)),
              children: [
                ...header,
                if (pager.items.isEmpty && pager.error != null)
                  ErrorBlock(error: pager.error!, onRetry: () => pager.load(reset: true))
                else if (pager.items.isEmpty && (pager.loading || !pager.loaded))
                  const LoadingBlock()
                else if (pager.items.isEmpty)
                  EmptyBlock(empty, icon: emptyIcon, detail: emptyDetail)
                else
                  for (final i in pager.items) fullWidth ? builder(context, i) : Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: builder(context, i)),
                if (pager.items.isNotEmpty && pager.loading) const LoadingBlock(),
                if (pager.items.isNotEmpty && pager.error != null) ErrorBlock(error: pager.error!, onRetry: pager.load),
                ...footer,
              ],
            ),
          ),
        ),
      );
}

/// Refreshes a screen on live socket events. Events say only what changed
/// and missed ones aren't replayed, so `connect` should refetch too.
mixin LiveRefresh<W extends StatefulWidget> on State<W> {
  StreamSubscription<SocketEvent>? _live;

  void listenLive(Set<String> names, void Function(SocketEvent e) onEvent) {
    _live?.cancel();
    _live = RealtimeService.instance.events.listen((e) {
      if (mounted && names.contains(e.name)) onEvent(e);
    });
  }

  Timer? _poll;

  /// For lists the server sends no event for: asks again every [every] while
  /// this screen is the one on show.
  void pollLive(Duration every, VoidCallback onTime) {
    _poll?.cancel();
    _poll = Timer.periodic(every, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (mounted && (state == null || state == AppLifecycleState.resumed) && (ModalRoute.of(context)?.isCurrent ?? true)) onTime();
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}
