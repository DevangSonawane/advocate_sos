import 'dart:async';
import 'dart:typed_data';

import '../../core/media/pick_file.dart';
import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/chat_service.dart';
import '../../data/api/file_service.dart';
import '../../data/api/nearby_service.dart';
import '../../data/api/pager.dart';
import '../../state/session.dart';
import '../client/advocate_profile_screen.dart';
import 'chat_screen.dart';

/// Advocates only, and only once verified (the demo is a verified advocate).
bool get canCreateGroup => Session.instance.user == null || Session.instance.user!.isVerifiedAdvocate;

Future<void> newGroup(BuildContext context) async {
  if (!canCreateGroup) return showToast(context, 'Available once your enrolment is verified.', icon: LucideIcons.badgeCheck);
  final t = await push<ChatThreadInfo>(context, const NewGroupScreen(), fullscreen: true);
  if (t != null && context.mounted) push(context, ChatScreen(threadId: t.id, title: t.title, thread: t));
}

/// The ids a 422 `MEMBERS_NOT_AVAILABLE` names.
Set<String> unavailableMembers(ApiException e) => e.code != 'MEMBERS_NOT_AVAILABLE' ? const {} : {for (final i in (e.details?['userIds'] as List? ?? const [])) '$i'};

/// Pick several verified advocates. Pops the chosen cards.
class MemberPickerScreen extends StatefulWidget {
  const MemberPickerScreen({super.key, this.selected = const [], this.exclude = const {}, this.blocked = const {}, this.limit = groupAddMax, this.action = 'Done'});
  final List<AdvocateCard> selected;

  /// Already in the group.
  final Set<String> exclude;

  /// The server said they can't be added. It never says why.
  final Set<String> blocked;
  final int limit;
  final String action;
  @override
  State<MemberPickerScreen> createState() => _MemberPickerScreenState();
}

class _MemberPickerScreenState extends State<MemberPickerScreen> {
  final q = TextEditingController();
  Timer? _debounce;
  String? query;
  late final chosen = {for (final a in widget.selected) a.id: a};
  late final pager = Pager<AdvocateCard>((c) async {
    final (items, next) = await NearbyService.instance.search(filters: AdvocateFilters(q: query), cursor: c);
    final me = ChatService.instance.myId;
    return ([for (final a in items) if (a.id != me && !widget.exclude.contains(a.id)) a], next);
  });

  @override
  void initState() {
    super.initState();
    pager.load(reset: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    q.dispose();
    pager.dispose();
    super.dispose();
  }

  void _search(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final n = v.trim().length < 2 ? null : v.trim();
      if (n == query) return;
      query = n;
      pager.load(reset: true);
    });
  }

  void _toggle(AdvocateCard a) {
    if (!chosen.containsKey(a.id) && chosen.length >= widget.limit) {
      return showToast(context, 'You can add ${widget.limit} ${widget.limit == 1 ? 'person' : 'people'} at a time.', icon: LucideIcons.info);
    }
    setState(() => chosen.containsKey(a.id) ? chosen.remove(a.id) : chosen[a.id] = a);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const TopBar(title: 'Add advocates'),
        body: PagedList<AdvocateCard>(
          pager: pager,
          fullWidth: true,
          empty: 'No verified advocates found',
          emptyIcon: LucideIcons.userSearch,
          header: [
            Padding(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.sm), child: SearchField(hint: 'Advocate name', controller: q, onChanged: _search)),
            if (chosen.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                child: Wrap(spacing: 8, runSpacing: 8, children: [for (final a in chosen.values) ChoiceChipX(a.name, selected: true, icon: LucideIcons.x, onTap: () => _toggle(a))]),
              ),
          ],
          builder: (context, a) {
            final no = widget.blocked.contains(a.id);
            final on = chosen.containsKey(a.id);
            return Opacity(
              opacity: no ? 0.5 : 1,
              child: ListRow(
                leading: Avatar(a.name, size: 44, verified: a.verified, photoUrl: a.photoUrl),
                title: a.name,
                subtitle: no ? 'Can\'t be added' : [?a.area, ?a.primaryCourt?.name].join(' · '),
                trailing: Icon(on ? LucideIcons.circleCheck : LucideIcons.circle, size: 22, color: on ? AppColors.navy : AppColors.ink4, semanticLabel: on ? 'Selected' : 'Not selected'),
                onTap: no ? null : () => _toggle(a),
              ),
            );
          },
        ),
        bottomNavigationBar: BottomActionBar(child: AppButton(chosen.isEmpty ? widget.action : '${widget.action} (${chosen.length})', onTap: chosen.isEmpty ? null : () => Navigator.of(context).pop(chosen.values.toList()))),
      );
}

