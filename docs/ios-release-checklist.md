# App Store release checklist

Bundle id: `com.sabtawya.sabtawya` · Code: branch `feat/ios` (commit 39d1371, not pushed)

**[You]** = only you can do it. **[Claude]** = ask me. **[Both]** = together.

## Phase 0: Decide (day 1)
- [ ] [You] Account: **Individual** (your name is shown, fastest) or **Organization** (church name; needs a legal entity and a D-U-N-S number)
- [ ] [You] Distribution: **Unlisted** (recommended, install by link) or public
- [x] [You] Build route: **Codemagic** cloud
- [ ] [You] Support and privacy contact email
- [ ] [You] An iPhone for testing

## Phase 1: Accounts (1 day to 2 weeks, mostly waiting)
- [ ] [You] Turn on two-factor sign-in on your Apple ID
- [ ] [You] Enroll in the Apple Developer Program ($99 a year)
- [ ] [You] Accept the agreements in App Store Connect
- [ ] [You] Register the App ID with **Push Notifications**
- [ ] [You] Create the app record (Arabic as primary language)
- [ ] [You] Create an APNs key (.p8). Download it once and keep it safe, never in git
- [ ] [You] Create an App Store Connect API key for the cloud build

## Phase 2: Firebase and code (1–2 days)
- [ ] [You] Firebase `sabtawya-a4907`: add an iOS app with the bundle id
- [ ] [You] Upload the APNs key to Firebase Cloud Messaging
- [ ] [You] Send me `GOOGLE_APP_ID` and `API_KEY` from `GoogleService-Info.plist`
- [ ] [Claude] Put them in `lib/firebase_options.dart`
- [ ] [Claude] Add the contact email to `web/privacy.html`
- [ ] [You] Read the privacy policy and approve it
- [ ] [Claude] Cloud build config: `codemagic.yaml` written (`ios-dev`, `ios-prod`), not yet validated or run
- [ ] [Claude] Set up crash symbol upload, so iPhone crash reports are readable
- [ ] [Claude] Push `feat/ios` to GitHub (when you ask)
- [ ] [You] Sign up at codemagic.io with GitHub and add the `Sabtawya-app` repo
- [ ] [You] Codemagic > Team settings > Integrations: add the App Store Connect API key, named `sabtawya-asc`
- [ ] [You] Codemagic > Code signing identities: add an Apple Distribution certificate and an App Store profile for the bundle id

## Phase 3: Test on dev (2–5 days)
- [ ] [Claude] Apply migration `20261216001_account_deletion.sql` to dev
- [ ] [Claude] Deploy `push-admins` to dev
- [ ] [Both] First TestFlight build against dev (expect some build fixes)
- [ ] [You] On the iPhone, check:
  - [ ] Sign up, approval, sign in, password reset email link
  - [ ] Attendance, including offline then sync
  - [ ] Child photo from camera and from library
  - [ ] Save a child's home location
  - [ ] Push with the app closed: sound, badge, tap opens the right screen
  - [ ] Excel and PDF export, import, sharing
  - [ ] WhatsApp, call and map buttons
  - [ ] Delete my account: ask, withdraw, admin approves, admin refuses
  - [ ] Privacy link; no Android or APK wording anywhere
  - [ ] No caller name setting
  - [ ] Arabic layout on a small and a large screen
- [ ] [Claude] Fix what you find

## Phase 4: Production backend (before submitting)
- [ ] [Claude] Merge `feat/ios` into dev, then master (when you ask)
- [ ] [Claude] Normal release: prod migration, `push-admins`, website with `privacy.html`, APK
- [ ] [You] Open https://sabtawya.vercel.app/privacy.html and confirm it loads
- [ ] [Both] Production TestFlight build; check sign-in and one push

## Phase 5: Store listing (1 day)
- [ ] [Claude] Draft name, subtitle, description and keywords in Arabic
- [ ] [You] 6.9" iPhone screenshots, using **fake data only**
- [ ] [You] Support URL and privacy policy URL
- [ ] [Both] App Privacy answers, matching `PrivacyInfo.xcprivacy` (no tracking)
- [ ] [You] Age rating questionnaire, category, price Free
- [ ] [You] Countries: only where you need it (EU countries add a trader declaration)

## Phase 6: Review (usually a few days; allow 2 weeks)
- [ ] [Both] Reviewer account in **production**, already approved, that sees only a test class with fake children. Check that it cannot see real names, servants' contacts or birthdays. If it can, I need to restrict it first
- [ ] [You] Enter that account in App Review Information
- [ ] [Claude] Draft the review notes: private tool for one service, accounts need approval, where account deletion is, why unlisted
- [ ] [You] Submit for review, release set to **manual**
- [ ] [You] Send Apple's unlisted distribution request form
- [ ] [Both] If rejected, send me the message; fix and resubmit

## Phase 7: Launch
- [ ] [You] Release the approved version and copy the App Store link
- [ ] [Claude] Fill `ios_release.json` (version, build, url) and redeploy the website
- [ ] [You] Send the link to the servants; iPhone web users sign in again in the app
- [ ] [Claude] Add the iOS steps to the release routine

## Every later release
- [ ] Same version and build number as Android (1.0.N+N)
- [ ] TestFlight, then submit, then wait for approval
- [ ] Only after approval: update `ios_release.json` and redeploy
- [ ] Raise its `min_build` only when iPhones must update
- [ ] Keep database changes compatible with the older iPhone build still live
- [ ] Renew the Apple membership every year

## Main risks
| Risk | What to do |
|---|---|
| Rejected as an app for one organization | Ask for unlisted distribution and explain it in the review notes |
| Reviewer sees real children's data | Verify the reviewer account before submitting |
| Children's and health data questions | Clear privacy policy; app is for adult servants only |
| First iOS build fails | Expected; nothing has been built on iOS yet |
| `min_app_build` database block | Leave it off while an iPhone build waits for review |
