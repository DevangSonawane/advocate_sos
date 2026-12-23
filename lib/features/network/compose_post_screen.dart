import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../core/media/pick_file.dart';
import '../../core/media/video_tools.dart';
import '../../core/ui.dart';
import '../../data/api/advocate_service.dart';
import '../../data/api/api_error.dart';
import '../../data/api/feed_service.dart';
import '../../data/api/file_service.dart';
import '../../data/api/plan_service.dart';
import '../../state/session.dart';
import '../plans/plan_limit_sheet.dart';
import '../plans/plans_screen.dart';
import '../profile/account_widgets.dart';
import 'video_edit_screen.dart';

/// Shows the community guidelines; true once they are accepted.
Future<bool> askGuidelines(BuildContext context, Guidelines g) async {
  var ok = false;
  final r = await showAppSheet<bool>(
    context,
    title: 'Community guidelines',
    child: StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Flexible(child: SingleChildScrollView(child: Text(g.text, style: AppText.body.copyWith(color: AppColors.ink)))),
          const SizedBox(height: Space.md),
          CheckRow(value: ok, label: 'I have read and agree to the guidelines', onChanged: (v) => set(() => ok = v)),
          const SizedBox(height: Space.md),
          AppButton('Agree and post', onTap: ok ? () => Navigator.of(ctx).pop(true) : null),
        ]),
      ),
    ),
  );
  return r == true;
}

/// A photo being added: uploads at once, so posting is quick.
class _Photo {
  _Photo(this.file);
  final LocalFile file;
  double progress = 0;
  String? fileId;
  bool failed = false;
  bool removed = false;
}

/// The video being added: compressed on the phone, then the video and its
/// cover are uploaded. Trying again goes on from the step that failed.
class _Video {
  _Video(this.path, this.cut);
  final String path;
  final VideoCut cut;

  /// The compression's, for stopping it.
  final task = const Uuid().v4();

  /// The compressed video, until it is uploaded.
  LocalFile? file;
  int? seconds;
  String? fileId;
  String? coverId;

  String step = '';
  double progress = 0;

  /// Why it stopped, in the user's words.
  String? problem;
  bool removed = false;

  bool get ready => fileId != null && coverId != null;
}

/// New post: text, up to four photos or one video, and ten tags. Pops with the [FeedPost].
class ComposePostScreen extends StatefulWidget {
  const ComposePostScreen({super.key});
  @override
  State<ComposePostScreen> createState() => _ComposePostScreenState();
}

class _ComposePostScreenState extends State<ComposePostScreen> {
  final text = TextEditingController();
  final tagInput = TextEditingController();
  final tags = <String>[];
  final photos = <_Photo>[];
  _Video? video;
  Guidelines? guidelines;
  String? error;
  String? tagError;
  bool busy = false;
  bool posted = false;

  final svc = FeedService.instance;
  final plans = PlanService.instance;

  @override
  void initState() {
    super.initState();
    text.addListener(() => setState(() => error = null));
    // Asked again when posting if this fails.
    svc.guidelines().then<void>((g) => guidelines = g, onError: (_) {});
    unawaited(plans.refreshQuietly());
  }

  @override
  void dispose() {
    if (video case final v? when !posted) _drop(v);
    text.dispose();
    tagInput.dispose();
    super.dispose();
  }

  int get _left => postMaxChars - text.text.trim().length;
  bool get _uploading => photos.any((p) => p.fileId == null && !p.failed) || (video != null && !video!.ready && video!.problem == null);
  bool get _dirty => text.text.trim().isNotEmpty || photos.isNotEmpty || video != null || tags.isNotEmpty;
  bool get _ready => !busy && !_uploading && !photos.any((p) => p.failed) && video?.problem == null && _left >= 0 && (text.text.trim().isNotEmpty || photos.isNotEmpty || video != null);

  /// My city and court, as one-tap tags.
  List<String> get _suggested {
    final card = Session.instance.user == null ? null : AdvocateService.instance.cachedProfile;
    return {
      for (final s in [Session.instance.user?.city, card?.primaryCourt?.name, card?.barAssociation, ...?card?.practiceLabels.take(3)])
        if (s != null) ?cleanTag(s),
    }.where((t) => !tags.contains(t)).toList();
  }

