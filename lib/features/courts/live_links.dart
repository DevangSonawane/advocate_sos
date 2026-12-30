import '../../core/ui.dart';
import '../../data/api/court_service.dart';

/// "Live" mark for a court with live links. Not tappable.
class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key});
  @override
  Widget build(BuildContext context) => const Pill('Live', tone: Tone.red, icon: LucideIcons.tv);
}

/// The Live button on a court: opens its links, with no extra call. Show it
/// only when `court.isLive`.
class LiveButton extends StatelessWidget {
  const LiveButton(this.court, {super.key});
  final Court court;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Pressable(
          onTap: () => showLiveLinks(context, court),
          // Room around the pill for a finger.
          child: const Padding(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 10), child: LiveBadge()),
        ),
      );
}

/// A court's live links as a sheet.
Future<void> showLiveLinks(BuildContext context, Court court) => showAppSheet<void>(
      context,
      title: court.name,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
        child: LiveLinkSections(court),
      ),
    );

/// "Official link from …", then Watch live, Join hearing (VC) and Live case
/// status, always in that order; a section with no link is hidden.
class LiveLinkSections extends StatelessWidget {
  const LiveLinkSections(this.court, {super.key});
  final Court court;

  static IconData _icon(String type, CourtLiveLink l) => switch (type) {
        'vc_link' => LucideIcons.video,
        'display_board' => LucideIcons.monitor,
        _ => l.platform == 'youtube' ? LucideIcons.circlePlay : LucideIcons.radio,
      };

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: Icon(LucideIcons.shieldCheck, size: 13, color: AppColors.ink3)),
          const SizedBox(width: 6),
          Expanded(child: Text('Official link from ${court.name}', style: AppText.caption)),
        ]),
        for (final (type, links) in court.liveStreams.sections) ...[
          const SizedBox(height: Space.md),
          Text(courtLiveTypes[type]!, style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: Space.xs),
          GroupedList(margin: EdgeInsets.zero, inset: 68, children: [
            for (final l in links)
              ListRow(
                leading: IconTile(_icon(type, l)),
                title: l.title,
                subtitle: [l.source, ?l.note].join('\n'),
                trailing: const Icon(LucideIcons.externalLink, size: 16, color: AppColors.ink3),
                // Outside the app: YouTube links open the YouTube app.
                onTap: () => openExternal(context, l.url),
              ),
          ]),
        ],
      ]);
}
