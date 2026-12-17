"""Run the demo against real database constraints and the ASGI API."""

from copy import deepcopy

import pytest

from app.main import app
from scripts.android_fixture import cleanup, participants, setup
from scripts.verify_android_api import ROUTE, check_schema
from tests.test_assistance_windows_api import future_window
from tests.test_request_api import request_client as request_client
from tests.test_sprint3_api import journey as journey


def test_deployment_check_requires_rescheduling_post():
    schema = deepcopy(app.openapi())
    check_schema(schema)
    del schema["paths"][ROUTE]["post"]
    with pytest.raises(ValueError, match="Missing POST"):
        check_schema(schema)


@pytest.mark.database
def test_fixture_replay_and_scoped_cleanup(journey, db_session):
    client, accounts, _, unrelated = journey
    auth = accounts[:3]
    owner, helper, _ = participants(client, auth)
    with pytest.raises(ValueError, match="distinct"):
        setup(client, [accounts[0]] * 3, "invalid")
    first = setup(client, auth, "demo")
    assert setup(client, auth, "demo") == first
    rid, _, _ = first
    with pytest.raises(ValueError, match="identity mismatch"):
        cleanup(db_session, "demo", unrelated, owner, helper)
    assert client.get(f"/requests/{rid}", headers=auth[0]).status_code == 200
    path = f"/requests/{rid}/assistance-windows"
    replacement = client.post(
        f"{path}/{first[1]}/reschedule", headers=auth[1], json=future_window()
    )
    assert replacement.status_code == 201
    confirm = client.post(f"{path}/{replacement.json()['id']}/confirm", headers=auth[0])
    assert confirm.status_code == 200
    assert confirm.json()["status"] == "confirmed"
    cleanup(db_session, "demo", rid, owner, helper)
    assert client.get(f"/requests/{rid}", headers=auth[0]).status_code == 404
    assert client.get(f"/requests/{unrelated}", headers=auth[0]).status_code == 200
    assert client.get(f"/requests/{rid}/assistance-windows", headers=auth[1]).status_code == 404
