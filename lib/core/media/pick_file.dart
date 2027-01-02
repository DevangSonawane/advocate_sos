import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/api/file_service.dart';
import '../ui.dart';

enum PickSource { camera, library, pdf, document }

/// Opens the camera, photo library or file browser and returns the chosen
/// file with its type, or null if the person cancelled. Photos are
/// re-encoded as JPEG (max 2400 px), so they stay well under the limits.
Future<LocalFile?> pickLocalFile(BuildContext context, PickSource source, {bool frontCamera = false}) async {
  try {
    if (source == PickSource.pdf || source == PickSource.document) {
      final f = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: source == PickSource.pdf ? const ['pdf'] : const ['pdf', 'docx', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
      );
      if (f == null) return null;
      final bytes = await f.xFile.readAsBytes();
      return LocalFile(bytes: bytes, name: f.name, mime: LocalFile.mimeFor(f.name) ?? 'application/pdf');
    }
    final x = await ImagePicker().pickImage(
      source: source == PickSource.camera ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: frontCamera ? CameraDevice.front : CameraDevice.rear,
      imageQuality: 85,
      maxWidth: 2400,
      maxHeight: 2400,
      requestFullMetadata: false,
    );
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    return LocalFile(bytes: bytes, name: x.name, mime: x.mimeType ?? LocalFile.mimeFor(x.name) ?? 'image/jpeg');
  } on PlatformException catch (e) {
    if (!context.mounted) return null;
    final camera = source == PickSource.camera;
    final denied = e.code.contains('denied') || e.code.contains('access');
    showToast(
      context,
      denied
          ? (camera ? 'Allow camera access in Settings to take a photo.' : 'Allow photo access in Settings to choose a file.')
          : (camera ? 'The camera isn\'t available. Choose from your library instead.' : 'Couldn\'t open that file. Try another.'),
      icon: LucideIcons.circleAlert,
    );
    return null;
  }
}

/// Bottom sheet: take a photo, choose one, or (if [allowPdf]) choose a PDF.
/// [onRemove] adds a "Remove" option.
/// [allowDocuments] offers any case-document file (PDF, DOCX, images).
Future<LocalFile?> pickFileSheet(BuildContext context, {required String title, bool allowPdf = false, bool allowDocuments = false, bool frontCamera = false, VoidCallback? onRemove}) async {
  final source = await showAppSheet<Object>(
    context,
    title: title,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppButton('Take photo', icon: LucideIcons.camera, onTap: () => Navigator.of(context).pop(PickSource.camera)),
          const SizedBox(height: 8),
          AppButton('Choose from library', icon: LucideIcons.images, tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop(PickSource.library)),
          if (allowPdf) ...[const SizedBox(height: 8), AppButton('Choose a PDF', icon: LucideIcons.fileText, tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop(PickSource.pdf))],
          if (allowDocuments) ...[const SizedBox(height: 8), AppButton('Choose a file', icon: LucideIcons.fileText, tone: ButtonTone.secondary, onTap: () => Navigator.of(context).pop(PickSource.document))],
          if (onRemove != null) ...[const SizedBox(height: 8), AppButton('Remove photo', icon: LucideIcons.trash2, tone: ButtonTone.ghost, onTap: () => Navigator.of(context).pop('remove'))],
        ],
      ),
    ),
  );
  if (source == 'remove') {
    onRemove?.call();
    return null;
  }
  if (source is! PickSource || !context.mounted) return null;
  return pickLocalFile(context, source, frontCamera: frontCamera);
}

/// Takes a photo, or picks up to [max] from the library at once. Empty when
/// the person cancelled.
Future<List<LocalFile>> pickPhotosSheet(BuildContext context, {required int max}) async {
  final source = await showAppSheet<PickSource>(
    context,
    title: 'Add photos',
    subtitle: max == 1 ? 'You can add 1 more.' : 'You can add up to $max.',
    child: Builder(
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton('Camera', icon: LucideIcons.camera, onTap: () => Navigator.of(ctx).pop(PickSource.camera)),
          const SizedBox(height: 8),
          AppButton('Gallery', icon: LucideIcons.images, tone: ButtonTone.secondary, onTap: () => Navigator.of(ctx).pop(PickSource.library)),
        ]),
      ),
    ),
  );
  if (source == null || !context.mounted) return const [];
  // The library's "several" mode needs room for two.
  if (source == PickSource.camera || max < 2) return [?await pickLocalFile(context, source)];
  try {
    final xs = await ImagePicker().pickMultiImage(limit: max, imageQuality: 85, maxWidth: 2400, maxHeight: 2400, requestFullMetadata: false);
    if (xs.length > max && context.mounted) showToast(context, 'Only the first $max were added.', icon: LucideIcons.images);
    return [for (final x in xs.take(max)) LocalFile(bytes: await x.readAsBytes(), name: x.name, mime: x.mimeType ?? LocalFile.mimeFor(x.name) ?? 'image/jpeg')];
  } on PlatformException catch (e) {
    if (context.mounted) {
      final denied = e.code.contains('denied') || e.code.contains('access');
      showToast(context, denied ? 'Allow photo access in Settings to choose photos.' : 'Couldn\'t open those photos. Try others.', icon: LucideIcons.circleAlert);
    }
    return const [];
  }
}

