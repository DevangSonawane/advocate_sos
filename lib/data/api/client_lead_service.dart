import 'package:flutter/foundation.dart';

/// Lifecycle of a user-created client lead visible to nearby advocates.
enum ClientLeadState { open, hidden, accepted, dismissed }

class ClientLead {
  const ClientLead({
    required this.id,
    required this.clientName,
    required this.matterType,
    required this.title,
    required this.description,
    required this.area,
    required this.distanceKm,
    required this.mode,
    required this.urgency,
    required this.createdAt,
    this.creditCost = 10,
    this.state = ClientLeadState.open,
    this.clientPhone = '+91 98220 54321',
    this.budgetLabel,
    this.createdByCurrentUser = false,
  });

  final String id;
  final String clientName;
  final String matterType;
  final String title;
  final String description;
  final String area;
  final double distanceKm;
  final String mode;
  final String urgency;
  final DateTime createdAt;
  final int creditCost;
  final ClientLeadState state;
  final String clientPhone;
  final String? budgetLabel;
  final bool createdByCurrentUser;

  bool get unlocked => state == ClientLeadState.accepted;

  ClientLead copyWith({ClientLeadState? state}) => ClientLead(
        id: id,
        clientName: clientName,
        matterType: matterType,
        title: title,
        description: description,
        area: area,
        distanceKm: distanceKm,
        mode: mode,
        urgency: urgency,
        createdAt: createdAt,
        creditCost: creditCost,
        state: state ?? this.state,
        clientPhone: clientPhone,
        budgetLabel: budgetLabel,
        createdByCurrentUser: createdByCurrentUser,
      );
}

/// Manages user-created nearby leads (Type 2 leads) and the advocate's credit
/// wallet (starts with 50 free mock credits, 10 credits per accepted lead).
class ClientLeadService extends ChangeNotifier {
  ClientLeadService._() {
    _seed();
  }
  static final instance = ClientLeadService._();

  static const int defaultCreditCost = 10;

  int _credits = 50;
  int get credits => _credits;

  final List<ClientLead> _items = [];

  void _seed() {
    final now = DateTime.now();
    _items
      ..clear()
      ..addAll([
        ClientLead(
          id: 'cl-1',
          clientName: 'Rahul Gaikwad',
          matterType: 'Property',
          title: 'Flat ownership suit & court summons',
          description:
              'My uncle has filed a suit claiming my late father\'s flat in Kothrud. I have received a civil court summons for next week and need urgent representation.',
          area: 'Kothrud, Pune',
          distanceKm: 3.1,
          mode: 'In person',
          urgency: 'Urgent · Court date next week',
          createdAt: now.subtract(const Duration(hours: 2)),
          creditCost: defaultCreditCost,
          clientPhone: '+91 98221 67890',
          budgetLabel: '₹15,000 – ₹25,000',
        ),
        ClientLead(
          id: 'cl-2',
          clientName: 'Pooja Deshmukh',
          matterType: 'Criminal',
          title: 'Cheque bounce ₹2.4L — Sec. 138 notice',
          description:
              'A client\'s cheque of ₹2.4 lakh was returned unpaid due to insufficient funds. I want to issue a statutory legal notice under Section 138 NI Act.',
          area: 'Shivajinagar, Pune',
          distanceKm: 1.8,
          mode: 'Phone call',
          urgency: 'Standard · 15 days notice window',
          createdAt: now.subtract(const Duration(hours: 5)),
          creditCost: defaultCreditCost,
          clientPhone: '+91 98230 11223',
          budgetLabel: '₹8,000 – ₹12,000',
        ),
        ClientLead(
          id: 'cl-3',
          clientName: 'Swapnil Kulkarni',
          matterType: 'Family',
          title: 'Mutual consent divorce & custody advice',
          description:
              'Looking for an advocate near Camp/Deccan for filing a mutual consent petition and drafting child visitation terms.',
          area: 'Deccan, Pune',
          distanceKm: 2.4,
          mode: 'Video',
          urgency: 'This week',
          createdAt: now.subtract(const Duration(hours: 18)),
          creditCost: defaultCreditCost,
          clientPhone: '+91 97650 33445',
          budgetLabel: '₹20,000 – ₹35,000',
        ),
        ClientLead(
          id: 'cl-4',
          clientName: 'Sneha Joshi',
          matterType: 'Consumer',
          title: 'Builder possession delay compensation',
          description:
              'Possession of my booked 2BHK in Wakad is delayed by 18 months. Want to file a RERA / Consumer complaint for interest and possession.',
          area: 'Wakad, Pune',
          distanceKm: 8.7,
          mode: 'In person',
          urgency: 'Flexible',
          createdAt: now.subtract(const Duration(days: 1)),
          creditCost: defaultCreditCost,
          clientPhone: '+91 99224 88776',
          budgetLabel: '₹18,000 – ₹30,000',
        ),
      ]);
  }

  List<ClientLead> get all => List.unmodifiable(_items.where((e) => e.state != ClientLeadState.dismissed));
  List<ClientLead> get open => List.unmodifiable(_items.where((e) => e.state == ClientLeadState.open));
  List<ClientLead> get hidden => List.unmodifiable(_items.where((e) => e.state == ClientLeadState.hidden));
  List<ClientLead> get accepted => List.unmodifiable(_items.where((e) => e.state == ClientLeadState.accepted));
  List<ClientLead> get mineAsClient => List.unmodifiable(_items.where((e) => e.createdByCurrentUser));

  /// User creates a new lead broadcast to nearby advocates.
  ClientLead createFromClient({
    required String clientName,
    required String matterType,
    required String title,
    required String description,
    required String area,
    required String mode,
    String urgency = 'Urgent',
    String? budgetLabel,
  }) {
    final item = ClientLead(
      id: 'cl-${DateTime.now().millisecondsSinceEpoch}',
      clientName: clientName.trim(),
      matterType: matterType,
      title: title.trim(),
      description: description.trim(),
      area: area.trim().isEmpty ? 'Shivajinagar, Pune' : area.trim(),
      distanceKm: 1.2,
      mode: mode,
      urgency: urgency,
      createdAt: DateTime.now(),
      creditCost: defaultCreditCost,
      budgetLabel: budgetLabel,
      createdByCurrentUser: true,
    );
    _items.insert(0, item);
    notifyListeners();
    return item;
  }

  /// Advocate hides a lead (still recoverable / acceptable until permanently dismissed).
  void hide(String id) {
    final i = _items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    _items[i] = _items[i].copyWith(state: ClientLeadState.hidden);
    notifyListeners();
  }

  /// Advocate permanently dismisses a lead.
  void dismiss(String id) {
    final i = _items.indexWhere((e) => e.id == id);
    if (i < 0) return;
    _items[i] = _items[i].copyWith(state: ClientLeadState.dismissed);
    notifyListeners();
  }

  /// Advocate accepts a lead (whether open or hidden) by paying credits.
  /// Returns `true` if accepted, `false` if credits are insufficient.
  bool accept(String id) {
    final i = _items.indexWhere((e) => e.id == id);
    if (i < 0) return false;
    final item = _items[i];
    if (item.state == ClientLeadState.accepted) return true;
    if (_credits < item.creditCost) return false;
    _credits -= item.creditCost;
    _items[i] = item.copyWith(state: ClientLeadState.accepted);
    notifyListeners();
    return true;
  }

  /// Mock top-up for advocate credits.
  void addCredits(int amount) {
    if (amount <= 0) return;
    _credits += amount;
    notifyListeners();
  }
}
