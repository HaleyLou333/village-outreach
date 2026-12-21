# CCVO-127 — Performance baseline and optimization review

Status: baseline collection pending. No performance numbers have been fabricated; no optimization has been applied in this increment. Use the post-CCVO-126, validated feature/frontend version as the baseline, then apply the later CCVO-127 change and repeat the identical protocol.

## Source review — initial candidates

| Screen | Observation | Measurement or proposed change (not applied) |
|---|---|---|
| Startup | SDK initialization, locale/distance preferences, AuthGate and home startup/geo requests are distinct operations. | Record cold launch Activity timings separately from first authenticated feed-ready time. Keep sign-in/session behavior unchanged. |
| Home/helper feed | Existing query generation/paging guards prevent stale filter results, but rapid filter changes and refreshes warrant measuring actual requests. | Record one initial search, repeated refresh, three quick filter changes, reset, scroll. Only optimize unnecessary queries confirmed by measurements. |
| Request detail | Detail and profile are loaded in parallel; explicit refreshes invoke both, and initial notification access check reads the detail before the detail screen loads it again. | Measure calls for feed-to-detail and notification-to-detail; test repeat refresh under latency. Do not remove notification authorization or reduce fresh identity verification merely to improve request count. Consider safe single-flight refresh and explicit state handling. |
| Profile | Profile fetch starts volunteer progress and photo; participation indicator also fetches its count. Those requests have different purposes. Refresh entry point lacks an explicit in-flight guard and photo decode/loading needs observation. | Count initial vs repeated refresh, profile photo load/error, and widget rebuilds. Coalesce duplicate concurrent reads if reproducible; avoid caching account-specific results across sign-out. |
| Notifications | Read state uses PATCH and inbox refresh before navigation, plus refresh after return. Access check before mark-read is intentional. Existing loading, pagination and account guards protect state. | Count GET/mark-read/linked-detail requests separately. Compare read/unread cases; preserve authorization and failure semantics. |
| Resource guides | Search and pagination have loading/generation guards; list results use stable IDs. | Measure initial/re-search/pagination/scroll, loading indicator and empty/error/retry states. Don't add caching unless justified. |
| Images | Request photo is scaffolded; member/profile photo and logo have memory/decode paths. | Observe placeholder, decode errors and smooth scrolling where photos are available. Do not use actual private photos or activate unavailable CCVO-79 upload integration. |

## Environment and mode

Record date, commit SHA, working tree, Flutter version, device ID/model/OS, mode (profile or debug), backend environment/version, network conditions and chosen synthetic account/fixture.

Flutter's official documentation recommends profile mode for frame measurements and states mobile profile mode is disabled on emulators/simulators. Use a physical Android device for the required representative profile-mode capture. If you have an emulator only, debug-mode DevTools and request counts still provide functional evidence, but mark representative profile-mode timing as blocked or obtain team-approved waiver; do not compare debug to profile FPS.

Start the usual development backend. On a physical device, use a team-approved reachable development API URL, not the emulator-specific 10.0.2.2 address. Keep the config local and access restricted; prefer HTTPS, don't expose the development backend publicly. Do not paste config values or logs.

From frontend:

```powershell
git rev-parse HEAD
git status --short
flutter --version
flutter devices
# Profile mode on a supported physical Android device; replace device ID and local config path.
flutter run --profile -d <physical-device-id> --dart-define-from-file=config/dev.json
# Emulator-only preliminary check, same mode/device for before and after comparison.
# flutter run -d emulator-5554 --dart-define-from-file=config/dev.json
```

Use the DevTools URL printed by Flutter or open DevTools from VS Code. Configure the same backend and test account for each run. The privacy guard in CCVO-126 allows HTTP for local debug/profile development, but does not permit HTTP endpoints in a distributable release build.

## Measurement protocol

