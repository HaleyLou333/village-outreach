"""Check the Android preview against this checkout. Run from backend with -m."""

import json
import re
import shutil
import subprocess
from datetime import UTC, datetime
from pathlib import Path
from urllib.parse import urlsplit

import httpx2

from app.main import app

CONFIG = Path(__file__).resolve().parents[2] / "frontend/config/dev.json"
ROUTE = "/requests/{request_id}/assistance-windows/{window_id}/reschedule"


def check_schema(schema):
    if "post" not in schema["paths"].get(ROUTE, {}):
        raise ValueError(f"Missing POST {ROUTE}")
    expected = app.openapi()
    for section in ("paths", "components"):
        if schema.get(section) != expected.get(section):
            raise ValueError(f"OpenAPI {section} differ from the checked-out backend")


def deployment(host):
    cli = shutil.which("vercel.cmd") or shutil.which("vercel")
    if not cli or not re.fullmatch(r"[a-z0-9-]+\.vercel\.app", host):
        raise ValueError("Expected Vercel CLI and a Vercel preview hostname")
    result = json.loads(subprocess.check_output([cli, "api", f"/v13/deployments/{host}"]))
    sha = result["meta"]["githubCommitSha"]
    if result["target"] == "production" or result["readyState"] != "READY":
        raise ValueError("Expected a ready preview")
    if not re.fullmatch("[0-9a-f]{40}", sha):
        raise ValueError("Invalid deployment revision")
    subprocess.run(["git", "merge-base", "--is-ancestor", "09f8519", sha], check=True)
    return result["id"], sha


def main():
    url = json.loads(CONFIG.read_text(encoding="utf-8-sig"))["API_BASE_URL"].rstrip("/")
    host = urlsplit(url).hostname
    if not host or url != f"https://{host}":
        raise ValueError("Expected an HTTPS origin")
    before = deployment(host)
    print(datetime.now(UTC).isoformat(), url, *before, "includes PR #31")
    with httpx2.Client(base_url=url, timeout=30) as client:
        health = client.get("/health")
        if health.status_code != 200 or health.json().get("status") != "ok":
            raise ValueError("Unexpected health response")
        print("GET /health 200 ok")
        schema = client.get("/openapi.json").raise_for_status().json()
    check_schema(schema)
    if deployment(host) != before:
        raise ValueError("Preview changed during verification")
    print("OpenAPI paths and components match. POST", ROUTE)
    del schema["paths"][ROUTE]
    try:
        check_schema(schema)
    except ValueError as error:
        print("Negative control rejected modified local copy:", error)
    else:
        raise RuntimeError("Missing route was accepted")


if __name__ == "__main__":
    main()
