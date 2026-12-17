import '../../core/ui.dart';
import '../../data/api/sos_service.dart';

/// The invitee's side (guide §11.d contact-invites): someone asked you to
/// be their trusted contact. Accept → they confirm → you get their alerts.
class ContactInvitesScreen extends StatefulWidget {
  const ContactInvitesScreen({super.key});
  @override
  State<ContactInvitesScreen> createState() => _ContactInvitesScreenState();
}

class _ContactInvitesScreenState extends State<ContactInvitesScreen> {
  List<ContactInvite>? items;
  Object? error;
  final busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => error = null);
    try {
      final r = await SosService.instance.invites();
      if (mounted) setState(() => items = r);
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> _act(ContactInvite i, bool accept) async {
    setState(() => busy.add(i.id));
    try {
      if (accept) {
        final r = await SosService.instance.acceptInvite(i.id);
        if (mounted) {
          setState(() => items = [for (final x in items!) x.id == i.id ? r : x]);
          showToast(context, 'Accepted. ${i.from.name} will confirm it\'s you.');
        }
      } else {
        await SosService.instance.declineInvite(i.id);
        if (mounted) setState(() => items = [...items!]..removeWhere((x) => x.id == i.id));
      }
    } catch (e) {
      if (mounted) {
        showApiError(context, e);
        _load();
      }
    } finally {
      if (mounted) setState(() => busy.remove(i.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = items;
    return Scaffold(
      appBar: const TopBar(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.only(bottom: pageBottom(context)), children: [
          const PageHeading('Contact requests', subtitle: 'People who want you as their trusted contact. You\'ll get their SOS alerts and live location.'),
          const SizedBox(height: Space.md),
          if (l == null)
            error != null ? ErrorBlock(error: error!, onRetry: _load) : const LoadingBlock()
          else if (l.isEmpty)
            const EmptyBlock('No requests', icon: LucideIcons.heartHandshake)
          else
            for (final i in l)
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.sm),
                child: AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Avatar(i.from.name, size: 40, photoUrl: i.from.photoUrl),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(i.from.name, style: AppText.titleSm),
                          if (i.invitedAt != null) Text('Asked ${Fmt.relative(Fmt.ymd(Fmt.toIst(i.invitedAt!)))}', style: AppText.caption),
                        ]),
                      ),
                      if (i.status != 'invited') Pill(i.status == 'confirmed' ? 'Confirmed' : (i.status == 'accepted' ? 'Waiting for them' : i.status), tone: i.status == 'confirmed' ? Tone.green : Tone.amber),
                    ]),
                    if (i.status == 'invited') ...[
                      const SizedBox(height: Space.md),
                      Row(children: [
                        Expanded(child: AppButton('Decline', tone: ButtonTone.secondary, onTap: busy.contains(i.id) ? null : () => _act(i, false))),
                        const SizedBox(width: Space.sm),
                        Expanded(child: AppButton('Accept', onTap: busy.contains(i.id) ? null : () => _act(i, true))),
                      ]),
                    ],
                  ]),
                ),
              ),
        ]),
      ),
    );
  }
}
