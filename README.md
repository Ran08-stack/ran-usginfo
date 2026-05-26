# cc-statusline-plus

A Claude Code statusline that shows **both** the current conversation's **context %** *and* your **5-hour plan-usage %** in one bar — refreshed automatically via a SessionStart hook.

```
◆ Opus 4.7 │ 📁 mechinet │ ⎇ main ● │ ◷ ███████░░░ 71% (143.1k/200k) │ ⚡ ████░░░░░░ 42% →68% ($10.42) · 2h17m left
                                          ^^ context window                ^^ 5h block usage (projection in dim)
```

## Why

Existing statuslines show context %. `ccusage` shows plan usage in a separate command. **This** plugin merges both into a single line, so you can see at a glance:

- How close you are to context compaction
- How much of your 5-hour billing block you've burned
- Projected end-of-block cost
- Time remaining in the block

## Install

### Prerequisites
- [Claude Code](https://docs.claude.com/en/docs/claude-code)
- Node.js (for `npx ccusage`)
- On macOS/Linux: `jq` and `bash`
- On Windows: PowerShell 5.1+ (built in)

### Option A — as a Claude Code plugin (recommended)

```bash
# from a Claude Code prompt:
/plugin install TheD3rkPanda/cc-statusline-plus
```

Then set your statusline in `~/.claude/settings.json`:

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

### Option B — manual

```bash
git clone https://github.com/TheD3rkPanda/cc-statusline-plus ~/.cc-statusline-plus
```

Then point `statusLine.command` at the full path of `statusline.ps1` or `statusline.sh`, and add the hook entries from `hooks/hooks.json` to your `~/.claude/settings.json`.

## Configure

Create `~/.claude/cc-statusline-plus/config.json` to override the 5h block budget (default: `$25` — tune to your plan):

```json
{ "budgetUSD": 35 }
```

The cache file lives at `~/.claude/cc-statusline-plus/plan-cache.json` and is refreshed by the hook every ~2 minutes max.

## How it works

1. `update-plan-cache.{ps1,sh}` runs on `SessionStart` and `UserPromptSubmit`. It calls `npx ccusage blocks --active --json`, extracts the active 5h block, and writes a small JSON cache.
2. `statusline.{ps1,sh}` runs every ~300ms (Claude Code refresh). It reads:
   - **Context tokens** from the latest `usage` entry in the session transcript
   - **Plan usage** from the cache file (only if <10 min old)
3. Both are rendered as 10-cell block bars with green/yellow/red thresholds.

No network calls happen on the hot path. The hook does the heavy lifting on session start.

## Roadmap

- [ ] Weekly usage % (Claude Max weekly cap)
- [ ] Burn rate arrow (↑↓)
- [ ] Hebrew / RTL label option
- [ ] Configurable bar style (blocks, braille, dots)

## License

MIT
