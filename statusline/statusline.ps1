$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
$OutputEncoding = [System.Text.UTF8Encoding]::new()

$raw = [Console]::In.ReadToEnd()
$j = $raw | ConvertFrom-Json

# ---------- Basics ----------
$model = $j.model.display_name
if (-not $model) { $model = $j.model.id }

$cwd = $j.workspace.current_dir
if (-not $cwd) { $cwd = $j.cwd }
$proj = Split-Path $cwd -Leaf

$branch = ''
$dirty = $false
try {
  Push-Location $cwd
  $b = git rev-parse --abbrev-ref HEAD 2>$null
  if ($b) {
    $branch = $b
    if (git status --porcelain 2>$null) { $dirty = $true }
  }
  Pop-Location
} catch {}

# ---------- Context usage from transcript ----------
$ctxTokens = 0
$ctxLimit = 200000
if ($j.exceeds_200k_tokens -eq $true) { $ctxLimit = 1000000 }

$tp = $j.transcript_path
if ($tp -and (Test-Path $tp)) {
  try {
    $lines = Get-Content $tp -Tail 80 -ErrorAction Stop
    for ($i = $lines.Count - 1; $i -ge 0; $i--) {
      $ln = $lines[$i]
      if ($ln -notmatch '"usage"') { continue }
      try {
        $obj = $ln | ConvertFrom-Json
        $u = $obj.message.usage
        if ($null -eq $u) { $u = $obj.usage }
        if ($u) {
          $inT = [int]($u.input_tokens)
          $cr  = [int]($u.cache_read_input_tokens)
          $cc  = [int]($u.cache_creation_input_tokens)
          $ctxTokens = $inT + $cr + $cc
          if ($ctxTokens -gt 0) { break }
        }
      } catch {}
    }
  } catch {}
}
$ctxPct = 0
if ($ctxTokens -gt 0) {
  $ctxPct = [math]::Round(($ctxTokens / $ctxLimit) * 100)
}

# ---------- Plan usage from cache (written by hook) ----------
$cacheFile = Join-Path $env:USERPROFILE '.claude\ran-usginfo\plan-cache.json'
$planPct     = $null
$planCost    = $null
$planRemMin  = $null
$planProjPct = $null

if (Test-Path $cacheFile) {
  try {
    $age = (Get-Date) - (Get-Item $cacheFile).LastWriteTime
    if ($age.TotalMinutes -lt 10) {
      $cache = Get-Content $cacheFile -Raw | ConvertFrom-Json
      $planCost    = [double]$cache.costUSD
      $planRemMin  = [int]$cache.remainingMinutes
      # 5h window soft-budget (configurable). Default: $25 per block (rough Max-equivalent).
      $budget = if ($cache.budgetUSD) { [double]$cache.budgetUSD } else { 25.0 }
      $planPct = [math]::Min(100, [math]::Round(($planCost / $budget) * 100))
      if ($cache.projectedCost) {
        $planProjPct = [math]::Round(([double]$cache.projectedCost / $budget) * 100)
      }
    }
  } catch {}
}

# ---------- Helpers ----------
function Make-Bar($pct, $cells = 10) {
  $filled = [math]::Min($cells, [math]::Floor($pct / (100 / $cells)))
  $empty  = $cells - $filled
  return ([string][char]0x2588) * $filled + ([string][char]0x2591) * $empty
}
function Fmt-K($n) {
  if ($n -ge 1000) { return ('{0:N1}k' -f ($n / 1000)) }
  return [string]$n
}

# ---------- ANSI ----------
$ESC = [char]27
$cyan="$ESC[36m"; $grn="$ESC[32m"; $ylw="$ESC[33m"
$mag="$ESC[35m";  $red="$ESC[31m"; $blu="$ESC[34m"
$dim="$ESC[2m";   $bold="$ESC[1m"; $rst="$ESC[0m"

function Bar-Color($pct) {
  if ($pct -ge 75)     { return $red }
  elseif ($pct -ge 50) { return $ylw }
  else                 { return $grn }
}

# ---------- Render ----------
$iModel  = [char]0x25C6      # ג—†
$iFolder = [string][char]0xD83D + [string][char]0xDCC1  # נ“
$iBranch = [char]0x2387      # ג‡
$iCtx    = [char]0x25F7      # ג—·
$iPlan   = [char]0x26A1      # ג¡
$iDirty  = [char]0x25CF      # ג—

$sep = " $dim" + [char]0x2502 + "$rst "

$parts = @()
$parts += "$bold$cyan$iModel $model$rst"
$parts += "$grn$iFolder  $proj$rst"
if ($branch) {
  $bp = "$ylw$iBranch $branch$rst"
  if ($dirty) { $bp += " $red$iDirty$rst" }
  $parts += $bp
}

# Context bar
$ctxBar = Make-Bar $ctxPct
$ctxCol = Bar-Color $ctxPct
$tokStr = (Fmt-K $ctxTokens) + '/' + (Fmt-K $ctxLimit)
$parts += "$dim$iCtx$rst $ctxCol$ctxBar$rst $bold${ctxPct}%$rst $dim($tokStr)$rst"

# Plan bar (only if cache fresh)
if ($null -ne $planPct) {
  $planBar = Make-Bar $planPct
  $planCol = Bar-Color $planPct
  $costStr = ('${0:N2}' -f $planCost)
  $remStr  = ''
  if ($planRemMin -gt 0) {
    $h = [math]::Floor($planRemMin / 60)
    $m = $planRemMin % 60
    $remStr = " $dimֲ· ${h}h${m}m left$rst"
  }
  $projStr = ''
  if ($null -ne $planProjPct -and $planProjPct -gt $planPct) {
    $projStr = " $dimג†’${planProjPct}%$rst"
  }
  $parts += "$dim$iPlan$rst $planCol$planBar$rst $bold${planPct}%$rst$projStr $dim($costStr)$rst$remStr"
}

$style = $j.output_style.name
if ($style -and $style -ne 'default') { $parts += "$dim$style$rst" }

($parts -join $sep)
