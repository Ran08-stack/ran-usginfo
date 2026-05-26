$ErrorActionPreference = 'SilentlyContinue'

# Writes ~/.claude/cc-statusline-plus/plan-cache.json from `ccusage blocks --active --json`.
# Designed to run from a Claude Code SessionStart / UserPromptSubmit hook.
# Cheap: if cache <2min old, skip. Otherwise spawn npx ccusage detached and exit.

$cacheDir  = Join-Path $env:USERPROFILE '.claude\cc-statusline-plus'
$cacheFile = Join-Path $cacheDir 'plan-cache.json'
$lockFile  = Join-Path $cacheDir '.updating'

if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }

# Throttle: skip if cache is fresh (<2min)
if (Test-Path $cacheFile) {
  $age = (Get-Date) - (Get-Item $cacheFile).LastWriteTime
  if ($age.TotalSeconds -lt 120) { exit 0 }
}

# Lock to avoid double-run
if (Test-Path $lockFile) {
  $lockAge = (Get-Date) - (Get-Item $lockFile).LastWriteTime
  if ($lockAge.TotalMinutes -lt 2) { exit 0 }
}
New-Item -ItemType File -Path $lockFile -Force | Out-Null

# Run ccusage detached, parse, write cache
try {
  $json = & npx -y ccusage@latest blocks --active --json 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $json) { Remove-Item $lockFile -Force; exit 0 }
  $parsed = $json | ConvertFrom-Json
  $active = $parsed.blocks | Where-Object { $_.isActive -eq $true } | Select-Object -First 1
  if (-not $active) { Remove-Item $lockFile -Force; exit 0 }

  # Read budget override from config (optional)
  $budget = 25.0
  $cfgFile = Join-Path $cacheDir 'config.json'
  if (Test-Path $cfgFile) {
    try {
      $cfg = Get-Content $cfgFile -Raw | ConvertFrom-Json
      if ($cfg.budgetUSD) { $budget = [double]$cfg.budgetUSD }
    } catch {}
  }

  $out = @{
    costUSD          = $active.costUSD
    totalTokens      = $active.totalTokens
    remainingMinutes = if ($active.projection) { $active.projection.remainingMinutes } else { $null }
    projectedCost    = if ($active.projection) { $active.projection.totalCost } else { $null }
    startTime        = $active.startTime
    endTime          = $active.endTime
    budgetUSD        = $budget
    updatedAt        = (Get-Date).ToString('o')
  }
  $out | ConvertTo-Json -Depth 5 | Out-File -FilePath $cacheFile -Encoding utf8 -Force
} catch {} finally {
  Remove-Item $lockFile -Force -ErrorAction SilentlyContinue
}
