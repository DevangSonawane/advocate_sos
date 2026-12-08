# AdvocateSOS

Flutter app for advocates and the people who need them: an SOS network that
alerts verified advocates nearby, plus a daily practice toolkit (case diary,
hearings, display boards, limitation, CNR lookup, Bare Acts, proxy counsel).

**Phase 1 — UI prototype on mock data.** No backend yet; Google / Apple
sign-in and the map are mocked.

## Flows
- **Launch** — native navy splash hands off to an animated welcome screen.
- **Auth** — sign up or log in with Google, Apple, mobile (OTP) or email.
- **Advocate onboarding** — mobile → OTP → enrolment verification (photo,
  Bar Council details, certificate, ID card) → review → digital ID.
- **SOS** — hold-to-send → countdown → live map that searches 2 km and
  widens to 5 km → responders accept with route + ETA → incident report.
- **Responder** — incoming alert, slide to respond, on the way → reached.
- **Client** — find verified advocates, profiles, case status, messages.

## Run
```bash
flutter pub get
flutter run
```

## Screenshots
Golden screenshots of every screen live in `screenshots/`. Regenerate with:
```bash
flutter test test/screenshots_test.dart --update-goldens
```

Design notes: [DESIGN_DIRECTION.md](DESIGN_DIRECTION.md)