  // ---- photos ----

  Future<void> _addPhoto() async {
    if (busy) return;
    if (video != null) {
      showToast(context, 'A post has either photos or one video. Remove the video to add photos.', icon: LucideIcons.image);
      return;
    }
    if (photos.length >= postMaxPhotos) {
      showToast(context, 'A post can have up to $postMaxPhotos photos.', icon: LucideIcons.image);
      return;
    }
    final f = await pickFileSheet(context, title: 'Add a photo');
    if (f == null || !mounted) return;
    final problem = FileService.check(f, 'post_media');
    if (problem != null) {
      showToast(context, problem, icon: LucideIcons.circleAlert);
      return;
    }
    final p = _Photo(f);
    setState(() => photos.add(p));
    _upload(p);
  }

  Future<void> _upload(_Photo p) async {
    setState(() {
      p.failed = false;
      p.progress = 0;
    });
    try {
      final s = await FileService.instance.upload(p.file, 'post_media', onProgress: (v) {
        if (mounted) setState(() => p.progress = v);
      });
      p.fileId = s.id;
      if (p.removed || (!mounted && !posted)) _discard(p);
      if (mounted) setState(() {});
    } catch (e) {
      if (!mounted || p.removed) return;
      setState(() => p.failed = true);
      showApiError(context, e);
    }
  }

  /// A photo that isn't posted needn't stay on the server.
  void _discard(_Photo p) {
    final id = p.fileId;
    if (id != null) unawaited(FileService.instance.delete(id).catchError((_) {}));
  }

  void _remove(_Photo p) {
    p.removed = true;
    setState(() => photos.remove(p));
    _discard(p);
  }

  // ---- video ----

  Future<void> _addVideo() async {
    if (busy || !requireVerified(context)) return;
    if (photos.isNotEmpty || video != null) {
      showToast(context, video != null ? 'A post can have one video.' : 'A post has either photos or one video. Remove the photos to add a video.', icon: LucideIcons.video);
      return;
    }
    try {
      // The count may have changed since, on another phone say.
      final plan = await plans.loadMine();
      if (!mounted) return;
      final u = plan.videoPosts;
      if (!u.included) {
        await push(context, const PlansScreen());
        if (mounted) unawaited(plans.refreshQuietly());
        return;
      }
      if (u.usedUp) {
        await showUsageLimit(context, u, planName: plan.plan.name);
        return;
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
      return;
    }
    final path = await pickVideoSheet(context, maxDuration: const Duration(seconds: postMaxVideoSec));
    if (path == null) return;
    final tools = VideoTools.instance;
    VideoCut? cut;
    try {
      final info = await tools.probe(path);
      if (mounted) cut = await push<VideoCut>(context, VideoEditScreen(path: path, info: info), fullscreen: true);
    } on VideoProblem catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    }
    // Photos can't have been added meanwhile unless two sheets were open.
    if (cut == null || !mounted || photos.isNotEmpty || video != null) {
      unawaited(tools.discard(path));
      return;
    }
    final v = _Video(path, cut);
    setState(() => video = v);
    unawaited(_send(v));
  }

