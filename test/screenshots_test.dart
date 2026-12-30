// Renders every screen to PNG for design review, without a simulator.
//
//   flutter test test/screenshots_test.dart --update-goldens
//
// Output: screenshots/*.png (iPhone 15 size, 390×844 pt @2x).
// Fonts: Inter / Newsreader / JetBrains Mono are fetched from Google Fonts
// at test start (same as the app at runtime); Lucide icons load from the
// package's bundled font.

import 'dart:convert';
import 'dart:io';

import 'package:advocate_sos/core/widgets/api_ui.dart';
import 'package:advocate_sos/data/api/plan_service.dart';
import 'package:advocate_sos/data/api/api_error.dart';
import 'package:advocate_sos/data/api/advocate_service.dart';
import 'package:advocate_sos/data/api/api_client.dart';
import 'package:advocate_sos/data/api/auth_models.dart';
import 'package:advocate_sos/data/api/network_service.dart';
import 'package:advocate_sos/data/api/token_store.dart';
import 'package:advocate_sos/state/session.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:advocate_sos/features/sos/sos_call_screen.dart';
import 'package:advocate_sos/services/call_media.dart';
import 'package:advocate_sos/services/realtime_service.dart';
import 'fake_call_media.dart';
import 'real_pdf.dart';

import 'package:advocate_sos/data/api/chat_service.dart' show ChatThreadInfo;
import 'package:advocate_sos/features/cases/credits_screen.dart';
import 'package:advocate_sos/features/chat/group_screens.dart';
import 'package:advocate_sos/features/client/my_requests_screen.dart';
import 'package:advocate_sos/features/consultations/consultation_screen.dart';
import 'package:advocate_sos/features/consultations/consultations_screen.dart';
import 'package:advocate_sos/features/courts/court_requests_screen.dart';
import 'package:advocate_sos/data/bare_acts.dart';
import 'package:advocate_sos/data/api/demo_pdf.dart';
import 'package:advocate_sos/data/mock.dart';
import 'package:advocate_sos/features/courtdata/acts_screens.dart';
import 'package:advocate_sos/features/diary/bare_acts_screen.dart';
import 'package:advocate_sos/features/advocate/advocate_shell.dart';
import 'package:advocate_sos/features/cases/case_form_screen.dart';
import 'package:advocate_sos/features/cases/recently_deleted_screen.dart';
import 'package:advocate_sos/features/cases/saved_calculations_screen.dart';
import 'package:advocate_sos/features/client/client_case_screen.dart';
import 'package:advocate_sos/features/courts/courts_screen.dart';
import 'package:advocate_sos/features/courts/court_detail_screen.dart';
import 'package:advocate_sos/features/courts/holidays_screen.dart';
import 'package:advocate_sos/features/courts/live_streams_screen.dart';
import 'package:advocate_sos/features/cases/case_detail_screen.dart';
import 'package:advocate_sos/features/cases/cases_screen.dart';
import 'package:advocate_sos/features/cases/client_requests_screen.dart';
import 'package:advocate_sos/features/cases/cnr_lookup_screen.dart';
import 'package:advocate_sos/features/cases/document_vault_screen.dart';
import 'package:advocate_sos/features/cases/limitation_screen.dart';
import 'package:advocate_sos/features/cases/pdf_viewer_screen.dart';
import 'package:advocate_sos/features/chat/chat_screen.dart';
import 'package:advocate_sos/features/client/advocate_profile_screen.dart';
import 'package:advocate_sos/features/client/client_shell.dart';
import 'package:advocate_sos/features/client/create_lead_screen.dart';
import 'package:advocate_sos/features/diary/bar_association_screen.dart';
import 'package:advocate_sos/features/diary/display_board_screen.dart';
import 'package:advocate_sos/features/diary/leads_screen.dart';
import 'package:advocate_sos/features/diary/notes_screen.dart';
import 'package:advocate_sos/features/diary/police_admin_screen.dart';
import 'package:advocate_sos/features/diary/updates_screen.dart';
import 'package:advocate_sos/features/network/careers_screen.dart';
import 'package:advocate_sos/features/network/compose_post_screen.dart';
import 'package:advocate_sos/features/network/network_lists.dart';
import 'package:advocate_sos/features/network/post_screen.dart';
import 'package:advocate_sos/features/network/proxy_screen.dart';
import 'package:advocate_sos/features/onboarding/enrolment_screen.dart' hide showApiError;
import 'package:advocate_sos/features/onboarding/otp_screen.dart';
import 'package:advocate_sos/features/onboarding/permissions_screen.dart';
import 'package:advocate_sos/features/onboarding/phone_screen.dart';
import 'package:advocate_sos/features/onboarding/suspended_screen.dart';
import 'package:advocate_sos/features/onboarding/welcome_screen.dart';
import 'package:advocate_sos/features/onboarding/auth_screen.dart';
import 'package:advocate_sos/features/onboarding/email_auth_screen.dart';
import 'package:advocate_sos/features/onboarding/credentials_screen.dart';
import 'package:advocate_sos/features/profile/account_security.dart';
import 'package:advocate_sos/features/onboarding/forgot_password_screen.dart';
import 'package:advocate_sos/features/plans/my_plan_screen.dart';
import 'package:advocate_sos/features/plans/plan_checkout_screen.dart';
import 'package:advocate_sos/features/plans/plans_screen.dart';
import 'package:advocate_sos/features/premium/broadcast_screen.dart';
import 'package:advocate_sos/features/nearby/nearby_screen.dart';
import 'package:advocate_sos/data/api/sos_service.dart' show SosCall, SosIncident, SosService;
import 'package:advocate_sos/features/notifications/notifications_screen.dart';
import 'package:advocate_sos/features/profile/profile_screen.dart';
import 'package:advocate_sos/features/profile/digital_id_screen.dart';
import 'package:advocate_sos/features/profile/edit_profile_screen.dart';
import 'package:advocate_sos/features/sos/incident_report_screen.dart';
import 'package:advocate_sos/features/sos/incoming_sos_screen.dart';
import 'package:advocate_sos/features/sos/sms_fallback_screen.dart';
import 'package:advocate_sos/features/sos/sos_active_screen.dart';
import 'package:advocate_sos/features/sos/sos_countdown_screen.dart';
import 'package:advocate_sos/features/sos/sos_settings_screen.dart';
import 'package:advocate_sos/features/sos/trusted_contacts_screen.dart';
import 'package:advocate_sos/main.dart';
import 'package:advocate_sos/core/theme/tokens.dart' show appDark, AppColors;
import 'package:advocate_sos/core/widgets/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const _size = Size(390, 844);
const _dpr = 2.0;

