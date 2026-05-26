#!/usr/bin/env bash
# ran-usginfo ג€” bash version
set -u

input="$(cat)"

jq_get() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }

model="$(jq_get '.model.display_name')"
[ -z "$model" ] && model="$(jq_get '.model.id')"

cwd="$(jq_get '.workspace.current_dir')"
[ -z "$cwd" ] && cwd="$(jq_get '.cwd')"
proj="$(basename "$cwd")"

branch=""
dirty=0
if command -v git >/dev/null 2>&1 && [ -d "$cwd" ]; then
  branch="$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  if [ -n "$branch" ]; then
    [ -n "$(git -C "$cwd" status --porcelain 2>/dev/null)" ] && dirty=1
  fi
fi

# Context usage
ctx_limit=200000
if [ "$(jq_get '.exceeds_200k_tokens')" = "true" ]; then ctx_limit=1000000; fi

tp="$(jq_get '.transcript_path')"
ctx_tokens=0
if [ -n "$tp" ] && [ -f "$tp" ]; then
  ctx_tokens="$(tail -n 80 "$tp" 2>/dev/null | tac | while read -r ln; do
    echo "$ln" | grep -q '"usage"' || continue
    t="$(echo "$ln" | jq -r '((.message.usage // .usage) | (.input_tokens + .cache_read_input_tokens + .cache_creation_input_tokens))' 2>/dev/null)"
    if [ -n "$t" ] && [ "$t" != "null" ] && [ "$t" -gt 0 ] 2>/dev/null; then echo "$t"; break; fi
  done)"
  [ -z "$ctx_tokens" ] && ctx_tokens=0
fi
ctx_pct=0
if [ "$ctx_tokens" -gt 0 ]; then
  ctx_pct=$(( ctx_tokens * 100 / ctx_limit ))
fi

# Plan usage from cache
cache_dir="${HOME}/.claude/ran-usginfo"
cache_file="${cache_dir}/plan-cache.json"
plan_pct=""
plan_cost=""
plan_rem=""
plan_proj_pct=""
if [ -f "$cache_file" ]; then
  age_sec=$(( $(date +%s) - $(stat -c %Y "$cache_file" 2>/dev/null || stat -f %m "$cache_file" 2>/dev/null || echo 0) ))
  if [ "$age_sec" -lt 600 ]; then
    plan_cost="$(jq -r '.costUSD // empty' "$cache_file" 2>/dev/null)"
    plan_rem="$(jq -r '.remainingMinutes // empty' "$cache_file" 2>/dev/null)"
    budget="$(jq -r '.budgetUSD // 25' "$cache_file" 2>/dev/null)"
    proj_cost="$(jq -r '.projectedCost // empty' "$cache_file" 2>/dev/null)"
    if [ -n "$plan_cost" ] && [ -n "$budget" ]; then
      plan_pct=$(awk -v c="$plan_cost" -v b="$budget" 'BEGIN{p=(c/b)*100; if(p>100)p=100; printf "%.0f", p}')
    fi
    if [ -n "$proj_cost" ] && [ -n "$budget" ]; then
      plan_proj_pct=$(awk -v c="$proj_cost" -v b="$budget" 'BEGIN{printf "%.0f", (c/b)*100}')
    fi
  fi
fi

# Helpers
make_bar() {
  local pct="$1" cells=10 filled empty bar=""
  filled=$(( pct / 10 )); [ "$filled" -gt "$cells" ] && filled="$cells"
  empty=$(( cells - filled ))
  for _ in $(seq 1 "$filled"); do bar="${bar}ג–ˆ"; done
  for _ in $(seq 1 "$empty"); do bar="${bar}ג–‘"; done
  printf '%s' "$bar"
}
fmt_k() {
  local n="$1"
  if [ "$n" -ge 1000 ]; then awk -v n="$n" 'BEGIN{printf "%.1fk", n/1000}'; else printf '%s' "$n"; fi
}
bar_color() {
  local p="$1"
  if [ "$p" -ge 75 ]; then printf '\033[31m'
  elif [ "$p" -ge 50 ]; then printf '\033[33m'
  else printf '\033[32m'; fi
}

ESC=$'\033'
cyan="${ESC}[36m"; grn="${ESC}[32m"; ylw="${ESC}[33m"; red="${ESC}[31m"
dim="${ESC}[2m"; bold="${ESC}[1m"; rst="${ESC}[0m"
sep=" ${dim}ג”‚${rst} "

out="${bold}${cyan}ג—† ${model}${rst}"
out="${out}${sep}${grn}נ“ ${proj}${rst}"
if [ -n "$branch" ]; then
  bp="${ylw}ג‡ ${branch}${rst}"
  [ "$dirty" -eq 1 ] && bp="${bp} ${red}ג—${rst}"
  out="${out}${sep}${bp}"
fi

ctx_bar="$(make_bar "$ctx_pct")"
ctx_col="$(bar_color "$ctx_pct")"
tok_str="$(fmt_k "$ctx_tokens")/$(fmt_k "$ctx_limit")"
out="${out}${sep}${dim}ג—·${rst} ${ctx_col}${ctx_bar}${rst} ${bold}${ctx_pct}%${rst} ${dim}(${tok_str})${rst}"

if [ -n "$plan_pct" ]; then
  plan_bar="$(make_bar "$plan_pct")"
  plan_col="$(bar_color "$plan_pct")"
  cost_str="$(awk -v c="$plan_cost" 'BEGIN{printf "$%.2f", c}')"
  rem_str=""
  if [ -n "$plan_rem" ] && [ "$plan_rem" -gt 0 ] 2>/dev/null; then
    h=$(( plan_rem / 60 )); m=$(( plan_rem % 60 ))
    rem_str=" ${dim}ֲ· ${h}h${m}m left${rst}"
  fi
  proj_str=""
  if [ -n "$plan_proj_pct" ] && [ "$plan_proj_pct" -gt "$plan_pct" ] 2>/dev/null; then
    proj_str=" ${dim}ג†’${plan_proj_pct}%${rst}"
  fi
  out="${out}${sep}${dim}ג¡${rst} ${plan_col}${plan_bar}${rst} ${bold}${plan_pct}%${rst}${proj_str} ${dim}(${cost_str})${rst}${rem_str}"
fi

printf '%s' "$out"