  /// Compress, upload the video, upload the cover. The video goes first: its
  /// request is where the server checks the plan, before any bytes are sent.
  Future<void> _send(_Video v) async {
    void show(String step, [double progress = 0]) {
      if (mounted && !v.removed) {
        setState(() {
          v.step = step;
          v.progress = progress;
        });
      }
    }

    setState(() => v.problem = null);
    try {
      if (v.fileId == null) {
        if (v.file == null) {
          show('Preparing video');
          final (f, sec) = await VideoTools.instance.compress(v.path, id: v.task, start: v.cut.start, end: v.cut.end, onProgress: (x) => show('Preparing video', x));
          if (v.removed) return;
          v.file = f;
          v.seconds = sec;
        }
        show('Uploading video');
        v.fileId = (await FileService.instance.upload(v.file!, 'feed_video', durationSec: v.seconds, cancelled: () => v.removed, onProgress: (x) => show('Uploading video', x))).id;
        v.file = null;
      }
      if (!v.removed) {
        show('Uploading cover');
        final cover = LocalFile(bytes: v.cut.cover, name: 'cover.jpg', mime: 'image/jpeg');
        v.coverId = (await FileService.instance.upload(cover, 'feed_video_thumb', cancelled: () => v.removed, onProgress: (x) => show('Uploading cover', x))).id;
      }
      // Removed while the last request was on its way.
      if (v.removed) _discardVideo(v);
      if (mounted) setState(() {});
    } catch (e) {
      if (v.removed) return _discardVideo(v);
      if (!mounted || e is VideoCancelled) return;
      setState(() => v.problem = switch (e) {
            VideoProblem() => e.message,
            ApiException(code: 'PLAN_LIMIT_REACHED') => planLimitText(e),
            ApiException() => e.code == 'VALIDATION_FAILED' ? (e.fields.values.firstOrNull ?? e.message) : apiErrorText(e),
            _ => 'Something went wrong. Try again.',
          });
      // The tile says the rest; a plan limit also gets its sheet.
      if (e is ApiException && e.code == 'PLAN_LIMIT_REACHED') {
        showApiError(context, e);
        unawaited(plans.refreshQuietly());
      }
    }
  }

  /// Stops what is still running and leaves nothing behind.
  void _drop(_Video v) {
    v.removed = true;
    unawaited(VideoTools.instance.cancel(v.task));
    unawaited(VideoTools.instance.discard(v.path));
    _discardVideo(v);
  }

  void _discardVideo(_Video v) {
    for (final id in [v.fileId, v.coverId]) {
      if (id != null) unawaited(FileService.instance.delete(id).catchError((_) {}));
    }
    v.fileId = v.coverId = null;
  }

  void _removeVideo(_Video v) {
    setState(() => video = null);
    _drop(v);
  }

  // ---- tags ----

  void _addTag(String raw) {
    final t = cleanTag(raw);
    setState(() {
      if (raw.trim().isEmpty) {
        tagError = null;
      } else if (t == null) {
        tagError = 'Use letters, numbers, - and _ (up to 30).';
      } else if (tags.any((x) => x.toLowerCase() == t.toLowerCase())) {
        tagError = null;
        tagInput.clear();
      } else if (tags.length >= postMaxTags) {
        tagError = 'A post can have up to $postMaxTags tags.';
      } else {
        tagError = null;
        tags.add(t);
        tagInput.clear();
      }
    });
  }

  // ---- post ----

