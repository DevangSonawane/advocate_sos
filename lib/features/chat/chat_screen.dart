import '../../core/ui.dart';
import '../../data/mock.dart';
import '../../data/models.dart';

class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key, this.showBack = true, this.threads});
  final bool showBack;
  final List<ChatThread>? threads;

  @override
  Widget build(BuildContext context) {
    final list = threads ?? Mock.threads;
    final body = ListView(
      padding: const EdgeInsets.only(bottom: Space.dock),
      children: [
        PageHeading('Messages', padding: EdgeInsets.fromLTRB(Space.gutter, showBack ? Space.xs : Space.sm, Space.gutter, 0)),
        const SizedBox(height: Space.md),
        const Padding(padding: EdgeInsets.symmetric(horizontal: Space.gutter), child: SearchField(hint: 'Search people and groups')),
        const SizedBox(height: Space.sm),
        for (var i = 0; i < list.length; i++) ...[
          if (i > 0) const Hairline(indent: 84),
          _ThreadRow(t: list[i]),
        ],
      ],
    );
    if (!showBack) return SafeArea(bottom: false, child: body);
    return Scaffold(appBar: TopBar(actions: [CircleIconButton(LucideIcons.squarePen, onTap: () {})]), body: body);
  }
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.t});
  final ChatThread t;
  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => push(context, ChatScreen(thread: t)),
      scale: 0.99,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: 12),
        child: Row(children: [
          if (t.sos)
            const IconTile(LucideIcons.siren, size: 50, radius: 25, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood)
          else if (t.group)
            const IconTile(LucideIcons.users, size: 50, radius: 25, bg: AppColors.navySoft, fg: AppColors.navy)
          else
            Avatar(t.name, size: 50, verified: t.name.startsWith('Adv.')),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(t.name, style: AppText.titleSm, overflow: TextOverflow.ellipsis)),
                Text(t.time, style: AppText.caption.copyWith(color: t.unread > 0 ? AppColors.navy : AppColors.ink3)),
              ]),
              const SizedBox(height: 3),
              Row(children: [
                Expanded(
                  child: Text(t.last, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodySm.copyWith(color: t.unread > 0 ? AppColors.ink : AppColors.ink3)),
                ),
                if (t.unread > 0)
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
                    child: Text('${t.unread}', style: AppText.caption.copyWith(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, required this.thread});
  final ChatThread thread;

  @override
  Widget build(BuildContext context) {
    final msgs = thread.sos ? Mock.sosMessages : Mock.clientMessages;
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          decoration: const BoxDecoration(color: AppColors.paper, border: Border(bottom: BorderSide(color: AppColors.line))),
          child: SizedBox(
            height: 64,
            child: Row(children: [
              const SizedBox(width: 12),
              CircleIconButton(LucideIcons.chevronLeft, onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              if (thread.sos)
                const IconTile(LucideIcons.siren, size: 38, radius: 19, bg: AppColors.oxbloodSoft, fg: AppColors.oxblood)
              else if (thread.group)
                const IconTile(LucideIcons.users, size: 38, radius: 19, bg: AppColors.navySoft, fg: AppColors.navy)
              else
                Avatar(thread.name, size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(thread.name, style: AppText.titleSm, overflow: TextOverflow.ellipsis),
                  Text(thread.subtitle ?? 'Online', style: AppText.caption),
                ]),
              ),
              CircleIconButton(LucideIcons.phone, filled: false, onTap: () {}),
              const SizedBox(width: 8),
            ]),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.md),
        children: [
          Center(child: Padding(padding: const EdgeInsets.only(bottom: Space.md), child: Text(thread.sos ? '12 December' : 'Today', style: AppText.caption))),
          for (var i = 0; i < msgs.length; i++) _Bubble(m: msgs[i], showAuthor: thread.group && !msgs[i].me && (i == 0 || msgs[i - 1].author != msgs[i].author)),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(color: AppColors.paper, border: Border(top: BorderSide(color: AppColors.line))),
        padding: EdgeInsets.fromLTRB(12, 10, 12, 10 + MediaQuery.paddingOf(context).bottom),
        child: Row(children: [
          CircleIconButton(LucideIcons.plus, onTap: () {}),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(Radii.pill), border: Border.all(color: AppColors.line)),
              child: Text('Message', style: AppText.body.copyWith(color: AppColors.ink4)),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 42,
            height: 42,
            decoration: const BoxDecoration(color: AppColors.navy, shape: BoxShape.circle),
            child: const Icon(LucideIcons.mic, size: 18, color: Colors.white),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.showAuthor});
  final Message m;
  final bool showAuthor;

  @override
  Widget build(BuildContext context) {
    if (m.kind == 'system') {
      return Center(
        child: Container(
          margin: const EdgeInsets.only(bottom: Space.md),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: AppColors.oxbloodSoft, borderRadius: BorderRadius.circular(Radii.pill)),
          child: Text(m.text, style: AppText.caption.copyWith(color: AppColors.oxblood, fontWeight: FontWeight.w600)),
        ),
      );
    }
    final fg = m.me ? Colors.white : AppColors.ink;
    Widget content;
    switch (m.kind) {
      case 'voice':
        content = Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(LucideIcons.play, size: 16, color: fg),
          const SizedBox(width: 8),
          for (var i = 0; i < 22; i++)
            Container(
              width: 2.5,
              height: 6.0 + (i * 7 % 13),
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(color: fg.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(2)),
            ),
          const SizedBox(width: 8),
          Text('0:24', style: AppText.caption.copyWith(color: fg.withValues(alpha: 0.8))),
        ]);
      case 'location':
        content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: const SizedBox(width: 210, height: 110, child: MapView(center: Offset(0.5, 0.55))),
          ),
          const SizedBox(height: 8),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(LucideIcons.navigation, size: 13, color: fg),
            const SizedBox(width: 6),
            Text('Live location · Shivajinagar PS', style: AppText.caption.copyWith(color: fg)),
          ]),
        ]);
      case 'file':
        content = Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Icon(LucideIcons.fileText, size: 17, color: fg),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.text, style: AppText.label.copyWith(color: fg)),
            Text('PDF · 14 pages', style: AppText.caption.copyWith(color: fg.withValues(alpha: 0.7))),
          ]),
        ]);
      default:
        content = Text(m.text, style: AppText.body.copyWith(color: fg, height: 1.4));
    }

    return Align(
      alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: m.me ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          if (showAuthor) Padding(padding: const EdgeInsets.only(left: 12, bottom: 4, top: 6), child: Text(m.author!, style: AppText.caption.copyWith(color: AppColors.navy, fontWeight: FontWeight.w600))),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.74),
            child: Container(
              padding: EdgeInsets.all(m.kind == 'location' ? 6 : 12),
              decoration: BoxDecoration(
                color: m.me ? AppColors.navy : AppColors.surface,
                border: m.me ? null : Border.all(color: AppColors.line),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft: Radius.circular(m.me ? 18 : 6),
                  bottomRight: Radius.circular(m.me ? 6 : 18),
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                content,
                const SizedBox(height: 4),
                Text(m.time, style: AppText.caption.copyWith(fontSize: 10.5, color: m.me ? Colors.white60 : AppColors.ink4)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
