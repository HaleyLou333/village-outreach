# Village Outreach — Frontend & Beta Project Plan

**Neighbors Helping Neighbors**  
**CAP460 alpha retrospective / COS469 beta plan | November 30, 2026**

## Introduction

Village Outreach is a mobile-first mutual-aid application that helps neighbors request support, volunteer their time, and discover community resources. It brings local requests, private communication, resource discovery, and assistance coordination into one place. The goal is to reduce the difficulty of finding help with everyday needs such as food, transportation, donated items, and local services.

The application is designed for a broad range of adults, including people who may have limited technical experience. Its warm visual identity, accessible navigation, English and Spanish interfaces, and optional voice input support that goal. Artificial intelligence is intended to reduce the effort of categorizing requests and finding relevant resources, not to decide who deserves assistance.

Village Outreach is not an emergency response service, payment platform, or background-check service. It does not guarantee the safety of a meeting or the availability of a resource.

## Project Status

**Alpha development completed; transitioning to beta development in COS469.** The Android frontend has a connected mutual-aid workflow and has been validated against the development API. The alpha is a development build, not a public production release. The original AI objective is partially complete: the suggestion interface, API contract and fallback behavior are implemented, but live AI recommendations are not yet available.

The November 30 frontend verification recorded 193 passing automated tests, 100 passing manual acceptance checks across recent development increments, zero Flutter analyzer issues, and a successful Android debug APK build. The frontend branch is synchronized with GitHub at commit `2364057`. Integration review and merge into `dev` have not been confirmed.

## Alpha Features

| Feature | Alpha outcome |
|---|---|
| Accounts and profiles | Account creation, sign-in, recovery, session handling, profile updates and sign-out. |
| Help requests | Create, browse, view, edit, complete and cancel requests according to ownership and status. |
| Nearby discovery | GPS and US ZIP-code location selection, combined filters and reset behavior; selected area carries into request creation. |
| Offers and messaging | Offer assistance, review and accept offers, and communicate through private conversations. |
| Community resources | Resource map, resource details, published resource guides, and organization resource management. Map rendering requires configured Google Maps access. |
| Notifications | In-app notification inbox and navigation to linked requests. |
| Request photos | Photo upload interface with retry and error handling. |
| Safety reporting | Report submission and receipt workflow; operational moderation remains a beta concern. |
| Accessibility and language | English/Spanish localization, accessibility improvements and optional speech input with transcript review before use. |
| Assistance scheduling (CCVO-84) | Propose, confirm and decline assistance windows with timezone-aware validation. |
| Participation (CCVO-95) | Completed assistance counts and neutral indicators for members without participation history. |
| Ratings (CCVO-106) | Eligible participants can submit post-completion ratings; mutual disclosure occurs after both submit. |
| **AI-assisted requests (CCVO-91)** | Optional category and urgency suggestion interface, explicit acceptance, editable selections, authenticated API access, timeout and manual fallback. Live inference remains incomplete. |

### Significant AI component — current implementation

The AI subsystem is intended to classify request descriptions, suggest relevant resource types, and provide non-binding urgency hints. The repository contains classification, recommendation and priority-hint adapters, a local baseline/mock classification workflow, synthetic evaluation fixtures and provider research. Google Cloud Natural Language is a proposed provider; final model selection and suitability for the project's categories remain team decisions.

The frontend submits request description text only when the user requests suggestions. The backend's authenticated `POST /ai/suggestions` endpoint applies preliminary sanitization and a safety check, but currently returns placeholder values for eligible text rather than invoking the inference service. The frontend rejects unsupported and `PENDING` values, preserves the user's input and permits manual submission. Mocked tests verify suggestion parsing and acceptance; they do not establish live model accuracy.

The original CAP460 goal of evaluated, live AI classification was therefore not fully achieved. Completing and evaluating this subsystem is the highest-priority beta feature, rather than treating the interface alone as a finished AI capability.

## Beta Features — COS469

The beta will prioritize completing existing workflows, particularly AI integration, before expanding the application into unrelated areas. The following is a proposed plan to confirm with the team at the beginning of COS469.

