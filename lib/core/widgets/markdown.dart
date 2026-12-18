import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'api_ui.dart';

/// A small Markdown view for legal updates: headings, paragraphs, bold,
/// italic, code, lists, quotes, rules and links. HTML is shown as plain
/// text, never run; only `https` links open.
class MarkdownText extends StatefulWidget {
  const MarkdownText(this.source, {super.key});
  final String source;
  @override
  State<MarkdownText> createState() => _MarkdownTextState();
}

class _MarkdownTextState extends State<MarkdownText> {
  final _taps = <TapGestureRecognizer>[];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks(context));
  }

  TextStyle get _body => AppText.body.copyWith(color: AppColors.ink, fontSize: 15.5, height: 1.65);

  List<Widget> _blocks(BuildContext context) {
    final out = <Widget>[];
    final para = <String>[];
    void flush() {
      if (para.isEmpty) return;
      out.add(Padding(padding: const EdgeInsets.only(bottom: Space.md), child: _rich(context, para.join(' '), _body)));
      para.clear();
    }

    for (final raw in widget.source.replaceAll('\r\n', '\n').split('\n')) {
      final line = raw.trimRight();
      final t = line.trimLeft();
      if (t.isEmpty) {
        flush();
        continue;
      }
      final h = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(t);
      if (h != null) {
        flush();
        final level = h.group(1)!.length;
        out.add(Padding(padding: EdgeInsets.only(top: out.isEmpty ? 0 : Space.xs, bottom: Space.sm), child: _rich(context, h.group(2)!, level == 1 ? AppText.h2 : (level == 2 ? AppText.h3 : AppText.titleSm))));
        continue;
      }
      if (RegExp(r'^(-{3,}|\*{3,}|_{3,})$').hasMatch(t)) {
        flush();
        out.add(const Padding(padding: EdgeInsets.only(bottom: Space.md), child: Divider(height: 1)));
        continue;
      }
      final li = RegExp(r'^([-*+]|\d{1,3}[.)])\s+(.*)$').firstMatch(t);
      if (li != null) {
        flush();
        final mark = li.group(1)!;
        final numbered = RegExp(r'\d').hasMatch(mark);
        final indent = ((line.length - t.length) ~/ 2).clamp(0, 4) * 16.0;
        out.add(Padding(
          padding: EdgeInsets.only(left: indent, bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: numbered ? 26 : 18, child: Text(numbered ? mark.replaceAll(')', '.') : '•', style: _body)),
            Expanded(child: _rich(context, li.group(2)!, _body)),
          ]),
        ));
        continue;
      }
      if (t.startsWith('>')) {
        flush();
        out.add(Container(
          margin: const EdgeInsets.only(bottom: Space.md),
          padding: const EdgeInsets.only(left: 14),
          decoration: const BoxDecoration(border: Border(left: BorderSide(color: AppColors.brass, width: 3))),
          child: _rich(context, t.replaceFirst(RegExp(r'^>\s?'), ''), _body.copyWith(color: AppColors.ink2, fontStyle: FontStyle.italic)),
        ));
        continue;
      }
      para.add(t);
    }
    flush();
    return out;
  }

  static final _inline = RegExp(r'\[([^\]]+)\]\(([^)\s]+)\)|\*\*(.+?)\*\*|__(.+?)__|`([^`]+)`|\*([^*\s][^*]*)\*|(?<![A-Za-z0-9])_([^_]+)_(?![A-Za-z0-9])');

  Widget _rich(BuildContext context, String text, TextStyle style) => Text.rich(TextSpan(style: style, children: _spans(context, text, style)));

  List<InlineSpan> _spans(BuildContext context, String text, TextStyle style) {
    final out = <InlineSpan>[];
    var at = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > at) out.add(TextSpan(text: text.substring(at, m.start)));
      at = m.end;
      final url = m.group(2);
      if (url != null) {
        if (Uri.tryParse(url)?.scheme == 'https') {
          final tap = TapGestureRecognizer()..onTap = () => openExternal(context, url);
          _taps.add(tap);
          out.add(TextSpan(text: m.group(1), recognizer: tap, style: style.copyWith(color: AppColors.navy, decoration: TextDecoration.underline)));
        } else {
          out.add(TextSpan(text: m.group(1)));
        }
      } else if (m.group(3) ?? m.group(4) case final String b) {
        final s = style.copyWith(fontWeight: FontWeight.w700);
        out.add(TextSpan(style: s, children: _spans(context, b, s)));
      } else if (m.group(5) case final String c) {
        out.add(TextSpan(text: c, style: AppText.mono.copyWith(color: AppColors.ink, backgroundColor: AppColors.surfaceSunk)));
      } else if (m.group(6) ?? m.group(7) case final String i) {
        out.add(TextSpan(text: i, style: style.copyWith(fontStyle: FontStyle.italic)));
      }
    }
    if (at < text.length) out.add(TextSpan(text: text.substring(at)));
    return out;
  }
}