Future<void> _loadFonts() async {
  // Lucide icons (bundled in the package).
  final pubCache = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  final lucide = Directory('$pubCache/hosted/pub.dev').listSync().whereType<Directory>().firstWhere((d) => d.path.contains('lucide_icons_flutter-'));
  final loader = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(Future.value(ByteData.sublistView(File('${lucide.path}/assets/lucide.ttf').readAsBytesSync())));
  await loader.load();

  // Google Fonts over the network. Its disk cache uses path_provider, which
  // has no plugin in tests, so point it at a temp folder.
  final tmp = Directory.systemTemp.createTempSync('gf_cache').path;
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp);
  HttpOverrides.global = null;
  GoogleFonts.config.allowRuntimeFetching = true;
  for (final w in [FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w700]) {
    GoogleFonts.inter(fontWeight: w);
    GoogleFonts.newsreader(fontWeight: w);
    GoogleFonts.newsreader(fontWeight: w, fontStyle: FontStyle.italic);
    GoogleFonts.jetBrainsMono(fontWeight: w);
  }
  await GoogleFonts.pendingFonts();
}

void main() {
  PdfViewerScreen.opener = RealPdf.open;
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    CallMedia.create = FakeCallMedia.new;
    await _loadFonts();
  });

  Future<void> shot(WidgetTester tester, String name, Widget screen, {Future<void> Function(WidgetTester t)? act, Size size = _size, bool dark = false, bool golden = true, double textScale = 1}) async {
    appDark = dark;
    // Client screens need the client side of the demo backend.
    final clientSide = RegExp(r'^(dark/)?(45|46|47|48|49|67)').hasMatch(name);
    if (Session.instance.user == null) Session.instance.setRole(clientSide ? Role.client : Role.advocate);
    addTearDown(() => Session.instance.setRole(Role.advocate));
    // The Network shows once the server says it's on.
    await tester.runAsync(() async {
      await NetworkAccess.instance.check();
      await NetworkService.instance.sync(force: true);
    });
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(() => appDark = false);
    addTearDown(SosService.instance.clear);
    tester.view.physicalSize = size * _dpr;
    tester.view.devicePixelRatio = _dpr;
    tester.view.padding = const FakeViewPadding(top: 47 * _dpr, bottom: 34 * _dpr);
    tester.view.viewPadding = const FakeViewPadding(top: 47 * _dpr, bottom: 34 * _dpr);
    addTearDown(tester.view.reset);
    debugDisableShadows = false; // real blurred shadows, as on device

    // Detail screens are always pushed in the app, so render them on a route
    // stack to show the back button exactly as a user sees it.
    final isRoot = screen is AdvocateShell || screen is ClientShell || screen is WelcomeScreen;
    await tester.pumpWidget(AdvocateSosApp(home: isRoot ? screen : _PushHost(screen)));
    await tester.runAsync(() async {
      final ctx = tester.element(find.byType(MaterialApp));
      await precacheImage(const AssetImage('assets/images/welcome_bg.jpg'), ctx);
      await precacheImage(const AssetImage('assets/images/scales.png'), ctx);
      await precacheImage(const AssetImage('assets/images/monogram.png'), ctx);
      for (final a in ['assets/images/role_user.svg', 'assets/images/role_advocate.svg']) {
        final loader = SvgAssetLoader(a);
        await svg.cache.putIfAbsent(loader.cacheKey(null), () => loader.loadBytes(null));
      }
      for (final g in Glyph.values) {
        final loader = SvgStringLoader(g.svg, theme: SvgTheme(currentColor: Color(AppColors.ink.toARGB32())));
        await svg.cache.putIfAbsent(loader.cacheKey(null), () => loader.loadBytes(null));
      }
    });
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (act != null) await act(tester);
    await tester.pump(const Duration(milliseconds: 400));
    if (golden) await expectLater(find.byType(AdvocateSosApp), matchesGoldenFile('../screenshots/$name.png'));
    if (!golden) {
      // Name each overflowing Row/Column by its ancestors and first text.
      for (final e in tester.allElements) {
        final r = e.renderObject;
        if (r is RenderFlex && r.toStringShort().contains('OVERFLOWING')) {
          final chain = <String>[];
          e.visitAncestorElements((a) {
            final t = a.widget.runtimeType.toString();
            if (!t.startsWith('_') && chain.length < 14) chain.add(t);
            return chain.length < 14;
          });
          String? text;
          void find(Element x) {
            if (text != null) return;
            final w = x.widget;
            if (w is Text) text = w.data;
            x.visitChildren(find);
          }
          find(e);
          // ignore: avoid_print
          print('OVERFLOW[$name] ${e.widget.runtimeType} text="${text ?? ''}" <- ${chain.join(' <- ')}');
        }
      }
    }

    // Unmount so timers/animations are disposed.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    debugDisableShadows = true;
  }

  final c = Mock.cases.first;

  final screens = <String, (Widget, Future<void> Function(WidgetTester)?)>{
    '01_welcome': (const WelcomeScreen(), null),
    '02_phone': (const PhoneScreen(), null),
    '03_otp_entering': (
      const OtpScreen(),
      (t) async {
        for (final d in ['4', '8', '2']) {
          await t.tap(find.text(d).last);
          await t.pump(const Duration(milliseconds: 120));
        }
      }
    ),
    '04_otp_verified': (
      const OtpScreen(),
      (t) async {
        await t.tap(find.text('From Messages'));
        for (var i = 0; i < 16; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
      }
    ),
    '01e_auth_signup': (const AuthScreen(role: Role.advocate), null),
    '01f_auth_login': (const AuthScreen(role: Role.client, login: true), null),
    '01g_email_signup': (const EmailAuthScreen(login: false), null),
    '01h_email_login': (const EmailAuthScreen(login: true), null),
    '01j_signup_form': (const CredentialsScreen(login: false), null),
    '01k_login_form': (const CredentialsScreen(login: true), null),
    '01l_signup_errors': (
      const CredentialsScreen(login: false),
      (WidgetTester t) async {
        await t.tap(find.text('Create account'));
        await t.pump(const Duration(milliseconds: 300));
      },
    ),
    '01m_forgot_password': (const ForgotPasswordScreen(), null),
    '38c_devices': (DevicesScreen(load: _fakeDevices), null),
    '38d_delete_account': (const DeleteAccountScreen(), null),
    '01n_new_password': (const NewPasswordScreen(resetToken: 'x', identifier: '98220 41187'), null),
    '05_enrolment': (EnrolmentScreen(initial: _verification(2)), null),
    '05e_enrolment_rejected': (EnrolmentScreen(initial: _verification(4, status: 'rejected')), null),
    '05b_photo_step': (const PhotoStepScreen(), null),
    '05d_details_step': (const DetailsStepScreen(), null),
    '06_documents': (const DocumentStepScreen(step: VStep.certificate), null),
    '06b_id_scan': (const DocumentStepScreen(step: VStep.idCard), null),
    '07_under_review': (VerificationStatusScreen(initial: _verification(4, status: 'pending')), null),
    '08_verified_id': (const VerifiedScreen(demo: DigitalIdData.demo), null),
    '09_home': (const AdvocateShell(), null),
    '10_sos': (const AdvocateShell(initial: 2), null),
    '10b_sos_respond': (const AdvocateShell(initial: 2), (t) async {
      await t.tap(find.textContaining('Respond').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
    }),
    '10c_sos_own_open': (
      const AdvocateShell(initial: 2),
      (t) async {
        SosService.instance.own.value = _sos('active');
        await t.tap(find.textContaining('Respond').first);
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
      }
    ),
    '13c_sos_incoming_advocate': (const IncomingSosScreen(incidentId: 'sos-colleague'), null),
    '13d_sos_responding_own': (
      const IncomingSosScreen(incidentId: 'sos-colleague'),
      (t) async {
        await SosService.instance.accept('sos-colleague');
        RealtimeService.instance.handle('connect', {});
        await t.pump(const Duration(seconds: 1));
        await t.pump(const Duration(seconds: 1));
        SosService.instance.own.value = _sos('active');
      }
    ),
    '11_sos_countdown': (SosCountdownScreen(incident: _sos('countdown')), null),
    '12_sos_active': (SosActiveScreen(incident: _sos('responding')), null),
    '12c_sos_video_unavailable': (SosActiveScreen(incident: _sos('responding', video: false)), null),
    '12b_sos_searching': (SosActiveScreen(incident: _sos('active')), null),
    '13_sos_incoming': (const IncomingSosScreen(incidentId: 'sos-near'), null),
    '13b_sos_responding': (
      const IncomingSosScreen(incidentId: 'sos-near'),
      (t) async {
        await SosService.instance.accept('sos-near');
        RealtimeService.instance.handle('connect', {});
        await t.pump(const Duration(seconds: 1));
        await t.pump(const Duration(seconds: 1));
      }
    ),
    '14_incident_report': (const IncidentReportScreen(incidentId: 'sos-past'), null),
    '15_trusted_contacts': (const TrustedContactsScreen(), null),
    '16_sms_fallback': (const SmsFallbackScreen(), null),
    '17_sos_settings': (const SosSettingsScreen(), null),
    '18_diary': (const AdvocateShell(initial: 1), null),
    '19_display_board': (const DisplayBoardScreen(), null),
    '20_bar_association': (const BarAssociationScreen(), null),
    '20b_police_admin': (const PoliceAdminScreen(), null),
    '21_cases': (const CasesScreen(), null),
    '22_case_detail': (CaseDetailScreen(caseId: c.id), null),
    '23_case_fees': (CaseDetailScreen(caseId: c.id, initialTab: 3), null),
    '24_case_documents': (CaseDetailScreen(caseId: c.id, initialTab: 4), null),
    '25_pdf_annotate': (PdfViewerScreen(name: c.docs.first.name, load: () async => demoBailApplication), _pdfMarks),
    '25b_pdf_list': (const PdfAnnotatorScreen(), null),
    '56_bare_acts': (const BareActsScreen(), null),
    '56b_act': (ActScreen(act: bareActs.first), null),
    '56c_act_section': (ActSectionScreen.of(bareActs.first, '318'), null),
    '56d_india_code': (const IndiaCodeScreen(initialQuery: 'cheating'), null),
    '26_limitation': (const LimitationScreen(), null),
    '27_cnr_lookup': (const CnrLookupScreen(), null),
    '28_vault': (const DocumentVaultScreen(), null),
    '29_add_case': (const CaseFormScreen(), null),
    '29b_courts': (const CourtsScreen(), null),
    '29c_court_detail': (const CourtDetailScreen(courtId: 'ct-pune'), null),
    '29g_live_streams': (const LiveStreamsScreen(), null),
    '29d_holidays': (const HolidaysScreen(), null),
    '29e_saved_calculations': (const SavedCalculationsScreen(), null),
    '29f_recently_deleted': (const RecentlyDeletedScreen(), null),
    '30_network_feed': (const AdvocateShell(initial: 4), null),
    '31_proxy': (const ProxyScreen(), null),
    '32_proxy_request': (const ProxyFormScreen(), null),
    '32b_proxy_detail': (const ProxyDetailScreen(id: 'px-1'), null),
    '32c_proxy_mine': (const ProxyDetailScreen(id: 'px-mine'), null),
    '32d_proxy_accepted': (const ProxyDetailScreen(id: 'px-took'), null),
    '32e_post': (const PostScreen(postId: 'post-1'), null),
    '32f_connections': (const ConnectionsScreen(), null),
    '32g_saved_posts': (const SavedPostsScreen(), null),
    '32h_my_posts': (UserPostsScreen.mine(), null),
    '32i_followers': (PeopleScreen.followers(userId: 'me'), null),
    '32j_tag': (const TagFeedScreen(tag: 'Pune'), null),
    '32k_advocate_profile': (const AdvocateProfileScreen(advocateId: 'adv-a2'), null),
    '33_careers': (const CareersScreen(), null),
    '34_job_detail': (const JobDetailScreen(jobId: 'job-1'), null),
    '35_compose_post': (const ComposePostScreen(), null),
    '36_plans': (const PlansScreen(), null),
    '36b_my_plan': (const MyPlanScreen(), null),
    '36c_plan_checkout': (
      const PlanCheckoutScreen(plan: Plan(id: 'plan-a-pro', name: 'Professional', description: 'For a busy practice', pricePaise: 49900, billingPeriod: 'monthly', entitlements: {'activeCasesMax': null, 'proxyRequestsPerMonth': 50, 'jobPostsPerMonth': 0}, isFree: false)),
      (t) async {
        await t.enterText(find.byType(TextFormField), 'launch20');
        await t.tap(find.text('Apply'));
        await t.pump(const Duration(milliseconds: 300));
      }
    ),
    '36d_plan_limit': (
      const PlansScreen(),
      (t) async {
        showApiError(
          t.element(find.byType(PlansScreen)),
          ApiException('PLAN_LIMIT_REACHED', '', status: 402, details: {'feature': 'proxyRequestsPerMonth', 'limit': 5, 'used': 5, 'resetsAt': '2027-01-01T00:00:00.000Z', 'plan': {'name': 'Free'}}),
        );
        await t.pump(const Duration(milliseconds: 500));
      }
    ),
    '37_broadcast': (const BroadcastScreen(), null),
    '38_profile': (const ProfileScreen(), null),
    '39_digital_id': (const DigitalIdScreen(demo: DigitalIdData.demo), null),
    '38e_edit_profile': (const EditProfileScreen(), null),
    '03_account_suspended': (const AccountSuspendedScreen(reason: 'Your account was suspended after repeated false SOS alerts.'), null),
    '40_notifications': (const NotificationsScreen(), null),
    '41_nearby_map': (const NearbyScreen(), null),
    '42_chat_sos_group': (const ChatScreen(threadId: 'thread-sos'), null),
    '43_updates': (const UpdatesScreen(), null),
    '43b_updates_news': (
      const UpdatesScreen(),
      (t) async {
        await t.drag(find.byType(ListView).first, const Offset(0, -330));
        await t.pump(const Duration(milliseconds: 300));
      }
    ),
    '43c_updates_empty_category': (
      const UpdatesScreen(),
      (t) async {
        await t.tap(find.text('All Topics').first);
        await t.pumpAndSettle();
        await t.tap(find.text('Supreme Court').last);
        await t.pumpAndSettle();
      }
    ),
    '43d_updates_blogs': (
      const UpdatesScreen(),
      (t) async {
        await t.tap(find.text('Blogs'));
        await t.pumpAndSettle();
      }
    ),
    '44_article': (const ArticleScreen(updateId: 'upd-1'), null),
    '44b_news_detail': (const ArticleScreen(updateId: 'news-1'), null),
    '44c_update_gone': (const ArticleScreen(updateId: 'removed'), null),
    '68_call_incoming': (_call(incoming: true), null),
    '68b_call_ringing': (_call(), null),
    '68c_call_video': (_call(), _inCall),
    '68d_call_audio_only': (
      _call(),
      (t) async {
        await _inCall(t);
        FakeCallMedia.last
          ..showRemote = false
          ..setCamera(false);
      }
    ),
    '68e_call_reconnecting': (
      _call(),
      (t) async {
        await _inCall(t);
        FakeCallMedia.last.showRemote = false;
        RealtimeService.instance.handle('sos:call:media', {'callId': 'call-shot', 'state': 'peer_left'});
      }
    ),
    '68f_call_weak_network': (
      _call(),
      (t) async {
        await _inCall(t);
        FakeCallMedia.last.weakNetwork = true;
        FakeCallMedia.last.changed();
      }
    ),
    '68g_call_mic_denied': (
      _call(),
      (t) async {
        await _inCall(t);
        FakeCallMedia.last
          ..micOn = false
          ..micDenied = true
          ..changed();
      }
    ),
    '68h_call_video_unavailable': (
      _call(),
      (t) async => RealtimeService.instance.handle('sos:call:answered', {'callId': 'call-shot', 'videoAvailable': false, 'providerData': null}),
    ),
    '68i_call_ended': (
      _call(),
      (t) async {
        await _inCall(t);
        RealtimeService.instance.handle('sos:call:ended', {'callId': 'call-shot', 'reason': 'hung_up', 'durationSec': 249});
      }
    ),
    '45_client_home': (const ClientShell(), null),
    '45c_client_create_lead': (const CreateLeadScreen(), null),
    '46_client_find': (const ClientShell(initial: 1), null),
    '47_client_advocate_profile': (const AdvocateProfileScreen(advocateId: 'adv-a1'), null),
    '48_client_case_status': (ClientCaseScreen(caseId: c.id), null),
    '49_client_messages': (const MessagesScreen(), null),
    '49c_client_account': (const ClientShell(initial: 4), null),
    '49d_client_plans': (const PlansScreen(), null),
    '49b_client_sos': (const ClientShell(initial: 2), null),
    '50_permissions': (
      const PermissionsScreen(),
      (t) async {
        await t.tap(find.text('Allow').first);
        await t.pump(const Duration(milliseconds: 300));
      }
    ),
    '51_client_requests': (const ClientRequestsScreen(), null),
    '52_leads': (const LeadsScreen(), null),
    '52b_leads_client_type': (
      const LeadsScreen(),
      (t) async {
        await t.tap(find.text('Client requests'));
        await t.pump(const Duration(milliseconds: 300));
      }
    ),
    '53_lead_detail': (const LeadDetailScreen(leadId: 'lead-4'), null),
    '54_notes': (const NotesScreen(), null),
    '60_consultations': (const ConsultationsScreen(), null),
    '60b_consultation': (const ConsultationDetailScreen(id: 'con-2'), null),
    '61_messages': (const MessagesScreen(), null),
    '61b_group_chat': (const ChatScreen(threadId: 'th-grp'), null),
    '61c_group_info': (const GroupInfoScreen(thread: ChatThreadInfo(id: 'th-grp', kind: 'group', title: 'Pune criminal bar')), null),
    '61d_new_group': (const NewGroupScreen(), null),
    '61e_member_picker': (const MemberPickerScreen(), null),
    '62_open_request': (const OpenRequestScreen(requestId: 'req-1'), null),
    '63_credits': (const CreditsScreen(), null),
    '64_saved_updates': (const SavedUpdatesScreen(), null),
    '65_court_requests': (const MyCourtRequestsScreen(), null),
    '65b_court_request': (const CourtRequestScreen(), null),
    '66_resume': (const ResumeScreen(), null),
    '66b_my_listings': (const MyListingsScreen(), null),
    '66c_applicants': (const ApplicantsScreen(jobId: 'job-mine', title: 'Junior for criminal practice'), null),
    '66d_post_job': (const PostJobScreen(), null),
    '67_client_requests_mine': (const MyRequestsScreen(), null),
    '67b_client_request': (const MyRequestScreen(requestId: 'my-1'), null),
    '55_note_editor': (const NoteEditorScreen(noteId: 'note-1'), null),
    '01i_welcome_role_picked': (
      const WelcomeScreen(),
      (t) async {
        await t.pump(const Duration(seconds: 3));
        await t.tap(find.text('Advocate'));
        await t.pump(const Duration(milliseconds: 300));
      }
    ),
  };

  // A signed-in advocate whose card comes from a fake `GET /v1/advocates/me`.
  Future<void> asAdvocate(WidgetTester t, String status) async {
    FlutterSecureStorage.setMockInitialValues({});
    final tokens = TokenStore();
    await t.runAsync(() => tokens.save(access: 'acc', refresh: 'rt', expiresIn: 900));
    final card = {
      'bio': 'Practising at the Pune District Court and the Bombay High Court since 2014.\nCriminal trials, property disputes and cheque bounce matters.',
      'practiceAreas': ['criminal', 'property', 'civil'],
      'primaryCourt': {'id': 'c1', 'name': 'District & Sessions Court, Pune', 'kind': 'district', 'district': 'Pune', 'state': 'Maharashtra'},
      'chamberAddress': 'Chamber 214, Bar Room, Shivajinagar District Court, Pune 411005',
      'languages': ['Marathi', 'English', 'Hindi'],
      'barAssociation': 'Pune Bar Association',
      'yearsAtBar': 12,
      'advocateStatus': status,
      'openToWork': true,
      'stats': {'cases': 0, 'sosResponded': 0, 'connections': 0},
    };
    AdvocateService.instance.apiOverride = ApiClient(tokens: tokens, baseUrl: 'https://x', client: MockClient((r) async => http.Response(jsonEncode(card), 200, headers: {'content-type': 'application/json'})));
    Session.instance.setUser(AppUser(id: 'u1', role: Role.advocate, fullName: 'Meera Kulkarni', advocateStatus: status, city: 'Pune', languages: const ['Marathi', 'English', 'Hindi']));
    addTearDown(() {
      AdvocateService.instance.apiOverride = null;
      Session.instance.setUser(null);
    });
  }
  final signedInScreens = <String, (Widget, String)>{
    '38f_profile_card': (const ProfileScreen(), 'verified'),
    '38g_edit_profile_advocate': (const EditProfileScreen(), 'verified'),
    '38h_edit_profile_pending': (const EditProfileScreen(), 'pending'),
  };

  // Layout sweep (no goldens): every screen at real phone widths, to catch
  // "RenderFlex overflowed" errors. Run with SWEEP=1.
  if (Platform.environment['SWEEP'] == '1') {
    for (final (w, h, scale) in [(366.0, 800.0, 1.0), (360.0, 780.0, 1.0), (320.0, 640.0, 1.0), (390.0, 844.0, 1.3)]) {
      for (final e in screens.entries) {
        testWidgets('sweep ${w.toInt()}@$scale ${e.key}', (t) => shot(t, e.key, e.value.$1, act: e.value.$2, size: Size(w, h), golden: false, textScale: scale));
      }
      // Tall, so the carousels at the end of both homes are laid out too.
      for (final (n, home) in [('09b_home_full', const AdvocateShell()), ('45b_client_home_full', const ClientShell())]) {
        testWidgets('sweep ${w.toInt()}@$scale $n', (t) => shot(t, n, home, size: Size(w, 1700), golden: false, textScale: scale));
      }
      for (final e in signedInScreens.entries) {
        testWidgets('sweep ${w.toInt()}@$scale ${e.key}', (t) async {
          await asAdvocate(t, e.value.$2);
          await shot(t, e.key, e.value.$1, size: Size(w, h), golden: false, textScale: scale);
        });
      }
    }
    return;
  }

  for (final e in signedInScreens.entries) {
    testWidgets(e.key, (t) async {
      await asAdvocate(t, e.value.$2);
      await shot(t, e.key, e.value.$1, size: const Size(390, 1300));
    });
  }
  for (final e in screens.entries) {
    testWidgets(e.key, (t) => shot(t, e.key, e.value.$1, act: e.value.$2));
    testWidgets('dark/${e.key}', (t) => shot(t, 'dark/${e.key}', e.value.$1, act: e.value.$2, dark: true));
  }
  // Live switch: start light, tap Dark in settings, everything repaints.
  testWidgets('dark/38b_profile_switched_live', (t) => shot(t, 'dark/38b_profile_switched_live', const ProfileScreen(), act: (t) async {
        await t.scrollUntilVisible(find.text('Dark'), 200, scrollable: find.byType(Scrollable).first);
        await t.tap(find.text('Dark'));
        await t.pump(const Duration(milliseconds: 300));
      }));
  testWidgets('18b_diary_full', (t) => shot(t, '18b_diary_full', const AdvocateShell(initial: 1), size: const Size(390, 1400)));
  testWidgets('09b_home_full', (t) => shot(t, '09b_home_full', const AdvocateShell(), size: const Size(390, 1500)));
  testWidgets('09c_home_next_update', (t) => shot(t, '09c_home_next_update', const AdvocateShell(), size: const Size(390, 1200), act: (t) async {
        await t.pump(const Duration(seconds: 4));
        await t.pump(const Duration(seconds: 1));
      }));
  testWidgets('45b_client_home_full', (t) => shot(t, '45b_client_home_full', const ClientShell(), size: const Size(390, 1400)));
  testWidgets('01b_welcome_iphone_se', (t) => shot(t, '01b_welcome_iphone_se', const WelcomeScreen(), size: const Size(375, 667)));
  testWidgets('01c_welcome_pro_max', (t) => shot(t, '01c_welcome_pro_max', const WelcomeScreen(), size: const Size(440, 956)));
  testWidgets('01d_welcome_android', (t) => shot(t, '01d_welcome_android', const WelcomeScreen(), size: const Size(360, 800)));
  {
  }
}


class _PushHost extends StatefulWidget {
  const _PushHost(this.child);
  final Widget child;
  @override
  State<_PushHost> createState() => _PushHostState();
}

class _PushHostState extends State<_PushHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).push(PageRouteBuilder(
        transitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => widget.child,
      ));
    });
  }

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Color(0xFFF5F2EC));
}

