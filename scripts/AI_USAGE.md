# Local AI usage for the dashboard

Run `python3 scripts/install-ai-usage.py` on macOS. It copies the four scripts
into `~/Library/Application Support/NekoNotch` (the folder the sandboxed app is
allowed to read), installs one LaunchAgent, `io.github.1zumiii.nekonotch.ai-usage`,
that runs `ai-usage-sync.py` every 60 seconds, and registers two things in
`~/.claude/settings.json` (a backup of the file is kept beside it):
`claude-statusline.py` as the Claude Code status line, and `claude-quota.py` as a
`UserPromptSubmit` and `Stop` hook. Without Claude Code, both are skipped. Each
source is optional: a missing Claude App, Claude Code, Codex or Antigravity
leaves its part of the cards empty and does not stop the others. Re-run the installer after changing a script; a
second run changes nothing. Compressed Codex transcripts require `zstd` on PATH
or at `/opt/homebrew/bin/zstd`.

Only `claude-quota.py` reads credentials and uses the network; see "Claude plan
limits" below. The folder name is fixed by the app's sandbox entitlement, which
allows reading only this folder.

## Updating from an earlier installation

Earlier versions used `~/Library/Application Support/RunCatIntegrations`,
`~/.codex/runcat-usage.json` and the LaunchAgent `dev.izumi.boringnotch-ai-usage`.
The app now reads only the new locations, so if you installed the collector
before, run the installer again after you update the app. The installer:

- stops and deletes the old LaunchAgent, and the two agents before it;
- moves the outputs, the token cache and the `legacy` subfolder into the new
  folder. A file that already exists there and is newer is kept, and the old
  copy stays where it was. The old folder is deleted when it is empty and
  otherwise left in place;
- moves `~/.codex/runcat-usage.json` to `codex-usage.json` in the new folder,
  or deletes it if that file already exists;
- points a status line command that names the old folder at the new one.

The token cache keeps the totals of deleted transcripts, so it is moved, never
rebuilt. Files of the earlier RunCat integration are moved into the `legacy`
subfolder.

## Files the app reads

| File | Written by | Card |
| --- | --- | --- |
| `claude-app-quota.json` | `ai-usage-sync.py`, from the desktop app's own `~/Library/Application Support/Claude/plan-usage-history.json` | Claude, App |
| `claude-cli-limits.json` | `claude-quota.py` from the Claude Code hooks; `claude-statusline.py` after every turn of a terminal session | Claude, CLI |
| `codex-usage.json` | `ai-usage-sync.py`, from the newest main Codex session | Codex |
| `antigravity-context.json` | `ai-usage-sync.py`, from the newest top-level Antigravity conversation | AGY (context) |
| `ai-token-stats.json` | `ai-usage-sync.py`, through `ai-token-stats.collect` | AI Tokens (Claude, Codex and Antigravity) |

## Claude plan limits

The desktop app writes its usage history only now and then, and the desktop
app's Code tab neither runs the status line nor renews the terminal sign-in. The
limits therefore come from the endpoint behind the desktop app's usage popover
and Claude Code's `/usage`: `claude-quota.py` asks
`https://api.anthropic.com/api/oauth/usage` and writes the 5-hour and 7-day
percentages with their reset times to `claude-cli-limits.json`.

Nothing polls. Claude Code runs the script as a `UserPromptSubmit` and `Stop`
hook, in the terminal and in the desktop app's Code tab alike. The hook compares
two timestamps and returns; when a fetch is due it starts a detached copy, so a
turn never waits on the network. A fetch is due when the newest sample is at
least 5 minutes old, and at least 30 minutes after a failed attempt. Without
Claude use, nothing is fetched and the card shows the last sample as older data.

The request uses Claude Code's own sign-in from the login keychain item
`Claude Code-credentials`; run `claude auth login` in a terminal once. The
access token is used as stored. Only an expired token is renewed, the same way
Claude Code renews it, and the result is written back to the keychain item, so
Claude Code keeps the same sign-in. Claude Code renews its token shortly before
it expires, so the script renews it only while no terminal session runs. The
last error, such as a missing sign-in, is kept in `claude-quota-state.json`.

In a terminal session the status line also writes the `rate_limits` block after
each assistant message, which keeps the file current between fetches.

The App quota changes only when the desktop app writes a new sample; the
export keeps the sample's own time. The Codex card is rebuilt only when the
newest session transcript changes. Token statistics are recomputed only when a
transcript's size or modification time changed since the last run or the UTC
day changed; otherwise the previous result stands and the cache is not parsed.

## Claude quota card

The Claude card has a persistent App / CLI selector, stored in
`claudeQuotaClient`. The accounts are read separately and a missing sample never
selects the other account. A sample older than 15 minutes, or a CLI sample whose
reset time has passed, is labeled as older data; its percentage is retained
rather than replaced by a zero. Hovering shows the selected client and sample time.

