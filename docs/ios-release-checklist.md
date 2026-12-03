# App Store release: plan and checklist

Goal: live as soon as possible. **Work directly on production** (decided: skip dev testing).
Last updated 2026-12-03. Store text and review notes: [ios-store-listing.md](ios-store-listing.md)

## Details you will need
| Item | Value |
|---|---|
| Bundle id | `com.sabtawya.sabtawya` |
| Code branch | `feat/ios` (pushed to GitHub, not merged) |
| Repository | https://github.com/FaresHanna96/Sabtawya-app |
| Firebase project | `sabtawya-a4907` |
| Supabase production | `fxclufgfkvfrhdleyndf` |
| Codemagic workflow | `ios-prod` (in `codemagic.yaml`) |
| App Store Connect key name in Codemagic | `sabtawya-asc` |
| Privacy URL | https://sabtawya.vercel.app/privacy.html (not live yet) |
| Build route | Codemagic cloud |
| Distribution | Unlisted (recommended) |

## Decisions already made
- Account deletion: the servant asks, an admin approves; class records are kept
- Caller name: hidden on iPhone for the first version
- iPhone only (no iPad layout)

## 1. Apple (you)
- [ ] Turn on two-factor sign-in on your Apple ID
- [ ] Enroll as Individual, $99 a year: https://developer.apple.com/programs/enroll/
- [ ] Identifiers: register the bundle id with **Push Notifications**
- [ ] App Store Connect (https://appstoreconnect.apple.com): accept agreements, create the app, primary language Arabic
- [ ] Keys: create an APNs key (.p8); note its Key ID and your Team ID
- [ ] App Store Connect > Users and Access > Integrations: create an API key (App Manager); note Issuer ID and Key ID
- [ ] Keep both .p8 files safe, never in git (each downloads only once)

## 2. Firebase
- [ ] [You] Add an iOS app with the bundle id; download `GoogleService-Info.plist`
- [ ] [You] Cloud Messaging: upload the APNs key
- [ ] [You] Send me `GOOGLE_APP_ID`, `API_KEY` and a contact email
- [ ] [Claude] Fill `lib/firebase_options.dart` and `web/privacy.html`
- [ ] [Claude] Set up crash symbol upload

## 3. Codemagic (you)
- [ ] Sign up at https://codemagic.io with GitHub; add `Sabtawya-app`, branch `feat/ios`
- [ ] Team settings > Integrations: add the API key as `sabtawya-asc`
- [ ] Code signing identities: Apple Distribution certificate and App Store profile
- [ ] Check the free build minutes

## 4. Production (Claude, each only after your yes)
- [ ] Apply `supabase/migrations/20261216001_account_deletion.sql`
- [ ] Deploy the `push-admins` function
- [ ] Merge `feat/ios` into dev and master
- [ ] Release the website with `privacy.html`. The normal script also builds a new APK and forces Android phones to update, and everyone sees «حذف حسابي»

## 5. Build and test
- [ ] [You] Run `ios-prod` in Codemagic
- [ ] [Claude] Fix build errors (first iPhone build, expect some; the YAML is not validated yet)
- [ ] [You] App Store Connect > TestFlight: add yourself as internal tester, install on your iPhone
- [ ] [You] Test (**this is real data**):
  - [ ] Sign in and password reset
  - [ ] Attendance, also offline
  - [ ] Child photo and home location
  - [ ] Notifications with the app closed
  - [ ] Export and sharing, WhatsApp, call, map
  - [ ] Delete account, with a throwaway account only
  - [ ] No Android or APK wording

## 6. Reviewer account (blocker)
A normal active account sees **every servant's name and mobile** (`servant_directory`) and **birthdays** (`v_servant_birthdays`). Do not give Apple a normal production account.
- [x] [Claude] Restricted reviewer account built: `supabase/migrations/20261216002_app_review_account.sql` (checked on dev, rolled back)
- [ ] [Claude] Apply it to production (after your yes)
- [ ] [You] Sign up in the app with a demo email (it can sit on a real inbox of yours)
- [ ] [You] Run `supabase/create_app_reviewer.sql` with that email: it activates the account and makes «فصل تجريبي» with fake children
- [ ] [Claude] Check the `send-email` function can't be misused by this account
- [ ] [Both] Sign in with it and open every screen: blocked parts may show an error that needs hiding
- [ ] Note: admins will see «فصل تجريبي» in their class lists

## 7. Store page
- [x] [Claude] Draft text, privacy answers, review notes
- [ ] [Claude] Add Health data to `PrivacyInfo.xcprivacy`
- [ ] [You] Approve the text and privacy policy
- [ ] [You] Screenshots (6.9" iPhone), fake data only
- [ ] [You] App Privacy answers, age rating, countries, price Free

## 8. Submit and launch
- [ ] [You] Choose the build, enter the reviewer account and notes, release set to **manual**
- [ ] [You] Submit, then request unlisted distribution: https://developer.apple.com/support/unlisted-app-distribution/
- [ ] [Both] If rejected, send me the message
- [ ] [You] After approval, release and copy the App Store link
- [ ] [Claude] Fill `ios_release.json` (version, build, url) and redeploy the website
- [ ] [You] Send the link to the servants

## Until it is approved
iPhone servants can use the website: Safari > Share > Add to Home Screen.

## Later releases
- Same version as Android (1.0.N+N); Codemagic adds its counter to the build
- Update `ios_release.json` only after Apple approves
- Keep database changes compatible with the iPhone build still live
- Leave `min_app_build` off while a build waits for review
- Renew the Apple membership yearly
