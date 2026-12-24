import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'api_ui.dart';

/// The Markdown body of a blog, in the app's type. HTML never runs; only
/// `https` links open and only `https` pictures load.
class MarkdownText extends StatelessWidget {
  const MarkdownText(this.source, {super.key});
  final String source;

  static bool _https(Uri? u) => u != null && u.scheme == 'https' && u.host.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final body = AppText.body.copyWith(color: AppColors.ink, fontSize: 15.5, height: 1.65);
    final sunk = BoxDecoration(color: AppColors.surfaceSunk, borderRadius: Radii.rMd);
    return MarkdownBody(
      data: source,
      onTapLink: (_, href, _) {
        if (href != null && _https(Uri.tryParse(href))) openExternal(context, href);
      },
      imageBuilder: (uri, _, alt) => _https(uri)
          ? ClipRRect(
              borderRadius: Radii.rMd,
              child: CachedNetworkImage(
                imageUrl: '$uri',
                fadeInDuration: const Duration(milliseconds: 150),
                errorWidget: (_, _, _) => Text(alt ?? '', style: AppText.caption),
              ),
            )
          : Text(alt ?? '', style: AppText.caption),
      styleSheet: MarkdownStyleSheet(
        textScaler: MediaQuery.textScalerOf(context),
        p: body,
        a: body.copyWith(color: AppColors.navy, decoration: TextDecoration.underline),
        strong: const TextStyle(fontWeight: FontWeight.w700),
        em: const TextStyle(fontStyle: FontStyle.italic),
        del: const TextStyle(decoration: TextDecoration.lineThrough),
        h1: AppText.h2,
        h2: AppText.h3,
        h3: AppText.titleSm,
        h4: AppText.titleSm,
        h5: AppText.titleSm,
        h6: AppText.titleSm,
        blockSpacing: Space.md,
        listIndent: 22,
        listBullet: body,
        blockquote: body.copyWith(color: AppColors.ink2, fontStyle: FontStyle.italic),
        blockquotePadding: const EdgeInsets.only(left: 14),
        blockquoteDecoration: const BoxDecoration(border: Border(left: BorderSide(color: AppColors.brass, width: 3))),
        code: AppText.mono.copyWith(color: AppColors.ink, backgroundColor: AppColors.surfaceSunk),
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: sunk,
        horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
        tableHead: AppText.label.copyWith(color: AppColors.ink),
        tableBody: AppText.bodySm.copyWith(color: AppColors.ink),
        tableBorder: TableBorder.all(color: AppColors.line),
        tableCellsPadding: const EdgeInsets.all(8),
        // Wide tables scroll sideways instead of squeezing their columns.
        tableColumnWidth: const IntrinsicColumnWidth(),
      ),
    );
  }
}
