param(
  [ValidateSet('calibration','full')]
  [string]$Phase = 'calibration',
  [string]$TagPrefix = '',
  [string]$TaskFilter = '',
  [string]$DriverModel = 'gemini-3.8-flash'
)
$ErrorActionPreference = 'Continue'
$LAB = if ($env:GLAZYR_LAB_DIR) { $env:GLAZYR_LAB_DIR } else { $PSScriptRoot }
$RUNS = "$LAB\runs-039"
$BLOG = "$RUNS\bench-039.log"
$RECFILE = "$RUNS\records.jsonl"
$OCTBIN = "$LAB\openclaw-app\node_modules\.bin\openclaw.cmd"
$HERMES = (Get-Content "$LAB\hermes-exe.txt" -Raw).Trim()
$DB = "$LAB\hermes-home\state.db"
$TIMEOUT = 900
$OC_VERSION = '2026.12.14 (2b74bd8)'
$HE_VERSION = 'Hermes Agent v1.0.6 (2026.9.24)'
$DRIVER_OC = "google/$DriverModel"
$DRIVER_HE = $DriverModel
$UTF8NoBom = New-Object System.Text.UTF8Encoding($false)

New-Item -ItemType Directory -Force -Path $RUNS | Out-Null

function Log($m) {
  $line = "$(Get-Date -Format o) $m"
  [System.IO.File]::AppendAllText($BLOG, $line + "`r`n", $UTF8NoBom)
  Write-Host $line
}

function Quote-Arg($a) {
  if ($a -match '[\s"]') { '"' + ($a -replace '"','\"') + '"' } else { $a }
}

function Append-Record($rec) {
  $json = $rec | ConvertTo-Json -Depth 8 -Compress
  [System.IO.File]::AppendAllText($RECFILE, $json + "`n", $UTF8NoBom)
}

function Check-QuotaOrFatal($texts) {
  foreach ($t in $texts) {
    if ($t -and $t -match '(?i)RESOURCE_EXHAUSTED|quota.*exceeded|rate.?limit.*exceeded|\b429\b|billing.*disabled|credit balance|insufficient credit|model.*not found|deprecated.*error|API_KEY_INVALID') {
      return $Matches[0]
    }
  }
  return $null
}

