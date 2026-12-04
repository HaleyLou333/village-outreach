"""Exercise private assistance scheduling through the authenticated request API."""

from datetime import UTC, datetime, timedelta, timezone
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.main import app
from tests.test_request_api import request_client as request_client
from tests.test_sprint3_api import accept, offer
from tests.test_sprint3_api import journey as journey


def window_path(request_id):
    return f"/requests/{request_id}/assistance-windows"


def future_window(**changes):
    starts_at = datetime.now(UTC).replace(microsecond=0) + timedelta(days=2)
    local_zone = timezone(timedelta(hours=-5, minutes=-30))
    return {
        "starts_at": starts_at.astimezone(local_zone).isoformat(),
        "ends_at": (starts_at + timedelta(hours=1)).astimezone(local_zone).isoformat(),
    } | changes


@pytest.fixture
def participants(journey):
    client, (owner, helper, outsider, _), users, request_id = journey
    submitted = offer(client, helper, request_id)
    assert submitted.status_code == 201
    assert accept(client, owner, submitted.json()["id"]).status_code == 200
    return client, owner, helper, outsider, users, request_id


def test_schedule_requires_authentication():
    with TestClient(app) as client:
        response = client.get(window_path(uuid4()))
    assert response.status_code == 401
    assert response.json()["code"] == "unauthenticated"


@pytest.mark.database
def test_only_the_accepted_participants_can_access_scheduling(journey):
    client, (owner, helper, outsider, _), _, request_id = journey
    path = window_path(request_id)
    submitted = offer(client, helper, request_id)
    assert submitted.status_code == 201
    assert client.get(path, headers=owner).status_code == 403
    assert client.post(path, headers=helper, json=future_window()).status_code == 403
    assert accept(client, owner, submitted.json()["id"]).status_code == 200
    scheduled = client.post(path, headers=owner, json=future_window())
    assert scheduled.status_code == 201
    action_path = f"{path}/{scheduled.json()['id']}"
    assert client.get(path, headers=outsider).status_code == 403
    assert client.post(path, headers=outsider, json=future_window()).status_code == 403
    assert client.post(f"{action_path}/confirm", headers=outsider).status_code == 403
    assert client.post(f"{action_path}/decline", headers=outsider).status_code == 403
    assert client.post(f"{path}/{uuid4()}/confirm", headers=helper).status_code == 404
    assert client.get(path, headers=helper).json() == [scheduled.json()]


@pytest.mark.database
def test_confirmation_is_idempotent_and_returns_utc(participants):
    client, owner, helper, _, users, request_id = participants
    path = window_path(request_id)
    proposal = future_window()
    created = client.post(path, headers=helper, json=proposal)
    assert created.status_code == 201
    body = created.json()
    assert body["status"] == "pending"
    assert body["request_id"] == request_id
    assert body["proposer_id"] == users[1]
    assert body["confirmer_id"] is None
    assert created.headers["cache-control"] == "no-store"
    for field in ("starts_at", "ends_at"):
        converted = datetime.fromisoformat(body[field])
        assert converted.utcoffset() == timedelta(0)
        assert converted == datetime.fromisoformat(proposal[field])

    confirm_path = f"{path}/{body['id']}/confirm"
    assert client.post(confirm_path, headers=helper).status_code == 403
    confirmed = client.post(confirm_path, headers=owner)
    assert confirmed.status_code == 200
    expected = body | {"status": "confirmed", "confirmer_id": users[0]}
    assert confirmed.json() == expected
    retry = client.post(confirm_path, headers=owner)
    assert retry.status_code == 200
    assert retry.json() == expected
    assert client.post(path, headers=owner, json=future_window()).status_code == 409
    assert client.get(path, headers=owner).json() == [expected]


