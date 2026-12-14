import '../../core/ui.dart';
import '../../data/mock.dart';
import 'case_detail_screen.dart' show DocRow;

class DocumentVaultScreen extends StatefulWidget {
  const DocumentVaultScreen({super.key});
  @override
  State<DocumentVaultScreen> createState() => _DocumentVaultScreenState();
}

class _DocumentVaultScreenState extends State<DocumentVaultScreen> {
  int filter = 0;

  @override
  Widget build(BuildContext context) {
    final docs = Mock.cases.expand((c) => c.docs).toList();
    const folders = [
      (LucideIcons.fileText, 'Pleadings', 14),
      (LucideIcons.gavel, 'Orders', 9),
      (LucideIcons.shieldCheck, 'Evidence', 11),
      (LucideIcons.receipt, 'Receipts', 4),
    ];
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.upload, onTap: () => showToast(context, 'Choose files to upload'))]),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        children: [
          const PageHeading('Document vault', subtitle: 'Encrypted storage. You choose what each client can see.'),
          const SizedBox(height: Space.lg),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('214 MB', style: AppText.numeral(24)),
                  const SizedBox(width: 6),
                  Text('of 5 GB used', style: AppText.caption),
                  const Spacer(),
                  const Pill('Encrypted', icon: LucideIcons.lock, tone: Tone.green),
                ]),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: const LinearProgressIndicator(value: 0.043, minHeight: 5, color: AppColors.navy, backgroundColor: AppColors.surfaceSunk),
                ),
              ]),
            ),
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              mainAxisSpacing: Space.sm,
              crossAxisSpacing: Space.sm,
              childAspectRatio: 1.55,
              children: [
                for (final f in folders)
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    onTap: () {},
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(f.$1, size: 18, color: AppColors.navy),
                      const Spacer(),
                      Text(f.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
                      Text('${f.$3} files', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                    ]),
                  ),
              ],
            ),
          ),
          const SectionHeader('Recent files', padding: EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm)),
          ChipRow(labels: const ['All', 'Shared with client', 'Evidence', 'Private'], selected: filter, onSelect: (i) => setState(() => filter = i)),
          const SizedBox(height: Space.md),
          for (final d in docs)
            Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: DocRow(d: d)),
        ],
      ),
    );
  }
}
