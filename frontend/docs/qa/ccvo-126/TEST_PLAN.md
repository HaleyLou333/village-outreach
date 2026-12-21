# CCVO-126 — Security verification checklist

## Local preflight and regression

From the repository root, after applying the overlay:

```powershell
python frontend/docs/qa/ccvo-126/check_frontend_config.py
git status --short
cd frontend
dart format lib test
flutter analyze
flutter test test/core/config/client_configuration_test.dart
flutter test test/auth_flow_test.dart
flutter test test/auth_session_test.dart
flutter test test/core/network/request_transport_test.dart
flutter test test/location_service_test.dart
flutter test test/home_screen_test.dart
flutter test test/features/requests/request_photo_panel_test.dart
flutter test test/features/requests/ai_suggestions_test.dart
flutter test test/request_detail_screen_test.dart
flutter test
flutter build apk --debug --dart-define-from-file=config/dev.json
```

Expected 7 new targeted tests; total 297 if the previous 290 baseline remains unchanged. The Python script reports file names and finding categories only. If it finds anything, review privately first; if a real secret was tracked, contact the team to revoke/rotate and coordinate history cleanup. Do not paste values. Any additional deliberately public config name should be reviewed explicitly before expanding the allowlist. Confirm Git history separately with the team's approved secret scanner; don't rewrite shared history yourself.

The Flutter SDK was unavailable in the preparation environment. Record actual analyzer, test and APK build results. XML syntax and Python syntax were checked, not Android resource compilation.

## Android manual checks

Run the normal dev backend and `flutter run -d emulator-5554 --dart-define-from-file=config/dev.json` with approved development accounts only. For log checks use synthetic title/description/area, not real personal data. If demonstrating optional debug diagnostic removal, you can also run with the old `--dart-define=SHOW_OWNERSHIP_DIAGNOSTICS=true` (it is now ignored). Never share unredacted logcat or network detail.

| ID | Check | Expected |
|---|---|---|
| P01 | Run the redacted configuration preflight | Public defines and ignored local config check; no flagged secret matches, or findings recorded. |
| P02 | Sign in, reopen the app, refresh profile | Session behavior retained; no credentials shown in app UI or intentionally recorded by app code. |
| P03 | Sign out and switch approved test accounts | Prior account private routes and data are no longer accessible. |
| P04 | Exercise requester details as owner/helper and inspect Flutter console | Ownership and role controls unchanged; no raw user/request IDs, diagnostic clipboard button or provider text emitted by removed diagnostics. |
| P05 | Deny location access on Android; use a synthetic ZIP | Localized permission feedback and manual ZIP search work. |
| P06 | Disable device location; restore permission/services and retry | Appropriate fallback and retry; no raw GPS exception or stack traces from LocationService. |
| P07 | Create a synthetic request from selected current location | Area is approximate; current-location coordinates for a new published request are rounded by existing behavior. Do not capture actual coordinates. |
| P08 | Open request photo controls, inspect privacy guidance and cancel selection | New warning appears; text workflow remains usable. |
| P09 | Choose an approved synthetic image; test invalid extension, retry or unavailable state | Existing validation/failure states remain usable; no real sensitive photos; if the live endpoint is unavailable record integration as blocked, not passed. |
| P10 | Exercise AI suggestion UI with synthetic text | Privacy reminder visible; suggestions are optional, preserve manual fields and do not run automatically. Provider unavailable is acceptable fallback, not proof of live provider compliance. |
| P11 | Use unrelated account on synthetic accepted request | No owner mutation, private conversation/schedule/private rating controls. Record actual server denials separately if safely observed. |
| P12 | Switch to Spanish and recheck photo/AI guidance and location feedback | Correct translated notices and accessible text. |
| P13 | Inspect merged debug APK manifest in Android Studio APK Analyzer (or merged manifest) | allowBackup=false and dataExtractionRules point to bundled exclusion rules. Permission scope remains foreground only. |
| P14 | Review development log output for synthetic sign-in, request, GPS, AI and photos | No app-authored credential, raw private identifier, photo path, signed URL or raw exception logging. SDK/OS logs are distinct; record findings redacted. |

Before distribution, complete S04/S05/S06/S07/S08/S09 release follow-up items in FINDINGS.md or link owners/tickets. For a beta config with proper HTTPS URLs, run `python frontend/docs/qa/ccvo-126/check_frontend_config.py --config frontend/config/beta.json --release` (substitute the actual approved config filename). Do not create or distribute a release with privileged keys or local plaintext API access. Verify resulting release signing and merged APK with CCVO-128.

Record each case result, actual environment/build SHA, evidence filename and any defect. Mark unavailable live integrations as BLOCKED/NOT RUN; do not claim storage encryption, backend privacy or release readiness solely from this review.
