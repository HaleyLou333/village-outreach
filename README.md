# Village Outreach
A smart cities mutual-aid mobile application designed to help neighbors request support, offer assistance, and discover nearby community resources.
This README summarizes the project architecture, team roles, development workflow, and milestone scope as defined in the Software Design Document.

The app brings neighborhood requests and community resources into one place so people can find local support and see where they can help.

## Project Status


**Alpha Complete / Preparing for Beta Development.** The Android development build connects Flutter to FastAPI and Supabase for the core mutual-aid workflow. Current development efforts are focused on expanding functionality, improving usability, and completing planned beta features.

- **Flutter:** Sign-in, profiles, requests, offers, acceptance, and private conversations work against a configured API. Nearby uses a selected development area and refreshes after posting.
- **Backend:** FastAPI validates Supabase access tokens and runs the core mutual-aid flow against PostgreSQL. The shared branch also includes resource discovery, private report submission, notifications, assistance scheduling, and mutual ratings APIs. See the [backend quickstart](backend/QUICKSTART.md).
- **AI:** AI recommendation and prioritization services have been implemented and tested in the backend. Current functionality focuses on supporting resource recommendations and prioritization logic while keeping human decision-making in control. Additional recommendation improvements and user-facing AI enhancements are planned for beta development.
- **Deployment:** Run the API separately and apply the migrations to the development database before testing the full app.

