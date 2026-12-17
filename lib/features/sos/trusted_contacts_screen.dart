import '../../core/ui.dart';
import '../../data/api/api_error.dart';
import '../../data/api/sos_service.dart';
import 'sos_widgets.dart';

/// Trusted contacts (guide §11.d contacts). Up to 10, drag to reorder.
/// Only **confirmed** contacts get alerts and the live map: invite → they
/// accept → you confirm. For privacy the app never says whether a number is
/// on Advo360: `invited` / `accepted` show "Waiting for confirmation".
class TrustedContactsScreen extends StatefulWidget {
  const TrustedContactsScreen({super.key});
  @override
  State<TrustedContactsScreen> createState() => _TrustedContactsScreenState();
}

class _TrustedContactsScreenState extends State<TrustedContactsScreen> {
  List<TrustedContact>? items;
  Object? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final c = await SosService.instance.contacts();
      if (mounted) setState(() => items = c);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  void _put(TrustedContact c) => setState(() {
        final l = [...?items];
        final i = l.indexWhere((x) => x.id == c.id);
        i >= 0 ? l[i] = c : l.add(c);
        items = l;
      });

  Future<void> _reorder(int from, int to) async {
    final l = [...?items];
    l.insert(to, l.removeAt(from));
    final before = items;
    setState(() => items = l);
    try {
      final r = await SosService.instance.reorder([for (final c in l) c.id]);
      if (mounted) setState(() => items = r);
    } catch (e) {
      if (!mounted) return;
      setState(() => items = before);
      showApiError(context, e);
    }
  }

  Future<void> _edit([TrustedContact? c]) async {
    if (c == null && (items?.length ?? 0) >= 10) {
      showToast(context, 'You can add up to 10 contacts.', icon: LucideIcons.circleAlert);
      return;
    }
    final saved = await showAppSheet<TrustedContact>(context, title: c == null ? 'Add a trusted contact' : 'Edit contact', child: _ContactForm(contact: c));
    if (saved != null) _put(saved);
  }

  Future<void> _actions(TrustedContact c) async {
    await showAppSheet(
      context,
      title: c.name,
      subtitle: '${c.phone}${c.relation == null ? '' : ' · ${c.relation}'}',
      child: Builder(
        builder: (ctx) {
          void close() => Navigator.of(ctx).pop();
          return Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
            child: GroupedList(margin: EdgeInsets.zero, children: [
              if (c.linkStatus == 'none' || c.linkStatus == 'declined')
                ListRow(title: 'Invite to get live alerts', subtitle: 'Works if they use Advo360', leading: const Icon(LucideIcons.send, size: 18, color: AppColors.navy), onTap: () {
                  close();
                  _run(() => SosService.instance.invite(c.id), done: 'Invite sent.');
                }),
              if (c.linkStatus == 'accepted') ...[
                ListRow(title: 'Confirm ${c.linkedAccount?.name ?? 'contact'}', subtitle: 'They accepted. Confirm it\'s them to start sending alerts.', leading: const Icon(LucideIcons.circleCheck, size: 18, color: AppColors.green), onTap: () {
                  close();
                  _run(() => SosService.instance.confirmLink(c.id, true), done: 'Contact confirmed.');
                }),
                ListRow(title: 'Not them', leading: const Icon(LucideIcons.x, size: 18, color: AppColors.ink2), onTap: () {
                  close();
                  _run(() => SosService.instance.confirmLink(c.id, false));
                }),
              ],
              ListRow(title: 'Edit', leading: const Icon(LucideIcons.pencil, size: 18, color: AppColors.ink2), onTap: () {
                close();
                _edit(c);
              }),
              ListRow(title: 'Remove', titleStyle: AppText.titleSm.copyWith(color: AppColors.oxblood), leading: const Icon(LucideIcons.trash2, size: 18, color: AppColors.oxblood), onTap: () {
                close();
                _delete(c);
              }),
            ]),
          );
        },
      ),
    );
  }

  Future<void> _run(Future<TrustedContact> Function() f, {String? done}) async {
    setState(() => busy = true);
    try {
      final c = await f();
      _put(c);
      if (done != null && mounted) showToast(context, done);
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'CONTACT_NOT_ON_APP':
          showToast(context, 'This contact is not on Advo360 yet. They will get SMS alerts once SMS is available.', icon: LucideIcons.info);
        case 'CONTACT_LINK_CONFLICT':
          showToast(context, e.message, icon: LucideIcons.circleAlert);
          _load();
        default:
          showApiError(context, e);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _delete(TrustedContact c) async {
    final ok = await confirm(context, title: 'Remove ${c.name}?', message: 'They won\'t get your SOS alerts any more.', action: 'Remove');
    if (!ok) return;
    try {
      await SosService.instance.deleteContact(c.id);
      if (mounted) setState(() => items = [...?items]..removeWhere((x) => x.id == c.id));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  (String, Tone) _status(TrustedContact c) => switch (c.linkStatus) {
        'confirmed' => ('Gets live alerts', Tone.green),
        'invited' || 'accepted' => (c.linkStatus == 'accepted' ? 'Confirm now' : 'Waiting for confirmation', Tone.amber),
        'declined' => ('Declined', Tone.neutral),
        _ => ('SMS later', Tone.neutral),
      };

  @override
  Widget build(BuildContext context) {
    final l = items;
    return Scaffold(
      appBar: TopBar(actions: [
        const Call112Button(compact: true),
        const SizedBox(width: 8),
        CircleIconButton(LucideIcons.plus, onTap: () => _edit()),
        const SizedBox(width: Space.gutter),
      ]),
      body: l == null
          ? (error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock())
          : RefreshIndicator(
              onRefresh: _load,
              child: CustomScrollView(slivers: [
                SliverToBoxAdapter(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const PageHeading('Trusted contacts', subtitle: 'Confirmed contacts get your SOS and your live location. Drag to set the order.'),
                    const SizedBox(height: Space.md),
                    if (l.isEmpty) const EmptyBlock('No trusted contacts yet', icon: LucideIcons.heartHandshake, detail: 'Add up to 10 people. Invite those on Advo360 so they get live alerts.'),
                  ]),
                ),
                SliverReorderableList(
                  itemCount: l.length,
                  onReorderItem: _reorder,
                  itemBuilder: (context, i) {
                    final c = l[i];
                    final (label, tone) = _status(c);
                    return ReorderableDelayedDragStartListener(
                      key: ValueKey(c.id),
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xs),
                        child: AppCard(
                          padding: EdgeInsets.zero,
                          onTap: busy ? null : () => _actions(c),
                          child: ListRow(
                            leading: Avatar(c.name, size: 40, photoUrl: c.linkedAccount?.photoUrl),
                            title: c.name,
                            subtitle: [c.phone, if (c.relation != null) c.relation!, if (c.group != null) c.group!].join(' · '),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              Pill(label, tone: tone),
                              const SizedBox(width: 6),
                              ReorderableDragStartListener(index: i, child: const Icon(LucideIcons.gripVertical, size: 18, color: AppColors.ink4)),
                            ]),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.xxl),
                    child: Column(children: [
                      if (l.length < 10) AppButton('Add contact', tone: ButtonTone.secondary, icon: LucideIcons.plus, onTap: () => _edit()),
                      const SizedBox(height: Space.md),
                      const NoteBox('SMS alerts aren\'t live yet. Until then, only contacts who confirm on Advo360 are alerted.'),
                    ]),
                  ),
                ),
              ]),
            ),
    );
  }
}

