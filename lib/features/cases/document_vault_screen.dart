import 'package:intl/intl.dart';

import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/case_service.dart';
import '../../data/api/file_service.dart';
import '../../data/api/pager.dart';
import 'pdf_viewer_screen.dart';

/// Document vault (`GET /v1/documents?folder=&access=`): folder tiles with
/// counts, storage used, and every document.
class DocumentVaultScreen extends StatefulWidget {
  const DocumentVaultScreen({super.key, this.title = 'Document vault'});
  final String title;
  @override
  State<DocumentVaultScreen> createState() => _DocumentVaultScreenState();
}

class _DocumentVaultScreenState extends State<DocumentVaultScreen> {
  static const accessFilters = [null, 'client', 'evidence', 'private'];
  int access = 0;
  String? folder;
  DocumentList? head;
  late final docs = Pager<CaseDocument>((cursor) async {
    final l = await CaseService.instance.documents(folder: folder, access: accessFilters[access], cursor: cursor);
    if (mounted) setState(() => head = l);
    return (l.items, l.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    docs.load(reset: true);
  }

  @override
  void dispose() {
    docs.dispose();
    super.dispose();
  }

  Future<void> _upload() async {
    if (await uploadDocument(context) != null) docs.load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    const icons = {'Pleadings': LucideIcons.fileText, 'Orders': LucideIcons.gavel, 'Evidence': LucideIcons.shieldCheck, 'Receipts': LucideIcons.receipt, 'Other': LucideIcons.folder};
    final h = head;
    return Scaffold(
      appBar: TopBar(actions: [CircleIconButton(LucideIcons.upload, onTap: _upload)]),
      body: ListenableBuilder(
        listenable: docs,
        builder: (context, _) => NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.extentAfter < 400) docs.more();
            return false;
          },
          child: RefreshIndicator(
            onRefresh: () => docs.load(reset: true),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: pageBottom(context)),
              children: [
                PageHeading(widget.title),
                const SizedBox(height: Space.lg),
                if (h != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                    child: AppCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(Fmt.bytes(h.usedBytes), style: AppText.numeral(24)),
                          const SizedBox(width: 6),
                          Expanded(child: Text('of ${Fmt.bytes(h.quotaBytes)} used', style: AppText.caption)),
                        ]),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: h.quotaBytes == 0 ? 0 : (h.usedBytes / h.quotaBytes).clamp(0, 1).toDouble(),
                            minHeight: 5,
                            color: h.usedBytes >= h.quotaBytes ? AppColors.oxblood : AppColors.navy,
                            backgroundColor: AppColors.surfaceSunk,
                          ),
                        ),
                      ]),
                    ),
                  ),
                const SizedBox(height: Space.md),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                  child: GridView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    // Fixed height that follows the text size: an aspect ratio
                    // clips the labels on narrow phones.
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: Space.sm,
                      crossAxisSpacing: Space.sm,
                      mainAxisExtent: 56 + MediaQuery.textScalerOf(context).scale(44),
                    ),
                    children: [
                      for (final f in documentFolders)
                        AppCard(
                          padding: const EdgeInsets.all(14),
                          borderColor: folder == f ? AppColors.navy : null,
                          onTap: () {
                            setState(() => folder = folder == f ? null : f);
                            docs.load(reset: true);
                          },
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(icons[f], size: 18, color: AppColors.navy),
                            const Spacer(),
                            Text(f, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.titleSm),
                            Text('${h?.folders[f] ?? 0} files', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption),
                          ]),
                        ),
                    ],
                  ),
                ),
                SectionHeader(folder ?? 'All files', padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.sm)),
                ChipRow(labels: const ['All', 'Shared with client', 'Evidence', 'Only me'], selected: access, onSelect: (i) {
                  setState(() => access = i);
                  docs.load(reset: true);
                }),
                const SizedBox(height: Space.md),
                for (final d in docs.items)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                    child: DocumentRow(d: d, onChanged: () => docs.load(reset: true)),
                  ),
                if (docs.error != null) ErrorBlock(error: docs.error!, onRetry: () => docs.load(reset: docs.items.isEmpty)),
                if (docs.loading) const LoadingBlock(),
                if (docs.loaded && docs.items.isEmpty && docs.error == null) const EmptyBlock('No documents here yet.', icon: LucideIcons.folderOpen),
                const SizedBox(height: Space.md),
                Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: AppButton('Upload document', icon: LucideIcons.upload, tone: ButtonTone.secondary, onTap: _upload)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A case's Documents tab (`GET /v1/documents?caseId=`).
