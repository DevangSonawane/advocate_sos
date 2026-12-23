import 'package:flutter/services.dart';

import '../nearby/chamber_location_field.dart';
import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/advocate_service.dart';
import '../../data/api/api_error.dart';
import '../../data/api/file_service.dart';
import '../../data/api/me_service.dart';
import '../../state/session.dart';
import '../courts/court_picker.dart';

/// Name, city and photo go to `PATCH /v1/me`. For advocates, the card's
/// fields (About, chamber, practice areas, court, languages, open to work)
/// go to `PATCH /v1/advocates/me`, whose answer refreshes the card.
/// Email, phone and role can't be changed yet.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final u = Session.instance.user;
  late final name = TextEditingController(text: u?.fullName ?? '');
  late final city = TextEditingController(text: u?.city ?? '');
  final newLanguage = TextEditingController();
  late List<String> languages = [...?u?.languages];
  Map<String, String> errors = {};
  bool saving = false;

  // Advocate card (`GET /v1/advocates/me`)
  bool get advocate => u?.isAdvocate ?? false;
  AdvocateProfile? card = AdvocateService.instance.cachedProfile;
  bool cardLoading = false;
  ApiException? cardError;
  final bio = TextEditingController();
  final chamber = TextEditingController();
  Set<String> areas = {};
  String? courtId;
  String? courtName;
  bool openToWork = false;

  @override
  void initState() {
    super.initState();
    if (card != null) _fill(card!);
    if (advocate) _loadCard();
  }

  void _fill(AdvocateProfile p) {
    bio.text = p.bio ?? '';
    chamber.text = p.chamberAddress ?? '';
    areas = {...p.practiceAreas};
    courtId = p.primaryCourt?.id;
    courtName = p.primaryCourt?.name;
    openToWork = p.openToWork;
    languages = [...p.languages];
  }

  Future<void> _loadCard() async {
    // Only fill from the server when nothing's been typed yet.
    final fresh = card == null;
    setState(() {
      cardLoading = fresh;
      cardError = null;
    });
    try {
      final p = await AdvocateService.instance.profile();
      if (!mounted) return;
      setState(() {
        if (fresh) _fill(p);
        card = p;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => cardError = e);
    } finally {
      if (mounted) setState(() => cardLoading = false);
    }
  }

  /// Practice areas and court are locked while a review is running.
  bool get pending => card?.pending ?? (u?.advocateStatus == 'pending');

  Future<void> _pickCourt() async {
    final c = await showPageSheet<Court>(context, CourtPickerScreen(selectedId: courtId));
    if (c == null || !mounted) return;
    setState(() {
      courtId = c.id;
      courtName = c.name;
      errors.remove('primaryCourtId');
    });
  }

  // Photo
  LocalFile? photo;
  double? progress;
  bool photoBusy = false;

  @override
  void dispose() {
    name.dispose();
    city.dispose();
    newLanguage.dispose();
    bio.dispose();
    chamber.dispose();
    super.dispose();
  }

  bool get signedIn => u != null;

  void _addLanguage() {
    final l = newLanguage.text.trim();
    if (l.isEmpty) return;
    if (l.length > 40) {
      setState(() => errors['languages'] = 'Keep each language under 40 characters.');
      return;
    }
    if (languages.length >= 10) {
      setState(() => errors['languages'] = 'Up to 10 languages.');
      return;
    }
    setState(() {
      errors.remove('languages');
      if (!languages.any((x) => x.toLowerCase() == l.toLowerCase())) languages.add(l);
      newLanguage.clear();
    });
  }

  static bool _same(List<String> a, List<String> b) => a.join('\u0000') == b.join('\u0000');

  Future<void> _save() async {
    final n = name.text.trim();
    final c = city.text.trim();
    final b = bio.text.trim();
    final ch = chamber.text.trim();
    final cardReady = advocate && card != null;
    final e = <String, String>{};
    if (n.length < 2 || n.length > 100) e['fullName'] = 'Enter 2–100 characters.';
    if (c.length > 100) e['city'] = 'Keep it under 100 characters.';
    if (cardReady) {
      if (b.length > 500) e['bio'] = 'Keep it under 500 characters (${b.length} now).';
      if (ch.length > 200) e['chamberAddress'] = 'Keep it under 200 characters.';
      if (!pending && (areas.isEmpty || areas.length > 6)) e['practiceAreas'] = 'Pick 1 to 6 practice areas.';
    }
    setState(() => errors = e);
    if (e.isNotEmpty || u == null) return;

    // Send only what changed, each to the API that owns it.
    final nameChanged = n != u!.fullName;
    final cityChanged = (c.isEmpty ? null : c) != u!.city;
    // An advocate's languages live on the card (saving them there also
    // updates the account), so they go with the card when it's loaded.
    final langOnCard = cardReady;
    final langChanged = !_same(languages, langOnCard ? card!.languages : u!.languages);
    final orderedAreas = [
      for (final k in practiceAreas.keys)
        if (areas.contains(k)) k,
    ];
    final bioChanged = cardReady && (b.isEmpty ? null : b) != card!.bio;
    final chamberChanged = cardReady && (ch.isEmpty ? null : ch) != card!.chamberAddress;
    final areasChanged = cardReady && !pending && !_same(orderedAreas, card!.practiceAreas);
    final courtChanged = cardReady && !pending && courtId != null && courtId != card!.primaryCourt?.id;
    final openChanged = cardReady && openToWork != card!.openToWork;
    final meChanged = nameChanged || cityChanged || (langChanged && !langOnCard);
    final cardChanged = bioChanged || chamberChanged || areasChanged || courtChanged || openChanged || (langChanged && langOnCard);
    if (!meChanged && !cardChanged) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => saving = true);
    try {
      if (meChanged) {
        await MeService.instance.update(fullName: nameChanged ? n : null, languages: langChanged && !langOnCard ? languages : null, city: cityChanged ? (c.isEmpty ? null : c) : MeService.unchanged);
      }
      if (cardChanged) {
        final p = await AdvocateService.instance.updateProfile(
          bio: bioChanged ? (b.isEmpty ? null : b) : MeService.unchanged,
          chamberAddress: chamberChanged ? (ch.isEmpty ? null : ch) : MeService.unchanged,
          practiceAreas: areasChanged ? orderedAreas : null,
          languages: langChanged && langOnCard ? languages : null,
          openToWork: openChanged ? openToWork : null,
          primaryCourtId: courtChanged ? courtId : null,
        );
        if (mounted) setState(() => card = p);
      }
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showToast(context, 'Profile saved');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'VERIFICATION_PENDING') {
        // Status changed under us: lock the fields and reload the card.
        _loadCard();
        showToast(context, 'Practice areas and court can\'t change while your verification is being reviewed.', icon: LucideIcons.lock);
        return;
      }
      setState(() => errors = {for (final x in e.fields.entries) x.key.split('.').first.split('[').first: x.value});
      if (e.fields.isEmpty || e.fields.containsKey('')) showToast(context, e.fields[''] ?? e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _fieldError(String key) => errors[key] == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(errors[key]!, style: AppText.caption.copyWith(color: AppColors.oxblood)),
        );

  List<Widget> _advocateFields() {
    if (cardLoading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: Space.lg),
          child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
        ),
      ];
    }
    if (card == null) {
      final e = cardError;
      final text = e == null
          ? 'Couldn\'t load your advocate profile.'
          : e.isNetwork
          ? 'Couldn\'t load your advocate profile. Check your connection.'
          : e.status == 404 || e.status == 501
          ? 'About, practice areas and court can\'t be edited yet. Try again later.'
          : e.message;
      return [NoteBox(text, icon: LucideIcons.circleAlert), const SizedBox(height: 10), AppButton('Try again', tone: ButtonTone.secondary, onTap: _loadCard), const SizedBox(height: Space.lg)];
    }
    final locked = pending;
    return [
      AppField(
        label: 'About',
        controller: bio,
        hint: 'Your practice, experience and the matters you take on',
        maxLines: 5,
        keyboard: TextInputType.multiline,
        error: errors['bio'],
        helper: '${bio.text.characters.length}/500',
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: Space.md),
      AppField(label: 'Chamber', controller: chamber, hint: 'e.g. Chamber 214, Bar Room, District Court', maxLines: 2, error: errors['chamberAddress']),
      const SizedBox(height: Space.sm),
      const ChamberLocationField(),
      const SizedBox(height: Space.lg),
      Text('Practice areas', style: AppText.label.copyWith(color: AppColors.ink2)),
      const SizedBox(height: 8),
      Opacity(
        opacity: locked ? 0.5 : 1,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in practiceAreas.entries)
              ChoiceChipX(
                a.value,
                selected: areas.contains(a.key),
                onTap: locked
                    ? null
                    : () => setState(() {
                        errors.remove('practiceAreas');
                        if (!areas.remove(a.key)) {
                          if (areas.length >= 6) {
                            errors['practiceAreas'] = 'Up to 6 practice areas.';
                          } else {
                            areas.add(a.key);
                          }
                        }
                      }),
              ),
          ],
        ),
      ),
      _fieldError('practiceAreas'),
      const SizedBox(height: Space.lg),
      Text('Primary court', style: AppText.label.copyWith(color: AppColors.ink2)),
      const SizedBox(height: 8),
      Opacity(
        opacity: locked ? 0.5 : 1,
        child: Pressable(
          onTap: locked ? null : _pickCourt,
          child: Container(
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: errors['primaryCourtId'] != null ? AppColors.oxblood : AppColors.line),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.gavel, size: 18, color: AppColors.ink2),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(courtName ?? 'Choose a court', style: AppText.body.copyWith(color: courtName == null ? AppColors.ink3 : AppColors.ink)),
                ),
                Icon(locked ? LucideIcons.lock : LucideIcons.chevronDown, size: 18, color: AppColors.ink3),
              ],
            ),
          ),
        ),
      ),
      _fieldError('primaryCourtId'),
      if (locked) ...[const SizedBox(height: 8), Text('Practice areas and court are locked while your verification is being reviewed.', style: AppText.caption)],
      const SizedBox(height: Space.lg),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Open to work', style: AppText.titleSm),
                Text('Show firms and colleagues you\'re taking on work', style: AppText.caption),
              ],
            ),
          ),
          AppSwitch(value: openToWork, onChanged: (v) => setState(() => openToWork = v)),
        ],
      ),
      _fieldError('openToWork'),
      const SizedBox(height: Space.lg),
    ];
  }

  Future<void> _changePhoto() async {
    final hasPhoto = Session.instance.user?.avatarUrl != null;
    final f = await pickFileSheet(context, title: 'Profile photo', frontCamera: true, onRemove: hasPhoto ? _removePhoto : null);
    if (f == null || !mounted) return;
    final problem = FileService.check(f, 'avatar');
    if (problem != null) {
      showToast(context, problem, icon: LucideIcons.circleAlert);
      return;
    }
    setState(() {
      photo = f;
      photoBusy = true;
      progress = 0;
    });
    try {
      final stored = await FileService.instance.upload(f, 'avatar', onProgress: (p) => mounted ? setState(() => progress = p) : null);
      await MeService.instance.update(avatarFileId: stored.id);
      if (mounted) showToast(context, 'Photo updated');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => photo = null);
      e.code == 'PLAN_LIMIT_REACHED' ? showApiError(context, e) : showToast(context, e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => photoBusy = false);
    }
  }

  Future<void> _removePhoto() async {
    setState(() => photoBusy = true);
    try {
      await MeService.instance.update(avatarFileId: null);
      if (!mounted) return;
      setState(() => photo = null);
      showToast(context, 'Photo removed');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => photoBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Session.instance,
      builder: (context, _) {
        final user = Session.instance.user;
        return Scaffold(
          appBar: const TopBar(title: 'Edit profile'),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xl),
            children: [
              if (!signedIn) ...[const NoteBox('Log in to edit your profile.', icon: LucideIcons.info), const SizedBox(height: Space.lg)],
              Center(
                child: Pressable(
                  onTap: !signedIn || photoBusy ? null : _changePhoto,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Avatar(user?.fullName ?? 'You', size: 104, hue: 5, photo: photo == null ? null : MemoryImage(photo!.bytes), photoUrl: user?.avatarUrl, photoCacheKey: user?.avatarCacheKey),
                      if (photoBusy)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), shape: BoxShape.circle),
                            alignment: Alignment.center,
                            child: SizedBox(
                              width: 30,
                              height: 30,
                              child: CircularProgressIndicator(strokeWidth: 2.5, value: progress == null || progress! >= 1 ? null : progress, color: Colors.white),
                            ),
                          ),
                        ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppColors.ink,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.paper, width: 3),
                          ),
                          child: const Icon(LucideIcons.camera, size: 15, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(child: Text(photoBusy ? (progress != null && progress! < 1 ? 'Uploading ${(progress! * 100).round()}%' : 'Saving…') : 'Change photo', style: AppText.caption)),
              const SizedBox(height: Space.xl),
              AppField(label: 'Full name', controller: name, enabled: signedIn, error: errors['fullName'], textInputAction: TextInputAction.next),
              const SizedBox(height: Space.md),
              AppField(label: 'City', controller: city, hint: 'e.g. Pune', enabled: signedIn, error: errors['city']),
              const SizedBox(height: Space.md),
              if (advocate) ...[const SizedBox(height: Space.sm), ..._advocateFields()],
              Text('Languages', style: AppText.label.copyWith(color: AppColors.ink2)),
              const SizedBox(height: 8),
              if (languages.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final l in languages) ChoiceChipX(l, selected: true, icon: LucideIcons.x, onTap: !signedIn ? null : () => setState(() => languages.remove(l)))],
                ),
              const SizedBox(height: 10),
              AppField(
                label: 'Add a language',
                controller: newLanguage,
                hint: 'e.g. Marathi',
                enabled: signedIn,
                error: errors['languages'],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addLanguage(),
                suffix: Pressable(
                  onTap: _addLanguage,
                  child: const Icon(LucideIcons.plus, size: 20, color: AppColors.ink2),
                ),
              ),
              const SizedBox(height: Space.xl),
              if (user != null) ...[
                KeyValue('Email', user.email ?? '—'),
                KeyValue('Mobile', user.phone ?? '—'),
                const SizedBox(height: 6),
                Text('Email and mobile can\'t be changed yet.', style: AppText.caption),
              ],
            ],
          ),
          bottomNavigationBar: BottomActionBar(child: AppButton(saving ? 'Saving…' : 'Save', onTap: !signedIn || saving || photoBusy ? null : _save)),
        );
      },
    );
  }
}
