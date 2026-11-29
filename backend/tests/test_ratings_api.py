"""Participant access and private score disclosure for completed requests."""

from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.main import app
from tests.test_request_api import request_client as request_client
from tests.test_sprint3_api import accept, offer
from tests.test_sprint3_api import journey as journey


@pytest.fixture
def matched_request(journey):
    client, auth, _, request_id = journey
    pending = offer(client, auth[2], request_id)
    candidate = offer(client, auth[1], request_id)
    assert pending.status_code == candidate.status_code == 201
    assert accept(client, auth[0], candidate.json()["id"]).status_code == 200
    return client, auth, f"/requests/{request_id}"


@pytest.fixture
def completed_request(matched_request):
    client, auth, route = matched_request
    assert client.patch(route, headers=auth[0], json={"status": "completed"}).status_code == 200
    return client, auth, f"{route}/ratings"


def test_rating_routes_require_authentication():
    route = f"/requests/{uuid4()}/ratings"
    with TestClient(app) as client:
        assert client.get(route).status_code == 401
        assert client.post(route, json={"score": 5}).status_code == 401


@pytest.mark.database
def test_scores_reveal_only_after_both_submit(completed_request):
    client, (owner, helper, _, _), route = completed_request
    assert client.get(route, headers=owner).json() == {
        "submitted_score": None,
        "received_score": None,
    }

    first = client.post(route, headers=owner, json={"score": 1})
    assert first.status_code == 201
    assert first.json() == {"submitted_score": 1, "received_score": None}
    assert client.get(route, headers=helper).json() == {
        "submitted_score": None,
        "received_score": None,
    }

    second = client.post(route, headers=helper, json={"score": 5})
    assert second.status_code == 201
    assert second.json() == {"submitted_score": 5, "received_score": 1}
    assert client.get(route, headers=owner).json() == {"submitted_score": 1, "received_score": 5}
    assert client.get(route, headers=helper).json() == {"submitted_score": 5, "received_score": 1}


@pytest.mark.database
def test_duplicate_scores_preserve_original(completed_request):
    client, (owner, helper, _, _), route = completed_request
    assert client.post(route, headers=helper, json={"score": 3}).status_code == 201
    for score in (3, 4):
        assert client.post(route, headers=helper, json={"score": score}).status_code == 409
    owner_score = client.post(route, headers=owner, json={"score": 2})
    assert owner_score.status_code == 201
    assert owner_score.json() == {"submitted_score": 2, "received_score": 3}


@pytest.mark.database
@pytest.mark.parametrize("status", ["active", "canceled"])
def test_ratings_require_completion(matched_request, status):
    client, (owner, helper, _, _), request_route = matched_request
    if status == "canceled":
        response = client.patch(request_route, headers=owner, json={"status": status})
        assert response.status_code == 200
    route = f"{request_route}/ratings"
    for auth in (owner, helper):
        assert client.get(route, headers=auth).status_code == 409
        assert client.post(route, headers=auth, json={"score": 4}).status_code == 409


@pytest.mark.database
def test_unrelated_and_declined_helpers_cannot_view_or_submit(completed_request):
    client, (owner, helper, declined, outsider), route = completed_request
    assert client.post(route, headers=owner, json={"score": 4}).status_code == 201
    assert client.post(route, headers=helper, json={"score": 3}).status_code == 201
    for auth in (declined, outsider):
        assert client.get(route, headers=auth).status_code == 403
        assert client.post(route, headers=auth, json={"score": 4}).status_code == 403


@pytest.mark.database
def test_completed_request_without_accepted_offer_cannot_be_rated(journey):
    client, (owner, helper, _, _), _, request_id = journey
    assert offer(client, helper, request_id).status_code == 201
    request_route = f"/requests/{request_id}"
    closed = client.patch(request_route, headers=owner, json={"status": "completed"})
    assert closed.status_code == 200
    route = f"{request_route}/ratings"
    for auth in (owner, helper):
        assert client.get(route, headers=auth).status_code == 403
        assert client.post(route, headers=auth, json={"score": 4}).status_code == 403


@pytest.mark.database
@pytest.mark.parametrize("score", [0, 6, True, 2.0, 2.5, "2", None])
def test_score_must_be_an_integer_between_one_and_five(completed_request, score):
    client, (owner, _, _, _), route = completed_request
    assert client.post(route, headers=owner, json={"score": score}).status_code == 422
    assert client.get(route, headers=owner).json() == {
        "submitted_score": None,
        "received_score": None,
    }