@pytest.mark.database
def test_revisions_and_declines_preserve_history(participants):
    client, owner, helper, _, _, request_id = participants
    path = window_path(request_id)
    proposal = future_window()
    first = client.post(path, headers=owner, json=proposal)
    assert first.status_code == 201
    first_path = f"{path}/{first.json()['id']}"
    revision = client.post(path, headers=helper, json=proposal)
    assert revision.status_code == 201
    second_path = f"{path}/{revision.json()['id']}"
    assert client.post(f"{first_path}/confirm", headers=helper).status_code == 409
    assert client.post(f"{second_path}/decline", headers=helper).status_code == 403
    declined = client.post(f"{second_path}/decline", headers=owner)
    assert declined.status_code == 200
    assert declined.json()["status"] == "declined"
    assert declined.json()["confirmer_id"] is None
    assert client.post(f"{second_path}/confirm", headers=owner).status_code == 409
    third = client.post(
        path, headers=owner | {"Idempotency-Key": "third-window-001"}, json=future_window()
    )
    assert third.status_code == 201
    assert client.get(path, headers=helper).json() == [
        first.json() | {"status": "superseded"},
        declined.json(),
        third.json(),
    ]


@pytest.mark.database
def test_delayed_equivalent_proposal_retry_does_not_revise_history(participants):
    client, owner, helper, _, _, request_id = participants
    path = window_path(request_id)
    proposal = future_window()
    created = client.post(path, headers=owner, json=proposal)
    assert created.status_code == 201
    utc_proposal = {field: created.json()[field] for field in proposal}

    later_end = datetime.fromisoformat(utc_proposal["ends_at"]) + timedelta(minutes=30)
    counterproposal = proposal | {"ends_at": later_end.isoformat()}
    revised = client.post(path, headers=helper, json=counterproposal)
    assert revised.status_code == 201

    retried = client.post(path, headers=owner, json=utc_proposal)
    assert retried.status_code == 200
    assert retried.json() == created.json() | {"status": "superseded"}
    changed = client.post(path, headers=owner, json=counterproposal)
    assert changed.status_code == 409
    assert client.get(path, headers=helper).json() == [retried.json(), revised.json()]

    repeated = client.post(
        path, headers=helper | {"Idempotency-Key": "fresh-window-001"}, json=counterproposal
    )
    assert repeated.status_code == 201
    assert repeated.json()["id"] != revised.json()["id"]


@pytest.mark.database
def test_proposal_requires_an_idempotency_key(participants):
    client, owner, _, _, _, request_id = participants
    path = window_path(request_id)
    auth = {"Authorization": owner["Authorization"]}
    assert client.post(path, headers=auth, json=future_window()).status_code == 422
    assert client.get(path, headers=owner).json() == []


@pytest.mark.database
def test_completed_request_retains_read_only_history(participants):
    client, owner, helper, outsider, _, request_id = participants
    path = window_path(request_id)
    proposal = future_window()
    created = client.post(path, headers=owner, json=proposal)
    assert created.status_code == 201
    completed = client.patch(f"/requests/{request_id}", headers=owner, json={"status": "completed"})
    assert completed.status_code == 200
    assert client.get(path, headers=helper).json() == [created.json()]
    assert client.get(path, headers=outsider).status_code == 403
    replay = client.post(path, headers=owner, json=proposal)
    assert replay.status_code == 200
    assert replay.json() == created.json()
    assert client.post(path, headers=helper, json=future_window()).status_code == 409
    for action in ("confirm", "decline"):
        assert (
            client.post(f"{path}/{created.json()['id']}/{action}", headers=helper).status_code
            == 409
        )


@pytest.mark.database
@pytest.mark.parametrize("invalid", ["naive", "numeric", "reversed", "zero", "past"])
def test_invalid_windows_do_not_create_records(participants, invalid):
    client, owner, _, _, _, request_id = participants
    path = window_path(request_id)
    proposal = future_window()
    starts_at = datetime.fromisoformat(proposal["starts_at"])
    if invalid == "naive":
        proposal["starts_at"] = starts_at.replace(tzinfo=None).isoformat()
    elif invalid == "numeric":
        proposal["starts_at"] = starts_at.timestamp()
    elif invalid in ("reversed", "zero"):
        proposal["ends_at"] = (
            starts_at - timedelta(hours=1 if invalid == "reversed" else 0)
        ).isoformat()
    else:
        proposal["starts_at"] = (datetime.now(UTC) - timedelta(days=1)).isoformat()
    assert client.post(path, headers=owner, json=proposal).status_code == 422
    assert client.get(path, headers=owner).json() == []


