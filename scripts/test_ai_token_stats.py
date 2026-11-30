import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from datetime import datetime, timezone

spec = importlib.util.spec_from_file_location("stats", Path(__file__).with_name("ai-token-stats.py"))
stats = importlib.util.module_from_spec(spec)
spec.loader.exec_module(stats)


def codex(total, last, stamp="2026-11-12T10:00:00Z"):
    return {"timestamp": stamp, "type": "event_msg", "payload": {"type": "token_count", "info": {
        "total_token_usage": {"total_tokens": total, "cached_input_tokens": 20},
        "last_token_usage": {"total_tokens": last}}}}


def claude(tokens, entrypoint="cli"):
    return {"timestamp": "2026-11-12T10:00:00Z", "type": "assistant", "entrypoint": entrypoint,
            "requestId": "request", "message": {"id": "message", "usage": {
                "input_tokens": 10, "output_tokens": tokens, "cache_read_input_tokens": 20,
                "cache_creation_input_tokens": 30}}}


def lines(events):
    return [json.dumps(event).encode() + b"\n" for event in events]


class StatsTests(unittest.TestCase):
    def test_app_quota_export_preserves_source_time_and_strips_other_fields(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            source = home / "Library/Application Support/Claude/plan-usage-history.json"
            source.parent.mkdir(parents=True)
            source.write_text(json.dumps({"version": 2, "samples": [
                {"t": 1000, "org": "private", "u": {"fh": 98, "sd": 21}},
                {"t": 500, "u": {"fh": 5, "sd": 6}}]}))
            output = home / "export.json"
            output.write_text("invalid previous export")
            stats.export_app_quota(home, output)
            expected = {"version": 2, "samples": [{"t": 1000, "u": {"fh": 98, "sd": 21}}]}
            self.assertEqual(json.loads(output.read_text()), expected)
            source.write_text("partial input")
            stats.export_app_quota(home, output)
            self.assertEqual(json.loads(output.read_text()), expected)

    def test_app_quota_export_marks_whether_the_cli_shares_the_account(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            source = home / "Library/Application Support/Claude/plan-usage-history.json"
            source.parent.mkdir(parents=True)
            source.write_text(json.dumps({"version": 2, "samples": [{"t": 1000, "u": {"fh": 2, "sd": 85}}]}))
            config = source.parent / "config.json"
            config.write_text(json.dumps({"lastKnownAccountUuid": "a", "oauth:tokenCacheV2": "secret"}))
            output = home / "export.json"
            (home / ".claude.json").write_text(json.dumps({"oauthAccount": {"accountUuid": "a", "emailAddress": "x"}}))
            stats.export_app_quota(home, output)
            self.assertEqual(json.loads(output.read_text()),
                             {"version": 2, "samples": [{"t": 1000, "u": {"fh": 2, "sd": 85}}], "sameAccount": True})
            (home / ".claude.json").write_text(json.dumps({"oauthAccount": {"accountUuid": "b"}}))
            stats.export_app_quota(home, output)
            self.assertIs(json.loads(output.read_text())["sameAccount"], False)
            config.unlink()
            stats.export_app_quota(home, output)
            self.assertNotIn("sameAccount", json.loads(output.read_text()))

    def test_claude_stream_blocks_and_client_overlap_count_once(self):
        records = stats.parse_lines(lines([claude(5), claude(10), claude(10, "claude-desktop")]), "claude")
        self.assertEqual(list(records.values()), [["claude", "2026-11-12", 70]])

    def test_codex_inherited_counter_repeats_and_reset(self):
        events = [codex(1000, 50), codex(1000, 50), codex(1100, 100, "2026-11-12T11:00:00Z"),
                  codex(20, 20, "2026-11-12T12:00:00Z")]
        self.assertEqual(sum(v[2] for v in stats.parse_lines(lines(events), "codex").values()), 170)

    def test_utc_dates_and_invalid_numbers(self):
        self.assertEqual(stats.day_key("2026-11-12T01:00:00+08:00"), "2026-11-11")
        self.assertIsNone(stats.day_key("bad"))
        for value in [-1, float("nan"), float("inf"), "100", True]:
            self.assertEqual(stats.number(value), 0)

    def test_seven_day_window_excludes_older_records(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            path = home / ".codex/sessions/a.jsonl"
            path.parent.mkdir(parents=True)
            path.write_bytes(b"".join(lines([codex(10, 10, "2026-11-05T23:59:59Z"),
                                            codex(30, 20, "2026-11-06T00:00:00Z")])) )
            result = stats.collect(home, home / "output/stats.json", datetime(2026, 11, 12, tzinfo=timezone.utc))
            self.assertEqual(result["total"], 30)
            self.assertEqual(result["last7"], 20)

    def test_collection_deduplicates_archives_and_refreshes_cache(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            session = home / ".codex/sessions/a.jsonl"
            archive = home / ".codex/archived_sessions/a.jsonl"
            claude_path = home / ".claude/projects/a.jsonl"
            for path in [session, archive, claude_path]:
                path.parent.mkdir(parents=True, exist_ok=True)
            session.write_bytes(b"".join(lines([codex(1000, 50)])))
            archive.write_bytes(session.read_bytes())
            claude_path.write_bytes(b"".join(lines([claude(10)])))
            output = home / "output/stats.json"
            now = datetime(2026, 11, 12, tzinfo=timezone.utc)
            first = stats.collect(home, output, now)
            self.assertEqual(first["total"], 120)
            self.assertEqual(first["last7"], 120)
            self.assertEqual(first["totals"], {"codex": 50, "claude": 70, "antigravity": 0})
            self.assertEqual(first, stats.collect(home, output, now))
            with session.open("ab") as stream:
                stream.write(b"".join(lines([codex(1100, 100, "2026-11-12T11:00:00Z")])))
                stream.write(b'{"partial":')
            self.assertEqual(stats.collect(home, output, now)["total"], 220)

    def test_antigravity_steps_count_once_with_cache_reads(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            logs = home / ".gemini/antigravity/brain/conv-1/.system_generated/logs"
            logs.mkdir(parents=True)
            step = {"step_index": 3, "type": "PLANNER_RESPONSE", "created_at": "2026-11-12T08:00:00Z",
                    "model": "gemini", "input_tokens": 10, "cache_read_tokens": 100, "output_tokens": 5}
            rows = [{"step_index": 0, "type": "USER_INPUT", "created_at": "2026-11-12T07:59:00Z", "content": "hi"},
                    step, step, dict(step, step_index=4, created_at="2026-11-11T23:00:00Z")]
            (logs / "transcript.jsonl").write_bytes(b"".join(lines(rows)))
            (logs / "other.jsonl").write_bytes(b"".join(lines([step])))
            result = stats.collect(home, home / "output/stats.json", datetime(2026, 11, 12, tzinfo=timezone.utc))
            self.assertEqual(result["totals"]["antigravity"], 230)
            self.assertEqual(result["days"]["2026-11-12"]["antigravity"], 115)
            self.assertEqual(result["days"]["2026-11-11"]["antigravity"], 115)

    def test_deleted_transcripts_keep_their_usage(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            old = home / ".claude/projects/old.jsonl"
            new = home / ".claude/projects/new.jsonl"
            old.parent.mkdir(parents=True)
            old.write_bytes(b"".join(lines([claude(10)])))
            output = home / "output/stats.json"
            now = datetime(2026, 11, 12, tzinfo=timezone.utc)
            self.assertEqual(stats.collect(home, output, now)["total"], 70)
            old.unlink()
            event = claude(5)
            event["requestId"] = "other"
            new.write_bytes(b"".join(lines([event])))
            result = stats.collect(home, output, now)
            self.assertEqual(result["total"], 135)
            self.assertEqual(result["readErrors"], 0)
            self.assertEqual(stats.collect(home, output, now)["total"], 135)

    def test_raw_usage_counts_every_streamed_line_by_day_and_model(self):
        events = [claude(5), claude(10)]
        for event in events:
            event["message"]["model"] = "m"
        raw = stats.Counter()
        stats.parse_lines(lines(events), "claude", raw)
        self.assertEqual(raw, {"2026-11-12|m": 65 + 70})

    def test_deleted_sessions_are_estimated_from_claude_code_stats(self):
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            transcript = home / ".claude/projects/kept.jsonl"
            transcript.parent.mkdir(parents=True)
            events = [claude(5), claude(10)]
            for event in events:
                event["message"]["model"] = "m"
            transcript.write_bytes(b"".join(lines(events)))  # raw 135, deduplicated 70
            (home / ".claude/stats-cache.json").write_text(json.dumps({"dailyModelTokens": [
                {"date": "2026-11-11", "tokensByModel": {"m": 270}},            # all of it deleted
                {"date": "2026-11-12", "tokensByModel": {"m": 135, "n": 27}},   # kept, plus a deleted one
                {"date": "2026-11-13", "tokensByModel": {"m": 999}}]}))         # in the future
            output = home / "output/stats.json"
            result = stats.collect(home, output, datetime(2026, 11, 12, tzinfo=timezone.utc))
            # Missing raw tokens scaled by 70 / 135.
            self.assertEqual(result["days"]["2026-11-11"]["claude"], 140)
            self.assertEqual(result["days"]["2026-11-12"]["claude"], 70 + 14)
            self.assertNotIn("2026-11-13", result["days"])
            self.assertEqual(result["estimated"], 154)
            self.assertEqual(result["total"], 224)


if __name__ == "__main__":
    unittest.main()
