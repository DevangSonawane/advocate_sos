import 'package:flutter/services.dart';

import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/file_service.dart';
import '../../data/api/me_service.dart';
import '../../state/session.dart';

/// `PATCH /v1/me`: name, city, languages and the profile photo. Email,
/// phone and role can't be changed yet.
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

  // Photo
  LocalFile? photo;
  double? progress;
  bool photoBusy = false;

  @override
  void dispose() {
    name.dispose();
    city.dispose();
    newLanguage.dispose();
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

  Future<void> _save() async {
    final n = name.text.trim();
    final c = city.text.trim();
    final e = <String, String>{};
    if (n.length < 2 || n.length > 100) e['fullName'] = 'Enter 2–100 characters.';
    if (c.length > 100) e['city'] = 'Keep it under 100 characters.';
    setState(() => errors = e);
    if (e.isNotEmpty || u == null) return;

    // Send only what changed.
    final nameChanged = n != (u!.fullName);
    final cityChanged = (c.isEmpty ? null : c) != u!.city;
    final langChanged = languages.join('\u0000') != u!.languages.join('\u0000');
    if (!nameChanged && !cityChanged && !langChanged) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => saving = true);
    try {
      await MeService.instance.update(
        fullName: nameChanged ? n : null,
        languages: langChanged ? languages : null,
        city: cityChanged ? (c.isEmpty ? null : c) : MeService.unchanged,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showToast(context, 'Profile saved');
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => errors = {for (final x in e.fields.entries) x.key.split('.').first: x.value});
      if (e.fields.isEmpty || e.fields.containsKey('')) showToast(context, e.fields[''] ?? e.message, icon: LucideIcons.circleAlert);
    } finally {
      if (mounted) setState(() => saving = false);
    }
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
      showToast(context, e.message, icon: LucideIcons.circleAlert);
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
              if (!signedIn) ...[
                const NoteBox('Log in to edit your profile.', icon: LucideIcons.info),
                const SizedBox(height: Space.lg),
              ],
              Center(
                child: Pressable(
                  onTap: !signedIn || photoBusy ? null : _changePhoto,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Avatar(
                      user?.fullName ?? 'You',
                      size: 104,
                      hue: 5,
                      photo: photo == null ? null : MemoryImage(photo!.bytes),
                      photoUrl: user?.avatarUrl,
                      photoCacheKey: user?.avatarCacheKey,
                    ),
                    if (photoBusy)
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 2.5, value: progress == null || progress! >= 1 ? null : progress, color: Colors.white)),
                        ),
                      ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle, border: Border.all(color: AppColors.paper, width: 3)),
                        child: const Icon(LucideIcons.camera, size: 15, color: Colors.white),
                      ),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Center(child: Text(photoBusy ? (progress != null && progress! < 1 ? 'Uploading ${(progress! * 100).round()}%' : 'Saving…') : 'Change photo', style: AppText.caption)),
              const SizedBox(height: Space.xl),
              AppField(label: 'Full name', controller: name, enabled: signedIn, error: errors['fullName'], textInputAction: TextInputAction.next),
              const SizedBox(height: Space.md),
              AppField(label: 'City', controller: city, hint: 'e.g. Pune', enabled: signedIn, error: errors['city']),
              const SizedBox(height: Space.md),
              Text('Languages', style: AppText.label.copyWith(color: AppColors.ink2)),
              const SizedBox(height: 8),
              if (languages.isNotEmpty)
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final l in languages)
                    ChoiceChipX(l, selected: true, icon: LucideIcons.x, onTap: !signedIn ? null : () => setState(() => languages.remove(l))),
                ]),
              const SizedBox(height: 10),
              AppField(
                label: 'Add a language',
                controller: newLanguage,
                hint: 'e.g. Marathi',
                enabled: signedIn,
                error: errors['languages'],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addLanguage(),
                suffix: Pressable(onTap: _addLanguage, child: const Icon(LucideIcons.plus, size: 20, color: AppColors.ink2)),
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
