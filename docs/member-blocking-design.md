# Member blocking (CCVO-104)

This is the proposed behavior for team review. The current API authorizes
offers and conversations through request ownership and accepted-offer
membership. Safety reports accept request and member targets and return a
receipt to the reporter. [Offer and messaging contract](sprint-3-backend-contract.md) · [Safety report contract](sprint-4-backend-contract.md#safety-reports-ccvo-34-ccvo-39)

An active signed-in member can block another member through an authorized
member card, offer, or conversation. The server derives the blocker from the
verified session and rejects self-blocks. Each member owns their own block and
can remove it in Settings. Repeat block and unblock calls are idempotent. If
both members block each other, contact stays disabled until both remove their
own block. Flutter shows the initiator their own block state and gives the
other member only a generic unavailable action state. Blocking and unblocking
send no notifications to the other member.

| Scenario | Behavior while either member’s block is active |
| --- | --- |
| Either member submits a new offer for the other’s request | Reject it before writing an offer or notifying the requester, even if the submitter already has the request ID. Unrelated members can still offer help. |
| Requester tries to accept an existing pending offer from the pair | The pending offer becomes ineligible immediately. Keep its record for review and close it as unavailable. Unblocking does not reopen it. |
| A request already has the other member as its accepted helper | Keep the accepted offer and request history. Freeze contact on the existing conversation. The requester can still close their own request without notifying the other participant. |
| Either member tries to send a message in a preexisting conversation | Reject it before writing a message. The participants can read messages already delivered through the existing participant access rule. Flutter opens the conversation in read-only mode and keeps the report action available. |
| An offer, acceptance, or message would notify the other member | Suppress new pairwise notification records and delivery in either direction. Archive unread pairwise events out of the inbox. Keep previously read events as history and apply current access rules to their destinations. Notifications involving unrelated members keep their normal behavior. |
| Either participant tries to schedule assistance or rate the other member | Disable new proposals, confirmations, declines, and ratings between the pair. Previously authorized schedule and rating history stays readable. Mark a pending proposal unavailable and require a new proposal after unblocking. |
| Either member follows a cached request, offer, or member card | Preserve prior authorized history and prevent pairwise actions on it. Hide member-card photo access between the pair. Never grant new access from a stale link, and clear cached photos when Flutter learns contact is unavailable. |
| The initiator unblocks and no reciprocal block remains | Re-evaluate future actions under the normal request, offer, and conversation rules. A still-open accepted conversation can resume. Closed requests and offers stay closed. Suppressed notifications are never replayed. |
| Either member reports a prior request or the other member | Keep private submissions available from history and blocked-member settings, even if discovery hides the target later. Reports keep their own target checks and receipt flow. No report or block alert reaches the other member. |

## Backend follow-ups

- Store directional blocks privately with a unique blocker and blocked-member
  pair. Expose authenticated create, remove, and list operations for the
  caller’s outgoing blocks. Keep this state out of public member responses.
- Check both directions in the write transaction for offer creation,
  acceptance, message delivery, scheduling, and rating. Serialize each pair’s block changes and
  contact writes so a committed block cannot race with a later contact write.
  Ensure an idempotent delivery retry has no notification or content side
  effects under an active block. Use the same availability check for member
  cards and photo responses.
- Current notifications identify a recipient, request, and event type. Add
  enough internal actor or source-event information to filter pairwise
  notifications without hiding events from other helpers on the same request.
  Apply the rule before delivery and to inbox reads. Keep report data and
  review access private.
- Test both directions, concurrent block and send or acceptance, duplicate
  operations, reciprocal blocks, stale IDs, prior message reads, prior unread
  and read notifications, reports after blocking, and an unrelated third member.

## Flutter follow-ups

- Put Block and Report in the member card, offer, or conversation menu. Explain
  that blocking stops new contact in both directions and keeps prior messages
  accessible for reporting. Provide Unblock in the member’s blocked list.
- Refresh offer and conversation state after a block or server rejection.
  Disable acceptance or sending on unavailable interactions, clear stale photos,
  and retain navigation to read-only history and the report form.

## Team choices before implementation

- Decide whether public request browsing should hide a blocked pair’s posts.
  The proposed contact controls apply to direct links and attempts using a
  saved request ID regardless of the discovery choice.
- Agree on whether an owner can reopen an in-progress request to recruit
  another helper and what guidance both participants receive if contact ends
  during an accepted arrangement.
- Confirm how long closed offers and read-only conversations stay visible to
  members and how long archived events and other evidence are retained for moderators.
  Agree on the response code and generic message Flutter will handle for a
  blocked contact attempt. [Threat model](village-outreach-threat-model.md)