/// Records a video or picks one from the library; its path, or null if the
/// person cancelled. The camera stops at [maxDuration]; a picked one can be
/// longer. Without it there is no limit, and [subtitle] says what there is.
Future<String?> pickVideoSheet(BuildContext context, {Duration? maxDuration, String title = 'Add a video', String? subtitle, String record = 'Record a video', String library = 'Choose from library'}) async {
  final source = await showAppSheet<ImageSource>(
    context,
    title: title,
    subtitle: subtitle ?? (maxDuration == null ? null : 'Up to ${maxDuration.inSeconds} seconds. Longer ones can be trimmed.'),
    child: Builder(
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppButton(record, icon: LucideIcons.video, onTap: () => Navigator.of(ctx).pop(ImageSource.camera)),
          const SizedBox(height: 8),
          AppButton(library, icon: LucideIcons.images, tone: ButtonTone.secondary, onTap: () => Navigator.of(ctx).pop(ImageSource.gallery)),
        ]),
      ),
    ),
  );
  if (source == null) return null;
  try {
    return (await ImagePicker().pickVideo(source: source, maxDuration: maxDuration))?.path;
  } on PlatformException catch (e) {
    if (!context.mounted) return null;
    final camera = source == ImageSource.camera;
    final denied = e.code.contains('denied') || e.code.contains('access');
    showToast(
      context,
      denied
          ? (camera ? 'Allow camera and microphone access in Settings to record a video.' : 'Allow photo access in Settings to choose a video.')
          : (camera ? 'The camera isn\'t available. Choose from your library instead.' : 'Couldn\'t open that video. Try another.'),
      icon: LucideIcons.circleAlert,
    );
    return null;
  }
}

/// Shows a stored file (image) by id, fetching a short-lived link first. A
/// PDF, or anything that won't decode as an image, shows a document tile.
class RemoteFilePreview extends StatefulWidget {
  const RemoteFilePreview(this.fileId, {super.key, this.fit = BoxFit.cover, this.label = 'Saved file'});
  final String fileId;
  final BoxFit fit;
  final String label;
  @override
  State<RemoteFilePreview> createState() => _RemoteFilePreviewState();
}

class _RemoteFilePreviewState extends State<RemoteFilePreview> {
  late Future<String> _url = FileService.instance.url(widget.fileId);

  @override
  void didUpdateWidget(RemoteFilePreview old) {
    super.didUpdateWidget(old);
    if (old.fileId != widget.fileId) _url = FileService.instance.url(widget.fileId);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _url,
    builder: (context, snap) {
      if (snap.hasError) return DocTile(label: widget.label);
      if (!snap.hasData) {
        return const ColoredBox(
          color: AppColors.surfaceSunk,
          child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
        );
      }
      return Image.network(
        snap.data!,
        fit: widget.fit,
        errorBuilder: (_, _, _) => DocTile(label: widget.label),
        loadingBuilder: (_, child, p) => p == null ? child : const ColoredBox(color: AppColors.surfaceSunk),
      );
    },
  );
}

/// A picked file before upload: the image itself, or a PDF tile.
class LocalFilePreview extends StatelessWidget {
  const LocalFilePreview(this.file, {super.key, this.fit = BoxFit.cover});
  final LocalFile file;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) => file.isImage
      ? Image.memory(
          file.bytes,
          fit: fit,
          errorBuilder: (_, _, _) => DocTile(label: file.name),
        )
      : DocTile(label: file.name, pdf: file.isPdf);
}

class DocTile extends StatelessWidget {
  const DocTile({super.key, required this.label, this.pdf = true});
  final String label;
  final bool pdf;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.surfaceSunk,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(pdf ? LucideIcons.fileText : LucideIcons.file, size: 30, color: AppColors.ink3),
            const SizedBox(height: 8),
            Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: AppText.caption),
          ],
        ),
      ),
    ),
  );
}
