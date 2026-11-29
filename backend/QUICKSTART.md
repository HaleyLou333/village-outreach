# Backend quickstart

Run the commands in PowerShell 7 from the repository’s `backend` directory.
Use Python 3.13 and an isolated development PostgreSQL database. Confirm the
development database and Supabase Auth project with the team before connecting.

## Install

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r tests/requirements.txt
.\.venv\Scripts\python.exe -m pip check
```

## Configure and migrate the development database

Copy `.env.example` to `.env` on first setup and enter the development values.
Keep `.env`, tokens, and database credentials out of Git and chat.

| Variable | Development value |
| --- | --- |
| `ENVIRONMENT` | `development` |
| `APP_NAME` | Optional. Defaults to `CCVO Backend`. |
| `DATABASE_URL` | Server-only PostgreSQL runtime URL. For hosted Supabase, use the runtime role’s transaction pooler URL, usually port 6543. |
| `MIGRATION_DATABASE_URL` | Server-only direct PostgreSQL URL or Supabase session pooler URL on port 5432. Use a role with migration permissions. |
| `SUPABASE_URL` | HTTPS project origin for the same Auth project as the development Flutter build. Its Auth access tokens must be signed with ES256 or RS256. |

Use `postgresql+psycopg://` URLs and percent-encode reserved characters in
passwords. Retain `sslmode=require` for hosted database connections. If using a
shared development database, coordinate the migration with its owner and give
any separate runtime role the grants required by the API contracts below.

```powershell
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m alembic current
.\.venv\Scripts\python.exe -m app.database.check
```

`alembic current` should show the checked-out revision at `(head)` and the
connectivity check should report `Database connection check passed (SELECT 1).`
The migration and runtime check use their respective URLs. The API starts
without database access and applies migrations only through the command above.

## Start and call the API

```powershell
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --no-access-log
```

In a second PowerShell 7 window, check the running API:

```powershell
$voApi = 'http://127.0.0.1:8000'
$voHealth = Invoke-WebRequest "$voApi/health"
$voHealth.StatusCode  # 200
$voHealth.Content     # {"status":"ok"}
(Invoke-WebRequest "$voApi/openapi.json").StatusCode  # 200
(Invoke-WebRequest "$voApi/users/me" -SkipHttpErrorCheck).StatusCode  # 401
```

Sign in with a development test account through the Flutter app configured for
the same Supabase Auth project. In a local Flutter debug session, inspect
`session.accessToken` at the profile service’s first authenticated request.
Enter that value at the masked prompt. The API receives it as
`Authorization: Bearer <current-session-access-token>`.
[Flutter profile service](../frontend/lib/features/profile/profile_service.dart)

```powershell
$voAccessToken = Read-Host 'Development access token' -MaskInput
try {
    $voHeaders = @{ Authorization = "Bearer $voAccessToken" }
    (Invoke-WebRequest "$voApi/users/me" -Headers $voHeaders).StatusCode  # 200
    (Invoke-WebRequest "$voApi/resources?limit=1" -Headers $voHeaders).StatusCode  # 200
} finally {
    Remove-Variable voAccessToken, voHeaders -ErrorAction SilentlyContinue
}
```

`GET /users/me` provisions the test account’s application profile on first
access. `GET /resources` returns an empty array when no active listings match.
For protected calls, 401 indicates a missing or rejected token, 403 indicates an
inactive account or an authorization rule, and 503 indicates an unavailable
dependency or configuration problem. Refresh the Supabase session if its
access token expires. `/docs` shows the running server’s interactive API schema.

## Run focused checks

The health and OpenAPI smoke test runs without a database.

```powershell
.\.venv\Scripts\python.exe -m pytest -q tests/test_health.py
```

For authenticated checks with synthetic identities, start the supplied
disposable PostgreSQL instance using Docker Desktop. Run these in a separate
PowerShell session. `TEST_DATABASE_URL` and `ALLOW_TEST_DATABASE_RESET` are
test-process variables. The URL below points to the throwaway loopback fixture.

```powershell
docker compose -p village-outreach-backend-test -f compose.test.yaml up -d --wait
$env:ENVIRONMENT = 'test'
$env:ALLOW_TEST_DATABASE_RESET = '1'
$env:TEST_DATABASE_URL = 'postgresql+psycopg://vo_test:local-test-only@127.0.0.1:55439/village_outreach_test'
.\.venv\Scripts\python.exe -m pytest -q tests/test_profile_api.py tests/test_sprint4_api.py
.\.venv\Scripts\python.exe -m scripts.verify_sprint2
docker compose -p village-outreach-backend-test -f compose.test.yaml down
Remove-Item Env:TEST_DATABASE_URL, Env:ALLOW_TEST_DATABASE_RESET, Env:ENVIRONMENT
```

The walkthrough starts a loopback HTTP server and a local public-key server,
uses short-lived signed test tokens, and verifies health, authenticated profile
read/update, and request create, retry, browse, edit, and close. The PostgreSQL
fixture applies the migrations. The walkthrough cleans up its synthetic records.

## API contracts

- Setup and grants, authentication, profiles, requests, and Sprint 5 features are in the [backend README](README.md).
- Offer creation and acceptance, and conversation access are in the [Sprint 3 backend contract](../docs/sprint-3-backend-contract.md).
- Resource browsing and safety report submission are in the [Sprint 4 backend contract](../docs/sprint-4-backend-contract.md).
- Mutual ratings and assistance scheduling are in the [Sprint 6 backend contract](../docs/sprint-6-backend-contract.md).
- Consult the running server’s `/openapi.json` for the schemas on your checkout.