  Future<void> _post() async {
    if (!_ready || !requireVerified(context)) return;
    // A tag typed but not added yet.
    if (tagInput.text.trim().isNotEmpty) {
      _addTag(tagInput.text);
      if (tagError != null) return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      var agreed = false;
      final g = guidelines ??= await svc.guidelines();
      if (!g.accepted) {
        if (!mounted || !await askGuidelines(context, g)) return;
        agreed = true;
      }
      FeedPost p;
      try {
        p = await _create(agreed);
      } on ApiException catch (e) {
        if (e.code != 'GUIDELINES_NOT_ACCEPTED') rethrow;
        // A new version came out meanwhile.
        final now = guidelines = await svc.guidelines();
        if (!mounted || !await askGuidelines(context, now)) return;
        p = await _create(true);
      }
      posted = true;
      if (video case final v?) {
        unawaited(VideoTools.instance.discard(v.path));
        unawaited(plans.refreshQuietly());
      }
      if (!mounted) return;
      showToast(context, p.underReview ? 'Posted. It\'s under review for now.' : 'Posted.');
      Navigator.of(context).pop(p);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'PREMIUM_REQUIRED') {
        push(context, const PlansScreen());
      } else if (e.status == 422 || e.status == 400) {
        // Contact details, ID numbers, language, fees: the server's words.
        final tag = e.fields.entries.where((x) => x.key.startsWith('tags')).firstOrNull?.value;
        setState(() {
          tagError = tag;
          if (tag == null) error = e.fields.values.firstOrNull ?? e.message;
        });
      } else {
        showApiError(context, e);
        if (e.code == 'PLAN_LIMIT_REACHED') unawaited(plans.refreshQuietly());
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<FeedPost> _create(bool agreed) => svc.create(body: text.text, tags: tags, mediaFileIds: [for (final p in photos) p.fileId!], videoFileId: video?.fileId, thumbnailFileId: video?.coverId, guidelinesAccepted: agreed);

  Future<void> _close() async {
    if (busy) return;
    if (_dirty && !await confirm(context, title: 'Discard this post?', message: 'What you wrote isn\'t saved.', action: 'Discard')) return;
    if (!mounted) return;
    for (final p in photos) {
      p.removed = true;
      _discard(p);
    }
    // The video goes in dispose.
    Navigator.of(context).pop();
  }

  /// Photo and video buttons. What the plan says about videos is asked each
  /// time this screen opens.
  Widget _attach() => ListenableBuilder(
        listenable: plans,
        builder: (context, _) {
          final u = plans.mine?.videoPosts;
          final String note;
          if (u == null || (u.included && u.limit == null)) {
            note = 'Up to $postMaxPhotos photos, or 1 video of up to $postMaxVideoSec seconds.';
          } else if (!u.included) {
            note = 'Up to $postMaxPhotos photos. Videos: available on higher plans.';
          } else {
            note = ['Videos: ${u.used} / ${u.limit} this month', if (u.usedUp && u.resetsAt != null) 'more from ${Fmt.dayMonth(u.resetsAt!)}'].join(' · ');
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _Attach(icon: LucideIcons.image, label: photos.isEmpty ? 'Photo' : 'Photo (${photos.length}/$postMaxPhotos)', onTap: _addPhoto),
              const SizedBox(width: 8),
              _Attach(icon: LucideIcons.video, label: 'Video', locked: u != null && (!u.included || u.usedUp), onTap: _addVideo),
            ]),
            const SizedBox(height: 10),
            Text(note, style: AppText.caption),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) {
    final suggested = _suggested;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (done, _) {
        if (!done) _close();
      },
      child: Scaffold(
        appBar: TopBar(showBack: false, title: 'New post', actions: [CircleIconButton(LucideIcons.x, onTap: _close)]),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl),
          children: [
            Row(children: [
              const MyAvatar(size: 40, hue: 5, fallbackName: 'Meera Kulkarni'),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(Session.instance.user?.fullName ?? 'Adv. Meera Kulkarni', style: AppText.titleSm, maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('Posting to advocates on Advo360', style: AppText.caption),
                ]),
              ),
            ]),
            const SizedBox(height: Space.md),
            TextField(
              controller: text,
              maxLines: null,
              minLines: 5,
              textCapitalization: TextCapitalization.sentences,
              style: AppText.body.copyWith(color: AppColors.ink, fontSize: 16.5),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: 'Share an update, a judgment note or a question for the Bar…',
                hintMaxLines: 3,
                hintStyle: AppText.body.copyWith(color: AppColors.ink4, fontSize: 16.5),
              ),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: error == null ? const SizedBox.shrink() : Text(error!, style: AppText.caption.copyWith(color: AppColors.oxblood))),
              const SizedBox(width: 8),
              Text('${postMaxChars - _left} / $postMaxChars', style: AppText.caption.copyWith(color: _left < 0 ? AppColors.oxblood : AppColors.ink3)),
            ]),
            const SizedBox(height: Space.sm),
            if (photos.isNotEmpty) ...[
              GridView.count(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [for (final p in photos) _Thumb(p: p, onRemove: busy ? null : () => _remove(p), onRetry: () => _upload(p))],
              ),
              const SizedBox(height: Space.sm),
            ],
            if (video case final v?) ...[
              _VideoTile(v: v, onRemove: busy ? null : () => _removeVideo(v), onRetry: () => _send(v)),
              const SizedBox(height: Space.sm),
            ],
            _attach(),
            const SizedBox(height: Space.lg),
            const Divider(),
            const SizedBox(height: Space.md),
            Text('Tags', style: AppText.label.copyWith(color: AppColors.ink2)),
            const SizedBox(height: 10),
            if (tags.isNotEmpty) ...[
              Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tags) ChoiceChipX('#$t', icon: LucideIcons.x, selected: true, onTap: () => setState(() => tags.remove(t)))]),
              const SizedBox(height: 10),
            ],
            if (tags.length < postMaxTags)
              AppField(
                label: 'Add a tag',
                controller: tagInput,
                hint: 'Bail, Pune, DistrictCourt',
                error: tagError,
                textInputAction: TextInputAction.done,
                onChanged: (v) {
                  // A space or comma ends a tag.
                  if (RegExp(r'[\s,]$').hasMatch(v)) _addTag(v);
                },
                onSubmitted: _addTag,
              ),
            if (suggested.isNotEmpty && tags.length < postMaxTags) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final t in suggested) ChoiceChipX('#$t', icon: LucideIcons.plus, selected: false, onTap: () => setState(() => tags.add(t)))]),
            ],
            const SizedBox(height: Space.lg),
            const NoteBox('No phone numbers, emails, ID numbers or fees. Posts can\'t be edited later, only deleted.'),
          ],
        ),
        bottomNavigationBar: BottomActionBar(
          child: ListenableBuilder(
            listenable: Session.instance,
            builder: (context, _) => VerifiedGate(child: AppButton(busy ? 'Posting…' : (_uploading ? (video == null ? 'Uploading photos…' : '${video!.step}…') : 'Post'), onTap: _ready ? _post : null)),
          ),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.p, required this.onRemove, required this.onRetry});
  final _Photo p;
  final VoidCallback? onRemove;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: Radii.rMd,
        child: Stack(fit: StackFit.expand, children: [
          LocalFilePreview(p.file),
          if (p.failed)
            GestureDetector(onTap: onRetry, child: const ColoredBox(color: Color(0x99000000), child: Icon(LucideIcons.rotateCw, size: 20, color: Colors.white, semanticLabel: 'Try again')))
          else if (p.fileId == null)
            ColoredBox(color: const Color(0x66000000), child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(value: p.progress > 0 && p.progress < 1 ? p.progress : null, strokeWidth: 2, color: Colors.white)))),
          Positioned(
            right: 4,
            top: 4,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Color(0xB3000000), shape: BoxShape.circle), child: const Icon(LucideIcons.x, size: 14, color: Colors.white, semanticLabel: 'Remove photo')),
            ),
          ),
        ]),
      );
}