class CaseDocumentsTab extends StatefulWidget {
  const CaseDocumentsTab({super.key, required this.caseId, this.onChanged});
  final String caseId;
  final VoidCallback? onChanged;
  @override
  State<CaseDocumentsTab> createState() => _CaseDocumentsTabState();
}

class _CaseDocumentsTabState extends State<CaseDocumentsTab> {
  late final docs = Pager<CaseDocument>((cursor) async {
    final l = await CaseService.instance.documents(caseId: widget.caseId, cursor: cursor);
    return (l.items, l.nextCursor);
  });

  @override
  void initState() {
    super.initState();
    docs.load(reset: true);
  }

  @override
  void dispose() {
    docs.dispose();
    super.dispose();
  }

  void _changed() {
    docs.load(reset: true);
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: docs,
        builder: (context, _) => Column(children: [
          for (final d in docs.items) Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm), child: DocumentRow(d: d, onChanged: _changed)),
          if (docs.error != null) ErrorBlock(error: docs.error!, onRetry: () => docs.load(reset: true)),
          if (docs.loading) const LoadingBlock(),
          if (docs.loaded && docs.items.isEmpty && docs.error == null)
            Padding(padding: const EdgeInsets.symmetric(horizontal: Space.gutter), child: Text('No documents yet.', style: AppText.body)),
          if (docs.hasMore && !docs.loading) AppButton('Show more', compact: true, tone: ButtonTone.ghost, onTap: docs.more),
          const SizedBox(height: Space.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: AppButton('Upload document', icon: LucideIcons.upload, tone: ButtonTone.secondary, onTap: () async {
              if (await uploadDocument(context, caseId: widget.caseId) != null) _changed();
            }),
          ),
        ]),
      );
}

/// Pick → upload (`purpose: document`) → `POST /v1/documents`. Returns the
/// new document, or null.
Future<CaseDocument?> uploadDocument(BuildContext context, {String? caseId}) async {
  final f = await pickFileSheet(context, title: 'Upload document', allowDocuments: true);
  if (f == null || !context.mounted) return null;
  return uploadDocumentFile(context, f, caseId: caseId);
}

/// The same for a file we already have (an annotated PDF).
Future<CaseDocument?> uploadDocumentFile(BuildContext context, LocalFile f, {String? caseId, String title = 'Upload document', String folder = 'Pleadings'}) async {
  final problem = FileService.check(f, 'document');
  if (problem != null) {
    showToast(context, problem, icon: LucideIcons.circleAlert);
    return null;
  }
  return showAppSheet<CaseDocument>(context, title: title, child: _UploadForm(file: f, caseId: caseId, folder: folder));
}

class _UploadForm extends StatefulWidget {
  const _UploadForm({required this.file, this.caseId, required this.folder});
  final LocalFile file;
  final String? caseId;
  final String folder;
  @override
  State<_UploadForm> createState() => _UploadFormState();
}

