import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import '../../services/sos_media.dart';
import '../../services/sos_message.dart';
import '../network/post_video.dart' show VideoSurface;
import '../network/video_edit_screen.dart' show VideoPlayBadge;

const _tile = 76.0;

/// "Photos and video" of an SOS message, with the buttons to add them. On the
/// create screen they wait in the [draft]; with an [incidentId] each one goes
/// into the message of that SOS as soon as it is uploaded.
class SosMediaEditor extends StatelessWidget {
  const SosMediaEditor.draft({super.key, required SosMessageDraft this.draft})
      : incidentId = null,
        message = null;
  const SosMediaEditor.live({super.key, required String this.incidentId, this.message}) : draft = null;
  final SosMessageDraft? draft;
  final String? incidentId;

  /// The message as the screen knows it; a newer answer of the server wins.
  final SosMessage? message;

  SosMessageOutbox get _out => SosMessageOutbox.instance;
  List<SosMediaItem> get _items => draft?.media ?? _out.media(incidentId!);

  SosMessage? get _now {
    if (incidentId == null) return null;
    final sent = _out.sent(incidentId!);
    return sent == null || sent.before(message) ? message : sent;
  }

  int get _photos => (_now?.images.length ?? 0) + _items.where((x) => !x.isVideo).length;

  void _add(List<SosMediaItem> items) {
    if (items.isEmpty) return;
    draft != null ? draft!.addMedia(items) : _out.addMedia(incidentId!, items);
  }

  Future<void> _addPhotos(BuildContext context) async {
    final files = await pickPhotosSheet(context, max: sosMaxPhotos - _photos);
    // Others may have been added meanwhile.
    _add([for (final f in files.take(sosMaxPhotos - _photos)) SosMediaItem.photo(f)]);
  }

  Future<void> _addVideo(BuildContext context) async {
    final had = _now?.video != null || _items.any((x) => x.isVideo);
    final path = await pickVideoSheet(context, title: had ? 'Replace the video' : 'Add a video', subtitle: 'Any length, up to 100 MB.', record: 'Record', library: 'Gallery');
    if (path != null) _add([SosMediaItem.video(path)]);
  }

  Future<void> _remove(BuildContext context, Future<void> Function() call) async {
    try {
      await call();
    } on ApiException catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: draft ?? _out,
        builder: (context, _) {
          final m = _now, items = _items, id = incidentId;
          final video = m?.video;
          final hasVideo = video != null || items.any((x) => x.isVideo);
          return ListenableBuilder(
            listenable: Listenable.merge(items),
            builder: (context, _) {
              // On the create screen an uploaded one waits as a picture.
              final ready = draft == null ? const <SosMediaItem>[] : items.where((x) => x.uploaded).toList();
              final busy = items.where((x) => !ready.contains(x)).toList();
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: _AddButton(icon: LucideIcons.camera, label: _photos == 0 ? 'Add photos' : 'Photos $_photos/$sosMaxPhotos', onTap: _photos >= sosMaxPhotos ? null : () => _addPhotos(context))),
                  const SizedBox(width: Space.xs),
                  Expanded(child: _AddButton(icon: LucideIcons.video, label: hasVideo ? 'Replace video' : 'Add video', onTap: () => _addVideo(context))),
                ]),
                if (ready.isNotEmpty || (m?.hasMedia ?? false)) ...[
                  const SizedBox(height: Space.sm),
                  Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
                    for (final i in ready)
                      _Removable(
                        label: i.isVideo ? 'Remove the video' : 'Remove the photo',
                        onRemove: () => draft!.removeMedia(i),
                        child: _Frame(child: _LocalPicture(i)),
                      ),
                    for (final (n, i) in (m?.images ?? const <SosImage>[]).indexed)
                      _Removable(
                        key: ValueKey(i.fileId),
                        label: 'Remove photo ${n + 1}',
                        busy: _out.removing(i.fileId),
                        onRemove: () => _remove(context, () => _out.removePhoto(id, i.fileId)),
                        child: _PhotoTile(incidentId: id!, images: m!.images, index: n),
                      ),
                    if (video != null)
                      _Removable(
                        key: ValueKey(video.fileId),
                        label: 'Remove the video',
                        busy: _out.removing(video.fileId),
                        onRemove: () => _remove(context, () => _out.removeVideo(id, video.fileId)),
                        child: _VideoTile(incidentId: id!, video: video),
                      ),
                  ]),
                ],
                for (final i in busy) ...[
                  const SizedBox(height: Space.xs),
                  _ItemRow(
                    key: ObjectKey(i),
                    item: i,
                    live: draft == null,
                    onRetry: () => draft != null ? draft!.retryMedia(i) : _out.retryMedia(id!, i),
                    onRemove: i.attaching ? null : () => draft != null ? draft!.removeMedia(i) : _out.cancelMedia(id!, i),
                  ),
                ],
              ]);
            },
          );
        },
      );
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.5 : 1,
            child: Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
              child: Row(children: [
                Icon(icon, size: 18, color: AppColors.oxblood),
                const SizedBox(width: 10),
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.label)),
              ]),
            ),
          ),
        ),
      );
}

