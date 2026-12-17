"""Set up one synthetic Android appointment, or remove its exact test rows."""

import argparse
import json
import os
import re
from datetime import UTC, datetime, timedelta
from uuid import UUID

import httpx2
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.database.session import build_engine
from app.models import AssistanceWindow, HelpRequest, Offer
from scripts.verify_android_api import CONFIG

PREVIEW = "https://village-outreach-api-git-dev-eric-reyes-projects.vercel.app"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def fixture_key(name):
    require(re.fullmatch(r"[a-z0-9-]{3,40}", name), "Use a short lowercase fixture ID")
    return f"ccvo130-{name}"


def participants(client, auth):
    profiles = [client.get("/users/me", headers=h).raise_for_status().json() for h in auth]
    require(
        all(p["role"] == "neighbor" and p["email"].endswith("@example.com") for p in profiles),
        "Use synthetic neighbor accounts at example.com only",
    )
    ids = [p["id"] for p in profiles]
    require(len(set(ids)) == 3, "Use three distinct test accounts")
    return ids


def setup(client, auth, name):
    key = fixture_key(name)
    owner_id, helper_id, _ = participants(client, auth)
    owner, helper, other = [h | {"Idempotency-Key": key} for h in auth]

    def post(path, headers, body=None):
        return client.post(path, headers=headers, json=body).raise_for_status().json()

    request = post(
        "/requests",
        owner,
        {
            "title": f"[TEST] {key}",
            "description": "Synthetic appointment. No help needed.",
            "category": "FOOD_ASSISTANCE",
            "urgency": "standard",
            "latitude": 33.4484,
            "longitude": -112.074,
            "area": "Phoenix test",
        },
    )
    rid = request["id"]
    require(
        request["status"] == "active" and request["requester_id"] == owner_id,
        "Unexpected request state",
    )
    offer = post("/offers", helper, {"request_id": rid, "message": "Synthetic helper"})
    post(f"/offers/{offer['id']}/accept", owner)
    offers = client.get(f"/requests/{rid}/offers", headers=owner).raise_for_status().json()
    require(
        len(offers) == 1
        and offers[0]["helper_id"] == helper_id
        and offers[0]["status"] == "accepted",
        "Expected one accepted test helper",
    )
    path = f"/requests/{rid}/assistance-windows"

    def windows(headers):
        return client.get(path, headers=headers).raise_for_status().json()

    rows = windows(owner)
    if not rows:
        start = datetime.now(UTC).replace(microsecond=0) + timedelta(days=7)
        rows = [
            post(
                path,
                owner,
                {
                    "starts_at": start.isoformat(),
                    "ends_at": (start + timedelta(hours=1)).isoformat(),
                },
            )
        ]
    require(len(rows) == 1 and rows[0]["proposer_id"] == owner_id, "Unexpected schedule")
    if rows[0]["status"] == "pending":
        post(f"{path}/{rows[0]['id']}/confirm", helper)
    [slot] = windows(owner)
    require(
        slot["status"] == "confirmed"
        and slot["confirmer_id"] == helper_id
        and datetime.fromisoformat(slot["starts_at"]) > datetime.now(UTC),
        "Expected one future confirmed slot",
    )
    require(windows(helper) == [slot], "Participant views differ")
    require(client.get(path, headers=other).status_code == 403, "Expected outsider denial")
    print(f"{key} request={rid} accepted=1 confirmed=1 outsider=403")
    print(f"Both participants verified slot={slot['id']} start={slot['starts_at']}")
    return rid, slot["id"], slot["starts_at"]


def cleanup(session, name, rid, owner_id, helper_id):
    key = fixture_key(name)
    request_id = UUID(rid)
    row = session.scalar(
        select(HelpRequest)
        .where(
            HelpRequest.id == request_id,
            HelpRequest.requester_id == UUID(owner_id),
            HelpRequest.idempotency_key == key,
            HelpRequest.title == f"[TEST] {key}",
            HelpRequest.status == "active",
        )
        .with_for_update()
    )
    require(row is not None, "Fixture identity mismatch. Nothing removed.")
    # Reject unexpected participants before touching any rows.
    offers = session.scalars(select(Offer).where(Offer.request_id == request_id)).all()
    require(
        all(o.helper_id == UUID(helper_id) and o.idempotency_key == key for o in offers),
        "Unrelated offer found",
    )
    slots = session.scalars(
        select(AssistanceWindow).where(AssistanceWindow.request_id == request_id)
    ).all()
    people = {UUID(owner_id), UUID(helper_id)}
    require(
        all(s.proposer_id in people and s.confirmer_id in people | {None} for s in slots),
        "Unrelated appointment found",
    )
    for model in (AssistanceWindow, Offer, HelpRequest):
        column = model.id if model is HelpRequest else model.request_id
        session.execute(delete(model).where(column == request_id))
    session.commit()
    print(f"Removed {key} request={rid} offers={len(offers)} slots={len(slots)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("name")
    parser.add_argument("--cleanup", metavar="REQUEST_UUID")
    args = parser.parse_args()
    config = json.loads(CONFIG.read_text(encoding="utf-8-sig"))
    require(config["API_BASE_URL"] == PREVIEW, "Expected the shared Android preview")
    auth = [
        {"Authorization": "Bearer " + os.environ[f"VO_{role}_TOKEN"]}
        for role in ("OWNER", "HELPER", "OTHER")
    ]
    with httpx2.Client(base_url=PREVIEW, timeout=30) as client:
        if not args.cleanup:
            setup(client, auth, args.name)
            return
        owner, helper, _ = participants(client, auth)
        settings = get_settings()
        require(
            settings.supabase_url == config["SUPABASE_URL"]
            and settings.environment != "production",
            "Check test database configuration",
        )
        if not settings.migration_database_url:
            raise ValueError("Missing test cleanup connection")
        engine = build_engine(settings.migration_database_url.get_secret_value())
        with Session(engine) as session:
            cleanup(session, args.name, args.cleanup, owner, helper)
        response = client.get(f"/requests/{args.cleanup}", headers=auth[0])
        require(response.status_code == 404, "Could not verify removal")
        print("Preview verified request absent (404)")


if __name__ == "__main__":
    main()