| Priority | Deliverable | Acceptance criteria |
|---|---|---|
| P0 | Live AI integration (CCVO-89/91) | Connect the authenticated endpoint to the selected classifier and adapters; return supported categories, urgency hints and an explicit no-suggestion outcome. Verify actual suggestions can be accepted, rejected and overridden. |
| P0 | AI confidence, privacy and evaluation | Define a confidence contract and abstention threshold using labeled synthetic examples; evaluate category performance, English/Spanish behavior, ambiguous inputs, sensitive text and failure cases. Document results and limitations. |
| P1 | AI resource recommendations | Connect suggestions to existing published resource records using validated identifiers; avoid fabricated resources and preserve manual browsing when no match exists. |
| P1 | Integrated workflow stabilization | Test account recovery, request creation, offers, messaging, scheduling, completion, ratings, reports and resources using separate test accounts against the integrated backend. Resolve integration defects. |
| P1 | Security and accessibility review | Verify authorization, location/photo privacy, session expiry, AI preferences, denied permissions, readable layouts, screen-reader behavior and bilingual error states. Define moderation and retention procedures. |
| P2 | Beta packaging and usability | Configure a signed test release, document API configuration, distribute to approved testers, gather feedback and fix high-impact usability defects. |

### Proposed delivery sequence

1. **Early COS469:** Synchronize the integrated branch, confirm the AI response contract and provider, establish a repeatable evaluation baseline, and complete live inference.
2. **Middle COS469:** Integrate confidence handling and verified resource recommendations; conduct privacy, fairness and end-to-end testing.
3. **Late COS469:** Resolve high-priority defects, conduct accessibility and usability review, prepare a signed beta build and update documentation with actual evaluation results.

The beta exit criteria are a working Android build, reliable core workflows, a demonstrated and evaluated AI component, manual fallback, no unresolved critical security defects, and documented installation instructions. Donations, background checks, municipal partnerships, emergency dispatch, and additional platform releases are outside the proposed beta scope.

## Project Changes

| Original CAP460 plan | Actual outcome and rationale |
|---|---|
| Preset development areas and nearby browsing | Expanded to GPS and verified US ZIP-code lookup to make discovery useful beyond a fixed list of cities. |
| Core request and offer workflow | Expanded to include assistance scheduling, participation indicators and mutual ratings so users can coordinate and complete assistance, not just connect. |
| Notifications, photos, organization tools and multilingual support as later targets | Implemented during alpha development to improve usability and resource management. |
| Resource map and discovery | Added resource browsing and published guides alongside map functionality; the beta will focus on resource quality and integration. |
| Live AI category classification during alpha | Frontend integration and preliminary backend screening were delivered, but live provider execution was postponed. Manual selection remains available to avoid blocking core functionality. |
| Broader AI/resource suggestions during beta | Retained as a focused beta objective, dependent on a validated model, confidence contract and stored resource links. |
| Public deployment | Development APK remains the current distribution method; production configuration, signing and operational policies require further work. |

## Technologies

| Component | Technology and purpose |
|---|---|
| Mobile UI | Flutter and Dart; Android-first development. `pubspec.yaml` requires Dart `^3.13.5`. |
| Authentication | Supabase Auth via `supabase_flutter`, PKCE and Android callback links. |
| API | Python 3.13, FastAPI, HTTP/JSON and authenticated bearer tokens. |
| Database | PostgreSQL/Supabase, SQLAlchemy, psycopg and Alembic migrations. |
| Location and maps | `geolocator`, `geocoding`, `google_maps_flutter`; device location and platform geocoding for US ZIP lookup. |
| Accessibility and media | `flutter_localizations`, `speech_to_text`, `image_picker`, `shared_preferences`, `url_launcher`. |
| Scheduling | `timezone` for timezone-aware assistance windows. |
| AI | Python adapters, local baseline/mock classifier, synthetic evaluation fixtures; proposed Google Cloud Natural Language provider, not live in alpha. |
| Testing and collaboration | Flutter test, Flutter analyze, pytest, Ruff, Git/GitHub, Jira, VS Code, Android Studio and Figma. |