/// One on its way: its picture, a progress bar, or what went wrong and
/// **Retry**.
class _ItemRow extends StatelessWidget {
  const _ItemRow({super.key, required this.item, required this.live, required this.onRetry, required this.onRemove});
  final SosMediaItem item;
  final bool live;
  final VoidCallback onRetry;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final i = item, what = i.isVideo ? 'Video' : 'Photo';
    final failed = i.error != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 5, 8),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
      child: Row(children: [
        ClipRRect(borderRadius: Radii.rSm, child: SizedBox(width: 44, height: 44, child: _LocalPicture(i, badge: 22))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              failed
                  ? i.problem(live: live)
                  : i.attaching || i.uploaded
                      ? '$what · Adding…'
                      : '$what · ${i.preparing ? 'Preparing' : 'Uploading'} ${(i.progress * 100).round()}%',
              style: AppText.label.copyWith(color: failed ? AppColors.oxblood : null),
            ),
            if (failed) ...[
              if (i.canRetry) Padding(padding: const EdgeInsets.only(top: 4), child: TextLink('Retry', icon: LucideIcons.rotateCw, onTap: onRetry)),
            ] else ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: i.uploaded || i.progress == 0 ? null : i.progress, minHeight: 4, borderRadius: BorderRadius.circular(2), color: AppColors.oxblood, backgroundColor: AppColors.line),
            ],
          ]),
        ),
        if (onRemove != null)
          Semantics(label: i.isVideo ? 'Remove the video' : 'Remove the photo', button: true, child: CircleIconButton(LucideIcons.x, size: 38, filled: false, onTap: onRemove))
        else
          const SizedBox(width: 9),
      ]),
    );
  }
}

/// A picked photo, or the still image of a picked video.
class _LocalPicture extends StatelessWidget {
  const _LocalPicture(this.item, {this.badge = 30});
  final SosMediaItem item;
  final double badge;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        _picture(item.isVideo ? item.still : item.photo!.bytes),
        if (item.isVideo) Center(child: VideoPlayBadge(size: badge)),
      ]);
}

/// [b] as a small picture, decoded small: five full ones take 100 MB.
Widget _picture(Uint8List? b) => b == null
    ? const ColoredBox(color: AppColors.surfaceSunk)
    : Image.memory(b, fit: BoxFit.cover, cacheWidth: 320, gaplessPlayback: true, errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.surfaceSunk, child: Center(child: Icon(LucideIcons.image, size: 20, color: AppColors.ink4))));

class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRRect(borderRadius: Radii.rSm, child: SizedBox(width: _tile, height: _tile, child: child));
}

class _Removable extends StatelessWidget {
  const _Removable({super.key, required this.label, required this.onRemove, required this.child, this.busy = false});
  final String label;
  final VoidCallback onRemove;
  final Widget child;
  final bool busy;
  @override
  Widget build(BuildContext context) => Stack(children: [
        child,
        if (busy)
          const Positioned.fill(child: ColoredBox(color: Color(0x80000000), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)))))
        else
          Positioned(
            right: 0,
            top: 0,
            child: Semantics(
              button: true,
              label: label,
              excludeSemantics: true,
              onTap: onRemove,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: const SizedBox(
                  width: 34,
                  height: 34,
                  child: Align(
                    alignment: Alignment(0.5, -0.5),
                    child: DecoratedBox(decoration: BoxDecoration(color: Color(0xB3000000), shape: BoxShape.circle), child: Padding(padding: EdgeInsets.all(4), child: Icon(LucideIcons.x, size: 13, color: Colors.white))),
                  ),
                ),
              ),
            ),
          ),
      ]);
}

