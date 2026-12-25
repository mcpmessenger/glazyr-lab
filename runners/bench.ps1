param([string]$TagPrefix = '')
$ErrorActionPreference = 'Continue'
$LAB = if ($env:GLAZYR_LAB_DIR) { $env:GLAZYR_LAB_DIR } else { $PSScriptRoot }
$RUNS = "$LAB\runs"
$BLOG = "$LAB\bench.log"
$CEILING = 4.00
$OCTBIN = "$LAB\openclaw-app\node_modules\.bin\openclaw.cmd"
$HERMES = (Get-Content "$LAB\hermes-exe.txt" -Raw).Trim()
$DB = "$LAB\hermes-home\state.db"
$TIMEOUT = 1250

function Log($m){ "$(Get-Date -Format o) $m" | Out-File -FilePath $BLOG -Append -Encoding utf8; Write-Host $m }
function Quote-Arg($a){ if ($a -match '[\s"]') { '"' + ($a -replace '"','\"') + '"' } else { $a } }

function Run-Proc($file, $argArray, $outFile, $errFile, $envExtra, $timeoutSec) {
  $saved = @{}
  foreach ($k in $envExtra.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process'); [Environment]::SetEnvironmentVariable($k, $envExtra[$k], 'Process') }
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
    if (-not $finished) { try { $p.Kill() } catch {}; $p.WaitForExit(10000) | Out-Null }
    $sw.Stop()
    return @{ exit = $(if ($finished) { $p.ExitCode } else { -999 }); wall = [math]::Round($sw.Elapsed.TotalSeconds, 1); timedOut = (-not $finished) }
  } finally {
    foreach ($k in $envExtra.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process') }
  }
}


function Run-OC-Watch($out, $err, $envx, $argArray) {
  $saved = @{}
  foreach ($k in $envx.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k, 'Process'); [Environment]::SetEnvironmentVariable($k, $envx[$k], 'Process') }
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
        try { $jj = Get-Content $out -Raw | ConvertFrom-Json; if ($jj -and $null -ne $jj.usage) { $ok = $true } } catch {}
        if ($ok) {
          if ($null -eq $graceStart) { $graceStart = $elapsed }
          elseif (($elapsed - $graceStart) -ge 20) { break }
        }
      }
      Start-Sleep -Seconds 5
    }
    if (-not $p.HasExited) { try { taskkill /PID $p.Id /T /F | Out-Null } catch {}; try { $p.WaitForExit(15000) | Out-Null } catch {} }
    $sw.Stop()
    return @{ exit = $exitCode; wall = [math]::Round($sw.Elapsed.TotalSeconds, 1); timedOut = $timedOut }
  } finally {
    foreach ($k in $envx.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k], 'Process') }
  }
}

$APIKEY = [Environment]::GetEnvironmentVariable('ANTHROPIC_API_KEY','User')
if (-not $APIKEY) { Log 'FATAL: ANTHROPIC_API_KEY user env var not found'; exit 1 }

# ---------- load prior records ----------
$recFile = "$RUNS\records.jsonl"
$done = @{}
$spent = 0.0
if (Test-Path $recFile) {
  foreach ($line in Get-Content $recFile) {
    if (-not $line.Trim()) { continue }
    $r = $line | ConvertFrom-Json
    $spent += [double]$r.cost
    if ($r.status -eq 'MEASURED') { $done[$r.tag] = $true }
  }
}
Log "bench start: spent so far = $spent, measured runs already done = $($done.Count)"

function Append-Record($rec) {
  ($rec | ConvertTo-Json -Depth 6 -Compress) | Out-File -FilePath $recFile -Append -Encoding utf8
}

function Check-Credit($texts) {
  foreach ($t in $texts) {
    if ($t -and $t -match '(?i)credit balance|insufficient credit|insufficient funds|billing.*balance|your credit') { return $true }
  }
  return $false
}

