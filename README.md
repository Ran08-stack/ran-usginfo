# ran-usginfo

A Claude Code statusline that shows **both** the current conversation's **context %** *and* your **5-hour plan-usage %** in one bar — refreshed automatically via a SessionStart hook.

```
◆ Opus 4.7 │ 📁 mechinet │ ⎇ main ● │ ◷ ███████░░░ 71% (143.1k/200k) │ ⚡ ████░░░░░░ 42% →68% ($10.42) · 2h17m left
                                          ^^ context window                ^^ 5h block usage (projection in dim)
```

## Why

Existing statuslines show context %. `ccusage` shows plan usage in a separate command. **ran-usginfo** merges both into a single line, so you can see at a glance:

- How close you are to context compaction
- How much of your 5-hour billing block you've burned
- Projected end-of-block cost (the `→68%` arrow)
- Time remaining in the block

## Install

### Prerequisites
- [Claude Code](https://docs.claude.com/en/docs/claude-code)
- Node.js (for `npx ccusage`)
- macOS/Linux: `jq` + `bash`
- Windows: PowerShell 5.1+ (built in)

### Option A — as a Claude Code plugin (recommended)

```
/plugin install TheD3rkPanda/ran-usginfo
```

Then add to `~/.claude/settings.json`:

**Windows:**
```json
{
  "statusLine": {
    "type": "command",
    "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"${CLAUDE_PLUGIN_ROOT}/statusline/statusline.ps1\""
  }
}
```

**macOS / Linux:**
```json
{
  "statusLine": {
    "type": "command",
    "command": "bash \"${CLAUDE_PLUGIN_ROOT}/statusline/statusline.sh\""
  }
}
```

### Option B — manual clone

```bash
git clone https://github.com/TheD3rkPanda/ran-usginfo ~/.ran-usginfo
```

Then point `statusLine.command` at the full path of `statusline.ps1` or `statusline.sh`, and add the hook entries from `hooks/hooks.json` to your `~/.claude/settings.json`.

## Configure

Create `~/.claude/ran-usginfo/config.json` to override the 5h block budget (default: `$25` — tune to your plan):

```json
{ "budgetUSD": 35 }
```

The cache file lives at `~/.claude/ran-usginfo/plan-cache.json` and is refreshed by the hook every ~2 minutes max.

## How it works

1. `update-plan-cache.{ps1,sh}` runs on `SessionStart` and `UserPromptSubmit`. It calls `npx ccusage blocks --active --json`, extracts the active 5h block, and writes a small JSON cache.
2. `statusline.{ps1,sh}` runs every ~300ms (Claude Code refresh). It reads:
   - **Context tokens** from the latest `usage` entry in the session transcript
   - **Plan usage** from the cache file (only if <10 min old)
3. Both render as 10-cell block bars with green/yellow/red thresholds.

No network calls on the hot path. Hook does the heavy lifting on session start.

## Roadmap

- [ ] Weekly usage % (Claude Max weekly cap)
- [ ] Burn-rate arrow
- [ ] Hebrew / RTL label option
- [ ] Configurable bar style (blocks / braille / dots)

## License

MIT