/// Picks and uploads a group photo. Returns the file id and the picture.
Future<(String, Uint8List)?> pickGroupPhoto(BuildContext context, {VoidCallback? onRemove, VoidCallback? onUploading}) async {
  final f = await pickFileSheet(context, title: 'Group photo', onRemove: onRemove);
  if (f == null || !context.mounted) return null;
  onUploading?.call();
  try {
    return ((await FileService.instance.upload(f, 'chat_group_photo')).id, f.bytes);
  } catch (e) {
    if (context.mounted) {
      final file = fieldErrors(e)['file'];
      file != null ? showToast(context, file, icon: LucideIcons.circleAlert) : showApiError(context, e);
    }
    return null;
  }
}

/// `POST /v1/chats/groups`. Pops the new thread.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({super.key});
  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

class _NewGroupScreenState extends State<NewGroupScreen> {
  final title = TextEditingController(), desc = TextEditingController();
  List<AdvocateCard> members = const [];
  Set<String> blocked = const {};
  (String, Uint8List)? photo;
  Map<String, String> errors = const {};
  bool busy = false;

  /// Kept for retries after a timeout, so no second group is made.
  String? _key, _keyFor;

  @override
  void dispose() {
    title.dispose();
    desc.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await push<List<AdvocateCard>>(context, MemberPickerScreen(selected: members, blocked: blocked));
    if (r != null && mounted) setState(() => members = r);
  }

  Future<void> _photo() async {
    final p = await pickGroupPhoto(
      context,
      onRemove: photo == null ? null : () => setState(() => photo = null),
      onUploading: () => setState(() => busy = true),
    );
    if (mounted) {
      setState(() {
        busy = false;
        photo = p ?? photo;
      });
    }
  }

