# CCVO-125 — End-to-end request lifecycle validation

## Scope

Verify the actual Flutter application with the development FastAPI/Supabase environment. No new app functionality, backend migration, API route or external AI service is required. The three new automated tests exercise the existing frontend repositories against scripted HTTP responses; they check request/response contracts, role-specific credentials and linked IDs, but do **not** prove live server authorization, database persistence, UI navigation or real filter computations. The Android checks below cover the actual integration.

## Setup

- Use development only. Confirm the API and Supabase configuration in your existing local `frontend/config/dev.json` without copying credentials into the QA record. Use approved synthetic test accounts A (requester), B (helper) and ideally C (unrelated account). Two separate accounts are mandatory; use C for full outsider coverage. Do not use real assistance requests, addresses, or private messages.
- Record the date, branch, commit SHA, working-tree status, emulator/device IDs, Flutter version and backend version. Save `git rev-parse HEAD` and `git status --short` before testing; note if the test/docs overlay has not yet been committed.
- Start the backend from the repository root in one PowerShell terminal:

  ```powershell
  cd C:\Users\matt9\source\repos\village-outreach\backend
  .\.venv\Scripts\Activate.ps1
  python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
  ```

  In a separate terminal, confirm `Invoke-RestMethod http://localhost:8000/health` works. If the backend cannot start or authenticate, record a blocker; do not modify backend code under this ticket.

- Start Flutter in another terminal:

  ```powershell
  cd C:\Users\matt9\source\repos\village-outreach\frontend
  flutter devices
  flutter run -d emulator-5554 --dart-define-from-file=config/dev.json
  ```

  If you have multiple emulators, launch a separate Flutter run for each known device ID (substitute its actual ID). Otherwise sign out/in between users on one emulator. Refresh or reopen detail, offers, schedules, conversation, notifications and profile when switching roles; immediate push delivery or background real-time refresh is not assumed.

- Use a unique timestamp to distinguish fixtures, e.g. `QA125-20261220-1530-COMPLETE` and `QA125-20261220-1530-CANCEL`. Description: "Synthetic development QA fixture. Do not fulfill." Use Food Assistance, Time-sensitive, and manually selected Phoenix ZIP 85004 for A and B (or use another supported designated synthetic area). Use only placeholder messages such as "QA schedule check" and "QA reply." For the distance check, choose a different supported ZIP so the fixture is measurable between two available radius options; do not guess a distance. Search for the exact fixture title, not total feed count, because shared development may have unrelated content.
- Preserve the notifications that open each fixture. Active-feed removal is expected on closure; reopening via notification is useful for validating closed data. Make sure notifications are enabled for both accounts. For C04 you may need to keep the public detail screen open on another emulator while A completes the request.
- Rating reminders are scheduled events, not required immediately after completion; do not alter the server clock, run shared jobs, or change the database to force them.

## Automated validation (run locally)

```powershell
cd C:\Users\matt9\source\repos\village-outreach\frontend
dart format test/features/requests/request_lifecycle_test.dart
flutter analyze
flutter test test/features/requests/request_lifecycle_test.dart
flutter test
```

Expected: zero analyzer issues, 3 targeted tests and 290 total tests if the prior 287-test baseline is unchanged. Record the actual results, not these expected counts.

## Manual acceptance checks

Run C01–C03 while the COMPLETE fixture is active and B is accepted (between A10 and A17), and C04 after A17. Use the accompanying CSV to record every result. A visible generic restricted/unavailable panel is acceptable provided it reveals no protected data and exposes no restricted operations. If C is unavailable, report C cases as NOT RUN or BLOCKED; the two-account pre-acceptance checks and mocked 403/404 tests are useful but not equivalent to live third-account verification. For enforcement evidence, record real 403/404 responses for the synthetic fixture if observed in backend access logs; do not submit credentials or raw private logs. UI absence alone is not proof that every server endpoint rejects unauthorized calls.

