import '../../core/ui.dart';
import '../../data/api/client_lead_service.dart';
import '../../state/session.dart';

/// Allows a Client/User to create a legal request (Type 2 Lead) visible to
/// nearest verified advocates who can accept it using credits.
class CreateLeadScreen extends StatefulWidget {
  const CreateLeadScreen({super.key});
  @override
  State<CreateLeadScreen> createState() => _CreateLeadScreenState();
}

class _CreateLeadScreenState extends State<CreateLeadScreen> {
  static const _matters = ['Property', 'Criminal', 'Family', 'Consumer', 'Civil', 'Labour'];
  static const _modes = ['In person', 'Phone call', 'Video'];
  static const _urgencies = ['Urgent · Need help today', 'This week', 'Flexible'];

  String _matter = _matters.first;
  String _mode = _modes.first;
  String _urgency = _urgencies.first;
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _area = TextEditingController(text: 'Kothrud, Pune');
  final _budget = TextEditingController();
  Map<String, String> _errors = const {};

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _area.dispose();
    _budget.dispose();
    super.dispose();
  }

  void _submit() {
    final e = <String, String>{
      if (_title.text.trim().length < 4) 'title': 'Briefly summarise your legal issue.',
      if (_desc.text.trim().length < 10) 'desc': 'Add a few details so nearby advocates can help.',
    };
    if (e.isNotEmpty) {
      setState(() => _errors = e);
      return;
    }
    final userName = Session.instance.user?.fullName ?? 'Kunal Bhosale';
    ClientLeadService.instance.createFromClient(
      clientName: userName,
      matterType: _matter,
      title: _title.text,
      description: _desc.text,
      area: _area.text,
      mode: _mode,
      urgency: _urgency,
      budgetLabel: _budget.text.trim().isEmpty ? null : _budget.text.trim(),
    );
    showToast(context, 'Request posted to nearby advocates');
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TopBar(title: 'Post legal request'),
      body: ListView(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, pageBottom(context)),
        children: [
          const NoteBox(
            'Your request is shared with verified advocates near you. Only advocates who accept it can message you and view your contact details.',
            icon: LucideIcons.shieldCheck,
          ),
          const SizedBox(height: Space.lg),
          Text('Matter category', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in _matters) ChoiceChipX(m, selected: _matter == m, onTap: () => setState(() => _matter = m)),
          ]),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Summary',
            controller: _title,
            hint: 'e.g. Received civil summons for flat dispute',
            error: _errors['title'],
          ),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Case details',
            controller: _desc,
            maxLines: 4,
            hint: 'Explain what happened, any court dates or notices received…',
            error: _errors['desc'],
          ),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Your area / locality',
            controller: _area,
            hint: 'e.g. Shivajinagar, Pune',
          ),
          const SizedBox(height: Space.md),
          Text('Preferred consultation', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in _modes) ChoiceChipX(m, selected: _mode == m, onTap: () => setState(() => _mode = m)),
          ]),
          const SizedBox(height: Space.md),
          Text('Urgency', style: AppText.label),
          const SizedBox(height: Space.xs),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final u in _urgencies) ChoiceChipX(u, selected: _urgency == u, onTap: () => setState(() => _urgency = u)),
          ]),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Estimated budget (optional)',
            controller: _budget,
            hint: 'e.g. ₹10,000 – ₹20,000',
          ),
        ],
      ),
      bottomNavigationBar: BottomActionBar(
        child: AppButton('Post request to nearby advocates', icon: LucideIcons.send, onTap: _submit),
      ),
    );
  }
}