  Future<void> _create() async {
    final t = title.text.trim();
    final e = {
      if (t.isEmpty) 'title': 'Name the group.',
      if (t.length > groupTitleMax) 'title': 'Keep it under $groupTitleMax characters.',
      if (desc.text.trim().length > groupDescriptionMax) 'description': 'Keep it under $groupDescriptionMax characters.',
    };
    setState(() => errors = e);
    if (e.isNotEmpty) return;
    if (members.isEmpty) return showToast(context, 'Add at least one advocate.', icon: LucideIcons.userPlus);
    final ids = [for (final m in members) m.id];
    final sig = [t, desc.text.trim(), photo?.$1, ...ids].join('|');
    if (sig != _keyFor) {
      _keyFor = sig;
      _key = ChatService.newKey();
    }
    setState(() => busy = true);
    try {
      final g = await ChatService.instance.createGroup(title: t, description: desc.text, photoFileId: photo?.$1, memberIds: ids, key: _key!);
      if (mounted) Navigator.of(context).pop(g);
    } on ApiException catch (x) {
      if (!mounted) return;
      final no = unavailableMembers(x);
      if (no.isNotEmpty) setState(() => blocked = {...blocked, ...no});
      x.fields.isNotEmpty && x.fields.keys.any((k) => k == 'title' || k == 'description') ? setState(() => errors = x.fields) : showApiError(context, x);
    } catch (x) {
      if (mounted) showApiError(context, x);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: TopBar(title: 'New group', showBack: false, actions: [CircleIconButton(LucideIcons.x, onTap: () => Navigator.of(context).pop())]),
        body: ListView(padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.xxl), children: [
          Center(
            child: Pressable(
              onTap: busy ? null : _photo,
              child: Column(children: [
                ClipOval(child: photo != null ? Image.memory(photo!.$2, width: 84, height: 84, fit: BoxFit.cover) : const IconTile(LucideIcons.camera, size: 84, radius: 42, bg: AppColors.navySoft, fg: AppColors.navy)),
                const SizedBox(height: 8),
                Text(photo == null ? 'Add a photo' : 'Change photo', style: AppText.label.copyWith(color: AppColors.navy)),
              ]),
            ),
          ),
          const SizedBox(height: Space.lg),
          AppField(label: 'Group name', controller: title, hint: 'e.g. Pune criminal bar', error: errors['title']),
          const SizedBox(height: Space.md),
          AppField(label: 'Description (optional)', controller: desc, maxLines: 3, error: errors['description']),
          SectionHeader('Members (${members.length})', action: members.isEmpty ? null : 'Change', onAction: _pick, padding: const EdgeInsets.fromLTRB(0, Space.xl, 0, Space.sm)),
          if (members.isEmpty) AppButton('Add advocates', icon: LucideIcons.userPlus, tone: ButtonTone.secondary, onTap: _pick),
          if (members.isNotEmpty)
            GroupedList(margin: EdgeInsets.zero, inset: 72, children: [
              for (final m in members)
                ListRow(
                  leading: Avatar(m.name, size: 40, verified: m.verified, photoUrl: m.photoUrl),
                  title: m.name,
                  subtitle: blocked.contains(m.id) ? 'Can\'t be added' : m.area,
                  trailing: CircleIconButton(LucideIcons.x, size: 34, onTap: () => setState(() => members = [for (final x in members) if (x.id != m.id) x])),
                ),
            ]),
        ]),
        bottomNavigationBar: BottomActionBar(child: AppButton(busy ? 'Please wait…' : 'Create group', onTap: busy ? null : _create)),
      );
}

/// What [GroupInfoScreen] pops when I am no longer in the group.
const leftGroup = 'left';