Future<List<DeviceSession>> _fakeDevices() async {
  final now = DateTime.now();
  return [
    DeviceSession(id: 'a', platform: 'android', model: 'Samsung Galaxy S24', appVersion: '1.0.0', lastSeenAt: now.subtract(const Duration(days: 3))),
    DeviceSession(id: 'b', platform: 'ios', model: 'iPhone16,2', appVersion: '1.0.0', lastSeenAt: now, current: true),
    DeviceSession(id: 'c', platform: 'android', model: 'OnePlus 12', appVersion: '0.9.4', lastSeenAt: now.subtract(const Duration(hours: 5))),
  ];
}

/// A sample enrolment with [done] of 4 steps saved (no files, so nothing
/// is fetched).
Verification _verification(int done, {String status = 'not_started'}) {
  final steps = ['photo', 'details', 'certificate', 'idCard'];
  return Verification.fromJson({
    'status': status,
    'submissionStatus': status == 'pending' ? 'submitted' : 'draft',
    'completedSteps': done,
    'totalSteps': 4,
    'steps': {for (final (i, k) in steps.indexed) k: {'complete': i < done}},
    'rejectReason': status == 'rejected' ? 'The ID card photo is blurred. Please upload a clearer photo.' : null,
    'fieldsToFix': status == 'rejected' ? ['idCard'] : [],
    'submittedAt': status == 'pending' ? '2026-12-14T03:54:45.552Z' : null,
    'timeline': [
      {'key': 'account_created', 'label': 'Account created', 'at': '2026-12-14T03:54:39.939Z'},
      {'key': 'documents_submitted', 'label': 'Documents submitted', 'at': status == 'pending' ? '2026-12-14T03:54:45.552Z' : null},
      {'key': 'roll_checked', 'label': 'Checked against the roll', 'at': null},
      {'key': 'digital_id_issued', 'label': 'Digital ID issued', 'at': null},
    ],
  });
}


