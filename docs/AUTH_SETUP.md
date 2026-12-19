# Auth setup: Google now, Apple later

The app talks to `https://api.advsos360.com` (see `lib/data/api/`). Sign-up, log in (email
or mobile), forgot/reset password, session restore and sign-out work with no extra setup.
**Google needs the client IDs below. Apple needs the paid Apple Developer account.**

App identifiers used below:

| Platform | ID |
|---|---|
| iOS bundle ID | `com.advo360.app` |
| Android application ID | `com.advo360.app` |

---

## 1. Google sign-in (set up 12 Dec 2026)

Google Cloud project **`adv360sos`** (account advosos360@gmail.com). Client IDs are public
values, so they're built into the app (`lib/data/api/api_config.dart`) and
`ios/Runner/Info.plist`; no `--dart-define` needed.

| Client | Type | Client ID |
|---|---|---|
| Adv360 | Web (`serverClientId`) | `88502904003-sntfl506ieueui7g8jh63p560uq4d1de.apps.googleusercontent.com` |
| Advo360 Android (debug) | Android, `com.advo360.app`, debug SHA-1 `89:10:D5:E5:0C:3D:8C:65:FC:7C:BF:38:FD:8C:F2:64:D1:EF:88:88` | `88502904003-31r62brsfvds1nl8dfjqhqm6jk0luoi5.apps.googleusercontent.com` |
| Advo360 Android (release) | Android, `com.advo360.app`, release SHA-1 `4F:B2:61:08:3E:08:3C:65:66:F0:24:04:82:C3:73:46:5B:84:8D:B8` (created 19 Dec 2026) | `88502904003-3v773jjjehlniq5j6e863vd5kdp1mu8b.apps.googleusercontent.com` |
| Advo360 iOS | iOS, `com.advo360.app` | `88502904003-5sq92amccu9elmaej9a02t2mr6i7k076.apps.googleusercontent.com` |

iOS URL scheme (in Info.plist): `com.googleusercontent.apps.88502904003-5sq92amccu9elmaej9a02t2mr6i7k076`

### Still to do

1. **Test users.** The consent screen is in *Testing*: only Google accounts listed under
   *Google Auth Platform → Audience → Test users* can sign in (max 100). Everyone else sees
   "Access blocked".
2. **Backend.** Send the three client IDs above to the backend team for
   `GOOGLE_OAUTH_CLIENT_IDS`. Until then a real Google sign-in returns `SOCIAL_TOKEN_INVALID`.
3. **Other machines / release.** The debug SHA-1 is from *this Mac's* `~/.android/debug.keystore`.
   The release key is done. Another developer's machine and the Play App Signing key each still
   need their own Android client here *and* their SHA-1 on the Maps key (adding a SHA-1 in
   Firebase does not create the client). Get one with:

   ```bash
   cd android && ./gradlew signingReport
   ```
4. **iOS Team ID.** Add it to the iOS client once the Apple Developer account exists.
5. **Publishing.** Before launch: add a logo, privacy policy and terms URLs under *Branding*, then
   *Publish app*. Only `openid email profile` are used, so Google verification should be light.

## 2. Sign in with Apple (after buying the developer account)

> **This is not optional for the App Store.** Guideline 4.8: an iOS app that offers Google
> sign-in must also offer Sign in with Apple (or an equivalent privacy-focused login). Plan to
> ship Apple before the first App Store submission.

Today the Apple button shows *"Sign in with Apple is coming soon."* The backend's
`/v1/auth/apple` exists in code but is switched off.

### 2.1 Apple Developer portal (you)

1. Enrol in the Apple Developer Program ($99/year). An **organization** enrolment needs a
   D-U-N-S number, so start early (it can take 1–2 weeks).
2. *Certificates, Identifiers & Profiles → Identifiers*: register the App ID
   `com.advo360.app`, tick **Sign in with Apple**.
3. *Keys*: create a key with **Sign in with Apple** enabled. Download the `.p8` (only once!) and
   note the **Key ID** and your **Team ID**. Give these to the backend team privately (never in
   the app or the repo). They're needed to revoke tokens when an account is deleted.
4. Only if you want Apple sign-in on **Android** too: create a **Services ID** with a web
   redirect URL on the backend domain. Most apps show the Apple button only on iOS.

### 2.2 Xcode (you)

Open `ios/Runner.xcworkspace` → Runner target → *Signing & Capabilities*: pick your team, then
**+ Capability → Sign in with Apple**. This creates `Runner.entitlements`.

### 2.3 Backend (backend team)

- Re-enable `POST /v1/auth/apple`. It should verify Apple's `identityToken` against Apple's
  public keys (`https://appleid.apple.com/auth/keys`) with `aud` = `com.advo360.app`
  (plus the Services ID if Android is used).
- Accept `fullName` in the request. **Apple sends the name and email only on the very first
  sign-in**, so the app forwards them on that call.
- Handle `ROLE_REQUIRED` exactly like Google (new account needs `role`).
- Users can choose "Hide my email" (`…@privaterelay.appleid.com`). Mail to it only arrives
  once the sending domain is registered under *Services → Sign in with Apple for Email
  Communication*.
- On `DELETE /v1/me` for an Apple account, call Apple's token-revoke endpoint (App Store rule
  for account deletion).

### 2.4 App (I'll do this when 2.1–2.3 are ready)

- Add the `sign_in_with_apple` package.
- `AuthService.apple({Role? role})`: request `email` + `fullName` scopes with a random nonce
  (send the SHA-256 to Apple, the raw nonce to the backend), then
  `POST /v1/auth/apple { identityToken, authorizationCode, nonce, fullName, role, device }`,
  then the same `_complete()` as Google.
- Replace `_apple()` in `auth_screen.dart` with the same flow as `_google()`; hide the button
  on Android unless 2.1 step 4 was done.

---

## 3. Known gaps (backend side)

- **Forgot password has no verification yet**: anyone who knows a user's email/phone can reset
  their password. The backend plans an OTP step before launch; the app will gain one "enter
  code" screen between the two reset screens.
- Theme choice and push token (`PUT /v1/me/devices/{id}`) aren't sent yet; the push token
  comes with Firebase Messaging setup.
