# Multiple helpers on a request

[CCVO-110](https://village-outreach.atlassian.net/browse/CCVO-110) · Proposed for team review

A requester who needs several people can say how many helpers they need, accept offers until the request is full, and coordinate separately with each person. Existing requests and new requests that omit the count use one helper. An example is a delivery request where one volunteer handles pickup and another handles unloading.

## Request and assignment data

Today, `uq_offers_accepted_request` allows one accepted offer per request. `accepted_offer()` supplies that helper to scheduling, messages, and ratings. Ratings are keyed by request and rater. Volunteer credit counts completed requests for which the member had the accepted offer. Those assumptions must move together when multiple helpers are enabled. [Offers service](../backend/app/services/offers.py) · [Ratings service](../backend/app/services/ratings.py) · [Profiles API](../backend/app/api/profiles.py)

| Record | Proposed fields and rules |
| --- | --- |
| Help request | Accept optional `requested_helper_count` when creating a request. Strict integer with default `1` in both API and DB. Propose a first-release cap of `5`. Keep the count fixed after creation for the initial release. |
| Assignment | One private row per accepted offer with `id`, `request_id`, `offer_id`, `helper_id`, `status`, `accepted_at`, and `ended_at`. Status is `active`, `completed`, or `canceled`. An offer ID is unique. Enforce that its request and helper match the referenced offer and that only one active or completed row exists for a given request and helper. Index request/status for capacity and helper/status for credit. |
| Private records | Key conversations, assistance windows, ratings, and their action links by assignment. A notification carries an assignment reference only for its intended recipient. Feed and request detail can show total and available places without any assignment IDs, identities, or schedules. |

## Lifecycle

- **Accept.** Keep `POST /offers/{offer_id}/accept`. Lock the request row first, as the current offer service does. Authorize the requester, then reload the offer and check capacity while holding the lock. Active and completed assignments consume places. If the request is active, the offer is pending, and a place is available, accept it, create the assignment, and insert the helper notification in one transaction. A retry returns the existing assignment and creates no second notification. If two transactions compete for the last place, the first to commit fills it and the second returns `409`.
- **Handle other offers.** For multi-helper requests, offers already pending when capacity is reached stay pending. Full requests reject new offers and acceptance of other offers with `409`. Pending offers provide choices after a cancellation, with no reservation, queue order, or automatic acceptance. Preserve the existing automatic decline behavior when a one-helper request accepts its first offer. A canceled helper may submit a fresh offer when space is available.
- **Cancel one assignment.** The requester or that helper can cancel an active assignment. Lock the request, authorize the pair, mark the assignment canceled, and disable new coordination actions on it. Release its place if the parent request is active. Keep the accepted offer as historical evidence and show the assignment status in capacity-aware clients. Repeat cancellation returns the canceled state. A completed assignment cannot be canceled.
- **Complete one assignment.** The requester marks that helper's work complete. A completed assignment still uses its allotted place, immediately enables mutual ratings and helper credit, and keeps the pair's coordination history readable. Other active assignments continue normally. A retry leaves the completion and credit unchanged.
- **Close the request.** Keep request status distinct from assignment status. On a multi-helper request, the requester closes it as completed after all active assignments have ended and at least one assignment is completed. If some places remained unfilled, the client should make that clear before closing. Canceling the whole request cancels its remaining active assignments and closes pending offers in the same transaction. Already completed assignments keep ratings and credit. Ordinary request closure stays explicit. Existing one-helper request actions remain compatible, including completing a request with no accepted offer and receiving no helper credit.

Creation, acceptance, assignment cancellation or completion, and parent closure use the same request-then-child lock order wherever they mutate an existing request or its offers. Leave capacity checks, writes, and inbox inserts inside the transaction. Send any future external delivery after commit. Idempotent retries of prior operations must acknowledge the original outcome even after newer state transitions, without reviving a canceled assignment.

## API and private coordination

New clients can list assignments at `GET /requests/{request_id}/assignments`. The requester sees their assignments and each helper sees only their own. Propose `POST /assignments/{assignment_id}/cancel` and `POST /assignments/{assignment_id}/complete` as explicit actions. Each endpoint resolves the request from the assignment, checks the caller, and acquires the request lock before writing. Public request counts are informational and can become stale before acceptance.

| Feature | Assignment behavior |
| --- | --- |
| Chat | Use `/assignments/{assignment_id}/messages` for sending and history. Derive the receiver from the pair. An assigned helper cannot read or send in another helper's thread. Completed or canceled pair histories are read-only, subject to existing safety access rules. |
| Scheduling | Use `/assignments/{assignment_id}/assistance-windows` for proposals and responses. A confirmed or pending window belongs to one pair. A pending replacement keeps that pair's confirmed time in effect until accepted. Completing or canceling an assignment prevents new scheduling actions for that pair. |
| Ratings | Use `/assignments/{assignment_id}/ratings`. Require a completed assignment and one rating per assignment and rater. Reveal the received score only after both people in that assignment have submitted. The private reminder also deduplicates per assignment and recipient. |
| Volunteer credit | Count distinct requests for which this helper has a completed assignment. Each of two helpers can earn credit while the other is still working, and retries never add credit. Canceled assignments earn none. For the public participation indicator, count completed helper assignments once per request and count the requester's own participation once the request is completed with assistance. |

Use the request-scoped chat, scheduling, and ratings routes as compatibility adapters only for requests with a one-helper limit and one unambiguous pairing. Keep existing response shapes there. When a capacity-aware client offers replacement after cancellation on a one-helper request, it must use the assignment-scoped APIs. A legacy route with multiple historical pairings returns an upgrade-required conflict without exposing a former helper's data. Old clients can keep creating ordinary requests. Gate advanced request creation and coordination on compatible client support before rollout.

## Migration

1. Add the request count and assignments with multiple-helper creation disabled. Backfill one assignment from each historical accepted offer. Preserve completed and canceled request states when deriving assignment states, and keep unassigned requests unassigned. Historical offers only record their creation time, so leave acceptance time unknown unless another trustworthy record supplies it.
2. Backfill assignment IDs on messages, windows, and ratings using the legacy accepted offer and their recorded actors. Check for unmatched rows and unexpected actor pairs before enabling the new reads. Preserve prior history and scores. Keep historical notification links on their existing routes where attribution is ambiguous.
3. Move chat, scheduling, ratings, reminders, and credit to assignment lookups. Replace request-level scheduling and rating uniqueness with assignment-level equivalents. Preserve one-helper request-create retries by hashing the legacy normalized payload when the count is `1`; hash a nondefault count into new requests so changed replays still conflict.
4. Deploy the changed application writers together before removing the one-accepted-offer constraint and enabling multi-helper creation. Before rollout, compare old and new one-helper counts, private histories, and rating visibility. After multi-helper writes start, disable new creations if rollback is needed and keep assignment-aware readers available for existing requests.

## Acceptance cases

| Scenario | Expected result |
| --- | --- |
| Two pending offers for one place | Simultaneous accepts yield one accepted offer, one assignment, one notification, and one `409`. Retrying the winning accept returns the original assignment. |
| Two places and two offers | Both can be accepted. Each helper can see only their own chat, schedule, rating, and notifications. The requester can switch between both assignments. |
| Third helper while full | A new offer and an attempt to accept a previously pending third offer both return `409`. Neither changes the two existing assignments. |
| An active helper cancels | One place reopens, existing history becomes read-only for that pair, and the requester can accept an eligible pending offer. Simultaneous cancellation and accept preserve the capacity limit. |
| One helper finishes first | That helper can be rated and earns one completion credit. The other helper remains active and cannot be rated yet. Completing the second helper gives them their own credit, and the requester can then close the request. |
| Old client or existing data | A create request without a count produces a one-helper request. Existing single-helper records retain authorized access, score privacy, and credit. A legacy lookup that cannot identify one pair fails without leaking data. |

## Instructor feedback on offering multiple times

Keep Chelsea Myers's suggestion as a follow-up to the current single-window flow. A proposal for one assignment could include two or three distinct start/end windows in an explicitly selected time zone. Normalize them to UTC for comparison and display them in each participant's local time with the zone visible. The other participant chooses one option or declines the set. The first valid confirmation commits the selected window and retires its alternatives in one transaction. Identical retries return the selected window, and a competing choice returns `409`. In a reschedule, the existing confirmed window stays in effect until a choice commits. An older client continues to submit one window and should receive only the compatible single-window view or a clear upgrade prompt if an options set requires a choice. Multiple times coordinate one pair's appointment. They never reserve more helper places or publish availability to another helper.

## Team decisions before implementation

- Confirm the initial count cap and whether any request categories require a lower limit.
- Confirm the policy for ending a request with unfilled places and who should authorize per-helper completion.
- Agree on the Flutter rollout and assignment-aware notification links before removing the existing one-helper constraint.
- Decide whether multi-option scheduling belongs in the next release. Waitlists and automatic promotion can be reconsidered after capacity and cancellation work.
