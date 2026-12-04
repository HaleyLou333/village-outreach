# Sprint 6 ratings and assistance scheduling

Send a Supabase session token in `Authorization: Bearer <access-token>`.
The API derives the requester and helper from the request and its accepted
offer. A third account or a helper whose offer was never accepted receives
403. An invalid token receives 401. A missing request or window receives 404.

Apply Alembic revision `61fa37c49d2e` through `alembic upgrade head` before
starting this revision of the API. A separate API runtime role needs schema
`USAGE`, `SELECT, INSERT` on `app_private.request_ratings`, and
`SELECT, INSERT, UPDATE` on `app_private.assistance_windows`. Keep both tables
in the private server schema.

## Mutual ratings (CCVO-105)

- `GET /requests/{request_id}/ratings` returns the caller's rating state with
  200. Either participant receives 409 if the request is active or canceled.
- `POST /requests/{request_id}/ratings` with `{"score": 5}` creates one rating
  for the other participant and returns 201. Scores must be JSON integers
  from 1 to 5. Invalid scores return 422. A repeat submission returns 409 and
  preserves the first score.

Before either participant submits, both response fields are null. Once the
requester submits 5, that requester's response is
`{"submitted_score": 5, "received_score": null}`. The helper still sees two
nulls. If the helper then submits 4, the helper sees
`{"submitted_score": 4, "received_score": 5}`. The requester can refresh
and receive `{"submitted_score": 5, "received_score": 4}`.

## Assistance windows (CCVO-83)

- `GET /requests/{request_id}/assistance-windows` returns proposal history in
  creation order. It accepts `limit` (default 20, range 1–100) and `offset`
  (default 0, range 0–10,000).
- `POST /requests/{request_id}/assistance-windows` proposes a time window on an
  active request. It accepts `starts_at` and `ends_at` as ISO 8601 timestamps
  with explicit offsets. The start must be in the future and the end must be
  later. Send an `Idempotency-Key` header such as `assist-window-001`. Use a
  new key for each deliberate proposal and reuse the same key on retries.
  A new proposal returns 201 and supersedes an earlier pending window.
  Retrying the same proposal with the same key returns 200 and the original
  proposal's current status, even after it was superseded or the request
  closed. Reusing a key with different timestamps returns 409.
- The other participant submits
  `POST /requests/{request_id}/assistance-windows/{window_id}/confirm` or
  `POST /requests/{request_id}/assistance-windows/{window_id}/decline` to accept
  or decline the pending window. A successful response returns 200. Repeating
  the same successful action while the request is active returns the same
  result. A stale proposal, a window that already started when confirming, a
  new initial proposal after confirmation, or a write after closure returns 409.
  The authorized participants retain read access to history after closure.

For example, if the proposed date is in the future, send:

```json
{
  "starts_at": "2026-12-04T15:00:00-06:00",
  "ends_at": "2026-12-04T16:00:00-06:00"
}
```

The server returns `starts_at` as `2026-12-04T21:00:00Z` and `ends_at` as
`2026-12-04T22:00:00Z`, along with the window, request, and proposer IDs,
creation time, and status. The `confirmer_id` stays null until confirmation.

### Rescheduling a confirmed window (CCVO-109)

After applying the Sprint 7 migrations, either participant can send
`POST /requests/{request_id}/assistance-windows/{confirmed_window_id}/reschedule`
with the same timestamp body and a fresh `Idempotency-Key`. The response is
201 for a new proposal and 200 for an exact retry. A stale confirmed-window
ID or a key reused with a different window or timestamps returns 409.

The replacement is `pending` and identifies the original in
`replaces_window_id`. The original stays `confirmed` until the other
participant confirms the replacement through its existing confirm route.
Confirming marks the original `superseded` and the replacement `confirmed`
in one transaction. Declining leaves the original confirmed. A new proposal
for that same confirmed window supersedes any earlier pending replacement.
Retrying an earlier successful confirmation on an active request returns
that window's current status, even after a later replacement was confirmed.

The other participant receives one private
`assistance_reschedule_proposed` inbox event for each new proposal. The
Flutter inbox opts in with
`GET /notifications?include_coordination_events=true`. Selecting the event
opens the request, where the scheduling panel shows the confirmed window
and pending replacement together until the recipient responds. Clients
that omit the query parameter receive the original inbox event types.