| ID | Account | Action | Expected result |
|---|---|---|---|
| A01 | A and B | Record starting participation counts from each profile. | Both profiles load and their baseline counts are recorded. |
| A02 | A | Create and submit the COMPLETE fixture with Food Assistance and Time-sensitive selected. | Request publishes as Active; title, description, category, urgency and chosen area match. |
| A03 | B | Use the same selected location on Home; refresh the nearby feed. | The exact COMPLETE fixture appears. |
| A04 | B | Select matching category, urgency and a radius that includes the fixture. | The fixture remains visible with all three filters applied. |
| A05 | B | Change only the category, then restore it and change only urgency. | The fixture is excluded for each mismatch and appears again when matching filters are restored. |
| A06 | B | Choose a nearby ZIP and expanded radius; note the fixture distance. Reduce radius below that distance, then expand and reset. | The exact fixture disappears and reappears as expected; Clear All resets filters without changing location. Restore the original ZIP. |
| A07 | A and B | Before acceptance, open the details/offers screens. | A cannot self-offer; B cannot manage the request or access a private conversation or schedule controls. |
| A08 | B | Offer to Help; submit a synthetic offer message. | Offer is saved and appears Pending; no duplicate submission. |
| A09 | A | Open the new-offer notification and Review Offers. | Notification opens the correct request, is marked read, and the correct helper offer is visible. |
| A10 | A | Accept B’s offer and refresh. | B’s offer is Accepted; the request is still Active. |
| A11 | B | Open the offer-accepted notification from the inbox. | Correct request opens and accepted status is visible. Save this notification as the route back to the closed request. |
| A12 | A | Open Conversation from the accepted offer and send a synthetic message. | Message is saved in the correct request conversation. |
| A13 | B | Open the message notification, then the linked conversation; reply. | Message belongs to the correct request and B can send a reply. |
| A14 | A and B | Refresh or reopen conversation from both accounts. | Both messages are present with expected sender and order. |
| A15 | A | Propose a future assistance interval and selected timezone. | Proposed interval displays Pending with correct local/UTC times; proposer cannot confirm their own proposal. |
| A16 | B then A | Refresh, inspect the same interval and confirm as B; refresh A. | Both participants see Confirmed and matching interval times. |
| A17 | A then B | A marks COMPLETE request completed and confirms; B reopens the acceptance notification and refreshes. | Both see Completed; it no longer appears in active nearby results. |
| A18 | A and B | Open the existing conversation and schedule on the completed request. | History remains readable; new messages and schedule changes are unavailable. |
| A19 | A and B | Reopen profiles and compare counts with A01. | Each participation count increased by exactly one (assuming no concurrent activity on the test accounts). |
| A20 | A then B | A submits a 5-star rating; B views rating panel before submitting. | A sees own submitted score and waiting state; B cannot see A’s score yet. |
| A21 | B then A | B submits a 4-star rating; A refreshes. | B receives 5 stars and A receives 4 stars; neither can submit a duplicate rating. |
| A22 | A and B | Restart app or sign out/in; revisit closed request through the saved notifications. | Completed status, prior messages, confirmed interval and ratings persist. |
| B01 | A and B | Record counts again; A creates the CANCEL fixture, B submits an offer and A accepts. | Second, separate Active request has an accepted helper. |
| B02 | A and B | Send one synthetic message; optionally propose an interval; save the notifications used to revisit the request. | Coordination data is present before cancellation. |
| B03 | A then B | A selects Cancel Request and confirms; B refreshes the linked detail. | Canceled is shown for both; fixture is absent from active feed. |
| B04 | A and B | Open the canceled request’s offers, conversation and schedule. | Existing visible history is retained; no new offer, message, scheduling action or reopening is available. |
| B05 | A and B | Inspect the canceled request detail and participation profiles. | Neither can rate the canceled request; both counts are unchanged from B01. |
| C01 | C | While COMPLETE is Active with B accepted, open it from the nearby feed (perform between A10 and A17). | Public request details are accessible; no owner edit, complete, cancel or offer-accept controls. |
| C02 | C | Open the offers screen and inspect scheduling for that same request. | No private offer details, conversation history, schedule data or private controls; any generic restricted/unavailable state is acceptable. |
| C03 | C | Refresh C’s inbox while A and B coordinate. | No offer, conversation or coordination notification for the fixture appears. |
| C04 | C | If using a separate emulator with the detail screen still open, refresh after A17; inspect rating panel. | No rating submission, received rating or other private data is available. If the closed screen is unreachable, mark Not Run and explain. |

## Evidence and reporting

- Save screenshots or short recordings of creation, combined filters, accepted offer, both-account conversation, pending/confirmed interval, completed status, participation counts, both ratings, canceled status and unrelated account restrictions. Name them by case ID, for example `A16-helper-confirmed.png`. Capture only synthetic content; crop emails, personal information, tokens, keys and raw logs.
- Complete `results.csv` with PASS, FAIL, BLOCKED or NOT RUN, actual observed result, evidence filename and any defect reference for every case. Keep actual build details in a Jira comment or alongside the results. Do not claim completion for untested cases.
- Use `DEFECT_TEMPLATE.md` for issues and attach reproducible steps, expected/actual behavior, account role, environment and redacted evidence. Re-test after fixes.
- Close any active synthetic QA fixtures created during the run using the owner controls. Do not delete unrelated requests or reset shared data. Completed/canceled records may remain as development test history.
- After verification, record automated and manual outcomes in Jira, link the feature-branch PR into `dev`, and attach the redacted Android evidence.