class _VideoTile extends StatelessWidget {
  const _VideoTile({required this.v, required this.onRemove, required this.onRetry});
  final _Video v;
  final VoidCallback? onRemove;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final problem = v.problem;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
      child: Row(children: [
        ClipRRect(
          borderRadius: Radii.rSm,
          child: SizedBox(
            width: 84,
            height: 84,
            child: Stack(fit: StackFit.expand, children: [
              Image.memory(v.cut.cover, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.surfaceSunk)),
              const Center(child: VideoPlayBadge(size: 32)),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Video · ${Fmt.clock(v.seconds ?? videoSeconds(v.cut.length))}', style: AppText.titleSm),
            const SizedBox(height: 3),
            if (problem != null) ...[
              Text(problem, style: AppText.caption.copyWith(color: AppColors.oxblood)),
              const SizedBox(height: 4),
              TextLink('Try again', onTap: onRetry),
            ] else if (v.ready)
              Text('Ready to post', style: AppText.caption)
            else ...[
              Text(v.progress > 0 ? '${v.step} · ${(v.progress * 100).round()}%' : '${v.step}…', style: AppText.caption),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(value: v.progress > 0 && v.progress < 1 ? v.progress : null, minHeight: 5, color: AppColors.navy, backgroundColor: AppColors.surfaceSunk),
              ),
            ],
          ]),
        ),
        const SizedBox(width: 8),
        CircleIconButton(LucideIcons.x, size: 32, onTap: onRemove),
      ]),
    );
  }
}

class _Attach extends StatelessWidget {
  const _Attach({required this.icon, required this.label, this.locked = false, required this.onTap});
  final IconData icon;
  final String label;
  final bool locked;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 64,
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.rMd, border: Border.all(color: AppColors.line)),
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 19, color: AppColors.ink2),
                  const SizedBox(height: 4),
                  Text(label, style: AppText.caption.copyWith(color: AppColors.ink2)),
                ]),
              ),
              if (locked) const Positioned(right: 8, top: 8, child: Icon(LucideIcons.crown, size: 13, color: AppColors.brass)),
            ]),
          ),
        ),
      );
}
