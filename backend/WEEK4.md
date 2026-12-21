# Android beta backend checks

Run from `backend` with Python 3.13 and the dependencies in `tests/requirements.txt`.
The scripts do not change the production deployment or schedule a recurring job.

## CCVO-129 · Verify the preview before seeding

Use the Android team's ignored `frontend/config/dev.json`, a full Git checkout
with the deployed revision available, and a signed-in Vercel CLI with project access.

```powershell
.\.venv\Scripts\python.exe -m scripts.verify_android_api
```

The check resolves the configured preview twice to detect alias changes. It
requires a ready preview descended from PR #31, health 200 with status ok, and
matching OpenAPI paths and components. It removes the POST route from an
in-memory copy and requires the validator to reject it. A real mismatch exits
nonzero. A failed check means stop before shared setup.

## CCVO-130 · Prepare and remove a shared test appointment

Use three distinct, approved synthetic neighbor accounts at example.com on
the shared test project. Never use a real member. The test request is visible
in the nearby feed while active. Use a unique fixture name for each tester.
Keep the same name and accounts for both runs. Do not record credentials.

In PowerShell 7, load short-lived Supabase access tokens using hidden prompts.
The order is requester, helper and unrelated account.

```powershell
$env:VO_OWNER_TOKEN = Read-Host 'Requester token' -MaskInput
$env:VO_HELPER_TOKEN = Read-Host 'Helper token' -MaskInput
$env:VO_OTHER_TOKEN = Read-Host 'Unrelated account token' -MaskInput
.\.venv\Scripts\python.exe -m scripts.android_fixture eric-week4
.\.venv\Scripts\python.exe -m scripts.android_fixture eric-week4
```

Compare both outputs. The request ID, single accepted helper, one confirmed
slot ID and UTC start must match. The third account must receive HTTP 403.
In Android, refresh the same request as both participants before changing
the appointment. After rescheduling, remove the fixture before starting over.

For cleanup use an authorized test operator's local backend configuration with
the matching SUPABASE_URL and MIGRATION_DATABASE_URL. Never put a database
credential in the Android app. Copy the request UUID from the setup output.

```powershell
$rid = Read-Host 'Fixture request UUID'
.\.venv\Scripts\python.exe -m scripts.android_fixture eric-week4 --cleanup $rid
Remove-Item Env:VO_OWNER_TOKEN, Env:VO_HELPER_TOKEN, Env:VO_OTHER_TOKEN
```

Cleanup checks the requester, active status, title, key, helper and participants.
It removes only that request, its windows, offers and associated inbox events
in a transaction. It checks for 404 afterward. Profiles remain available for
reuse. Unexpected records or foreign key errors should be investigated.
Never reset a shared database to clean up a demo.

## Local rehearsal and CCVO-131

Use only the disposable Compose service below. Run in a separate shell
from shared testing. The tests migrate a fresh local PostgreSQL database,
use signed synthetic identities and roll back each case.

```powershell
docker compose -p village-outreach-backend-test -f compose.test.yaml up -d --wait
$env:ENVIRONMENT = 'test'
$env:ALLOW_TEST_DATABASE_RESET = '1'
$env:TEST_DATABASE_URL = 'postgresql+psycopg://vo_test:local-test-only@127.0.0.1:55439/village_outreach_test'
.\.venv\Scripts\python.exe -m pytest -sv tests/test_android_fixture.py
.\.venv\Scripts\python.exe -m pytest -v tests/test_rating_reminders.py
.\.venv\Scripts\python.exe -m pytest -q
```

The fixture test also rejects a wrong cleanup target, reschedules the slot,
confirms the replacement and verifies an unrelated request survives removal.
The fixed UTC cutoff test expects 0, 1 and 0 new notifications at elapsed
23:59:59, 24:00:00 and 24:00:01. It checks the missing rater's event ID stays
the same on retry and the participant who rated sees no reminder.

## December 17 verification record

Android debug build 4002, Android 36.1 emulator, application source
`fff4968`, test scripts at `5cd531f`. The shared preview was deployed from
`fff4968`. Identifiers below are shortened. No account tokens are needed to
read the results.

### CCVO-129

```text
2026-12-17T14:38:42Z  https://village-outreach-api-git-dev-eric-reyes-projects.vercel.app
fff496883f82748f4418f8a8fd2219dde6e09f46 includes PR #31
GET /health 200 ok
OpenAPI paths and components match. POST /requests/{request_id}/assistance-windows/{window_id}/reschedule
Negative control rejected modified local copy: Missing POST /requests/{request_id}/assistance-windows/{window_id}/reschedule
```

### CCVO-130

The two runs used the same fixture name and three signed-in synthetic accounts.

```text
14:41:08 UTC  request=6d6bee4b  accepted=1  confirmed=1  outsider=403
              both participants slot=d3dfc1c7  start=2026-12-24T14:41:13Z
14:41:28 UTC  request=6d6bee4b  accepted=1  confirmed=1  outsider=403
              both participants slot=d3dfc1c7  start=2026-12-24T14:41:13Z
```

In Android, the requester proposed December 22 from 10 to 11 a.m. Central.
The helper opened the new-time notification and confirmed. Both accounts
showed the new appointment as Confirmed and the original as Revised after
refresh. At 14:44:57 UTC both API responses were 200 with the same confirmed
slot `e7faa519` at 16:00–17:00 UTC on December 22 and superseded slot
`d3dfc1c7`. The unrelated account received 403.

Cleanup returned 404 on the subsequent request lookup. The requester's
Android inbox was empty after refresh.

| Records | Fixture before | Fixture after | Other rows before | Other rows after |
| --- | ---: | ---: | ---: | ---: |
| Requests | 1 | 0 | 16 | 16 |
| Offers | 1 | 0 | 6 | 6 |
| Assistance windows | 2 | 0 | 6 | 6 |
| Notifications | 3 | 0 | 10 | 10 |

### CCVO-131

[Cutoff test commit](https://github.com/HaleyLou333/village-outreach/commit/947d67b11e3b72836f51396c44529d4c18ab235b)
on disposable PostgreSQL 17.11. The fixed clock produced 0, 1 and 0 new events.

```text
tests/test_rating_reminders.py::test_exact_24_hour_cutoff_and_retry PASSED
8 passed in 2.11s
```
