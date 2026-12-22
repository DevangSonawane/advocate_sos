import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Cards that move sideways by themselves, with dots below. Waits while a
/// finger is on it, and stays still when the phone asks for less motion.
class AutoCarousel extends StatefulWidget {
  const AutoCarousel({super.key, required this.count, required this.height, required this.builder, this.interval = const Duration(seconds: 4)});
  final int count;

  /// At normal text size; grows with larger system text.
  final double height;
  final IndexedWidgetBuilder builder;
  final Duration interval;
  @override
  State<AutoCarousel> createState() => _AutoCarouselState();
}

class _AutoCarouselState extends State<AutoCarousel> {
  final _controller = PageController(viewportFraction: 0.9);
  Timer? _timer;
  int _page = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.interval, (_) {
      if (!mounted || _dragging || widget.count <= 1 || !_controller.hasClients || MediaQuery.disableAnimationsOf(context)) return;
      _controller.animateToPage((_page + 1) % widget.count, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final at = _page < widget.count ? _page : 0;
    return Column(children: [
      SizedBox(
        height: widget.height + (MediaQuery.textScalerOf(context).scale(100) - 100).clamp(0, 200) * 1.2,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null) _dragging = true;
            if (n is ScrollEndNotification) _dragging = false;
            return false;
          },
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.count,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) => Padding(padding: const EdgeInsets.only(right: 10), child: widget.builder(context, i)),
          ),
        ),
      ),
      if (widget.count > 1) ...[
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < widget.count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: at == i ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(color: at == i ? AppColors.navy : AppColors.line, borderRadius: BorderRadius.circular(999)),
            ),
        ]),
      ],
    ]);
  }
}
