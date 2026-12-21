"""Verify the scheduled job through the private inbox and profile APIs."""

from datetime import UTC, datetime, timedelta
from uuid import UUID

import pytest

from app.jobs.rating_reminders import send_rating_reminders
from app.models import HelpRequest
from tests.test_ratings_api import completed_request as completed_request
from tests.test_ratings_api import matched_request as matched_request
from tests.test_request_api import request_client as request_client
from tests.test_sprint3_api import journey as journey

pytestmark = pytest.mark.database
PREFERENCES = "/users/me/notification-preferences"


def run_job(session, *, hours_later=25):
    return send_rating_reminders(session, now=datetime.now(UTC) + timedelta(hours=hours_later))


def reminders(client, auth, *, include_coordination_events=True):
    response = client.get(
        "/notifications",
        headers=auth,
        params={"include_coordination_events": include_coordination_events},
    )
    assert response.status_code == 200
    return [row for row in response.json() if row["type"] == "rating_reminder"]


def test_only_missing_participant_receives_one_private_reminder(completed_request, db_session):
    client, (owner, helper, declined, outsider), route = completed_request
    assert client.post(route, headers=owner, json={"score": 3}).status_code == 201
    assert run_job(db_session) == 1
    assert run_job(db_session) == 0
    for account in (owner, declined, outsider):
        assert reminders(client, account) == []
    [event] = reminders(client, helper)
    assert event["request_id"] == route.split("/")[2]
    assert set(event) == {"id", "request_id", "type", "created_at", "read_at"}
    assert reminders(client, helper, include_coordination_events=False) == []
    assert client.patch(f"/notifications/{event['id']}/read", headers=owner).status_code == 404
    assert client.patch(f"/notifications/{event['id']}/read", headers=helper).status_code == 200
    assert run_job(db_session) == 0
    assert client.get(route, headers=helper).json() == {
        "submitted_score": None,
        "received_score": None,
    }


def test_reminder_waits_until_24_hours_after_completion(completed_request, db_session):
    client, (owner, helper, _, _), route = completed_request
    assert run_job(db_session, hours_later=23) == 0
    assert client.post(route, headers=helper, json={"score": 5}).status_code == 201
    assert run_job(db_session) == 1
    assert reminders(client, helper) == []
    assert len(reminders(client, owner)) == 1


def test_exact_24_hour_cutoff_and_retry(completed_request, db_session):
    client, (owner, helper, _, _), route = completed_request
    assert client.post(route, headers=helper, json={"score": 5}).status_code == 201
    completed_at = datetime(2026, 12, 15, 12, tzinfo=UTC)
    request = db_session.get(HelpRequest, UUID(route.split("/")[2]))
    request.updated_at = completed_at
    db_session.commit()

    cutoff = completed_at + timedelta(hours=24)
    assert send_rating_reminders(db_session, now=cutoff - timedelta(seconds=1)) == 0
    assert reminders(client, owner) == reminders(client, helper) == []
    assert send_rating_reminders(db_session, now=cutoff) == 1
    [event] = reminders(client, owner)
    assert event["request_id"] == route.split("/")[2]
    assert reminders(client, helper) == []
    assert send_rating_reminders(db_session, now=cutoff + timedelta(seconds=1)) == 0
    assert reminders(client, owner) == [event]
    assert reminders(client, helper) == []


def test_respects_recipient_preference_at_send_time(completed_request, db_session):
    client, (owner, helper, _, _), _ = completed_request
    assert client.get(PREFERENCES, headers=helper).json() == {"notifications_enabled": True}
    assert (
        client.put(PREFERENCES, headers=helper, json={"notifications_enabled": "false"}).status_code
        == 422
    )
    opted_out = client.put(PREFERENCES, headers=helper, json={"notifications_enabled": False})
    assert opted_out.status_code == 200
    assert client.get(PREFERENCES, headers=helper).json() == {"notifications_enabled": False}
    assert client.get("/users/me", headers=helper).json()["notifications_enabled"] is False
    assert client.get(PREFERENCES, headers=owner).json() == {"notifications_enabled": True}
    assert run_job(db_session) == 1
    assert reminders(client, helper) == []
    assert len(reminders(client, owner)) == 1


@pytest.mark.parametrize("status", ["active", "canceled"])
def test_incomplete_request_never_sends_a_rating_reminder(matched_request, db_session, status):
    client, (owner, helper, _, _), route = matched_request
    if status == "canceled":
        assert client.patch(route, headers=owner, json={"status": status}).status_code == 200
    assert run_job(db_session) == 0
    assert reminders(client, owner) == reminders(client, helper) == []


def test_completed_request_without_accepted_helper_has_no_reminders(journey, db_session):
    client, (owner, _, _, _), _, request_id = journey
    closed = client.patch(f"/requests/{request_id}", headers=owner, json={"status": "completed"})
    assert closed.status_code == 200
    assert run_job(db_session) == 0
    assert reminders(client, owner) == []


def test_both_participants_receive_one_reminder_when_both_are_missing(
    completed_request, db_session
):
    client, (owner, helper, _, _), _ = completed_request
    assert run_job(db_session) == 2
    assert len(reminders(client, owner)) == len(reminders(client, helper)) == 1