The collector also compares the account id of the desktop app
(`lastKnownAccountUuid` in its `config.json`) with that of Claude Code
(`oauthAccount.accountUuid` in `~/.claude.json`) and writes the result to the
App export as `sameAccount`; nothing else from those files is read or copied.
When both clients use one account and the dashboard setting "Merge Claude App
and CLI on the same account" (`claudeMergeSameAccount`, on by default) is on,
App and CLI become one Claude tab that shows the fresher sample: one whose reset
time has not passed, then the newer one.

Codex is a tab of the same card (the selector reads Claude | Codex, or
App | CLI | Codex when the accounts differ); there is no separate Codex
widget. The Codex export takes its sample time from the token count event, not
from the export run, and stores each window's `resetsAt`. Once that time has
passed the card shows the window at 0%: a new window has started and any newer
local Codex use would have produced a newer token count. Codex use on another
machine is not seen until a local session runs. The desktop app writes its history only
now and then (gaps of hours are normal), so the sample from `claude-quota.py` is
usually the one shown.

Antigravity is the third tab (AGY). Antigravity shows no quota locally, so this
tab shows the context of the newest top-level conversation instead: its title
and model, the tokens of its last model step against the model's window, and how
often it was compacted. The conversation is the newest one in
`~/.gemini/antigravity/conversation_summaries.db` that is not a subagent; without
that database, the newest transcript is used. A step's context is its uncached
input, cache reads and output. After a compaction (a `CHECKPOINT` step) only the
summary remains. The transcripts do not record the window, so the collector uses
512K for Gemini models, the point where Antigravity compacted a conversation on
its own, and 200K for Claude models (`AGY_WINDOWS` in `ai-usage-sync.py`).

Decoder checks, from the repository root:

```sh
swiftc boringNotch/components/Usage/UsageStore.swift scripts/test-claude-quota.swift -o /tmp/test-claude-quota
/tmp/test-claude-quota
```

## Token statistics

- Claude combines App and CLI records under `~/.claude/projects`. Repeated
  streaming blocks and copied messages are deduplicated by request/message ID.
  Input, output, cache reads and cache writes are included. Ordinary Claude chats
  without local token records are excluded; quota percentages are not tokens.
- Codex combines `~/.codex/sessions` and `~/.codex/archived_sessions`, including
  `.jsonl.zst` files. Cumulative counter deltas exclude duplicate events. The
  first event uses its last-request count to avoid counting inherited counters.
  Cache and reasoning counts are already included in `total_tokens`.
- Antigravity reads `~/.gemini/antigravity/brain/<conversation>/.system_generated/logs/transcript.jsonl`.
  Each model step (`PLANNER_RESPONSE`) counts its uncached input, cache reads and
  output, once per conversation, step and time. Every model used in Antigravity,
  including Claude models, counts as Antigravity.
- Dates use UTC. The last-seven-days figure includes today and the six preceding
  dates. Totals cover local transcripts, not account-wide billing history.
- Claude Code deletes transcripts after its retention period (30 days by
  default), and Codex moves or compresses old ones. The cache keeps the records
  of a vanished transcript, so the totals never go backwards; a moved copy is
  deduplicated. The cache stores hashed request identities, dates and token
  counts only, plus each Claude transcript's undeduplicated tokens per UTC day
  and model.
- Usage from Claude transcripts deleted before the cache was in place is
  estimated from Claude Code's `~/.claude/stats-cache.json`, which keeps daily
  tokens per model by UTC day but counts every streamed line of a request.
  Where it holds more than the known transcripts counted the same way, the
  difference is scaled by the overall deduplicated-to-undeduplicated ratio and
  added to that day. The card's tooltip shows how much of the total is
  estimated. Deleted Codex sessions are not recovered.

Orange denotes Claude, violet Codex and cyan Antigravity (AGY on the card). Each
day takes the color of the provider with the most tokens; colors are not blended,
since a blend of two reads as a fourth provider. The shade, one of five, is the
square root of the day's total over the 95th percentile of the visible days with
usage; the focused view keeps this reference. Hovering a day shows the tokens
and share of each provider that has usage that day. Clicking a legend entry narrows the
card to that provider (its total, its last seven days and its own heat map);
clicking it again shows all providers. Antigravity appears in the legend once it
has usage. Hover over the card for provider totals,
scope, refresh time and read errors.

## Checks and removal

```sh
python3 -m unittest discover -s scripts -p 'test_*.py'
```

To remove the collector, run
`launchctl bootout gui/$(id -u)/io.github.1zumiii.nekonotch.ai-usage`, delete its
plist from `~/Library/LaunchAgents`, and remove the `statusLine` entry and the
hooks that run `claude-quota.py` from `~/.claude/settings.json`. The collected data is in
`~/Library/Application Support/NekoNotch`.