# ---------- OpenClaw run ----------
function Run-OC($tag, $cell, $task) {
  $cfg = "$LAB\configs\oc-$cell-pc.json"
  $taskfile = "$LAB\tasks\task$task-$cell.txt"
  $out = "$RUNS\$tag.result.json"; $err = "$RUNS\$tag.stderr.log"
  $envx = @{ 'OPENCLAW_STATE_DIR' = "$LAB\oc-state-$cell"; 'ANTHROPIC_API_KEY' = $APIKEY }
  $args = @('agent','exec','--json','--config',$cfg,'--model','anthropic/claude-sonnet-5','--timeout','1100','--message-file',$taskfile)
  $res = Run-OC-Watch $out $err $envx $args
  $rec = [ordered]@{ tag=$tag; client='openclaw'; cell=$cell; task=$task; wall=$res.wall; exit=$res.exit }
  $raw = ''; if (Test-Path $out) { $raw = Get-Content $out -Raw }
  $errTxt = ''; if (Test-Path $err) { $errTxt = Get-Content $err -Raw }
  $j = $null
  try { $j = $raw | ConvertFrom-Json } catch {}
  if ($res.timedOut) {
    $rec.status = 'HARNESS_ERROR'; $rec.note = 'timeout'; $rec.cost = 0
  } elseif (-not $j -or $null -eq $j.usage) {
    $rec.status = $(if (Check-Credit @($raw, $errTxt)) { 'CREDIT_ERROR' } else { 'HARNESS_ERROR' })
    $rec.note = 'no parseable usage in result json'; $rec.cost = 0
  } else {
    $tools = @(); if ($j.toolSummary -and $j.toolSummary.tools) { $tools = @($j.toolSummary.tools) }
    $rec.input = $j.usage.input; $rec.output = $j.usage.output
    $rec.cache_write = $j.usage.cacheWrite; $rec.cache_read = $j.usage.cacheRead
    $rec.total = $j.usage.total; $rec.cost = [double]$j.costUsd
    $rec.turns = $j.assistantTurns; $rec.tools = $tools
    $rec.final = "$($j.final)"; if ($rec.final.Length -gt 4000) { $rec.final = $rec.final.Substring(0, 4000) }
    if ($cell -eq 'glazyr' -and ($tools | Where-Object { $_ -match '^(browser|web_fetch|web_search)$' }).Count -gt 0) {
      $rec.status = 'HARNESS_ERROR'; $rec.note = "isolation breach: non-glazyr browsing tools used: $($tools -join ',')"
    } elseif ($cell -eq 'native' -and ($tools | Where-Object { $_ -match 'web_fetch|web_search|glazyr' }).Count -gt 0) {
      $rec.status = 'HARNESS_ERROR'; $rec.note = "invalid native run: fallback tools used: $($tools -join ',')"
    } else {
      $rec.status = 'MEASURED'
    }
  }
  return $rec
}