Dependency versions are maintained in [pubspec.yaml](pubspec.yaml), [backend requirements](../backend/requirements.txt) and the [AI module](../ai/README.md). The AI module documentation identifies Python 3.14 for its standalone environment; compatibility with the Python 3.13 backend must be confirmed before live integration.

## Software Architecture

The application separates presentation, business rules, authentication, persistence and AI processing. This makes it possible to test individual components and replace AI providers without redesigning the mobile interface.

```mermaid
flowchart TD
    U[Android user] --> F[Flutter UI and feature services]
    F <--> A[Supabase Auth]
    F -->|Bearer token and JSON| B[FastAPI]
    B -->|Validate identity and permissions| A
    B <--> D[(PostgreSQL private schema)]
    F <--> M[Maps and device location services]
    F <--> S[Device speech recognition]
    B --> P[AI privacy screening and fallback]
    P -. Beta integration .-> I[Classification, recommendation and urgency adapters]
    I -. Proposed provider .-> G[AI provider]
```

Solid connections describe the current architecture; dashed connections represent the remaining live AI integration. FastAPI validates tokens using public signing keys rather than forwarding passwords. The mobile client does not directly query application database tables.

### Frontend organization

```text
frontend/
  assets/brand/              Logo and canonical color palette
  assets/fonts/              Bundled typography
  lib/main.dart              Supabase initialization
  lib/app/                   Application shell and navigation
  lib/core/                  Theme, localization and accessibility
  lib/features/              Feature-specific screens, models and services
    auth/ home/ profile/     Accounts, discovery and profiles
    requests/ offers/        Requests, photos, scheduling, ratings, suggestions
    messaging/ notifications/
    resources/ reports/      Resource discovery and safety reporting
  test/                      Unit and widget tests
  android/                   Android build and permission configuration
```

Feature services and repositories isolate API calls from widgets. Shared localization, theme and accessibility components reduce duplicated UI logic. The backend enforces authorization and business rules; frontend controls are not a substitute for server-side validation. The backend maintains application entities for profiles, requests, offers, messages, resources, reports, organizations, notifications, assistance windows and ratings. See the [backend guide](../backend/README.md) for endpoint and migration details.

### Brand identity and design system

Village Outreach emphasizes warmth, accessibility, trust and neighborhood connection. The canonical palette is in [`assets/brand/color_palette.json`](assets/brand/color_palette.json), with Soft Forest Green (`#4A7C59`) as the primary color. Nunito is used for headings, Inter for body text and controls, and Raleway SemiBold for the wordmark and limited accents. Preserve the approved logo's aspect ratio, clear space and contrast; do not recolor or distort it without design approval. Flutter theme definitions live in [`lib/core/theme/`](lib/core/theme/). See the [design documentation](../docs/design/README.md) and [style tile](../docs/design/village_outreach_style_tile.png).

## Ethics, Privacy & Security

Village Outreach handles information that can reveal vulnerable circumstances. Protecting users is a requirement of the beta, not an assumption that every risk has already been resolved.

| Data or service | Use and protection considerations |
|---|---|
| Accounts | Supabase handles credentials; application profiles store identity references, email, display name, role and account status. Do not store passwords in application tables. |
| Requests and location | Descriptions, categories, urgency and selected coordinates support discovery. Approximate location responses reduce precision but do not guarantee anonymity. GPS is optional; ZIP lookup is available. Avoid posting addresses or medical details. |
| Photos and messages | May reveal faces, addresses or other sensitive information. Verify access controls, photo metadata handling, retention and deletion before beta distribution. Private messaging does not imply end-to-end encryption. |
| Reports, ratings and participation | Restrict access and eligibility on the server. Mutual rating disclosure reduces immediate retaliation opportunities but cannot eliminate bias. Participation counts are not background checks or safety guarantees. |
| Maps and speech | Platform geocoding, Google Maps and device speech services may process location or audio according to their own policies. Request permissions only when needed; retain manual alternatives. Speech transcripts are reviewed before use. |
| AI | Request text may contain identifying information. Only description text is submitted for suggestions; external provider execution is not yet enabled on the endpoint. |

### Current safeguards and remaining work