class _ContactForm extends StatefulWidget {
  const _ContactForm({this.contact});
  final TrustedContact? contact;
  @override
  State<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<_ContactForm> {
  late final name = TextEditingController(text: widget.contact?.name);
  late final phone = TextEditingController(text: widget.contact?.phone);
  late final relation = TextEditingController(text: widget.contact?.relation);
  late final group = TextEditingController(text: widget.contact?.group);
  Map<String, String> errors = const {};
  bool saving = false;

  @override
  void dispose() {
    for (final c in [name, phone, relation, group]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final n = name.text.trim(), p = phone.text.replaceAll(RegExp(r'[\s-]'), '');
    final e = <String, String>{
      if (n.isEmpty) 'name': 'Enter a name.',
      if (!RegExp(r'^(\+91)?[6-9]\d{9}$').hasMatch(p)) 'phone': 'Enter a 10-digit Indian mobile number.',
    };
    if (e.isNotEmpty) return setState(() => errors = e);
    setState(() {
      saving = true;
      errors = const {};
    });
    try {
      final c = widget.contact;
      final r = c == null
          ? await SosService.instance.addContact(name: n, phone: p, relation: relation.text.trim(), group: group.text.trim())
          : await SosService.instance.updateContact(c.id, {
              if (n != c.name) 'name': n,
              if (p != c.phone) 'phone': p,
              if (relation.text.trim() != (c.relation ?? '')) 'relation': relation.text.trim().isEmpty ? null : relation.text.trim(),
              if (group.text.trim() != (c.group ?? '')) 'group': group.text.trim().isEmpty ? null : group.text.trim(),
            });
      if (mounted) Navigator.of(context).pop(r);
    } on ApiException catch (e) {
      if (!mounted) return;
      switch (e.code) {
        case 'CONTACT_EXISTS':
          setState(() => errors = {'phone': e.message.isEmpty ? 'This number is already a contact.' : e.message});
        case 'CONTACTS_LIMIT':
          showToast(context, 'You can add up to 10 contacts.', icon: LucideIcons.circleAlert);
        default:
          final f = fieldErrors(e);
          f.isEmpty ? showApiError(context, e) : setState(() => errors = f);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AppField(label: 'Name', controller: name, error: errors['name'], textInputAction: TextInputAction.next),
          const SizedBox(height: Space.sm),
          AppField(label: 'Mobile number', controller: phone, hint: '98xxxxxxxx', keyboard: TextInputType.phone, error: errors['phone'], helper: widget.contact == null ? null : 'Changing the number resets the link.'),
          const SizedBox(height: Space.sm),
          Row(children: [
            Expanded(child: AppField(label: 'Relation (optional)', controller: relation, hint: 'e.g. sister', error: errors['relation'])),
            const SizedBox(width: Space.sm),
            Expanded(child: AppField(label: 'Group (optional)', controller: group, hint: 'e.g. Family', error: errors['group'])),
          ]),
          const SizedBox(height: Space.md),
          AppButton(saving ? 'Saving…' : 'Save', onTap: saving ? null : _save),
        ]),
      );
}
