#!/usr/bin/env python3
"""Refreshes the local AI usage files the notch dashboard reads.

A LaunchAgent runs it once a minute. Each run is cheap when nothing changed:
every source is compared by file signature before anything is parsed.

- Claude App quota: the latest sample of the desktop app's own history, exported
  into the folder the sandboxed app may read (claude-app-quota.json).
- Claude plan limits are not handled here: claude-quota.py fetches them from
  Claude Code hooks while Claude is in use, and claude-statusline.py writes
  them after each turn of a terminal session.
- Codex: the last token count and rate limits of the newest main session,
  written to codex-usage.json beside the other outputs.
- Token statistics: ai-token-stats.collect, for the Claude Code card.

Nothing here reads credentials or uses the network.
"""
import importlib.util
import json
import os
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent
HOME = Path.home()
STATE = ROOT / "ai-usage-state.json"
CODEX_OUTPUT = ROOT / "codex-usage.json"
APP_QUOTA = ROOT / "claude-app-quota.json"
TOKEN_STATS = ROOT / "ai-token-stats.json"
CODEX_FORMAT = 2


def atomic_json(path, payload, indent=2):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=".ai-usage-", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            json.dump(payload, stream, ensure_ascii=False, indent=indent)
            stream.write("\n")
        os.replace(temporary, path)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)


def signature(path):
    stat = path.stat()
    return [str(path), stat.st_mtime_ns, stat.st_size]