function Run-Proc($file, $argArray, $outFile, $errFile, $envExtra, $timeoutSec) {
  $saved = @{}
  foreach ($k in $envExtra.Keys) {
    $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
    [Environment]::SetEnvironmentVariable($k, $envExtra[$k], 'Process')
  }
  try {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    if ($file -match '\.(cmd|bat)$') {
      $inner = (@($file) + $argArray | ForEach-Object { Quote-Arg $_ }) -join ' '
      $p = Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c ' + $inner) -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -PassThru
    } else {
      $argStr = ($argArray | ForEach-Object { Quote-Arg $_ }) -join ' '
      $p = Start-Process -FilePath $file -ArgumentList $argStr -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -PassThru
    }
    $finished = $p.WaitForExit($timeoutSec * 1000)
    if (-not $finished) {
      try { taskkill /PID $p.Id /T /F | Out-Null } catch {}
      try { $p.WaitForExit(10000) | Out-Null } catch {}
    }
    $sw.Stop()
    return @{ exit = $(if ($finished) { $p.ExitCode } else { -999 }); wall = [math]::Round($sw.Elapsed.TotalSeconds, 1); timedOut = (-not $finished) }
  } finally {
    foreach ($k in $envExtra.Keys) {
      [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process')
    }
  }
}

function Run-OC-Watch($out, $err, $envx, $argArray) {
  $saved = @{}
  foreach ($k in $envx.Keys) {
    $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process')
    [Environment]::SetEnvironmentVariable($k, $envx[$k], 'Process')
  }
  try {
    $inner = (@($OCTBIN) + $argArray | ForEach-Object { Quote-Arg $_ }) -join ' '
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c ' + $inner) -RedirectStandardOutput $out -RedirectStandardError $err -NoNewWindow -PassThru
    $graceStart = $null; $timedOut = $false; $exitCode = $null
    while ($true) {
      if ($p.HasExited) { $exitCode = $p.ExitCode; break }
      $elapsed = $sw.Elapsed.TotalSeconds
      if ($elapsed -gt $TIMEOUT) { $timedOut = $true; break }
      if (Test-Path $out) {
        $ok = $false
        try {
          $jj = Get-Content $out -Raw -Encoding UTF8 | ConvertFrom-Json
          if ($jj -and $null -ne $jj.usage) { $ok = $true }
        } catch {}
        if ($ok) {
          if ($null -eq $graceStart) { $graceStart = $elapsed }
          elseif (($elapsed - $graceStart) -ge 20) { break }
        }
      }
      Start-Sleep -Seconds 5
    }
    if (-not $p.HasExited) {
      try { taskkill /PID $p.Id /T /F | Out-Null } catch {}
      try { $p.WaitForExit(15000) | Out-Null } catch {}
    }
    $sw.Stop()
    return @{ exit = $exitCode; wall = [math]::Round($sw.Elapsed.TotalSeconds, 1); timedOut = $timedOut }
  } finally {
    foreach ($k in $envx.Keys) {
      [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process')
    }
  }
}

$GKEY = [Environment]::GetEnvironmentVariable('GEMINI_API_KEY', 'User')
if (-not $GKEY) { Log 'FATAL: GEMINI_API_KEY user env var not found'; exit 1 }

# Clear ANTHROPIC_API_KEY in this process too for extra safety
[Environment]::SetEnvironmentVariable('ANTHROPIC_API_KEY', $null, 'Process')

# Load already measured tags
$done = @{}
$totalTokensSoFar = 0
$totalCostSoFar = 0.0
if (Test-Path $RECFILE) {
  foreach ($line in Get-Content $RECFILE -Encoding UTF8) {
    if (-not $line.Trim()) { continue }
    $r = $line | ConvertFrom-Json
    if ($r.total) { $totalTokensSoFar += [int64]$r.total }
    if ($r.cost) { $totalCostSoFar += [double]$r.cost }
    if ($r.status -eq 'MEASURED') { $done[$r.tag] = $true }
  }
}
Log "bench-039 start phase=$Phase tagPrefix='$TagPrefix' driver='$DriverModel' measuredDone=$($done.Count) tokensSoFar=$totalTokensSoFar costSoFar=$totalCostSoFar"

function Capture-GT($tag, $task) {
  if ($task -eq 'A') {
    $gtOut = "$RUNS\gt-$tag.json"
    $gtLog = python "$LAB\fetch_ground_truth.py" A $gtOut 2>&1
    Log "gt($tag): $($gtLog -join ' | ')"
    return $gtOut
  } else {
    $gtOut = "$RUNS\gt-task$task.json"
    if (-not (Test-Path $gtOut)) {
      $gtLog = python "$LAB\fetch_ground_truth.py" $task $gtOut 2>&1
      Log "gt(task$task): $($gtLog -join ' | ')"
    }
    return $gtOut
  }
}

function Ensure-Hermes-Config($cell) {
  $src = "$LAB\configs\hermes-config-$cell.yaml"
  $dst = "$LAB\hermes-home\config.yaml"
  $needSwitch = $true
  if (Test-Path $dst) {
    $hSrc = (Get-FileHash $src -Algorithm SHA256).Hash
    $hDst = (Get-FileHash $dst -Algorithm SHA256).Hash
    if ($hSrc -eq $hDst) { $needSwitch = $false }
  }
  if ($needSwitch) {
    $env:HERMES_HOME = "$LAB\hermes-home"
    $env:ANTHROPIC_API_KEY = $null
    $st = (& $HERMES gateway status 2>&1) -join ' '
    if ($st -notmatch '(?i)not running|stopped') {
      Log "stopping hermes gateway before switching config to $cell"
      & $HERMES gateway stop 2>&1 | Out-Null
      Start-Sleep -Seconds 3
    }
    Copy-Item $src $dst -Force
    Log "switched hermes config.yaml -> $cell"
  }
}

function Run-OC($tag, $cell, $task, $gtPath) {
  $cfg = "$LAB\configs\oc-$cell-pc.json"
  $taskfile = "$LAB\tasks\task$task-$cell.txt"
  $out = "$RUNS\$tag.result.json"
  $err = "$RUNS\$tag.stderr.log"
  if (Test-Path $out) { Remove-Item $out -Force }
  if (Test-Path $err) { Remove-Item $err -Force }
  $envx = @{
    'OPENCLAW_STATE_DIR' = "$LAB\oc-state-$cell"
    'GEMINI_API_KEY' = $GKEY
    'GOOGLE_API_KEY' = $null
    'ANTHROPIC_API_KEY' = $null
    'OPENAI_API_KEY' = $null
    'OPENROUTER_API_KEY' = $null
  }
  $args = @('agent','exec','--json','--config',$cfg,'--model',$DRIVER_OC,'--timeout','750','--message-file',$taskfile)
  $res = Run-OC-Watch $out $err $envx $args
  $rec = [ordered]@{
    tag = $tag
    phase = $Phase
    timestamp = (Get-Date -Format o)
    client = 'openclaw'
    client_version = $OC_VERSION
    driver_requested = $DRIVER_OC
    driver_reported = $null
    provider_reported = $null
    glazyr_version = $(if ($cell -eq 'glazyr') { '0.3.9' } else { 'none' })
    task = $task
    arm = $cell
    gt_file = $gtPath
    wall = $res.wall
    exit = $res.exit
  }
  $raw = ''; if (Test-Path $out) { $raw = Get-Content $out -Raw -Encoding UTF8 }
  $errTxt = ''; if (Test-Path $err) { $errTxt = Get-Content $err -Raw -Encoding UTF8 }
  $j = $null
  try { $j = $raw | ConvertFrom-Json } catch {}
  $quotaHit = Check-QuotaOrFatal @($raw, $errTxt)
  if ($res.timedOut) {
    $rec.status = 'HARNESS_ERROR'
    $rec.error = 'timeout'
    $rec.cost = 0
  } elseif (-not $j -or $null -eq $j.usage) {
    $rec.status = $(if ($quotaHit) { 'QUOTA_OR_API_ERROR' } else { 'HARNESS_ERROR' })
    $jErr = $(if ($j -and $j.error -and $j.error.message) { "$($j.error.kind): $($j.error.message)" } else { '' })
    $rec.error = $(if ($quotaHit) { "matched: $quotaHit; $jErr" } elseif ($jErr) { $jErr } else { 'no parseable usage in result json' })
    $rec.cost = 0
  } else {
    $tools = @()
    if ($j.toolSummary -and $j.toolSummary.tools) { $tools = @($j.toolSummary.tools) }
    $rec.driver_reported = $j.model
    $rec.provider_reported = $j.provider
    $rec.session_id = $j.sessionId
    $rec.usage_state = $(if ($j.usage.usageReport) { $j.usage.usageReport.state } else { 'unknown' })
    $rec.input = $j.usage.input
    $rec.output = $j.usage.output
    $rec.cache_read = $j.usage.cacheRead
    $rec.cache_write = $j.usage.cacheWrite
    $rec.total = $j.usage.total
    $rec.cost = [double]$j.costUsd
    $rec.turns = $j.assistantTurns
    $rec.tools = $tools
    $rec.tool_calls = $(if ($j.toolSummary) { $j.toolSummary.calls } else { $null })
    $rec.tool_failures = $(if ($j.toolSummary) { $j.toolSummary.failures } else { $null })
    $rec.bridge_calls = $j.bridgeCalls
    $rec.code_mode_engaged = $j.codeModeEngaged
    $rec.error = $(if ($j.error) { "$($j.error.kind): $($j.error.message)" } else { $null })
    $rec.final = "$($j.final)"
    if ($rec.final.Length -gt 6000) { $rec.final = $rec.final.Substring(0, 6000) }

    $usedGlazyr = ($tools | Where-Object { $_ -match 'glazyr' }).Count -gt 0
    $usedNative = ($tools | Where-Object { $_ -match '^browser$' }).Count -gt 0
    $usedWeb = ($tools | Where-Object { $_ -match '^(web_fetch|web_search)$' }).Count -gt 0
    if ($cell -eq 'glazyr' -and ($usedNative -or $usedWeb)) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "non-glazyr browsing tool used: $($tools -join ',')"
    } elseif ($cell -eq 'glazyr' -and -not $usedGlazyr) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "no glazyr tool used: $($tools -join ',')"
    } elseif ($cell -eq 'native' -and ($usedGlazyr -or $usedWeb)) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "non-native browsing tool used: $($tools -join ',')"
    } elseif ($cell -eq 'native' -and -not $usedNative) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "no native browser tool used: $($tools -join ',')"
    } else {
      $rec.status = 'MEASURED'
    }
  }
  return $rec
}