- Protected routes verify Supabase access tokens and apply account, ownership and participant checks. Application tables use the private `app_private` schema, which must remain outside exposed Supabase Data API schemas.
- Keep database credentials, migration URLs, service-role keys and AI provider secrets in private backend configuration. Never commit `.env`, credentials, tokens or sensitive screenshots. The Flutter publishable key is a client configuration value, not a server secret. Restrict the Android Maps key to the intended application/signing certificate and API.
- Use HTTPS and encrypted database connections in deployed environments. Local HTTP is for isolated development only. Avoid logging request bodies, access tokens and location query strings. Verify token expiry and revocation behavior; sign-out does not necessarily invalidate an already issued token immediately.
- Preliminary AI screening masks common email, phone, coordinate and profile-ID patterns. The current implementation is incomplete: names, addresses and other sensitive details may remain. The beta must improve screening, test leakage and abstain when safe processing cannot be established. Do not send real sensitive requests to an external provider before that review.
- Evaluate AI output across categories, languages and writing styles using synthetic or appropriately consented data. Confidence is not a guarantee of correctness. Never use sentiment, urgency hints or participation counts to determine eligibility for assistance. Users must retain control of their request fields and be able to proceed without AI.
- Before beta distribution, confirm provider retention and processing terms, establish reporting/moderation responsibilities, define retention and deletion procedures, and review resource accuracy. Closing a request does not automatically erase stored records.

See [AI data flow](../docs/ai/data-flow.md) and [evaluation privacy rules](../ai/evaluation/README.md).

## Installation — Android testers

The alpha is available as a team-provided debug APK, not through a public app store. Obtain a build configured for a reachable development API and Supabase project. An APK configured for an emulator's `10.0.2.2` address will not connect from a physical phone without rebuilding or changing the development environment.

1. Obtain the APK from the team and install it on an approved Android test device. If installing directly, Android may require permission to install from the selected source. Alternatively, with Android platform tools and USB debugging enabled, run `adb install -r path/to/app-debug.apk`.
2. Open Village Outreach, create a test account or sign in, and complete any required email confirmation.
3. Select a location using GPS or a US ZIP code, browse nearby requests, or create a test request. Location and microphone permissions are optional for manual workflows.
4. Explore offers, messages, resources and assistance coordination using approved test accounts. AI suggestions may show an unavailable message in alpha; manual request creation still works.

Use synthetic data rather than real personal information during development testing. Public distribution and release signing are beta tasks.

## Development Setup

### Prerequisites

- Git, Flutter SDK compatible with Dart `^3.13.5`, Android Studio/SDK, an Android emulator or USB-debugging device, and a Gradle-compatible JDK (Android source targets Java 17).
- Python 3.13 for the backend and access to a separate development Supabase/PostgreSQL project. Docker is only required for the disposable database test workflow.
- Development Supabase URL and publishable key; backend runtime and migration database connections; restricted Google Maps Android key for map testing.

### Clone and select the branch

```powershell
git clone https://github.com/HaleyLou333/village-outreach.git
Set-Location village-outreach
git switch dev
```

Use `feature/frontend` to reproduce the November 30 frontend snapshot until the integration PR is merged. Confirm the corresponding backend revision with the team.

### Backend setup (separate terminal, from repository root)

```powershell
Set-Location backend
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r tests/requirements.txt
.\.venv\Scripts\python.exe -m pip check
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
```

Populate the local `.env` using the team's development values:

| Variable | Value / purpose |
|---|---|
| `ENVIRONMENT` | `development` |
| `SUPABASE_URL` | HTTPS origin of the same Supabase project used by Flutter |
| `DATABASE_URL` | Server-only runtime PostgreSQL connection |
| `MIGRATION_DATABASE_URL` | Direct/session PostgreSQL connection for Alembic; not transaction pooler |

Use `postgresql+psycopg://` URLs with `sslmode=require` for hosted database connections. Review and apply migrations only to the intended development database:

```powershell
.\.venv\Scripts\python.exe -m app.database.check
.\.venv\Scripts\python.exe -m alembic upgrade head --sql
.\.venv\Scripts\python.exe -m alembic upgrade head
.\.venv\Scripts\python.exe -m alembic current
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000 --no-access-log
```