/// Group details: name, photo, members and what my role allows.
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.thread});
  final ChatThreadInfo thread;
  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> with LiveRefresh {
  final svc = ChatService.instance;
  late ChatThreadInfo t = widget.thread;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    listenLive(const {'chat:group', 'connect'}, (e) {
      if (e.name == 'connect') return _load().ignore();
      if (e.data['threadId'] != t.id) return;
      // The chat underneath closes itself; only refresh here.
      if (e.data['removed'] != true) _load();
    });
  }

  Future<void> _load() async {
    try {
      final r = await svc.thread(t.id);
      if (mounted) setState(() => t = r);
    } on ApiException catch (e) {
      if (mounted && e.status == 404) Navigator.of(context).pop(leftGroup);
    } catch (_) {}
  }

  Future<void> _run(Future<ChatThreadInfo?> Function() f, {String? done}) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final r = await f();
      if (!mounted) return;
      if (r != null) {
        setState(() => t = r);
      } else {
        await _load();
      }
      if (mounted && done != null) showToast(context, done);
    } on ApiException catch (e) {
      if (!mounted) return;
      showApiError(context, e);
      // Not a member any more, or that person has gone: the reload tells.
      if (e.status == 404 || e.status == 403) await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _add() async {
    final room = groupMax - t.memberCount;
    if (room <= 0) return showToast(context, 'A group can have at most $groupMax members.', icon: LucideIcons.users);
    var blocked = const <String>{};
    var picked = const <AdvocateCard>[];
    while (mounted) {
      final r = await push<List<AdvocateCard>>(
        context,
        MemberPickerScreen(selected: [for (final a in picked) if (!blocked.contains(a.id)) a], blocked: blocked, exclude: {for (final m in t.members) if (!m.left) m.id}, limit: room < groupAddMax ? room : groupAddMax, action: 'Add'),
      );
      if (r == null || !mounted) return;
      picked = r;
      try {
        final x = await svc.addMembers(t.id, [for (final a in r) a.id]);
        if (!mounted) return;
        setState(() => t = x);
        showToast(context, r.length == 1 ? '${r.first.name} added' : '${r.length} people added');
        return;
      } on ApiException catch (e) {
        if (!mounted) return;
        showApiError(context, e);
        final no = unavailableMembers(e);
        if (no.isEmpty) return _load();
        blocked = {...blocked, ...no};
      } catch (e) {
        if (mounted) showApiError(context, e);
        return;
      }
    }
  }

  Future<void> _edit() async {
    final title = TextEditingController(text: t.title), desc = TextEditingController(text: t.group?.description);
    String? err, dErr;
    final ok = await showAppSheet<bool>(
      context,
      title: 'Edit group',
      child: StatefulBuilder(
        builder: (ctx, set) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppField(label: 'Group name', controller: title, error: err),
            const SizedBox(height: Space.md),
            AppField(label: 'Description', controller: desc, maxLines: 3, error: dErr),
            const SizedBox(height: Space.md),
            AppButton('Save', onTap: () {
              final n = title.text.trim().length;
              err = n == 0 ? 'Name the group.' : (n > groupTitleMax ? 'Keep it under $groupTitleMax characters.' : null);
              dErr = desc.text.trim().length > groupDescriptionMax ? 'Keep it under $groupDescriptionMax characters.' : null;
              err != null || dErr != null ? set(() {}) : Navigator.of(ctx).pop(true);
            }),
          ]),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final n = title.text.trim(), d = desc.text.trim();
    final body = <String, Object?>{if (n != t.title) 'title': n, if (d != (t.group?.description ?? '')) 'description': d};
    if (body.isNotEmpty) _run(() => svc.updateGroup(t.id, body), done: 'Saved');
  }

  Future<void> _photo() async {
    var remove = false;
    final p = await pickGroupPhoto(context, onRemove: t.avatarUrl == null ? null : () => remove = true);
    if (!mounted) return;
    if (remove) _run(() => svc.updateGroup(t.id, {'photoFileId': null}), done: 'Photo removed');
    if (p != null) _run(() => svc.updateGroup(t.id, {'photoFileId': p.$1}), done: 'Photo changed');
  }

  bool _canRemove(ChatMember m) => m.id != svc.myId && m.groupRole != 'owner' && (t.isOwner || (t.isAdmin && m.groupRole != 'admin'));

  Future<void> _member(ChatMember m) async {
    final name = m.name ?? 'this person';
    final pick = await showAppSheet<String>(
      context,
      title: m.name ?? 'Member',
      child: Builder(
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: Space.md),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (k, icon, label, show) in [
              ('profile', LucideIcons.circleUser, 'View profile', true),
              ('chat', LucideIcons.messageCircle, 'Message', true),
              ('admin', LucideIcons.shieldCheck, 'Make admin', t.isOwner && m.groupRole == 'member'),
              ('member', LucideIcons.shieldOff, 'Remove as admin', t.isOwner && m.groupRole == 'admin'),
              ('remove', LucideIcons.userMinus, 'Remove from group', _canRemove(m)),
            ])
              if (show)
                ListRow(
                  leading: Icon(icon, size: 20, color: k == 'remove' ? AppColors.oxblood : AppColors.ink2),
                  title: label,
                  titleStyle: k == 'remove' ? AppText.titleSm.copyWith(color: AppColors.oxblood) : null,
                  chevron: false,
                  onTap: () => Navigator.of(ctx).pop(k),
                ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    switch (pick) {
      case 'profile':
        push(context, AdvocateProfileScreen(advocateId: m.id));
      case 'chat':
        try {
          final x = await svc.openWith(m.id);
          if (mounted) push(context, ChatScreen(threadId: x.id, title: x.title, thread: x));
        } catch (e) {
          if (mounted) showApiError(context, e);
        }
      case 'admin' || 'member':
        _run(() => svc.setGroupRole(t.id, m.id, pick));
      case 'remove':
        if (!await confirm(context, title: 'Remove $name?', message: 'They can\'t read this group any more.', action: 'Remove')) return;
        _run(() async {
          await svc.removeMember(t.id, m.id);
          return null;
        }, done: 'Removed');
    }
  }

  Future<void> _end({required bool delete}) async {
    final ok = await confirm(
      context,
      title: delete ? 'Delete this group?' : 'Leave this group?',
      message: delete ? 'The group and its messages disappear for everyone. This can\'t be undone.' : (t.isOwner && t.memberCount > 1 ? 'Another member becomes the owner. You can\'t read the group any more.' : 'You can\'t read the group any more.'),
      action: delete ? 'Delete group' : 'Leave group',
    );
    if (!ok || !mounted) return;
    setState(() => busy = true);
    try {
      await (delete ? svc.deleteGroup(t.id) : svc.leaveGroup(t.id));
      if (mounted) Navigator.of(context).pop(leftGroup);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 404) return Navigator.of(context).pop(leftGroup);
      setState(() => busy = false);
      showApiError(context, e);
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const order = {'owner': 0, 'admin': 1};
    final members = [for (final m in t.members) if (!m.left) m]..sort((a, b) {
        final r = (order[a.groupRole] ?? 2).compareTo(order[b.groupRole] ?? 2);
        return r != 0 ? r : (a.name ?? '').toLowerCase().compareTo((b.name ?? '').toLowerCase());
      });
    final red = AppText.titleSm.copyWith(color: AppColors.oxblood);
    final description = t.group?.description;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) Navigator.of(context).pop(t);
      },
      child: Scaffold(
        appBar: TopBar(actions: [if (t.isAdmin) CircleIconButton(LucideIcons.pencil, onTap: busy ? null : _edit)]),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(bottom: pageBottom(context)),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: Column(children: [
                  Pressable(onTap: t.isAdmin && !busy ? _photo : null, child: ThreadAvatar(t, size: 92)),
                  if (t.isAdmin) ...[const SizedBox(height: 8), TextLink(t.avatarUrl == null ? 'Add a photo' : 'Change photo', onTap: busy ? null : _photo)],
                  const SizedBox(height: Space.md),
                  Text(t.title, style: AppText.h2, textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text(t.memberCount == 1 ? '1 member' : '${t.memberCount} members', style: AppText.bodySm),
                  if (description != null) ...[const SizedBox(height: Space.sm), Text(description, textAlign: TextAlign.center, style: AppText.body.copyWith(color: AppColors.ink))],
                ]),
              ),
              SectionHeader('Members', action: t.isAdmin ? 'Add' : null, onAction: _add),
              GroupedList(inset: 72, children: [
                for (final m in members)
                  ListRow(
                    leading: Avatar(m.name ?? 'Member', size: 42, photoUrl: m.photoUrl, verified: m.role == 'advocate'),
                    title: m.id == svc.myId ? '${m.name ?? 'You'} (you)' : (m.name ?? 'Deleted user'),
                    trailing: switch (m.groupRole) { 'owner' => const Pill('Owner', tone: Tone.brass), 'admin' => const Pill('Admin', tone: Tone.navy), _ => null },
                    chevron: false,
                    onTap: m.id == svc.myId || busy ? null : () => _member(m),
                  ),
              ]),
              const SizedBox(height: Space.lg),
              GroupedList(children: [
                ListRow(title: 'Leave group', titleStyle: red, leading: const Icon(LucideIcons.logOut, size: 20, color: AppColors.oxblood), chevron: false, onTap: busy ? null : () => _end(delete: false)),
                if (t.isOwner) ListRow(title: 'Delete group', titleStyle: red, leading: const Icon(LucideIcons.trash2, size: 20, color: AppColors.oxblood), chevron: false, onTap: busy ? null : () => _end(delete: true)),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