class _UploadFormState extends State<_UploadForm> {
  late final name = TextEditingController(text: widget.file.name.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), ''));
  late String folder = widget.folder;
  String access = 'private';
  double? progress;
  String? error;
  Map<String, String> fields = {};

  /// Kept so a retry after a failed step 4 doesn't upload the bytes again.
  String? fileId;

  Future<void> _go() async {
    if (name.text.trim().isEmpty) {
      setState(() => fields = {'name': 'Name the document.'});
      return;
    }
    setState(() {
      progress = 0;
      error = null;
      fields = {};
    });
    try {
      fileId ??= (await FileService.instance.upload(widget.file, 'document', onProgress: (p) => mounted ? setState(() => progress = p) : null)).id;
      final d = await CaseService.instance.addDocument(fileId: fileId!, caseId: widget.caseId, name: name.text, folder: folder, access: access);
      if (!mounted) return;
      showToast(context, 'Uploaded');
      Navigator.of(context).pop(d);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        progress = null;
        fields = e.fields;
        error = e.fields.isEmpty ? apiErrorText(e) : null;
      });
      if (e.code == 'PLAN_LIMIT_REACHED') showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = progress != null;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('${widget.file.name} · ${Fmt.bytes(widget.file.bytes.length)}', style: AppText.caption),
        const SizedBox(height: Space.md),
        AppField(label: 'Name', controller: name, error: fields['name']),
        const SizedBox(height: Space.md),
        Text('Folder', style: AppText.label.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final f in documentFolders) ChoiceChipX(f, selected: folder == f, onTap: () => setState(() => folder = f))]),
        const SizedBox(height: Space.md),
        Text('Who can see it', style: AppText.label.copyWith(color: AppColors.ink2)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in documentAccess.entries)
            if (a.key != 'client' || widget.caseId != null) ChoiceChipX(a.value, selected: access == a.key, onTap: () => setState(() => access = a.key)),
        ]),
        if (widget.caseId == null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Link a document to a case to share it with the client.', style: AppText.caption)),
        if (error != null) ...[const SizedBox(height: Space.md), NoteBox(error!, icon: LucideIcons.circleAlert, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft)],
        const SizedBox(height: Space.lg),
        if (busy) ...[
          ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: progress, minHeight: 5, color: AppColors.navy, backgroundColor: AppColors.surfaceSunk)),
          const SizedBox(height: Space.sm),
        ],
        AppButton(busy ? 'Uploading…' : (error != null ? 'Try again' : 'Upload'), onTap: busy ? null : _go),
      ]),
    );
  }
}

