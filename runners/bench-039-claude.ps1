param(
  [ValidateSet('liveness','calibration','full')]
  [string]$Phase = 'liveness',
  [string]$TaskFilter = '',
  [string]$TagPrefix = '',
  [double]$Ceiling = 6.00
)
$ErrorActionPreference = 'Continue'
$LAB = if ($env:GLAZYR_LAB_DIR) { $env:GLAZYR_LAB_DIR } else { $PSScriptRoot }
$RUNS = "$LAB\runs-039-claude"
$BLOG = "$RUNS\bench-039-claude.log"
$RECFILE = "$RUNS\records.jsonl"
$OCTBIN = "$LAB\openclaw-app\node_modules\.bin\openclaw.cmd"
$HERMES = (Get-Content "$LAB\hermes-exe.txt" -Raw).Trim()
$DB = "$LAB\hermes-home\state.db"
$ERR_LOG = "$LAB\hermes-home\logs\errors.log"
$TIMEOUT = 420
$OC_VERSION = '2026.12.14 (2b74bd8)'
$HE_VERSION = 'Hermes Agent v1.0.6 (2026.9.24)'
$DRIVER_OC = 'anthropic/claude-sonnet-5'
$DRIVER_HE = 'claude-sonnet-5'
$UTF8NoBom = New-Object System.Text.UTF8Encoding($false)

New-Item -ItemType Directory -Force -Path $RUNS | Out-Null

# Ensure minimal liveness prompt file exists
$livePromptPath = "$RUNS\prompt-liveness.txt"
if (-not (Test-Path $livePromptPath)) {
  [System.IO.File]::WriteAllText($livePromptPath, 'Reply with only the single word: OK', $UTF8NoBom)
}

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

$QUOTA_REGEX = '(?i)credit balance|insufficient credit|insufficient funds|billing.*balance|your credit|\b429\b|rate.?limit|too_many_requests|quota|overloaded|authentication_error|invalid x-api-key|api_key_invalid|\b401\b|\b402\b'

function Check-QuotaOrFatal($texts) {
  foreach ($t in $texts) {
    if ($t -and $t -match $QUOTA_REGEX) {
      return $Matches[0]
    }
  }
  return $null
}