SosCallScreen _call({bool incoming = false}) => SosCallScreen(
      incidentId: 'sos-shot',
      callId: 'call-shot',
      incoming: incoming,
      otherName: incoming ? 'Priya Sharma' : 'Adv. Rohan Deshpande',
      initial: SosCall(id: 'call-shot', incidentId: 'sos-shot', callerId: 'a', calleeId: 'b', status: 'ringing', startedAt: DateTime.now(), videoAvailable: true),
    );

/// Answered, and both in the room.
Future<void> _inCall(WidgetTester t) async {
  RealtimeService.instance.handle('sos:call:answered', {
    'callId': 'call-shot',
    'videoAvailable': true,
    'providerData': {'url': 'wss://livekit.example.com', 'token': 'test', 'room': 'r'},
  });
  await t.pump(const Duration(milliseconds: 100));
}

/// A sample incident for the SOS screenshots.
SosIncident _sos(String status, {bool video = true}) => SosIncident.fromJson({
      'id': 'sos-shot',
      'code': 'SOS-2026-000377',
      'status': status,
      'category': 'A',
      'band': status == 'active' ? 5 : 2,
      'myRole': 'requester',
      'countdownEndsAt': DateTime.now().toUtc().add(const Duration(seconds: 5)).toIso8601String(),
      'createdAt': DateTime.now().toUtc().subtract(const Duration(minutes: 4)).toIso8601String(),
      'activatedAt': DateTime.now().toUtc().subtract(const Duration(minutes: 4)).toIso8601String(),
      'counts': {'notified': 6, 'seen': 3, 'accepted': status == 'responding' ? 1 : 0, 'reached': 0},
      'responders': [
        if (status == 'responding') {'id': 'adv-a1', 'name': 'Adv. Rohan Deshpande', 'status': 'on_the_way', 'distanceKm': 1.5, 'etaSec': 360, 'reachConfirmed': false},
      ],
      'chatThreadId': 'thread-1',
      'lastLocation': {'lat': 18.5201, 'lng': 73.8602},
      'addressText': 'Near FC Road bus stop, Shivajinagar',
      'videoAvailable': video,
    });

Future<void> _pdfMarks(WidgetTester t) async {
  await settleReal(t);
  Offset at(double x, double y) => t.getRect(find.byKey(const ValueKey(0))).topLeft + Offset(x * 366, y * 366 * 842 / 595);
  await t.tap(find.text('Highlight'));
  await t.pump();
  await t.dragFrom(at(.14, .36), const Offset(230, 9));
  await t.tap(find.text('Underline'));
  await t.pump();
  await t.dragFrom(at(.14, .28), const Offset(200, 0));
  await t.tap(find.text('Draw'));
  await t.pump();
  final g = await t.startGesture(at(.2, .6));
  for (var i = 0; i < 20; i++) {
    await g.moveBy(Offset(8, i.isEven ? 9 : -9));
  }
  await g.up();
  await t.pump(const Duration(milliseconds: 300));
}