/// Opens a document in the browser, with a fresh link each time.
Future<void> openDocument(BuildContext context, CaseDocument d) async {
  try {
    final url = await CaseService.instance.documentUrl(d.fileId);
    if (context.mounted) await openExternal(context, url);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

/// One document: tap to open (fresh link each time), long actions sheet to
/// rename, move, share or delete.
class DocumentRow extends StatelessWidget {
  const DocumentRow({super.key, required this.d, this.onChanged});
  final CaseDocument d;
  final VoidCallback? onChanged;

  Future<void> _open(BuildContext context) => openDocument(context, d);

  Future<void> _actions(BuildContext context) async {
    final a = await showAppSheet<String>(
      context,
      title: d.name,
      subtitle: '${d.folder} · ${documentAccess[d.access]}',
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.md),
        child: Builder(
          builder: (ctx) => GroupedList(inset: 56, children: [
            ListRow(leading: const Icon(LucideIcons.externalLink, size: 18, color: AppColors.navy), title: 'Open', onTap: () => Navigator.of(ctx).pop('open')),
            if (d.kind == 'pdf') ListRow(leading: const Icon(LucideIcons.highlighter, size: 18, color: AppColors.navy), title: 'Annotate', onTap: () => Navigator.of(ctx).pop('annotate')),
            ListRow(leading: const Icon(LucideIcons.pencil, size: 18, color: AppColors.ink2), title: 'Rename, move or share', onTap: () => Navigator.of(ctx).pop('edit')),
            if (d.caseId != null) ListRow(leading: const Icon(LucideIcons.unlink, size: 18, color: AppColors.ink2), title: 'Detach from case', onTap: () => Navigator.of(ctx).pop('detach')),
            ListRow(leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), title: 'Delete', onTap: () => Navigator.of(ctx).pop('delete')),
          ]),
        ),
      ),
    );
    if (!context.mounted || a == null) return;
    try {
      switch (a) {
        case 'open':
          await _open(context);
        case 'annotate':
          if (await push<bool>(context, PdfViewerScreen.document(d)) == true) onChanged?.call();
        case 'edit':
          if (await showAppSheet<CaseDocument>(context, title: 'Edit document', child: _EditDoc(d: d)) != null) onChanged?.call();
        case 'detach':
          await CaseService.instance.updateDocument(d.id, {'caseId': null, if (d.access == 'client') 'access': 'private'});
          onChanged?.call();
        case 'delete':
          if (!await confirm(context, title: 'Delete document?', message: 'The file is removed and its storage given back. This can\'t be undone.')) return;
          await CaseService.instance.deleteDocument(d.id);
          if (context.mounted) showToast(context, 'Document deleted', icon: LucideIcons.trash2);
          onChanged?.call();
      }
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (icon, tint) = switch (d.kind) {
      'img' => (LucideIcons.image, AppColors.green),
      'docx' => (LucideIcons.fileType, AppColors.navy),
      'audio' => (LucideIcons.audioLines, AppColors.brass),
      'video' => (LucideIcons.video, AppColors.brass),
      'pdf' => (LucideIcons.fileText, AppColors.oxblood),
      _ => (LucideIcons.file, AppColors.ink2),
    };
    final (label, tone, aIcon) = switch (d.access) {
      'client' => ('Shared with client', Tone.green, LucideIcons.eye),
      'evidence' => ('Evidence', Tone.brass, LucideIcons.shieldCheck),
      _ => ('Only me', Tone.neutral, LucideIcons.lock),
    };
    return AppCard(
      onTap: () => _open(context),
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        Container(
          width: 40,
          height: 48,
          decoration: BoxDecoration(color: tint.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(8), border: Border.all(color: tint.withValues(alpha: 0.18))),
          child: Icon(icon, size: 18, color: tint),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.name, style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            Text(
              [Fmt.bytes(d.sizeBytes), if (d.pages != null) '${d.pages} pages', d.folder, if (d.createdAt != null) DateFormat('d MMM').format(Fmt.toIst(d.createdAt!))].join(' · '),
              style: AppText.caption,
            ),
            const SizedBox(height: 8),
            Pill(label, tone: tone, icon: aIcon),
          ]),
        ),
        CircleIconButton(LucideIcons.ellipsisVertical, size: 34, filled: false, onTap: () => _actions(context)),
      ]),
    );
  }
}

class _EditDoc extends StatefulWidget {
  const _EditDoc({required this.d});
  final CaseDocument d;
  @override
  State<_EditDoc> createState() => _EditDocState();
}

class _EditDocState extends State<_EditDoc> {
  late final name = TextEditingController(text: widget.d.name);
  late String folder = widget.d.folder;
  late String access = widget.d.access;
  Map<String, String> fields = {};
  String? error;
  bool busy = false;

  Future<void> _save() async {
    final body = {
      if (name.text.trim() != widget.d.name) 'name': name.text.trim(),
      if (folder != widget.d.folder) 'folder': folder,
      if (access != widget.d.access) 'access': access,
    };
    if (body.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final d = await CaseService.instance.updateDocument(widget.d.id, body);
      if (mounted) Navigator.of(context).pop(d);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        fields = e.fields;
        error = e.code == 'DOCUMENT_NEEDS_CASE' ? 'Link it to a case first.' : (e.fields.isEmpty ? apiErrorText(e) : null);
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          AppField(label: 'Name', controller: name, error: fields['name']),
          const SizedBox(height: Space.md),
          Text('Folder', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final f in documentFolders) ChoiceChipX(f, selected: folder == f, onTap: () => setState(() => folder = f))]),
          const SizedBox(height: Space.md),
          Text('Who can see it', style: AppText.label.copyWith(color: AppColors.ink2)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final a in documentAccess.entries) ChoiceChipX(a.value, selected: access == a.key, onTap: () => setState(() => access = a.key))]),
          if (error != null) ...[const SizedBox(height: Space.md), NoteBox(error!, icon: LucideIcons.circleAlert, tone: AppColors.oxblood, bg: AppColors.oxbloodSoft)],
          const SizedBox(height: Space.lg),
          AppButton(busy ? 'Saving…' : 'Save', onTap: busy ? null : _save),
        ]),
      );
}
