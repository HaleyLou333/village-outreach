# CCVO-127 — Increment 2 performance assessment

## Scope and status

Frontend only, on `feature/frontend`. Source inspection and deterministic
comparisons target overlapping refresh operations and image decoding. The
implementation does not change authenticated API routes, authorization, private
data visibility, AI integrations, or persisted server state. The Flutter SDK
and Android device are not available in the packaging environment; all tests,
emulator observations and measurements below must be run locally before marking
the task complete.

| Area reviewed | Source observation | Increment 2 decision |
|---|---|---|
| Home / helper feed | Nearby queries already have loading and query-generation safeguards. | Keep current filters, location, and result selection. Compare initial load and filter/reset in DevTools. |
| Request details | Refresh from multiple controls could launch overlapping detail and account identity reads. | Coalesce in-flight reads per screen and disable refresh during either read. Retain fresh error-reconciliation reads after mutations. |
| Settings / profile | The primary profile read finishes before optional photo and volunteer reads; previously, another refresh could start while optional reads were pending. Closely spaced callbacks could also duplicate primary reads. | Join concurrent profile refreshes across all three reads, keep account fields usable after the primary response, show localized photo-loading feedback. Join overlapping participation reads by member ID within this screen, without caching finished responses. |
| Notifications | Navigation performs intentional access verification before opening a linked request. | Preserve permission checks and read-state operations. Review network count without treating security checks as redundancy. |
| Resource guides | Existing loading/pagination guards prevent some overlapping requests. | No speculative changes. Review guide navigation/filters and errors. |
| Account and member avatars | Encoded images were decoded at their original dimensions regardless of display size. | Use fitted, bounded physical-pixel decode dimensions (max 512; no upscaling). Do not alter upload bytes, server data, fallback behavior, or image authorization. |

## Deterministic comparison

Run the single comparison test file against the old code before applying the
full overlay and again after applying it. Mocks are delayed with completers
to reproduce overlapping operations without live credentials, network timing,
or private data. A count is a service/repository invocation, not a measured
HTTP wire count.

| Case | Source-derived expected old counts (not yet measured) | Expected optimized counts |
|---|---|---|
| Three same-frame detail refresh callbacks | 3 detail, 3 identity | 1 detail, 1 identity |
| Three same-frame settings refresh callbacks | 3 profile, 3 photo, 3 volunteer progress | 1 profile, 1 photo, 1 volunteer progress |
| Initial settings read with deferred photo; two additional refresh callbacks | 3 profile, 3 photo, 3 volunteer progress total | 1 profile, 1 photo, 1 volunteer progress total |

The comparison test deliberately asserts the optimized behavior. On the old
implementation, assertion failures with the above counts reproduce the issue.
Record actual output rather than assuming the old counts. New code also checks
a later, genuinely new refresh performs fresh reads, and that the profile
remains usable while its optional photo loads.

The single-flight helper has three additional tests (concurrent sharing,
retry after asynchronous failure, retry after synchronous failure). Two avatar
tests check decode dimensions, aspect-ratio-fit policy, disabled upscaling,
and unchanged original bytes. These are configuration checks, not measured
GPU or memory usage. For example, the avatar diameter of 44 logical pixels at
device pixel ratio 3 requests a maximum decode box of 132 × 132 physical pixels.

## Actual results — fill in locally

| Case | Before | After | Result |
|---|---|---|---|
| Detail read count (ordered detail, identity) | Not run | Not run | Pending |
| Settings read count (ordered profile, photo, progress) | Not run | Not run | Pending |
| Slow-photo settings count | Not run | Not run | Pending |
| Flutter analyzer | — | Not run | Pending |
| Full regression suite | — | Not run | Pending |
| Android emulator manual checks | Not run | Not run | Pending |
| Physical Android profile-mode startup, frame timing and widget rebuild measurements | Not run | Not run | Device unavailable |

For actual live measurements, use the Increment 1 baseline tracker and
record the same debug-mode emulator, dataset, network condition and workflow
before/after; don't fill unobserved metrics. Record route templates/counts only,
never access tokens, headers, request content or identifying data. Emulator
debug observations and mock counts cannot establish release-mode performance,
frame-budget compliance, or real-device timing improvements. Supported physical
Android profile-mode verification remains outstanding.

Flutter reference: https://docs.flutter.dev/testing/build-modes
