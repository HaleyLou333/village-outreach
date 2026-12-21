"""Local redacted preflight; reports paths/categories only, never key values.

Run from the actual Git checkout. This is a heuristic scanner, not proof that
no secret exists in Git history, dependencies, build artifacts or a device.
"""
import argparse
import base64
import json
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import urlsplit

PUBLIC_DEFINES = {"SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEY", "API_BASE_URL"}
JWT = re.compile(r"\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b")
PATTERNS = {
    "Supabase secret key": re.compile(r"\bsb_secret_[A-Za-z0-9_-]{20,}\b"),
    "private key": re.compile(r"-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----"),
    "provider key": re.compile(r"\bsk-(?:proj-)?[A-Za-z0-9_-]{32,}\b"),
    "database connection credentials": re.compile(
        r"postgres(?:ql)?(?:\+[a-z0-9_]+)?://[^\s:/]+:[^\s@/]+@", re.I
    ),
}


def jwt_role(value):
    try:
        parts = value.split(".")
        if len(parts) != 3:
            return None
        payload = parts[1] + "=" * (-len(parts[1]) % 4)
        return json.loads(base64.urlsafe_b64decode(payload)).get("role")
    except (ValueError, TypeError, AttributeError):
        return None


def endpoint_ok(value, release):
    if not isinstance(value, str):
        return False
    try:
        uri = urlsplit(value)
        # Access port to validate invalid port syntax too.
        _ = uri.port
        return (
            uri.scheme in ({"https"} if release else {"http", "https"})
            and bool(uri.hostname)
            and uri.username is None
            and uri.password is None
            and not uri.fragment
            and not uri.query
        )
    except ValueError:
        return False


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--config", default="frontend/config/dev.json")
    parser.add_argument("--release", action="store_true")
    args = parser.parse_args()
    try:
        root = Path(
            subprocess.check_output(
                ["git", "rev-parse", "--show-toplevel"], text=True
            ).strip()
        )
        raw = subprocess.check_output(
            ["git", "-C", str(root), "ls-files", "-z", "--", "frontend/"]
        )
    except (OSError, subprocess.CalledProcessError):
        print("BLOCKED: run this check in the Village Outreach Git checkout.")
        return 2

    tracked = {p for p in raw.decode("utf-8").split("\0") if p}
    if not tracked:
        print("BLOCKED: no tracked frontend paths found.")
        return 2

    issues = []
    skipped = 0
    for relative in sorted(tracked):
        path = root / relative
        name = path.name.lower()
        if (
            (name.startswith(".env") and name != ".env.example")
            or name in {"key.properties", "local.properties", "credentials.json", "service-account.json"}
            or path.suffix.lower() in {".jks", ".keystore", ".p12", ".pem", ".key"}
            or relative.startswith("frontend/config/")
        ):
            issues.append((relative, "tracked local configuration or credential file"))
        try:
            if path.stat().st_size > 2 * 1024 * 1024:
                skipped += 1
                continue
            data = path.read_bytes()
            if b"\0" in data:
                skipped += 1
                continue
            content = data.decode("utf-8")
        except (OSError, UnicodeDecodeError):
            skipped += 1
            continue

        for category, pattern in PATTERNS.items():
            if pattern.search(content):
                issues.append((relative, category))
        for match in JWT.finditer(content):
            role = jwt_role(match.group())
            if role in {"service_role", "authenticated"}:
                issues.append((relative, "privileged or user-session JWT"))
                break

    configured = (root / args.config).resolve()
    try:
        config_relative = configured.relative_to(root / "frontend")
    except ValueError:
        print("BLOCKED: select a local config JSON under frontend.")
        return 2
    config_git_path = "frontend/" + config_relative.as_posix()

    if config_git_path in tracked:
        issues.append((config_git_path, "selected config is tracked"))
    ignore = subprocess.run(
        ["git", "-C", str(root), "check-ignore", "--no-index", "--", config_git_path],
        capture_output=True,
    )
    if ignore.returncode != 0:
        issues.append((config_git_path, "selected config is not covered by an ignore rule"))

    try:
        config = json.loads(configured.read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        config = None
    if not isinstance(config, dict):
        issues.append((config_git_path, "config file missing or invalid JSON object"))
    else:
        if set(config) - PUBLIC_DEFINES:
            issues.append((config_git_path, "unexpected build define(s); review locally"))
        for key in ("SUPABASE_URL", "API_BASE_URL"):
            if not endpoint_ok(config.get(key), args.release):
                issues.append((config_git_path, f"missing or invalid {key}"))
        key = config.get("SUPABASE_PUBLISHABLE_KEY")
        if not isinstance(key, str) or not (
            re.fullmatch(r"sb_publishable_[A-Za-z0-9_-]+", key)
            or jwt_role(key) == "anon"
        ):
            issues.append((config_git_path, "Supabase key is not a recognized public key"))

    print(f"Tracked frontend files considered: {len(tracked)}")
    print(f"Binary, oversized, or unreadable files skipped for content: {skipped}")
    if issues:
        print("REVIEW REQUIRED (no secret values printed):")
        for relative, category in sorted(set(issues)):
            print(f"  {relative}: {category}")
        print("Review findings privately. Rotate any confirmed exposed credentials with the team.")
        return 1
    print("PASS: no matches in the scanned text and selected configuration checks.")
    print("This is a heuristic result; history, APK contents and device storage remain separate reviews.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
