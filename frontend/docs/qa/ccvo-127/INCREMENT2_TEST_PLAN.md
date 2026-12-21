# CCVO-127 — Emulator verification

Use synthetic development accounts/data. Keep environment, emulator, ZIP,
filters and network conditions consistent across comparisons. Record the Git
SHA and whether you have uncommitted Increment 2 changes.

## Automated verification

1. Before applying the implementation, copy only the comparison test in the
   ZIP's baseline_tests directory into frontend/test/features/performance.
   Run it and record counts from assertion results. Those expected failures
   are evidence, not a regression in the already-validated baseline. If a
   different runtime failure occurs, capture and investigate it.
2. Apply the changed_files overlay. Run dart format lib test, flutter analyze,
   the comparison test, single-flight unit tests, avatar unit tests, and
   flutter test. Record actual counts and analyzer output.
3. All assertions must pass after the overlay; later refreshes and retries
   must get fresh responses. Do not report test count until the tests run.

## Manual Android emulator checks

Run from frontend:
```powershell
flutter run -d emulator-5554 --dart-define-from-file=config/dev.json
```

With DevTools Network open and recording, use the same account and request
for each detail comparison. Clear recorded traffic between actions where
available. Record method + route template + count, not private payloads.

- [ ] Launch the app and reach usable Home; use one fixed ZIP and check feed.
- [ ] Apply a category, urgency and distance filter, then reset; verify results.
- [ ] Open one active request; verify title, details, and identity-based controls.
- [ ] Tap detail refresh quickly several times; while outstanding, refresh is
      disabled and no overlapping duplicate detail/identity calls occur.
- [ ] Pull to refresh on the details screen; wait, then refresh again and
      confirm that a genuinely new refresh performs fresh authorized reads.
- [ ] Trigger an approved temporary local API outage, recover and retry detail.
- [ ] Open Settings with a synthetic account; wait for normal profile/avatar.
- [ ] Repeat refresh quickly, including while optional reads are outstanding
      if a slow response can be reproduced; verify no duplicate refresh cycle.
- [ ] During optional photo loading, verify account fields remain usable,
      localized loading feedback is shown, then clears. If the response is too
      fast to observe, record not observed (covered by deterministic test).
- [ ] Verify profile editing and cancel/save still work; refresh cannot
      overwrite unsaved edits.
- [ ] Verify own photo upload/change/removal with a synthetic picture, only
      in an authorized dev account. Verify profile and member avatar display
      plus initials or icon when no photo is available.
- [ ] Open and refresh notifications; open authorized linked request; confirm
      mark-read, navigation and access verification are unchanged.
- [ ] Open resource guides, change filters and retry after an approved
      connectivity interruption; verify loading and empty/error feedback.
- [ ] Switch to Spanish; check refreshed detail/settings controls and photo
      loading label where observable; repeat with larger system text.
- [ ] Sign out and sign into another synthetic account; confirm correct
      profile, photo and account-specific controls without stale data.

Use DevTools Inspector/available widget rebuild diagnostics for qualitative
observations if supported in emulator debug mode. Do not use that capture as
a device profile-mode frame benchmark. Complete the Increment 1 tracker for
observed scenarios; note everything unsupported or not observed. Attach only
redacted screenshots, test output and aggregate measurements to Jira.

Keep physical-device profile-mode verification open or record an explicitly
approved limitation with the reviewer. Never mark it passed on emulator evidence.