Verify `http://127.0.0.1:8000/health` and use `http://127.0.0.1:8000/docs` for API documentation. For the emulator, `10.0.2.2` refers to the host loopback interface. If a physical test device needs LAN access, use a deliberately configured development host/firewall or HTTPS test deployment; do not expose an unsecured API publicly.

### Frontend setup (new terminal, from repository root)

```powershell
Set-Location frontend
flutter doctor
flutter pub get
flutter devices
```

Create `frontend/config/dev.json` locally (do not commit environment-specific configuration):

```json
{
  "SUPABASE_URL": "https://PROJECT_REF.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "YOUR_DEVELOPMENT_PUBLISHABLE_KEY",
  "API_BASE_URL": "http://10.0.2.2:8000"
}
```

Add `io.villageoutreach://auth-callback/` to the development Supabase project's allowed redirect URLs for Android email confirmation and recovery. For map rendering, add `GOOGLE_MAPS_API_KEY=YOUR_RESTRICTED_KEY` to the local `frontend/android/local.properties` file. Enable Maps SDK for Android in the corresponding Google Cloud project and restrict the key appropriately.

Launch the app, replacing the example emulator ID if needed:

```powershell
flutter run -d emulator-5554 --dart-define-from-file=config/dev.json
```

Running without the Dart defines causes a missing Supabase configuration error. The API and database must be available for authenticated workflows. No live AI provider credentials are needed for the alpha fallback workflow; beta provider setup will be documented after selection.

### Verification and build

From `frontend`:

```powershell
dart format lib test
flutter analyze
flutter test
flutter build apk --debug --dart-define-from-file=config/dev.json
```

The APK is generated at `frontend/build/app/outputs/flutter-apk/app-debug.apk`. The November 30 baseline is 193 passing tests and zero analyzer issues. Java native-access warnings were observed during a successful debug build; review Gradle/JDK compatibility before release.

From `backend`:

```powershell
.\.venv\Scripts\python.exe -m pytest -q -m 'not database'
.\.venv\Scripts\python.exe -m ruff check app tests alembic scripts
```

Follow the [backend guide](../backend/README.md) for database tests, which must use a disposable test database. From the repository root, `python ai/evaluation/validate_fixtures.py` validates synthetic fixture structure, not model accuracy. Follow the [AI module setup](../ai/README.md) for baseline and smoke tests.

### Development workflow

Use `main` for stable milestones, `dev` for integration and `feature/<name>` for individual work. Keep changes focused, run relevant tests, avoid committing credentials and request teammate review before merging. The frontend maintainer owns widget and usability testing; the backend and AI maintainers own their respective integration and evaluation tests. End-to-end and outside-user testing are shared responsibilities.

## License

Village Outreach is licensed under the [MIT License](../LICENSE), copyright (c) 2026 Village Outreach contributors. Third-party dependencies, fonts, assets and hosted services retain their respective licenses and terms. Review those terms and preserve required notices when packaging the beta; the project license does not override provider restrictions.

## Contributors

| Contributor | Role and maintenance responsibility |
|---|---|
| Haley Eason | Project lead and AI development; provider selection, model evaluation and AI integration. |
| Matthew Bakken | Frontend and UI/UX maintainer; Flutter implementation, design system, accessibility and frontend testing. |
| Eric Joel Reyes Rivera | Backend maintainer; FastAPI, database, migrations and server-side integration. |

The team maintains the project collaboratively through reviewed pull requests. These roles are retained from the CAP460 project README. Report reproducible, non-sensitive issues through [GitHub Issues](https://github.com/HaleyLou333/village-outreach/issues). Do not include credentials, private messages or real user data in reports.

## Known Limitations and Beta Readiness

- Live AI execution, confidence-based abstention and stored resource-link integration remain outstanding. The existing frontend fallback is validated, but live end-to-end AI acceptance and accuracy are not.
- Final integration PR approval and merged-branch verification remain unconfirmed.
- Public release signing, production hosting, data retention/deletion and moderation procedures are not finalized.
- Android is the validated platform; other platforms are not beta commitments.

The transition to COS469 is an opportunity to complete the significant AI component and improve reliability, security and usability rather than increase scope indiscriminately. The beta plan will be updated as integration and evaluation results become available.
