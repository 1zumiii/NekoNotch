#!/usr/bin/env python3
"""Fetches the Claude plan limits from the same endpoint the desktop app's usage
popover and Claude Code's /usage read, and writes claude-cli-limits.json.

Nothing polls. Claude Code runs this script as a UserPromptSubmit and Stop hook
(`--hook`), in the terminal and in the desktop app's Code tab alike, so the
limits are fetched only while Claude is in use, at most once per MIN_INTERVAL.
The hook itself only compares two timestamps; when a fetch is due it starts a
detached copy of this script and returns at once, so a turn never waits on the
network.

The request uses Claude Code's own sign-in from the login keychain
("Claude Code-credentials"). The access token is used as stored. Only when it
has expired is it renewed, the way Claude Code does it, and the renewed token is
written back so Claude Code keeps using the same sign-in. Claude Code renews a
token shortly before it expires, so this happens only while no terminal session
runs. Only the two percentages and reset times are written to disk.
"""
import binascii
import fcntl
import json
import math
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

ROOT = Path.home() / "Library/Application Support/NekoNotch"
OUTPUT = ROOT / "claude-cli-limits.json"
STATE = ROOT / "claude-quota-state.json"
LOCK = ROOT / ".claude-quota.lock"
SERVICE = "Claude Code-credentials"
USAGE_URL = "https://api.anthropic.com/api/oauth/usage"
TOKEN_URL = "https://platform.claude.com/v1/oauth/token"
CLIENT_ID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
BETA = "oauth-2025-04-20"
MIN_INTERVAL = 5 * 60
# After a failure (signed out, network down) the next attempt waits longer.
RETRY_INTERVAL = 30 * 60


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def read_json(path):
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        return value if isinstance(value, dict) else {}
    except (OSError, ValueError):
        return {}


def atomic_json(path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".claude-quota-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(payload, stream, indent=2)
            stream.write("\n")
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


_READ = object()


def due(now, state=None, sample=_READ):
    """Whether a fetch is due: the newest sample (from this script or the
    status line) is older than MIN_INTERVAL, and the last failed attempt is
    older than RETRY_INTERVAL."""
    state = read_json(STATE) if state is None else state
    sample = read_json(OUTPUT).get("t") if sample is _READ else sample
    if number(sample) and now - sample < MIN_INTERVAL:
        return False
    if number(state.get("attemptAt")) and now - state["attemptAt"] < MIN_INTERVAL:
        return False
    if number(state.get("failedAt")) and now - state["failedAt"] < RETRY_INTERVAL:
        return False
    return True


def epoch(stamp):
    """Epoch seconds of '2026-11-30T20:10:00.142813+00:00', or None."""
    if not isinstance(stamp, str):
        return None
    try:
        return datetime.fromisoformat(stamp.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


def limits(usage, now):
    """The notch file content from the endpoint's answer, or None."""
    windows = {}
    for key in ("five_hour", "seven_day"):
        window = usage.get(key) if isinstance(usage, dict) else None
        if not isinstance(window, dict):
            continue
        used = window.get("utilization")
        if not number(used) or not 0 <= used <= 100:
            continue
        windows[key] = {"used": float(used), "resets_at": epoch(window.get("resets_at"))}
    return {"t": now, **windows} if windows else None


# MARK: Keychain

def read_credentials():
    result = subprocess.run(["/usr/bin/security", "find-generic-password", "-s", SERVICE, "-w"],
                            capture_output=True, text=True, timeout=10)
    if result.returncode != 0:
        return None
    try:
        return json.loads(result.stdout)
    except ValueError:
        return None


def write_credentials(credentials):
    """Replaces the stored sign-in. The secret goes through stdin as hex, never
    through the command line, where other processes could read it."""
    secret = binascii.hexlify(json.dumps(credentials, separators=(",", ":")).encode()).decode()
    account = os.environ.get("USER") or Path.home().name
    command = f'add-generic-password -U -a "{account}" -s "{SERVICE}" -X {secret}\n'
    result = subprocess.run(["/usr/bin/security", "-i"], input=command, capture_output=True, text=True, timeout=10)
    if result.returncode != 0:
        raise OSError("could not update the keychain item")


# MARK: Network

def request(url, data=None, headers=None):
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json", **(headers or {})})
    with urllib.request.urlopen(req, timeout=20) as response:
        return json.load(response)


def renew(credentials, oauth):
    answer = request(TOKEN_URL, {"grant_type": "refresh_token", "refresh_token": oauth["refreshToken"],
                                 "client_id": CLIENT_ID, "scope": " ".join(oauth.get("scopes") or [])})
    token = answer.get("access_token")
    if not isinstance(token, str) or not number(answer.get("expires_in")):
        raise ValueError("unexpected token answer")
    oauth.update(accessToken=token, refreshToken=answer.get("refresh_token") or oauth["refreshToken"],
                 expiresAt=int(time.time() * 1000 + answer["expires_in"] * 1000))
    write_credentials(credentials)


def fetch(now):
    credentials = read_credentials()
    oauth = (credentials or {}).get("claudeAiOauth")
    if not isinstance(oauth, dict) or not oauth.get("accessToken"):
        raise PermissionError("Claude Code is not signed in; run `claude auth login`")
    expires = oauth.get("expiresAt")
    if number(expires) and expires / 1000 <= now:
        if not oauth.get("refreshToken"):
            raise PermissionError("the sign-in expired; run `claude auth login`")
        renew(credentials, oauth)
    usage = request(USAGE_URL, headers={"Authorization": "Bearer " + oauth["accessToken"], "anthropic-beta": BETA})
    payload = limits(usage, now)
    if payload is None:
        raise ValueError("no limits in the answer")
    return payload


def run():
    ROOT.mkdir(parents=True, exist_ok=True)
    with LOCK.open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return  # another fetch is running
        now = time.time()
        state = read_json(STATE)
        if not due(now, state):
            return
        state["attemptAt"] = now
        atomic_json(STATE, state)
        try:
            atomic_json(OUTPUT, fetch(now))
            state.pop("failedAt", None)
            state.pop("error", None)
        except (OSError, ValueError, KeyError, urllib.error.URLError) as error:
            state["failedAt"] = now
            state["error"] = str(error)[:200]
            print(f"claude-quota: {error}", file=sys.stderr)
        atomic_json(STATE, state)


def hook():
    """Hook entry: returns at once, starting the fetch in the background."""
    try:
        sys.stdin.read()
    except (OSError, ValueError):
        pass
    if due(time.time()):
        log = open(ROOT / "ai-usage-error.log", "a")
        subprocess.Popen([sys.executable, str(Path(__file__).resolve())], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=log, start_new_session=True, close_fds=True)


if __name__ == "__main__":
    hook() if "--hook" in sys.argv[1:] else run()
