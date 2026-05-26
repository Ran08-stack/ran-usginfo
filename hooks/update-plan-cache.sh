#!/usr/bin/env bash
# Refresh ~/.claude/cc-statusline-plus/plan-cache.json from `ccusage blocks --active --json`.
set -u

cache_dir="${HOME}/.claude/cc-statusline-plus"
cache_file="${cache_dir}/plan-cache.json"
lock_file="${cache_dir}/.updating"
cfg_file="${cache_dir}/config.json"

mkdir -p "$cache_dir"

# Throttle
if [ -f "$cache_file" ]; then
  age=$(( $(date +%s) - $(stat -c %Y "$cache_file" 2>/dev/null || stat -f %m "$cache_file" 2>/dev/null || echo 0) ))
  [ "$age" -lt 120 ] && exit 0
fi
if [ -f "$lock_file" ]; then
  lage=$(( $(date +%s) - $(stat -c %Y "$lock_file" 2>/dev/null || stat -f %m "$lock_file" 2>/dev/null || echo 0) ))
  [ "$lage" -lt 120 ] && exit 0
fi
: > "$lock_file"

trap 'rm -f "$lock_file"' EXIT

json="$(npx -y ccusage@latest blocks --active --json 2>/dev/null)" || exit 0
[ -z "$json" ] && exit 0

budget=25
[ -f "$cfg_file" ] && budget="$(jq -r '.budgetUSD // 25' "$cfg_file" 2>/dev/null)"

echo "$json" | jq --argjson budget "$budget" '
  .blocks
  | map(select(.isActive == true))
  | .[0]
  | select(. != null)
  | {
      costUSD: .costUSD,
      totalTokens: .totalTokens,
      remainingMinutes: (.projection.remainingMinutes // null),
      projectedCost: (.projection.totalCost // null),
      startTime: .startTime,
      endTime: .endTime,
      budgetUSD: $budget,
      updatedAt: (now | todate)
    }
' > "$cache_file" 2>/dev/null