1. Use only existing authorized synthetic development fixtures. No production requests, real location or profile details. Use the same chosen ZIP, distance unit, filters and dataset for each baseline/after observation. Avoid restarting the backend during timings.
2. Cold startup: stop the app (do not clear app data) and launch again while signed in with the same test account. On a connected Android device, optional activity timing:
   ```powershell
   $device = "emulator-5554"  # replace with the actual device ID
   $adb = "$env:LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
   & $adb -s $device shell am force-stop com.example.village_outreach
   & $adb -s $device shell am start -W -n com.example.village_outreach/.MainActivity
   ```
   Record TotalTime in ms where reported; separately time first usable Home screen using stopwatch/screen recording. Activity launch time is not full content-ready time. Repeat 3 times. Reconnect DevTools for in-app flow as needed; do not label hot restart as cold launch.
3. DevTools Network view: clear/pause/resume recording as available between cases, start from the same screen state, then stop when content is usable. Count requests by HTTP method and route template only; count pagination and refresh separately. Do not export raw headers, URLs with query values, bodies or trace files with sensitive details.
4. DevTools Performance view in profile mode: record the fixed 10-second scroll/navigation flow; note total frames, slow frames and UI/raster timings if shown. Use the device's actual refresh rate/frame budget; do not impose a 60-Hz threshold on all devices. Run a separate diagnostic capture with Track Widget Builds (if available), note frequently rebuilt widgets and turn tracing off for timing comparisons to avoid conflating instrumentation overhead.
5. Record three observations for each scenario at baseline and repeat the same scenarios after optimization. Use median of three time measurements; for request counts record all three and compare like-for-like. Capture counts for successful requests, errors, and duplicates. Note any unusual network delay/fixture count change.
6. Redact all screenshots before attaching. Record actual values in measurements.csv; blank/NOT RUN is intentional until measured. For observed errors keep localized public text only, not private server detail.

## Scenarios

| ID | Action | Measure |
|---|---|---|
| P01 | Cold relaunch into authenticated Home | Activity TotalTime and first usable Home time separately |
| P02 | Home initial feed with same ZIP and filters | Content-ready ms, GET calls, 10-second scroll frames |
| P03 | Change category, urgency and distance; Clear All | Request counts per action, final correct results, redundant calls |
| P04 | Open one active synthetic request from feed | First usable time, detail/profile/schedule GETs, loading states |
| P05 | Pull-to-refresh detail, then rapid repeat under normal/slow development response | Count same-path overlapping GETs, controls disabled appropriately |
| P06 | Open own profile | Ready ms, profile/photo/participation/volunteer calls, image/error state |
| P07 | Repeated profile refresh | Duplicate requests, disabled/accurate progress, no stale data |
| P08 | Open notifications and refresh | Inbox time, GET count, duplicate prevention |
| P09 | Open one unread notification and return | Access GET, mark-read PATCH, inbox GET, linked detail GET; correct read state/navigation |
| P10 | Open one already-read notification and return | Same route counts, no mark-read duplication |
| P11 | Open guides, search/filter and scroll; load more if available | Ready time, page requests, 10-second scroll frames |
| P12 | Trigger approved simulated connectivity error and retry on feed/guide/detail/profile | Accessible localized feedback, no unintended duplicate operations, retained-state behavior remains correct |
| P13 | Open an authorized test member/profile image and inspect error placeholder where feasible | Image display and failure handling without revealing private data |
| P14 | Track builds separately for Home, detail, profile, notifications, guides | Largest repeat rebuild observations, no privacy-sensitive data |

## Final acceptance

After baseline, select only changes with a measurable or reproducible benefit. Keep authentication rules, localization, accessibility, manual fallback and private request protections intact. Repeat measurement protocol, run flutter analyze/full tests, and record comparisons. Do not claim improved speed from mocked tests or unmeasured latency. Report unavailable physical Android profile evidence explicitly.

References:
- Flutter build modes: https://docs.flutter.dev/testing/build-modes
- Flutter DevTools performance: https://docs.flutter.dev/tools/devtools/performance
- Flutter DevTools network: https://docs.flutter.dev/tools/devtools/network