# ---------- Hermes run ----------
function Run-Hermes($tag, $cell, $task) {
  Copy-Item "$LAB\configs\hermes-config-$cell.yaml" "$LAB\hermes-home\config.yaml" -Force
  $cfgTxt = Get-Content "$LAB\hermes-home\config.yaml" -Raw
  $hasGlazyr = $cfgTxt -match '@glazyr/mcp'
  $rec = [ordered]@{ tag=$tag; client='hermes'; cell=$cell; task=$task }
  if (($cell -eq 'glazyr' -and -not $hasGlazyr) -or ($cell -eq 'native' -and $hasGlazyr)) {
    $rec.status = 'HARNESS_ERROR'; $rec.note = 'config isolation check failed'; $rec.cost = 0; $rec.wall = 0
    return $rec
  }
  $snap = "$RUNS\$tag.snap.json"
  python "$LAB\hermes_usage.py" snapshot $DB $snap *> "$RUNS\$tag.snap.log"
  $taskText = (Get-Content "$LAB\tasks\task$task-$cell.txt" -Raw).Trim()
  $toolsets = $(if ($cell -eq 'glazyr') { 'mcp-glazyr' } else { 'browser,terminal' })
  $out = "$RUNS\$tag.result.txt"; $err = "$RUNS\$tag.stderr.log"
  $envx = @{ 'HERMES_HOME' = "$LAB\hermes-home"; 'ANTHROPIC_API_KEY' = $APIKEY }
  $args = @('chat','-q',$taskText,'--oneshot','-Q','--yolo','--provider','anthropic','-m','claude-sonnet-5','-t',$toolsets,'--max-turns','40')
  $res = Run-Proc $HERMES $args $out $err $envx $TIMEOUT
  $rec.wall = $res.wall; $rec.exit = $res.exit
  $dump = python "$LAB\hermes_usage.py" dump $DB $snap 2>"$RUNS\$tag.dump.err"
  $u = $null
  try { $u = ($dump -join "`n") | ConvertFrom-Json } catch {}
  $outTxt = ''; if (Test-Path $out) { $outTxt = Get-Content $out -Raw }
  $errTxt = ''; if (Test-Path $err) { $errTxt = Get-Content $err -Raw }
  if ($res.timedOut) {
    $rec.status = 'HARNESS_ERROR'; $rec.note = 'timeout'; $rec.cost = 0
  } elseif (-not $u -or $u.api_call_count -eq 0) {
    $rec.status = $(if (Check-Credit @($outTxt, $errTxt)) { 'CREDIT_ERROR' } else { 'HARNESS_ERROR' })
    $rec.note = 'no new usage rows in state.db'; $rec.cost = 0
  } else {
    $rec.input = $u.input; $rec.output = $u.output
    $rec.cache_write = $u.cache_write; $rec.cache_read = $u.cache_read
    $rec.reasoning = $u.reasoning; $rec.total = $u.total
    $rec.turns = $u.api_call_count
    $cost = [double]$u.estimated_cost_usd
    if ($cost -le 0 -and $u.total -gt 0) {
      $cost = ($u.input*3 + $u.output*15 + $u.cache_write*3.75 + $u.cache_read*0.30) / 1000000.0
      $rec.cost_source = 'computed-list-prices'
    } else { $rec.cost_source = 'hermes-estimated' }
    $rec.cost = $cost
    $rec.final = "$outTxt"; if ($rec.final.Length -gt 4000) { $rec.final = $rec.final.Substring(0, 4000) }
    $rec.status = 'MEASURED'
  }
  return $rec
}

# ---------- plan ----------
$plan = @()
foreach ($task in @('B','C')) {
  foreach ($run in 1..3) { $plan += ,@("ocg-$($task.ToLower())$run", 'openclaw', 'glazyr', $task) }
  foreach ($run in 1..3) { $plan += ,@("ocn-$($task.ToLower())$run", 'openclaw', 'native', $task) }
  foreach ($run in 1..3) { $plan += ,@("heg-$($task.ToLower())$run", 'hermes', 'glazyr', $task) }
  foreach ($run in 1..3) { $plan += ,@("hen-$($task.ToLower())$run", 'hermes', 'native', $task) }
}
# Task B cells all before Task C (plan built per task loop above)

foreach ($item in $plan) {
  $tag = $item[0]; $client = $item[1]; $cell = $item[2]; $task = $item[3]
  if ($TagPrefix -and -not $tag.StartsWith($TagPrefix)) { continue }
  if ($done.ContainsKey($tag)) { Log "skip $tag (already measured)"; continue }
  if ($spent -ge $CEILING) { Log "STOP: spend ceiling reached ($spent)"; break }
  Log "run $tag ($client/$cell/task $task) - spent before: $spent"
  if ($client -eq 'openclaw') { $rec = Run-OC $tag $cell $task } else { $rec = Run-Hermes $tag $cell $task }
  Append-Record $rec
  $spent += [double]$rec.cost
  Log "done $tag status=$($rec.status) total=$($rec.total) cost=$($rec.cost) wall=$($rec.wall) spent=$spent"
  if ($rec.status -ne 'MEASURED') { Log "STOP: $($rec.status) on $tag - $($rec.note)"; break }
}
Log "=== bench end: spent=$spent ==="
"done $(Get-Date -Format o) spent=$spent" | Out-File "$LAB\BENCH_DONE.txt" -Encoding utf8