/// The photos and video of a message, to look at only.
class SosMediaTiles extends StatelessWidget {
  const SosMediaTiles({super.key, required this.incidentId, required this.message});
  final String incidentId;
  final SosMessage message;
  @override
  Widget build(BuildContext context) => Wrap(spacing: Space.xs, runSpacing: Space.xs, children: [
        for (final (n, i) in message.images.indexed) _PhotoTile(key: ValueKey(i.fileId), incidentId: incidentId, images: message.images, index: n),
        if (message.video case final v?) _VideoTile(key: ValueKey(v.fileId), incidentId: incidentId, video: v),
      ]);
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({super.key, required this.incidentId, required this.images, required this.index});
  final String incidentId;
  final List<SosImage> images;
  final int index;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Photo ${index + 1} of ${images.length}',
        child: GestureDetector(
          onTap: () => push(context, SosPhotoViewer(incidentId: incidentId, images: images, index: index), fullscreen: true),
          child: _Frame(child: SosPicture(incidentId: incidentId, image: images[index], builder: _picture)),
        ),
      );
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({super.key, required this.incidentId, required this.video});
  final String incidentId;
  final SosVideo video;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Play the video${video.durationSec == null ? '' : ', ${Fmt.clock(video.durationSec!)}'}',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => push(context, SosVideoScreen(incidentId: incidentId, video: video), fullscreen: true),
          child: _Frame(
            child: Stack(fit: StackFit.expand, children: [
              if (video.thumbnail case final t?) SosPicture(incidentId: incidentId, image: t, builder: _picture) else const ColoredBox(color: Color(0xFF2A2E37)),
              const Center(child: VideoPlayBadge(size: 30)),
              if (video.durationSec != null)
                Positioned(
                  left: 4,
                  bottom: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(5)),
                    child: Text(Fmt.clock(video.durationSec!), style: AppText.caption.copyWith(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
                  ),
                ),
            ]),
          ),
        ),
      );
}

/// Loads one photo and keeps it: the links in a message change with every
/// answer, the photo doesn't.
class SosPicture extends StatefulWidget {
  const SosPicture({super.key, required this.incidentId, required this.image, required this.builder, this.dark = false});
  final String incidentId;
  final SosImage image;
  final Widget Function(Uint8List) builder;
  final bool dark;
  @override
  State<SosPicture> createState() => _SosPictureState();
}

class _SosPictureState extends State<SosPicture> {
  late Uint8List? bytes = SosMediaStore.instance.cached(widget.image.fileId);
  bool failed = false;

  @override
  void initState() {
    super.initState();
    if (bytes == null) _load();
  }

  @override
  void didUpdateWidget(SosPicture old) {
    super.didUpdateWidget(old);
    if (old.image.fileId != widget.image.fileId) {
      bytes = SosMediaStore.instance.cached(widget.image.fileId);
      failed = false;
      if (bytes == null) _load();
    }
  }

  Future<void> _load() async {
    final id = widget.image.fileId;
    try {
      final b = await SosMediaStore.instance.image(widget.incidentId, widget.image);
      if (mounted && id == widget.image.fileId) setState(() => bytes = b);
    } catch (_) {
      if (mounted && id == widget.image.fileId) setState(() => failed = true);
    }
  }

  void _again() {
    setState(() => failed = false);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final b = bytes, fg = widget.dark ? Colors.white70 : AppColors.ink3;
    if (b != null) return widget.builder(b);
    return ColoredBox(
      color: widget.dark ? Colors.black : AppColors.surfaceSunk,
      child: Center(
        child: failed
            ? IconButton(onPressed: _again, tooltip: 'Load the photo again', icon: Icon(LucideIcons.rotateCw, size: 20, color: fg))
            : SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
      ),
    );
  }
}

class SosPhotoViewer extends StatefulWidget {
  const SosPhotoViewer({super.key, required this.incidentId, required this.images, this.index = 0});
  final String incidentId;
  final List<SosImage> images;
  final int index;
  @override
  State<SosPhotoViewer> createState() => _SosPhotoViewerState();
}

