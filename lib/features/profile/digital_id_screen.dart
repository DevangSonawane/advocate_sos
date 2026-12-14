import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/ui.dart';
import '../../data/api/advocate_service.dart';
import '../../data/api/api_error.dart';
import '../../data/api/me_service.dart';
import '../../state/session.dart';
import 'account_widgets.dart';
import 'digital_id_card.dart';

export 'digital_id_card.dart';

/// Everything the card prints: the ID from `GET /v1/advocates/me/digital-id`,
/// name and photo from `GET /v1/me`, enrolment details from the verification.
class DigitalIdData {
  const DigitalIdData({
    required this.name,
    required this.idNumber,
    required this.qrUrl,
    this.photoUrl,
    this.photoCacheKey,
    this.council,
    this.enrolmentNo,
    this.practice,
    this.issuedAt,
    this.walletPassUrl,
  });
  final String name;
  final String idNumber;
  final String qrUrl;
  final String? photoUrl;
  final String? photoCacheKey;
  final String? council;
  final String? enrolmentNo;
  final String? practice;
  final DateTime? issuedAt;
  final String? walletPassUrl;

  static DigitalIdData? _last;

  /// Sample card for screenshots and the signed-out demo.
  static const demo = DigitalIdData(
    name: 'Meera Prakash Kulkarni',
    idNumber: 'ADV-MAH-26-TBPK6C',
    qrUrl: 'https://api.advsos360.com/v/demo',
    council: 'Bar Council of Maharashtra & Goa',
    enrolmentNo: 'MAH/2318/2014',
    practice: 'Criminal · Civil · Property',
  );

  /// Throws the API error (e.g. `ADVOCATE_NOT_VERIFIED`) if there's no ID.
  /// Offline, the last card shown this run is used.
  static Future<DigitalIdData> load() async {
    try {
      final svc = AdvocateService.instance;
      final results = await Future.wait([svc.digitalId(), svc.verification(), MeService.instance.refreshQuietly()]);
      final id = results[0] as DigitalId;
      final v = results[1] as Verification;
      final u = Session.instance.user;
      final d = v.details;
      return _last = DigitalIdData(
        name: d.rollName ?? u?.fullName ?? '',
        idNumber: id.idNumber,
        qrUrl: id.qrUrl,
        photoUrl: u?.avatarUrl,
        photoCacheKey: u?.avatarCacheKey,
        council: d.stateBarCouncil == null ? null : 'Bar Council of ${stateBarCouncils[d.stateBarCouncil] ?? d.stateBarCouncil}',
        enrolmentNo: d.enrolmentNo,
        practice: d.practiceAreas.isEmpty ? null : d.practiceAreas.map((a) => practiceAreas[a] ?? a).join(' · '),
        issuedAt: id.issuedAt,
        walletPassUrl: id.walletPassUrl,
      );
    } on ApiException catch (e) {
      if (e.isNetwork && _last != null) return _last!;
      rethrow;
    }
  }
}

/// What to say instead of the card.
String digitalIdErrorText(Object? e) => switch (e) {
      ApiException(code: 'ADVOCATE_NOT_VERIFIED') => 'Your Digital ID is issued once your enrolment is verified.',
      ApiException(code: 'NOT_FOUND') => 'Your Digital ID is being prepared. Check back soon.',
      ApiException(code: 'FORBIDDEN') => 'Digital IDs are for advocate accounts.',
      ApiException(:final message) => message,
      _ => 'Couldn\'t load your Digital ID. Try again.',
    };

class DigitalIdScreen extends StatefulWidget {
  const DigitalIdScreen({super.key, this.demo});

  /// Card shown without calling the API (screenshots and signed-out demo).
  final DigitalIdData? demo;
  @override
  State<DigitalIdScreen> createState() => _DigitalIdScreenState();
}

class _DigitalIdScreenState extends State<DigitalIdScreen> {
  late Future<DigitalIdData> _future = _fetch();

  Future<DigitalIdData> _fetch() => widget.demo != null || Session.instance.user == null ? Future.value(widget.demo ?? DigitalIdData.demo) : DigitalIdData.load();

  Future<void> _reload() async {
    final f = _fetch();
    setState(() => _future = f);
    await f.then((_) {}, onError: (_) {});
  }

  void _copyLink(DigitalIdData d) {
    Clipboard.setData(ClipboardData(text: d.qrUrl));
    showToast(context, 'Verification link copied', icon: LucideIcons.link);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DigitalIdData>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        return Scaffold(
          appBar: const TopBar(title: 'Digital Advocate ID'),
          body: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(36, Space.md, 36, Space.xxl),
              children: [
                if (snap.connectionState != ConnectionState.done)
                  const Padding(padding: EdgeInsets.only(top: 120), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))))
                else if (snap.hasError) ...[
                  const SizedBox(height: Space.md),
                  if (snap.error case ApiException(code: 'ADVOCATE_NOT_VERIFIED')) const EnrolmentBanner(padding: EdgeInsets.only(bottom: Space.md)),
                  NoteBox(digitalIdErrorText(snap.error), icon: LucideIcons.info),
                ] else ...[
                  DigitalIdCard(data: d!),
                  const SizedBox(height: Space.lg),
                  Text('Anyone can scan the code to confirm your enrolment on Advo360. It shows only what\'s printed on this card.', textAlign: TextAlign.center, style: AppText.bodySm),
                  if (d.issuedAt != null) ...[
                    const SizedBox(height: 8),
                    Text('Issued on ${DateFormat('d MMM y').format(d.issuedAt!)}', textAlign: TextAlign.center, style: AppText.caption),
                  ],
                ],
              ],
            ),
          ),
          bottomNavigationBar: d == null
              ? null
              : BottomActionBar(
                  border: false,
                  child: Row(children: [
                    // Wallet passes come later; walletPassUrl is null until then.
                    if (d.walletPassUrl != null) ...[
                      Expanded(child: AppButton('Add to Wallet', tone: ButtonTone.dark, icon: LucideIcons.wallet, onTap: () => _copyLink(d))),
                      const SizedBox(width: Space.sm),
                    ],
                    Expanded(child: AppButton('Copy verify link', tone: ButtonTone.secondary, icon: LucideIcons.link, onTap: () => _copyLink(d))),
                  ]),
                ),
        );
      },
    );
  }
}