function Calc-SonnetListCost($inTok, $outTok, $cwTok, $crTok) {
  return ([double]$inTok * 3.0 + [double]$outTok * 15.0 + [double]$cwTok * 3.75 + [double]$crTok * 0.30) / 1000000.0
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

function Run-OC-Watch($out, $err, $envx, $argArray, $timeoutSec) {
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
      if ($elapsed -gt $timeoutSec) { $timedOut = $true; break }
      if (Test-Path $out) {
        $ok = $false
        try {
          $jj = Get-Content $out -Raw -Encoding UTF8 | ConvertFrom-Json
          if ($jj -and $null -ne $jj.usage) { $ok = $true }
          elseif ($jj -and $jj.error) { $ok = $true }
        } catch {}
        if ($ok) {
          if ($null -eq $graceStart) { $graceStart = $elapsed }
          elseif (($elapsed - $graceStart) -ge 20) { break }
        }
      }
      Start-Sleep -Seconds 3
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

$AKEY = [Environment]::GetEnvironmentVariable('ANTHROPIC_API_KEY', 'User')
if (-not $AKEY) { Log 'FATAL: ANTHROPIC_API_KEY user env var not found'; exit 1 }

# Anthropic-only fence in this process too
[Environment]::SetEnvironmentVariable('GEMINI_API_KEY', $null, 'Process')
[Environment]::SetEnvironmentVariable('GOOGLE_API_KEY', $null, 'Process')
[Environment]::SetEnvironmentVariable('OPENAI_API_KEY', $null, 'Process')
[Environment]::SetEnvironmentVariable('OPENROUTER_API_KEY', $null, 'Process')

# Load prior records & cumulative spend
$done = @{}
$spent = 0.0
$totalTokensSoFar = [int64]0
if (Test-Path $RECFILE) {
  foreach ($line in Get-Content $RECFILE -Encoding UTF8) {
    if (-not $line.Trim()) { continue }
    $r = $line | ConvertFrom-Json
    if ($r.cost) { $spent += [double]$r.cost }
    if ($r.total) { $totalTokensSoFar += [int64]$r.total }
    if ($r.status -eq 'MEASURED') { $done[$r.tag] = $true }
  }
}
Log "bench-039-claude start phase=$Phase taskFilter='$TaskFilter' tagPrefix='$TagPrefix' ceiling=$Ceiling measuredDone=$($done.Count) spentSoFar=$([math]::Round($spent,5)) tokensSoFar=$totalTokensSoFar"

function Capture-GT($tag, $task) {
  if ($task -eq 'L') { return $null }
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
    $env:GEMINI_API_KEY = $null
    $st = (& $HERMES gateway status 2>&1) -join ' '
    if ($st -notmatch '(?i)not running|stopped|no gateway') {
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
  $taskfile = $(if ($task -eq 'L') { $livePromptPath } else { "$LAB\tasks\task$task-$cell.txt" })
  $ocTimeout = $(if ($task -eq 'L') { '60' } else { '360' })
  $watchTimeout = $(if ($task -eq 'L') { 90 } else { $TIMEOUT })
  $out = "$RUNS\$tag.result.json"
  $err = "$RUNS\$tag.stderr.log"
  if (Test-Path $out) { Remove-Item $out -Force }
  if (Test-Path $err) { Remove-Item $err -Force }
  $envx = @{
    'OPENCLAW_STATE_DIR' = "$LAB\oc-state-$cell"
    'ANTHROPIC_API_KEY' = $AKEY
    'GEMINI_API_KEY' = $null
    'GOOGLE_API_KEY' = $null
    'OPENAI_API_KEY' = $null
    'OPENROUTER_API_KEY' = $null
  }
  $args = @('agent','exec','--json','--config',$cfg,'--model',$DRIVER_OC,'--timeout',$ocTimeout,'--message-file',$taskfile)
  $res = Run-OC-Watch $out $err $envx $args $watchTimeout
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

  $errKind = $(if ($j -and $j.error -and $j.error.kind) { "$($j.error.kind)" } else { '' })
  $errMsg = $(if ($j -and $j.error -and $j.error.message) { "$($j.error.message)" } else { '' })
  $quotaHit = Check-QuotaOrFatal @($errMsg, $raw, $errTxt)

  # Capture usage even if run errored so spend tracking is always honest
  if ($j -and $null -ne $j.usage) {
    $rec.driver_reported = $j.model
    $rec.provider_reported = $j.provider
    $rec.session_id = $j.sessionId
    $rec.usage_state = $(if ($j.usage.usageReport) { $j.usage.usageReport.state } else { 'unknown' })
    $rec.input = [int64]($j.usage.input)
    $rec.output = [int64]($j.usage.output)
    $rec.cache_read = [int64]($j.usage.cacheRead)
    $rec.cache_write = [int64]($j.usage.cacheWrite)
    $rec.total = [int64]($j.usage.total)
    $rec.turns = $j.assistantTurns
    $cost = [double]$j.costUsd
    if ($cost -le 0 -and $rec.total -gt 0) {
      $cost = Calc-SonnetListCost $rec.input $rec.output $rec.cache_write $rec.cache_read
      $rec.cost_source = 'computed-list-prices'
    } else {
      $rec.cost_source = 'openclaw-reported'
    }
    $rec.cost = $cost
    $tools = @(); if ($j.toolSummary -and $j.toolSummary.tools) { $tools = @($j.toolSummary.tools) }
    $rec.tools = $tools
    $rec.tool_calls = $(if ($j.toolSummary) { $j.toolSummary.calls } else { $null })
    $rec.tool_failures = $(if ($j.toolSummary) { $j.toolSummary.failures } else { $null })
    $rec.bridge_calls = $j.bridgeCalls
    $rec.code_mode_engaged = $j.codeModeEngaged
    $rec.final = "$($j.final)"
    if ($rec.final.Length -gt 6000) { $rec.final = $rec.final.Substring(0, 6000) }
  } else {
    $rec.cost = 0
  }

  # Runner fix #2: NEVER treat incomplete_turn or 429/quota/credit error as MEASURED
  if ($errKind -eq 'incomplete_turn') {
    $rec.status = 'QUOTA_OR_API_ERROR'
    $rec.error = "incomplete_turn: $errMsg"
  } elseif ($errKind -and $errKind -ne 'cleanup') {
    $rec.status = $(if ($quotaHit) { 'QUOTA_OR_API_ERROR' } else { 'HARNESS_ERROR' })
    $rec.error = "${errKind}: $errMsg"
  } elseif ($res.timedOut) {
    $rec.status = $(if ($quotaHit) { 'QUOTA_OR_API_ERROR' } else { 'HARNESS_ERROR' })
    $rec.error = $(if ($quotaHit) { "timeout (matched: $quotaHit)" } else { 'timeout' })
  } elseif (-not $j -or $null -eq $j.usage) {
    $rec.status = $(if ($quotaHit) { 'QUOTA_OR_API_ERROR' } else { 'HARNESS_ERROR' })
    $rec.error = $(if ($quotaHit) { "matched: $quotaHit; $errMsg" } else { 'no parseable usage in result json' })
  } elseif ($quotaHit -and (-not $rec.final)) {
    $rec.status = 'QUOTA_OR_API_ERROR'
    $rec.error = "matched: $quotaHit"
  } else {
    $rec.error = $(if ($errKind -eq 'cleanup') { "cleanup: $errMsg" } else { $null })
    if ($task -eq 'L') {
      $rec.status = 'MEASURED'
    } else {
      $tools = @($rec.tools)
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
  $errLogSizeBefore = $(if (Test-Path $ERR_LOG) { (Get-Item $ERR_LOG).Length } else { 0 })
  $taskText = $(if ($task -eq 'L') { 'Reply with only the single word: OK' } else { (Get-Content "$LAB\tasks\task$task-$cell.txt" -Raw -Encoding UTF8).Trim() })
  $toolsets = $(if ($cell -eq 'glazyr') { 'mcp-glazyr' } else { 'browser,terminal' })
  $maxTurns = $(if ($task -eq 'L') { '2' } else { '40' })
  $runTimeout = $(if ($task -eq 'L') { 90 } else { $TIMEOUT })
  $out = "$RUNS\$tag.result.txt"
  $err = "$RUNS\$tag.stderr.log"
  if (Test-Path $out) { Remove-Item $out -Force }
  if (Test-Path $err) { Remove-Item $err -Force }
  $envx = @{
    'HERMES_HOME' = "$LAB\hermes-home"
    'ANTHROPIC_API_KEY' = $AKEY
    'GEMINI_API_KEY' = $null
    'GOOGLE_API_KEY' = $null
    'OPENAI_API_KEY' = $null
    'OPENROUTER_API_KEY' = $null
  }
  $args = @('chat','-q',$taskText,'--oneshot','-Q','--yolo','--provider','anthropic','-m',$DRIVER_HE,'-t',$toolsets,'--max-turns',$maxTurns)
  $res = Run-Proc $HERMES $args $out $err $envx $runTimeout
  $rec.wall = $res.wall
  $rec.exit = $res.exit
  $dump = python "$LAB\hermes_usage_039.py" dump $DB $snap 2>"$RUNS\$tag.dump.err"
  $u = $null
  try { $u = ($dump -join "`n") | ConvertFrom-Json } catch {}
  $outTxt = ''; if (Test-Path $out) { $outTxt = Get-Content $out -Raw -Encoding UTF8 }
  $errTxt = ''; if (Test-Path $err) { $errTxt = Get-Content $err -Raw -Encoding UTF8 }
  $errLogDelta = ''
  if (Test-Path $ERR_LOG) {
    $sz = (Get-Item $ERR_LOG).Length
    if ($sz -gt $errLogSizeBefore) {
      $fs = [System.IO.File]::OpenRead($ERR_LOG)
      try {
        $skip = [math]::Max($errLogSizeBefore, $sz - 4096)
        $fs.Seek($skip, [System.IO.SeekOrigin]::Begin) | Out-Null
        $buf = New-Object byte[] ($sz - $skip)
        $fs.Read($buf, 0, $buf.Length) | Out-Null
        $errLogDelta = [System.Text.Encoding]::UTF8.GetString($buf)
      } finally { $fs.Close() }
    }
  }
  $quotaHit = Check-QuotaOrFatal @($outTxt, $errTxt, $errLogDelta)
  $outFailMsg = ($outTxt -match "(?i)didn't answer|temporarily unavailable|credit balance|insufficient credit|rate.?limit|incomplete_turn|too_many_requests|overloaded")

  if ($u -and $u.api_call_count -gt 0) {
    $rec.sessions = $u.sessions
    $rec.session_ids = $u.session_ids
    $rec.driver_reported = ($u.models -join ',')
    $rec.provider_reported = ($u.billing_providers -join ',')
    $rec.billing_base_urls = $u.billing_base_urls
    $rec.input = [int64]$u.input
    $rec.output = [int64]$u.output
    $rec.cache_read = [int64]$u.cache_read
    $rec.cache_write = [int64]$u.cache_write
    $rec.reasoning = [int64]$u.reasoning
    $rec.total = [int64]$u.total
    $rec.turns = $u.api_call_count
    $cost = [double]$u.estimated_cost_usd
    if ($cost -le 0 -and $rec.total -gt 0) {
      $cost = Calc-SonnetListCost $rec.input $rec.output $rec.cache_write $rec.cache_read
      $rec.cost_source = 'computed-list-prices'
    } else {
      $rec.cost_source = 'hermes-estimated'
    }
    $rec.cost = $cost
    $rec.actual_cost = [double]$u.actual_cost_usd
    $rec.tools = @($u.tools_used)
    $rec.tool_calls = $u.tool_result_count
    $rec.final = "$outTxt"
    if ($rec.final.Length -gt 6000) { $rec.final = $rec.final.Substring(0, 6000) }
  } else {
    $rec.cost = 0
  }

  # Runner fix #2: stop immediately on any API/credit/429 failure
  if ($outFailMsg -or ($quotaHit -and (-not $u -or $u.api_call_count -eq 0 -or $res.timedOut))) {
    $rec.status = 'QUOTA_OR_API_ERROR'
    $tail = ($outTxt.Trim() -replace '\s+', ' ')
    if ($tail.Length -gt 240) { $tail = $tail.Substring(0, 240) }
    $rec.error = "matched: $quotaHit; $tail"
  } elseif ($res.timedOut) {
    $rec.status = 'HARNESS_ERROR'
    $rec.error = 'timeout'
  } elseif (-not $u -or $u.api_call_count -eq 0) {
    $rec.status = $(if ($quotaHit) { 'QUOTA_OR_API_ERROR' } else { 'HARNESS_ERROR' })
    $tail = ($outTxt.Trim() -replace '\s+', ' ')
    if ($tail.Length -gt 240) { $tail = $tail.Substring(0, 240) }
    $rec.error = $(if ($tail) { "no usage rows; out=$tail" } else { 'no new usage rows in state.db' })
  } elseif ($u.sessions -ne 1) {
    $rec.status = 'HARNESS_ERROR'
    $rec.error = "expected 1 session, saw $($u.sessions): $($u.session_ids -join ',')"
  } elseif ($task -eq 'L') {
    $rec.status = 'MEASURED'
    $rec.error = $null
  } else {
    $tools = @($u.tools_used)
    $usedGlazyr = ($tools | Where-Object { $_ -match 'glazyr' }).Count -gt 0
    $usedBrowser = ($tools | Where-Object { $_ -match '^browser' }).Count -gt 0
    $usedOther = ($tools | Where-Object { $_ -match '^(terminal|web_search|web_extract)$' }).Count -gt 0
    if ($cell -eq 'glazyr' -and ($usedBrowser -or $usedOther -or -not $usedGlazyr)) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "glazyr arm isolation issue: $($tools -join ',')"
    } elseif ($cell -eq 'native' -and ($usedGlazyr -or $usedOther -or -not $usedBrowser)) {
      $rec.status = 'ISOLATION_VIOLATION'
      $rec.error = "native arm isolation issue: $($tools -join ',')"
    } else {
      $rec.status = 'MEASURED'
      $rec.error = $null
    }
  }
  return $rec
}

# Build plan
$plan = @()
if ($Phase -eq 'liveness') {
  $plan += ,@('live-oc', 'openclaw', 'native', 'L')
  $plan += ,@('live-he', 'hermes',   'native', 'L')
} elseif ($Phase -eq 'calibration') {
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
  if ($spent -ge $Ceiling) {
    Log "STOP: budget ceiling reached ($([math]::Round($spent,5)) >= $Ceiling)"
    exit 4
  }
  $gtPath = Capture-GT $tag $task
  Log "run $tag ($client/$cell/task $task) spentBefore=$([math]::Round($spent,5))"
  if ($client -eq 'openclaw') {
    $rec = Run-OC $tag $cell $task $gtPath
  } else {
    $rec = Run-Hermes $tag $cell $task $gtPath
  }
  Append-Record $rec
  if ($rec.cost) { $spent += [double]$rec.cost }
  if ($rec.total) { $totalTokensSoFar += [int64]$rec.total }
  Log "done $tag status=$($rec.status) model=$($rec.driver_reported) total=$($rec.total) turns=$($rec.turns) cost=$([math]::Round([double]$rec.cost,5)) wall=$($rec.wall)s spent=$([math]::Round($spent,5)) tools=$($rec.tools -join ',') err=$($rec.error)"
  if ($rec.status -eq 'QUOTA_OR_API_ERROR') {
    Log "STOP: QUOTA_OR_API_ERROR on $tag - $($rec.error)"
    exit 3
  }
}
Log "=== bench-039-claude end phase=$Phase taskFilter='$TaskFilter' spent=$([math]::Round($spent,5)) tokens=$totalTokensSoFar ==="