See [Alpha Features](#alpha-features), [Installation](#installation), and [Development Setup](#development-setup) for scope and setup.

---

## Team Members & Roles
| Team Member | Primary Role | Email |
|-------------|--------------|-------|
| **Haley Eason** | Project Lead / AI | haeason@student.fullsail.edu |
| **Matthew Bakken** | Frontend / UI-UX | matt96bakken@gmail.com |
| **Eric Joel Reyes Rivera** | Backend Developer | Ejreyesrivera@gmail.com |

These teammates maintain the project in their assigned areas. Pull requests receive teammate review before integration.

---

## Project Purpose
Village Outreach is a community support platform that enables users to:

- Post help requests
- Offer assistance
- Communicate safely
- Discover nearby resources
- Coordinate mutual aid within their neighborhood

---

## Goals & Non-Goals

### **Goals**
- Make local help easier to find and organize
- Provide safe communication between requester and helper
- Support community resource discovery

### **Non-Goals**
- Emergency response or crisis intervention
- Peer-to-peer payments
- Direct client-side database access
- AI-dependent workflows
- Background checks

---

## Technologies & System Architecture

Village Outreach uses a mobile-first architecture:

### **Frontend**
- Flutter mobile app
- Android-first prototype
- UI built with Nunito, Inter, and Raleway
- Soft forest green, pale orange, + off-white brand palette

### **Backend**
- FastAPI (Python)
- Business logic, authentication checks, and data access
- AI recommendation and prioritization services
- Backend business logic and API endpoints
- SQLAlchemy and psycopg for database access; Alembic for migrations
- Pytest and Ruff for backend verification

### **Database**
- PostgreSQL (Supabase or hosted PostgreSQL)
- Implemented backend models: User, HelpRequest, Offer, and Message
- Planned additional entities: Resource, Report, and Organization

### **Authentication**
- Supabase Auth
- Flutter signs in through Supabase Auth. FastAPI validates the signed access token on protected routes.

### **Maps Provider**
- Google Maps (planned integration)

### **AI Provider**
Current AI functionality is implemented through backend recommendation and prioritization services. External AI provider integration remains under evaluation and may be expanded during beta development.

Dependency versions are maintained in [backend requirements](backend/requirements.txt), [backend constraints](backend/constraints.txt), and [Flutter pubspec](frontend/pubspec.yaml).

---

## Core Features (MVP)

### **Minimum Viable Product**
The following describes the intended product, not a list of completed features:

- Account creation & sign-in
- Create help requests (category, description, urgency, location)
- Browse nearby requests
- Offer help
- Resource map
- Messaging
- Safety reporting
- Database persistence for all core entities

## Alpha Features

The alpha release focused on establishing the core mutual-aid workflow and validating the project's technical foundation.

### Frontend

- Create an account and sign in using Supabase Authentication.
- View and update user profile information.
- Create help requests with a title, description, category, urgency level, and location.
- Browse nearby active requests and view request details.
- Edit, complete, or cancel requests as the request owner.

### Backend

- Validate Supabase access tokens and enforce ownership and participant permissions on protected routes.
- Store member profiles, help requests, offers, and private messages in PostgreSQL. Support nearby request browsing, request updates, and offer acceptance through FastAPI.
- Add automated checks for authentication, request ownership, and access to private conversations. See the [Sprint 3 API contract](docs/sprint-3-backend-contract.md).

### AI

- Implement AI-assisted recommendation and prioritization services within the backend architecture.
- Develop and validate recommendation logic through automated testing.
- Implement priority hint functionality to help identify requests that may require quicker attention.
- Maintain user control by ensuring AI-generated recommendations remain advisory and non-blocking.

### Deferred Features

Several planned features were deferred beyond the alpha milestone, including:

- Live AI provider integration
- Resource recommendations
- Reporting and moderation tools
- Push notifications
- Advanced filtering
- Organization support
- Photo uploads
- Multilingual support
- Interactive resource maps

These features remain candidates for beta development.

---

## Project Changes

Several aspects of the project evolved during alpha development as the team gained a better understanding of technical requirements, project scope, and available development time.

One significant change involved the AI component. The original plan focused on AI-powered request classification using an external provider. During development, the team shifted toward building foundational AI recommendation and prioritization services within the backend. This approach established a flexible AI architecture while reducing complexity during the alpha phase.

The project scope was also adjusted to prioritize core mutual-aid functionality. Features such as notifications, organization support, photo uploads, multilingual support, reporting tools, and advanced resource discovery were deferred to future milestones so the team could focus on completing the primary user workflow.

Additional improvements were made to the backend architecture, authentication flow, testing strategy, and documentation. These changes created a stronger foundation for beta development while maintaining a realistic and achievable development schedule.

---

## Beta Features

The beta phase will focus on expanding core functionality, improving user experience, and building upon the foundation established during alpha development.

### Frontend

- Improve overall user experience and navigation.
- Implement interactive resource map functionality.
- Add advanced filtering and search capabilities.
- Improve accessibility and usability across the application.
- Continue polishing the Android user interface.

### Backend

- Verify the existing resource, reporting, notification, and messaging APIs on the shared Android build. Test that an unrelated account cannot access private conversations or notification records and that report submission returns only a receipt.
- Validate the merged assistance-window and mutual-rating APIs with the Android client. Cover role checks, duplicate submissions, and rating visibility after both participants submit.
- Reconcile request-photo work with Jira. [CCVO-79](https://village-outreach.atlassian.net/browse/CCVO-79) is marked Done, and the shared API still needs request-attachment routes for the Flutter photo panel.
- Keep member blocking in design follow-up. The backend work for this sprint documents the behavior and acceptance cases. See the [member-blocking design](docs/member-blocking-design.md).

### AI

- Expand recommendation capabilities for community resources.
- Improve recommendation and prioritization logic.
- Increase AI testing and evaluation coverage.
- Explore future integration with external AI providers.
- Improve transparency and explainability of AI-generated recommendations.

### Additional Features

- Notification support.
- Organization and community partner support.
- Reporting and moderation tools.
- Resource guides and community information.
- Multilingual support evaluation.

---

## User Experience Overview

Village Outreach priorities:

- Warm, calm, community-focused UI
- Clear navigation
- Accessibility (readable text, simple flows)
- Fast posting and simple communication

Primary screens include:
- Sign In / Account
- Home / Nearby Requests
- Create Request
- Request Details
- Resource Map
- Messages
- Profile / Safety

---

### Entity Relationship Model (ERD)

**Entities:**
- User
- HelpRequest
- Offer
- Message
- Resource
- Report
- Organization

---

## Backend API Surface

API groups implemented on `dev`:

- **Health, users, and requests** — check service health, read and update profiles, and create, browse, update, or close requests.
- **Offers and messages** — submit and accept offers and exchange messages within the accepted request.
- **Resources and resource guides** — browse active resources and published guides.
- **Reports and notifications** — submit a private safety report and read or update notifications belonging to the signed-in recipient.
- **Assistance windows and ratings** — propose and confirm a time with the accepted helper, then exchange ratings after completion.
- **AI suggestions** — authenticated route for suggestion requests. See [AI Model Integration](#ai-model-integration) for AI scope.

See the [backend quickstart](backend/QUICKSTART.md), [Sprint 4 API contract](docs/sprint-4-backend-contract.md), and [Sprint 6 API contract](docs/sprint-6-backend-contract.md).

---

## Ethics, Privacy & Security

### User data and location privacy

The backend stores an application profile linked to the verified Supabase identity: email, display name, role, account status, and timestamps. Help requests store a title, description, category, urgency, selected coordinates/area, owner reference, status, and timestamps. Nearby searches use the location supplied by the caller; a manually selected area can be used instead of device location.

Request responses round coordinates to two decimal places, and nearby filtering uses that same approximate point. This reduces location precision but does not make a request anonymous. Signed-in active users can read request details, including closed requests. Users should avoid putting addresses, phone numbers, medical details, or other sensitive information in request text; location rounding does not remove those details.

Application tables live in the private `app_private` schema and are accessed through the backend. That schema must remain outside Supabase's exposed Data API schemas, with no table access for Flutter's API roles. Data retention, deletion requests, and moderation procedures still need to be finalized before public use. Completing or canceling a request changes its status; it does not delete the stored record.

### Authentication and credentials

- Supabase Auth handles account credentials. Application profile tables do not store passwords or password hashes.
- Protected backend routes verify access-token signatures, issuer, audience, expiry, and authenticated identity. Account status and request ownership control access and edits.
- Database URLs, passwords, service-role keys, and provider secrets belong only in private backend configuration. Never put them in Flutter assets, source files, screenshots, logs, or Git commits.
- Use the committed `.env.example` as a template; local `.env` files are ignored by Git. Use separate development and production credentials and rotate any secret that is exposed.
- Use HTTPS for deployed API traffic and encrypted hosted database connections. The local HTTP commands below bind only to this computer.
- Application logs omit request bodies, tokens, and query coordinates. Start Uvicorn with `--no-access-log` as shown below to avoid its default query-string logging.

Offline token verification does not immediately revoke an already issued token after sign-out. The backend checks application account status, but session revocation and expiry behavior still need to be considered in release testing.

### AI and third-party services

Request text can reveal personal information even when it contains no account ID. The planned AI flow screens text before external processing and keeps potentially sensitive text in local/manual review. This is a design requirement, not a completed privacy filter. The current AI evaluation dataset contains synthetic examples only.

Before enabling a provider, review what it receives, its retention practices, usage costs, and failure behavior. Do not send raw profiles, precise coordinates, credentials, or unreviewed request text. Maps integrations also need clear permission handling and a manual-location alternative. Keep provider secrets on the backend; restrict any required client map key to its intended application and APIs.

AI can misclassify requests or perform unevenly across languages and writing styles. Category suggestions must remain editable, with manual fallback when the provider is unavailable or uncertain. Sentiment must not decide who deserves help or determine emergency priority. The app does not provide emergency response, verify helpers through background checks, or guarantee that posted resources are accurate. Reporting and moderation remain planned safeguards, not completed protections.

See the [AI data flow](docs/ai/data-flow.md) and [evaluation privacy rules](ai/evaluation/README.md).

---

## Installation

To try the app, follow the [Flutter setup](#flutter-development-build) on an Android emulator or development device, or use a team-provided development APK.

For a team-provided debug APK:

1. Use an Android development device or emulator. With Android SDK platform tools installed, connect the device with USB debugging enabled and confirm it appears in `adb devices`.
2. Install the APK with `adb install -r path/to/app-debug.apk`, replacing the path with the file supplied by the team.
3. Open **Village Outreach** to view the branded home screen and sample nearby requests.

The sample cards are demonstration data. The current prototype does not submit requests, sign users in, or connect them to real neighbors. Do not enter real personal information for a prototype demonstration.

---

## Development Setup

### Prerequisites

- Git and a terminal. Commands below use PowerShell.
- Python 3.13 for the backend.
- Flutter with Dart compatible with `sdk: ^3.13.5` in `frontend/pubspec.yaml`. The local setup used for this README has Flutter 3.47.7 and Dart 3.13.5.
- Android Studio, Android SDK, and a configured emulator or USB-debugging device for Android builds. The Android project targets Java 17 bytecode; use a JDK compatible with its Gradle configuration and check `flutter doctor`.
- A separate development PostgreSQL/Supabase project for persistent API use. Docker Desktop is needed only for the disposable database test workflow.

### Get the code

```powershell
git clone https://github.com/HaleyLou333/village-outreach.git
Set-Location village-outreach
git switch dev
```

`dev` is the integration branch for the app and API.

### Flutter development build

From the repository root:

```powershell
Set-Location frontend
flutter doctor
flutter pub get
flutter analyze
flutter test
flutter devices
```

Create a local `frontend/config/dev.json` with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from the development Supabase project. Set `API_BASE_URL` to the development API address. This file is ignored by Git. Use the project's publishable key in Flutter and keep database credentials in the backend configuration.

For the Android emulator with FastAPI running on the same computer, set `API_BASE_URL` to `http://127.0.0.1:8000` and run the following from `frontend`. Replace `<device-id>` with the ID from `flutter devices`.

```powershell
adb -s <device-id> reverse tcp:8000 tcp:8000
flutter run -d <device-id> --dart-define-from-file=config/dev.json
```

Android confirmation and recovery links require `io.villageoutreach://auth-callback/` in the development project's allowed redirect URLs.

To create a development APK from `frontend`:

```powershell
flutter build apk --debug --dart-define-from-file=config/dev.json
```

The APK is written to `frontend/build/app/outputs/flutter-apk/app-debug.apk`. Debug builds are for development and review; release signing and app-store distribution remain separate work. See [Flutter build modes](https://docs.flutter.dev/testing/build-modes).

### Backend initial build and startup

In a separate terminal, start from the repository root:

```powershell
Set-Location backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r tests/requirements.txt
.\.venv\Scripts\python.exe -m pip check
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --no-access-log
```

Python runs the API directly; there is no separate compilation step. Open `http://127.0.0.1:8000/health` and expect `{"status":"ok"}`. Interactive endpoint documentation is at `http://127.0.0.1:8000/docs`. Startup and health do not require database credentials and do not run migrations.

For authenticated database-backed requests, stop the API and create private configuration from `backend` if `.env` does not already exist:

```powershell
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
```

Edit `.env` locally with the isolated development project's values:

| Variable | Purpose |
|---|---|
| `ENVIRONMENT` | `development` |
| `SUPABASE_URL` | HTTPS origin of the same Supabase project used for sign-in |
| `DATABASE_URL` | Server-only runtime PostgreSQL connection |
| `MIGRATION_DATABASE_URL` | Separate direct/session connection for Alembic; do not use the transaction pooler |

Use `postgresql+psycopg://` URLs with `sslmode=require` for hosted connections. The current token verifier accepts ES256/RS256 tokens and uses public signing keys; it does not need a service-role key or JWT signing secret. See [Supabase signing keys](https://supabase.com/docs/guides/auth/signing-keys) and the [backend configuration guide](backend/README.md).

Review migrations before applying them to the intended development database. From `backend`:

```powershell
.\.venv\Scripts\python.exe -m app.database.check
.\.venv\Scripts\python.exe -m alembic upgrade head --sql
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m alembic current
```

Restart the API afterward. Flutter sends the Supabase session access token on protected routes. The [backend guide](backend/README.md) includes endpoint examples and runtime role permissions.

### Verification

From `backend`, run checks that do not require a database:

```powershell
.\.venv\Scripts\python.exe -m pytest -q -m 'not database'
.\.venv\Scripts\python.exe -m ruff check app tests alembic scripts
```

For database/migration tests, follow the [disposable PostgreSQL test setup](backend/README.md#run-the-full-test-suite--ccvo-30). Those tests reset schema objects and must use the dedicated local test database, never a shared or production database.

From the repository root, validate the synthetic AI fixtures:

```powershell
python ai/evaluation/validate_fixtures.py
```

This validates fixture structure and labels; it does not measure a working classifier's accuracy. See [Sprint 2 backend verification](docs/sprint-2-backend-verification.md) for the API review handoff.

### Development tools

- Git/GitHub
- VS Code
- Android Studio and Flutter SDK
- Python / FastAPI
- PostgreSQL and Supabase Dashboard
- Figma (UI/UX)

---

## Branching & Workflow

### **Branch Types**
- `main` — stable milestone builds  
- `dev` — integrated development
- `feature/<name>` — individual features  
- `release/<milestone>` — optional stabilization  
- `hotfix/<name>` — urgent fixes

### **Pull Request Rules**
- Test locally before review  
- No credentials committed  
- Clear commit messages  
- Reviewer approval required

---

## Testing Plan

| Area | Focus | Owner |
|------|--------|--------|
| Backend/API | Validation, permissions, DB behavior | Eric / Haley |
| Frontend | Navigation, forms, layout | Matt |
| AI | Output quality, fallback behavior | Haley |
| End-to-end | Full user flows | Whole team |
| Outside testing | Scenario-based testing | Whole team |

---

## Repository Structure

The repo separates:

- [`frontend/`](frontend/) — Flutter app, assets, and widget tests
- [`backend/`](backend/) — FastAPI, models, migrations, API tests, and configuration template
- [`ai/`](ai/) — synthetic evaluation fixtures and planned classification work
- [`docs/`](docs/) — design documentation, AI data flow, and verification notes

---

## AI Model Integration

Current AI functionality is implemented through backend recommendation and prioritization services. These services provide guidance and recommendations to users while maintaining human control over final decisions.

The current alpha implementation focuses on:
- Resource recommendation support
- Priority hint generation
- Backend service testing and validation
- Extensible architecture for future AI enhancements

Future beta development may include:
- Enhanced recommendation accuracy
- External AI service integration
- Context-aware recommendation generation
- Improved transparency and explainability of AI-assisted suggestions

All AI-generated outputs are intended to assist users and remain editable and non-blocking.

---

## Open Team Decisions

| Decision | Owner |
|----------|--------|
| Flutter/Android versions/Map provider | Matt |
| Python/FastAPI/PostgreSQL versions | Eric |
| AI provider/model | Haley |

---

## Roadmap
- **Alpha:** Completed core authentication, profile management, request creation and management, nearby request browsing, backend API integration, AI recommendation services, and priority hint functionality.
- **Beta:** Expanded resource recommendations, improved prioritization logic, accessibility improvements, interactive maps integration, reporting features, resource guides, and additional user experience enhancements.
- **Version 2.0:** Donations, background checks, municipal partnerships

## Known Issues

- Nearby uses preset Phoenix-area search centers. Device location, interactive category/radius filters, and the maps experience remain planned.
- Notifications and the Community, Help, and Events navigation destinations are placeholders. Use the refresh controls to see updates from another account.
- Advanced AI recommendation capabilities, external AI integrations, and reporting features remain in development.
- Retention/deletion policy, moderation procedures, release signing, and public distribution remain unfinished.

## License

Village Outreach is licensed under the [MIT License](LICENSE). Copyright (c) 2026 Village Outreach contributors. Third-party dependencies and bundled assets retain their own license terms.

## Support

For setup questions, contact the maintainer responsible for the affected area in [Team Members & Roles](#team-members--roles). Report reproducible, non-sensitive bugs through [GitHub Issues](https://github.com/HaleyLou333/village-outreach/issues). Do not include credentials, real request text, or private user/location data in public reports.