function Run-Hermes($tag, $cell, $task, $gtPath) {
  Ensure-Hermes-Config $cell
  $cfgTxt = Get-Content "$LAB\hermes-home\config.yaml" -Raw -Encoding UTF8
  $hasGlazyr = $cfgTxt -match '@glazyr/mcp@0\.3\.9'
  $rec = [ordered]@{
    tag = $tag
    phase = $Phase
    timestamp = (Get-Date -Format o)
    client = 'hermes'
    client_version = $HE_VERSION
    driver_requested = $DRIVER_HE
    driver_reported = $null
    provider_reported = $null
    glazyr_version = $(if ($cell -eq 'glazyr') { '0.3.9' } else { 'none' })
    task = $task
    arm = $cell
    gt_file = $gtPath
  }
  if (($cell -eq 'glazyr' -and -not $hasGlazyr) -or ($cell -eq 'native' -and $hasGlazyr)) {
    $rec.status = 'HARNESS_ERROR'
    $rec.error = 'config isolation check failed'
    $rec.cost = 0; $rec.wall = 0
    return $rec
  }
  $snap = "$RUNS\$tag.snap.json"
  python "$LAB\hermes_usage_039.py" snapshot $DB $snap *> "$RUNS\$tag.snap.log"
  $taskText = (Get-Content "$LAB\tasks\task$task-$cell.txt" -Raw -Encoding UTF8).Trim()
  $toolsets = $(if ($cell -eq 'glazyr') { 'mcp-glazyr' } else { 'browser' })
  $out = "$RUNS\$tag.result.txt"
  $err = "$RUNS\$tag.stderr.log"
  if (Test-Path $out) { Remove-Item $out -Force }
  if (Test-Path $err) { Remove-Item $err -Force }
  $envx = @{
    'HERMES_HOME' = "$LAB\hermes-home"
    'GEMINI_API_KEY' = $GKEY
    'GOOGLE_API_KEY' = $null
    'ANTHROPIC_API_KEY' = $null
    'OPENAI_API_KEY' = $null
    'OPENROUTER_API_KEY' = $null
  }
  $args = @('chat','-q',$taskText,'--oneshot','-Q','--yolo','--provider','gemini','-m',$DRIVER_HE,'-t',$toolsets,'--max-turns','40')
  $res = Run-Proc $HERMES $args $out $err $envx $TIMEOUT
  $rec.wall = $res.wall
  $rec.exit = $res.exit
  $dump = python "$LAB\hermes_usage_039.py" dump $DB $snap 2>"$RUNS\$tag.dump.err"
  $u = $null
  try { $u = ($dump -join "`n") | ConvertFrom-Json } catch {}
  $outTxt = ''; if (Test-Path $out) { $outTxt = Get-Content $out -Raw -Encoding UTF8 }
  $errTxt = ''; if (Test-Path $err) { $errTxt = Get-Content $err -Raw -Encoding UTF8 }
  $quotaHit = Check-QuotaOrFatal @($outTxt, $errTxt)
  if ($res.timedOut) {
    $rec.status = 'HARNESS_ERROR'
    $rec.error = 'timeout'
    $rec.cost = 0
  } elseif (-not $u -or $u.api_call_count -eq 0) {
    $rec.status = $(if ($quotaHit) { 'QUOTA_OR_API_ERROR' } else { 'HARNESS_ERROR' })
    $tail = ($outTxt.Trim() -replace '\s+', ' ')
    if ($tail.Length -gt 240) { $tail = $tail.Substring(0, 240) }
    $rec.error = $(if ($quotaHit) { "matched: $quotaHit; $tail" } elseif ($tail) { "no usage rows; out=$tail" } else { 'no new usage rows in state.db' })
    $rec.cost = 0
  } else {
    $rec.sessions = $u.sessions
    $rec.session_ids = $u.session_ids
    $rec.driver_reported = ($u.models -join ',')
    $rec.provider_reported = ($u.billing_providers -join ',')
    $rec.billing_base_urls = $u.billing_base_urls
    $rec.input = $u.input
    $rec.output = $u.output
    $rec.cache_read = $u.cache_read
    $rec.cache_write = $u.cache_write
    $rec.reasoning = $u.reasoning
    $rec.total = $u.total
    $rec.turns = $u.api_call_count
    $rec.cost = [double]$u.estimated_cost_usd
    $rec.actual_cost = [double]$u.actual_cost_usd
    $rec.tools = @($u.tools_used)
    $rec.tool_calls = $u.tool_result_count
    $rec.error = $(if ($quotaHit) { "warn: $quotaHit" } else { $null })
    $rec.final = "$outTxt"
    if ($rec.final.Length -gt 6000) { $rec.final = $rec.final.Substring(0, 6000) }
    $tools = @($u.tools_used)
    if ($u.sessions -ne 1) {
      $rec.status = 'HARNESS_ERROR'
      $rec.error = "expected 1 session, saw $($u.sessions): $($u.session_ids -join ',')"
    } elseif ($cell -eq 'glazyr' -and ($tools | Where-Object { $_ -notmatch 'glazyr' }).Count -gt 0) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "non-glazyr tool used: $($tools -join ',')"
    } elseif ($cell -eq 'native' -and ($tools | Where-Object { $_ -match 'glazyr|terminal|web_' }).Count -gt 0) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "non-native tool used: $($tools -join ',')"
    } else {
      $rec.status = 'MEASURED'
    }
  }
  return $rec
}