class _SosPhotoViewerState extends State<SosPhotoViewer> {
  late final pages = PageController(initialPage: widget.index);
  late int at = widget.index;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: TopBar(title: widget.images.length > 1 ? '${at + 1} of ${widget.images.length}' : null, background: Colors.black, foreground: Colors.white),
        body: PageView(
          controller: pages,
          onPageChanged: (i) => setState(() => at = i),
          children: [
            for (final i in widget.images)
              InteractiveViewer(
                maxScale: 5,
                child: SizedBox.expand(
                  child: SosPicture(
                    incidentId: widget.incidentId,
                    image: i,
                    dark: true,
                    builder: (b) => Image.memory(b, fit: BoxFit.contain, errorBuilder: (_, _, _) => const Center(child: Icon(LucideIcons.imageOff, size: 30, color: Colors.white70))),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// Downloads the video, then plays it from the phone: the server can't stream
/// it. The copy is deleted when this closes.
class SosVideoScreen extends StatefulWidget {
  const SosVideoScreen({super.key, required this.incidentId, required this.video});
  final String incidentId;
  final SosVideo video;
  @override
  State<SosVideoScreen> createState() => _SosVideoScreenState();
}

class _SosVideoScreenState extends State<SosVideoScreen> {
  File? file;
  VideoPlayerController? player;
  double progress = 0;
  String? problem;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Something came on top (a call): no sound under it.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) player?.pause();
  }

  @override
  void dispose() {
    _closed = true;
    final p = player, f = file;
    unawaited(() async {
      try {
        await p?.dispose();
      } finally {
        if (f != null) _delete(f);
      }
    }());
    super.dispose();
  }

  void _delete(File f) => unawaited(f.delete().then<void>((_) {}, onError: (_) {}));

  Future<void> _open() async {
    setState(() {
      problem = null;
      progress = 0;
    });
    try {
      var f = file;
      if (f == null) {
        f = await SosMediaStore.instance.video(
          widget.incidentId,
          widget.video,
          cancelled: () => _closed,
          onProgress: (p) {
            if (mounted && (p * 100).round() != (progress * 100).round()) setState(() => progress = p);
          },
        );
        if (_closed) return _delete(f);
        file = f;
      }
      final c = VideoPlayerController.file(f);
      try {
        await c.initialize();
      } catch (_) {
        unawaited(c.dispose());
        rethrow;
      }
      if (_closed) return unawaited(c.dispose());
      setState(() => player = c);
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) await c.play();
    } catch (e) {
      if (!mounted) return;
      setState(() => problem = switch (e) {
            ApiException(code: 'NOT_FOUND') => 'This video was removed from the message.',
            ApiException() => apiErrorText(e),
            _ => 'This video couldn\'t be played on this phone.',
          });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = player;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: const TopBar(background: Colors.black, foreground: Colors.white),
      body: SafeArea(top: false, child: c != null ? VideoSurface(c) : _waiting()),
    );
  }

  Widget _waiting() => Stack(fit: StackFit.expand, children: [
        if (widget.video.thumbnail case final t?)
          Opacity(opacity: 0.5, child: SosPicture(incidentId: widget.incidentId, image: t, dark: true, builder: (b) => Image.memory(b, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox()))),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: problem != null
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(LucideIcons.videoOff, size: 30, color: Colors.white70),
                    const SizedBox(height: Space.md),
                    Text(problem!, textAlign: TextAlign.center, style: AppText.body.copyWith(color: Colors.white)),
                    const SizedBox(height: Space.lg),
                    AppButton('Try again', tone: ButtonTone.secondary, expand: false, onTap: _open),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    LinearProgressIndicator(value: progress == 0 ? null : progress, minHeight: 5, borderRadius: BorderRadius.circular(3), color: Colors.white, backgroundColor: Colors.white24),
                    const SizedBox(height: Space.sm),
                    Text(
                      ['Downloading ${(progress * 100).round()}%', if (widget.video.sizeBytes != null) '${(widget.video.sizeBytes! / (1024 * 1024)).toStringAsFixed(1)} MB'].join(' · '),
                      style: AppText.bodySm.copyWith(color: Colors.white),
                    ),
                  ]),
          ),
        ),
      ]);
}
