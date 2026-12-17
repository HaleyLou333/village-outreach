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