def load_stats_module():
    spec = importlib.util.spec_from_file_location("ai_token_stats", ROOT / "ai-token-stats.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# MARK: Codex

def codex_session():
    candidates = []
    for path in (HOME / ".codex/sessions").glob("*/*/*/*.jsonl"):
        try:
            candidates.append((path.stat().st_mtime_ns, path))
        except OSError:
            continue
    for _, path in sorted(candidates, reverse=True)[:30]:
        try:
            with path.open(encoding="utf-8") as stream:
                event = json.loads(stream.readline())
            if event.get("type") != "session_meta":
                continue
            # Subagents have independent contexts; the main chat stays on the card.
            source = event.get("payload", {}).get("source")
            if isinstance(source, dict) and "subagent" in source:
                continue
            return path
        except (OSError, ValueError):
            continue
    return None


def percentage_metric(title, used):
    if not isinstance(used, (int, float)) or isinstance(used, bool):
        return None
    clamped = max(0.0, min(float(used), 100.0))
    formatted = f"{clamped:.1f}".rstrip("0").rstrip(".")
    return {"title": title, "formattedValue": f"{formatted}%", "normalizedValue": round(clamped / 100, 4)}


def window_title(minutes):
    if not isinstance(minutes, (int, float)) or isinstance(minutes, bool):
        return None
    if minutes % 1440 == 0:
        return f"{minutes / 1440:g}d"
    if minutes % 60 == 0:
        return f"{minutes / 60:g}h"
    return f"{minutes:g}m"


def iso_utc(seconds):
    return datetime.fromtimestamp(seconds, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def event_time(stamp):
    """Epoch seconds of a transcript timestamp like 2026-11-19T07:27:37.982Z, or None.
    strptime, not fromisoformat: the LaunchAgent runs the system Python 3.9."""
    if not isinstance(stamp, str):
        return None
    for pattern in ("%Y-%m-%dT%H:%M:%S.%fZ", "%Y-%m-%dT%H:%M:%SZ"):
        try:
            return datetime.strptime(stamp, pattern).replace(tzinfo=timezone.utc).timestamp()
        except ValueError:
            continue
    return None


def codex_snapshot(lines, now=None):
    """The Codex card content from a transcript's lines, or None without a token count.
    The sample time is that of the token count itself, not of this export."""
    model = "Codex"
    token_count = None
    sampled = None
    for line in lines:
        try:
            event = json.loads(line)
        except (ValueError, TypeError):
            continue
        payload = event.get("payload") or {}
        if event.get("type") == "turn_context":
            model = payload.get("model") or model
        elif payload.get("type") == "token_count":
            token_count = payload
            sampled = event_time(event.get("timestamp"))
    if token_count is None:
        return None
    metrics = [{"title": "Model", "formattedValue": model}]
    info = token_count.get("info") or {}
    used = (info.get("last_token_usage") or {}).get("total_tokens")
    window = info.get("model_context_window")
    context = None
    if isinstance(used, (int, float)) and isinstance(window, (int, float)) and window > 0:
        context = percentage_metric("Context", used / window * 100)
        metrics.append(context)
    titles = set()
    for key in ("primary", "secondary"):
        limit = (token_count.get("rate_limits") or {}).get(key) or {}
        title = window_title(limit.get("window_minutes"))
        metric = percentage_metric(title, limit.get("used_percent")) if title else None
        if metric is not None and title not in titles:
            # Past this time the window has restarted; the card shows it as 0%.
            resets = limit.get("resets_at")
            if isinstance(resets, (int, float)) and not isinstance(resets, bool) and resets > 0:
                metric["resetsAt"] = iso_utc(resets)
            metrics.append(metric)
            titles.add(title)
    if sampled is None:
        sampled = now if now is not None else time.time()
    snapshot = {"title": "Codex", "symbol": "camera.aperture", "metrics": metrics,
                "lastUpdatedDate": iso_utc(sampled)}
    if context is not None:
        snapshot["metricsBarValue"] = context["formattedValue"]
    return snapshot


def sync_codex(state):
    transcript = codex_session()
    if transcript is None:
        return
    # The format number makes a changed export format rebuild the file once.
    current = signature(transcript) + [CODEX_FORMAT]
    if state.get("codex") == current and CODEX_OUTPUT.exists():
        return
    with transcript.open(encoding="utf-8") as stream:
        snapshot = codex_snapshot(stream)
    if snapshot is not None:
        atomic_json(CODEX_OUTPUT, snapshot, indent=None)
    state["codex"] = current


# MARK: Antigravity

AGY_BRAIN = HOME / ".gemini/antigravity/brain"
AGY_SUMMARIES = HOME / ".gemini/antigravity/conversation_summaries.db"
AGY_OUTPUT = ROOT / "antigravity-context.json"
AGY_FORMAT = 1
# The transcripts do not record the model's window. Antigravity compacted a
# gemini-4 conversation on its own at about 511K tokens, so Gemini models are
# measured against 512K; Claude models against their 200K window.
AGY_WINDOWS = (("claude", 200_000), ("", 512_000))


def agy_window(model):
    name = (model or "").lower()
    return next(size for prefix, size in AGY_WINDOWS if name.startswith(prefix))


def agy_transcript(conversation):
    return AGY_BRAIN / conversation / ".system_generated/logs/transcript.jsonl"


def agy_conversation():
    """(id, title) of the newest top-level conversation; subagents have their
    own context and stay off the card. Without the summaries database, the
    newest transcript stands and the title is empty."""
    import sqlite3
    query = ("SELECT conversation_id, title FROM conversation_summaries "
             "WHERE nesting_depth = 0 AND parent_conversation_id = '' "
             "ORDER BY last_modified_time DESC LIMIT 20")
    # While Antigravity holds the database, a read-only open can fail with
    # "unable to open database file"; an immutable open still reads it.
    for mode in ("mode=ro", "immutable=1"):
        try:
            db = sqlite3.connect("file:" + str(AGY_SUMMARIES) + "?" + mode, uri=True, timeout=1)
            try:
                rows = db.execute(query).fetchall()
            finally:
                db.close()
        except Exception:
            continue
        for conversation, title in rows:
            if agy_transcript(conversation).exists():
                return conversation, title or ""
        break
    newest = None
    for path in AGY_BRAIN.glob("*/.system_generated/logs/transcript.jsonl"):
        try:
            mtime = path.stat().st_mtime_ns
        except OSError:
            continue
        if newest is None or mtime > newest[0]:
            newest = (mtime, path.parents[2].name)
    return (newest[1], "") if newest else None


def agy_snapshot(lines, title=""):
    """The context card from a transcript's lines, or None before the first model step.
    A model step's uncached input, cache reads and output are what the next step
    starts from. After a compaction only the summary (the checkpoint's output) remains."""
    model = None
    used = None
    sampled = None
    compactions = 0
    for line in lines:
        try:
            event = json.loads(line)
        except (ValueError, TypeError):
            continue
        kind = event.get("type")
        if kind == "PLANNER_RESPONSE":
            model = event.get("model") or model
            used = sum(int(event.get(k) or 0) for k in ("input_tokens", "cache_read_tokens", "output_tokens"))
        elif kind == "CHECKPOINT":
            compactions += 1
            used = int(event.get("output_tokens") or 0)
        else:
            continue
        sampled = event_time(event.get("created_at")) or sampled
    if used is None or sampled is None:
        return None
    window = agy_window(model)
    context = percentage_metric("Context", used / window * 100)
    context["formattedValue"] = f"{used / 1000:.0f}K / {window / 1000:.0f}K"
    metrics = [{"title": "Model", "formattedValue": model or "Antigravity"}, context,
               {"title": "Compactions", "formattedValue": str(compactions)}]
    return {"title": title or "Antigravity", "symbol": "sparkles", "metrics": metrics,
            "lastUpdatedDate": iso_utc(sampled)}


def sync_antigravity(state):
    found = agy_conversation()
    if found is None:
        return
    conversation, title = found
    # Without the database the title is unknown, not empty: keep the last one
    # read for this conversation.
    if title:
        state["antigravityTitle"] = [conversation, title]
    elif (state.get("antigravityTitle") or [None])[0] == conversation:
        title = state["antigravityTitle"][1]
    transcript = agy_transcript(conversation)
    current = signature(transcript) + [title, AGY_FORMAT]
    if state.get("antigravity") == current and AGY_OUTPUT.exists():
        return
    with transcript.open(encoding="utf-8") as stream:
        snapshot = agy_snapshot(stream, title)
    if snapshot is not None:
        atomic_json(AGY_OUTPUT, snapshot, indent=None)
    state["antigravity"] = current


# MARK: Main

def main():
    try:
        state = json.loads(STATE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        state = {}
    state.pop("cliFallbackAt", None)
    previous = dict(state)
    stats = load_stats_module()
    jobs = (
        ("Claude App quota", lambda: stats.export_app_quota(HOME, APP_QUOTA)),
        ("Codex", lambda: sync_codex(state)),
        ("Antigravity context", lambda: sync_antigravity(state)),
        ("token stats", lambda: stats.collect(HOME, TOKEN_STATS)),
    )
    for name, job in jobs:
        try:
            job()
        except Exception as error:
            print(f"ai-usage-sync {name}: {error}", file=sys.stderr)
    if state != previous:
        atomic_json(STATE, state)


if __name__ == "__main__":
    main()
