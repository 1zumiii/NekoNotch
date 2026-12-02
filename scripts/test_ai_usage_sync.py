import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from datetime import datetime, timezone


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), Path(__file__).with_name(name))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sync = load("ai-usage-sync.py")
statusline = load("claude-statusline.py")

SESSION = {"model": {"display_name": "Fable 5.1"}, "context_window": {"used_percentage": 34.2},
           "rate_limits": {"five_hour": {"used_percentage": 5, "resets_at": 1794514800},
                           "seven_day": {"used_percentage": 22.5, "resets_at": 1794801540}}}


class StatusLineTests(unittest.TestCase):
    def test_limits_follow_the_session_and_keep_the_notch_format(self):
        self.assertEqual(statusline.limits(SESSION, now=1000), {
            "t": 1000, "five_hour": {"used": 5.0, "resets_at": 1794514800.0},
            "seven_day": {"used": 22.5, "resets_at": 1794801540.0}})

    def test_sessions_without_limits_write_nothing(self):
        self.assertIsNone(statusline.limits({}))
        self.assertIsNone(statusline.limits({"rate_limits": {"five_hour": {"used_percentage": "5"}}}))
        self.assertIsNone(statusline.limits({"rate_limits": {"five_hour": {"used_percentage": True}}}))
        self.assertIsNone(statusline.limits({"rate_limits": {"five_hour": {"used_percentage": 101}}}))

    def test_a_window_without_reset_time_is_still_reported(self):
        limits = statusline.limits({"rate_limits": {"seven_day": {"used_percentage": 40}}}, now=1)
        self.assertEqual(limits, {"t": 1, "seven_day": {"used": 40.0, "resets_at": None}})

    def test_text_shows_model_context_and_limits(self):
        text = statusline.status_text(SESSION)
        self.assertTrue(text.startswith("[Fable 5.1] "))
        for part in ("ctx 34%", "5h 5%", "7d 22%"):
            self.assertIn(part, text)
        self.assertEqual(statusline.status_text({}), "")


quota = load("claude-quota.py")


class QuotaTests(unittest.TestCase):
    def test_limits_keep_the_notch_format(self):
        usage = {"five_hour": {"utilization": 34.0, "resets_at": "2026-11-30T20:10:00.142813+00:00"},
                 "seven_day": {"utilization": 16, "resets_at": None}, "seven_day_opus": None}
        self.assertEqual(quota.limits(usage, 1000), {
            "t": 1000, "five_hour": {"used": 34.0, "resets_at": datetime(2026, 11, 30, 20, 10, 0, 142813, tzinfo=timezone.utc).timestamp()},
            "seven_day": {"used": 16.0, "resets_at": None}})
        self.assertIsNone(quota.limits({"five_hour": {"utilization": 120}}, 1))
        self.assertIsNone(quota.limits(None, 1))

    def test_fetch_is_throttled_by_sample_attempt_and_failure(self):
        minute = 60
        self.assertTrue(quota.due(10000, {}, None))
        self.assertFalse(quota.due(10000, {}, 10000 - 4 * minute))
        self.assertTrue(quota.due(10000, {}, 10000 - 5 * minute))
        self.assertFalse(quota.due(10000, {"attemptAt": 10000 - minute}, None))
        self.assertFalse(quota.due(10000, {"failedAt": 10000 - 20 * minute}, None))
        self.assertTrue(quota.due(10000, {"failedAt": 10000 - 30 * minute, "attemptAt": 10000 - 30 * minute}, None))


class CodexTests(unittest.TestCase):
    def test_snapshot_uses_the_last_token_count_and_model(self):
        lines = [json.dumps(e) for e in [
            {"type": "turn_context", "payload": {"model": "gpt-5-codex"}},
            {"type": "event_msg", "payload": {"type": "token_count", "info": {
                "last_token_usage": {"total_tokens": 10}, "model_context_window": 100}}},
            {"type": "event_msg", "timestamp": "2026-11-19T07:27:37.982Z", "payload": {"type": "token_count", "info": {
                "last_token_usage": {"total_tokens": 25}, "model_context_window": 100},
                "rate_limits": {"primary": {"window_minutes": 300, "used_percent": 12.34, "resets_at": 1795090627},
                                "secondary": {"window_minutes": 10080, "used_percent": 56}}}},
        ]]
        snapshot = sync.codex_snapshot(lines, now=0)
        self.assertEqual(snapshot["lastUpdatedDate"], "2026-11-19T07:27:37Z")
        self.assertEqual(snapshot["metrics"][2]["resetsAt"], "2026-11-19T12:17:07Z")
        self.assertNotIn("resetsAt", snapshot["metrics"][3])
        self.assertEqual(snapshot["title"], "Codex")
        self.assertEqual(snapshot["metricsBarValue"], "25%")
        self.assertEqual([m["title"] for m in snapshot["metrics"]], ["Model", "Context", "5h", "7d"])
        self.assertEqual(snapshot["metrics"][0]["formattedValue"], "gpt-5-codex")
        self.assertEqual(snapshot["metrics"][2]["formattedValue"], "12.3%")
        self.assertEqual(snapshot["metrics"][3]["normalizedValue"], 0.56)

    def test_no_token_count_means_no_snapshot(self):
        self.assertIsNone(sync.codex_snapshot(['{"type":"turn_context","payload":{}}', "not json"]))


def agy_step(kind, stamp, model=None, uncached=0, cached=0, output=0):
    return json.dumps({"type": kind, "created_at": stamp, "model": model, "input_tokens": uncached,
                       "cache_read_tokens": cached, "output_tokens": output})


class AntigravityTests(unittest.TestCase):
    def test_context_is_the_last_model_step(self):
        lines = [agy_step("USER_INPUT", "2026-12-02T07:00:00Z"),
                 agy_step("PLANNER_RESPONSE", "2026-12-02T07:01:00Z", "gemini-4-neon-medium", 1000, 9000, 500),
                 "not json",
                 agy_step("PLANNER_RESPONSE", "2026-12-02T07:02:00Z", "gemini-4-neon-medium", 2000, 100000, 1000),
                 agy_step("GENERIC", "2026-12-02T07:03:00Z")]
        snapshot = sync.agy_snapshot(lines, "Fix the IME")
        self.assertEqual(snapshot["title"], "Fix the IME")
        self.assertEqual(snapshot["lastUpdatedDate"], "2026-12-02T07:02:00Z")
        self.assertEqual(snapshot["metrics"], [
            {"title": "Model", "formattedValue": "gemini-4-neon-medium"},
            {"title": "Context", "formattedValue": "103K / 512K", "normalizedValue": 0.2012},
            {"title": "Compactions", "formattedValue": "0"}])

    def test_a_compaction_leaves_only_its_summary(self):
        lines = [agy_step("PLANNER_RESPONSE", "2026-12-02T07:01:00Z", "claude-opus-5-5-medium", 0, 150000, 0),
                 agy_step("CHECKPOINT", "2026-12-02T07:02:00Z", None, 2000, 150000, 4000)]
        snapshot = sync.agy_snapshot(lines)
        self.assertEqual(snapshot["title"], "Antigravity")
        self.assertEqual(snapshot["metrics"][1]["formattedValue"], "4K / 200K")
        self.assertEqual(snapshot["metrics"][2]["formattedValue"], "1")

    def test_no_model_step_means_no_snapshot(self):
        self.assertIsNone(sync.agy_snapshot([agy_step("USER_INPUT", "2026-12-02T07:00:00Z")]))


if __name__ == "__main__":
    unittest.main()