@pytest.mark.database
def test_started_proposal_cannot_be_confirmed(participants, db_session):
    client, owner, helper, _, _, request_id = participants
    path = window_path(request_id)
    created = client.post(path, headers=owner, json=future_window())
    assert created.status_code == 201
    window_id = created.json()["id"]
    db_session.execute(
        text(
            "UPDATE app_private.assistance_windows "
            "SET starts_at = clock_timestamp() - interval '1 minute' WHERE id = :id"
        ),
        {"id": window_id},
    )
    db_session.commit()
    assert client.post(f"{path}/{window_id}/confirm", headers=helper).status_code == 409
    assert client.get(path, headers=owner).json()[0]["status"] == "pending"


@pytest.mark.database
def test_either_participant_can_propose_decline_and_confirm_a_replacement(participants):
    client, owner, helper, outsider, users, request_id = participants
    path = window_path(request_id)
    original = client.post(path, headers=owner, json=future_window()).json()
    original_path = f"{path}/{original['id']}"
    assert client.post(f"{original_path}/confirm", headers=helper).status_code == 200
    starts_at = datetime.fromisoformat(original["starts_at"]) + timedelta(hours=2)
    replacement = {
        "starts_at": starts_at.isoformat(),
        "ends_at": (starts_at + timedelta(hours=1)).isoformat(),
    }

    proposed = client.post(f"{original_path}/reschedule", headers=helper, json=replacement)
    assert proposed.status_code == 201
    pending = proposed.json()
    pending_path = f"{path}/{pending['id']}"
    assert pending["replaces_window_id"] == original["id"]
    assert pending["status"] == "pending"
    original_confirmed = original | {"status": "confirmed", "confirmer_id": users[1]}
    for member in (owner, helper):
        assert client.get(path, headers=member).json() == [original_confirmed, pending]
    retry = client.post(f"{original_path}/reschedule", headers=helper, json=replacement)
    assert retry.status_code == 200
    assert retry.json()["id"] == pending["id"]
    assert (
        client.post(f"{original_path}/reschedule", headers=outsider, json=replacement).status_code
        == 403
    )
    assert client.post(f"{pending_path}/decline", headers=helper).status_code == 403
    assert client.post(f"{pending_path}/decline", headers=owner).status_code == 200
    assert [row["status"] for row in client.get(path, headers=owner).json()] == [
        "confirmed",
        "declined",
    ]

    next_owner_key = owner | {"Idempotency-Key": "replacement-owner-002"}
    next_proposal = client.post(
        f"{original_path}/reschedule", headers=next_owner_key, json=replacement
    )
    assert next_proposal.status_code == 201
    next_id = next_proposal.json()["id"]
    confirm_path = f"{path}/{next_id}/confirm"
    assert client.post(confirm_path, headers=owner).status_code == 403
    confirmed = client.post(confirm_path, headers=helper)
    assert confirmed.status_code == 200
    assert client.post(confirm_path, headers=helper).json() == confirmed.json()
    schedule = client.get(path, headers=helper).json()
    assert client.get(path, headers=owner).json() == schedule
    assert [row["status"] for row in schedule] == ["superseded", "declined", "confirmed"]
    assert schedule[0]["confirmer_id"] == users[1]
    assert schedule[-1]["id"] == next_id
    original_confirm_retry = client.post(f"{original_path}/confirm", headers=helper)
    assert original_confirm_retry.status_code == 200
    assert original_confirm_retry.json() == schedule[0]
    assert client.get(path, headers=owner).json() == schedule
    assert (
        client.post(
            f"{original_path}/reschedule",
            headers=owner | {"Idempotency-Key": "replacement-stale-003"},
            json=replacement,
        ).status_code
        == 409
    )
    completed_retry = client.post(
        f"{original_path}/reschedule", headers=next_owner_key, json=replacement
    )
    assert completed_retry.status_code == 200
    assert completed_retry.json() == confirmed.json()

    for member, count in [(owner, 1), (helper, 1), (outsider, 0)]:
        response = client.get("/notifications?include_coordination_events=true", headers=member)
        assert response.status_code == 200
        assert (
            sum(row["type"] == "assistance_reschedule_proposed" for row in response.json()) == count
        )