# Build plan
$plan = @()
if ($Phase -eq 'calibration') {
  $plan += ,@('cal-ocg-a', 'openclaw', 'glazyr', 'A')
  $plan += ,@('cal-ocn-a', 'openclaw', 'native', 'A')
  $plan += ,@('cal-heg-a', 'hermes',   'glazyr', 'A')
  $plan += ,@('cal-hen-a', 'hermes',   'native', 'A')
} else {
  foreach ($task in @('A','B','C')) {
    $tl = $task.ToLower()
    foreach ($run in 1..3) { $plan += ,@("ocg-$tl$run", 'openclaw', 'glazyr', $task) }
    foreach ($run in 1..3) { $plan += ,@("ocn-$tl$run", 'openclaw', 'native', $task) }
    foreach ($run in 1..3) { $plan += ,@("heg-$tl$run", 'hermes',   'glazyr', $task) }
    foreach ($run in 1..3) { $plan += ,@("hen-$tl$run", 'hermes',   'native', $task) }
  }
}

foreach ($item in $plan) {
  $tag = $item[0]; $client = $item[1]; $cell = $item[2]; $task = $item[3]
  if ($TagPrefix -and -not $tag.StartsWith($TagPrefix)) { continue }
  if ($TaskFilter -and $task -ne $TaskFilter.ToUpper()) { continue }
  if ($done.ContainsKey($tag)) { Log "skip $tag (already measured)"; continue }
  $gtPath = Capture-GT $tag $task
  Log "run $tag ($client/$cell/task $task)"
  if ($client -eq 'openclaw') {
    $rec = Run-OC $tag $cell $task $gtPath
  } else {
    $rec = Run-Hermes $tag $cell $task $gtPath
  }
  Append-Record $rec
  if ($rec.total) { $totalTokensSoFar += [int64]$rec.total }
  if ($rec.cost) { $totalCostSoFar += [double]$rec.cost }
  Log "done $tag status=$($rec.status) model=$($rec.driver_reported) total=$($rec.total) turns=$($rec.turns) wall=$($rec.wall)s tools=$($rec.tools -join ',') err=$($rec.error)"
  if ($rec.status -eq 'QUOTA_OR_API_ERROR') {
    Log "STOP: QUOTA_OR_API_ERROR on $tag - $($rec.error)"
    exit 3
  }
}
Log "=== bench-039 end phase=$Phase tagPrefix='$TagPrefix' tokensSoFar=$totalTokensSoFar costSoFar=$totalCostSoFar ==="
