param(
    [Parameter(Mandatory=$true)][ValidateSet("glazyr","playwright")][string]$Arm,
    [Parameter(Mandatory=$true)][ValidateSet("W","A","B","C")][string]$Task,
    [Parameter(Mandatory=$true)][string]$Tag,
    [double]$BudgetCeilingUsd = 5.00,
    [double]$RunMaxBudgetUsd = 0.60,
    [int]$TimeoutSec = 240
)

$ErrorActionPreference = "Stop"

$LabDir = if ($env:GLAZYR_LAB_DIR) { $env:GLAZYR_LAB_DIR } else { $PSScriptRoot }
$RunDir = Join-Path $LabDir "runs-039-claudecode"
$WorkDir = Join-Path $RunDir "workdir"
$PwOutDir = Join-Path $RunDir "pw-output"
$RecordsPath = Join-Path $RunDir "records.jsonl"
$ProxyScript = Join-Path $LabDir "anthropic_meter_proxy.py"
$GtScript = Join-Path $LabDir "fetch_ground_truth.py"

New-Item -ItemType Directory -Force -Path $RunDir | Out-Null
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
New-Item -ItemType Directory -Force -Path $PwOutDir | Out-Null

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# Check cumulative spend guard before launching any paid run
$ExistingSpend = 0.0
if (Test-Path $RecordsPath) {
    Get-Content $RecordsPath -Encoding UTF8 | ForEach-Object {
        if ($_.Trim()) {
            try {
                $r = $_ | ConvertFrom-Json
                if ($r.spend_guard_usd -ne $null) {
                    $ExistingSpend += [double]$r.spend_guard_usd
                }
            } catch {}
        }
    }
}
if ($ExistingSpend -ge $BudgetCeilingUsd) {
    Write-Output "BUDGET_CEILING_REACHED: existing=`$$([math]::Round($ExistingSpend,4)) >= ceiling=`$$BudgetCeilingUsd"
    exit 42
}

# Anthropic-only env setup (API-key mode; clear any competing provider/OAuth vars)
$UserAnthropicKey = [Environment]::GetEnvironmentVariable("ANTHROPIC_API_KEY", "User")
if (-not $UserAnthropicKey) {
    $UserAnthropicKey = $env:ANTHROPIC_API_KEY
}
if (-not $UserAnthropicKey) {
    throw "ANTHROPIC_API_KEY is missing from User env and process env."
}
$env:ANTHROPIC_API_KEY = $UserAnthropicKey
Remove-Item Env:GEMINI_API_KEY -ErrorAction SilentlyContinue
Remove-Item Env:GOOGLE_API_KEY -ErrorAction SilentlyContinue
Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
Remove-Item Env:OPENROUTER_API_KEY -ErrorAction SilentlyContinue
Remove-Item Env:CLAUDE_CODE_OAUTH_TOKEN -ErrorAction SilentlyContinue
Remove-Item Env:CLAUDECODE -ErrorAction SilentlyContinue

# Arm-specific config and prompt
if ($Arm -eq "glazyr") {
    $McpCfg = Join-Path $LabDir "configs\cc-mcp-glazyr.json"
    $AllowedTools = "mcp__glazyr__*"
    $PromptPath = Join-Path $LabDir "tasks\task$Task-glazyr.txt"
} else {
    $McpCfg = Join-Path $LabDir "configs\cc-mcp-playwright.json"
    $AllowedTools = "mcp__playwright__*"
    $PromptPath = Join-Path $LabDir "tasks\task$Task-playwright.txt"
}

if (-not (Test-Path $McpCfg)) { throw "Missing MCP config: $McpCfg" }
if (-not (Test-Path $PromptPath)) { throw "Missing prompt file: $PromptPath" }
$PromptText = [System.IO.File]::ReadAllText($PromptPath, $Utf8NoBom).Trim()

# Capture live ground truth before every run of A, B, C
$GtFile = $null
if ($Task -in @("A","B","C")) {
    $GtFile = Join-Path $RunDir "gt-$Tag.json"
    Write-Output "Capturing ground truth for Task $Task -> $GtFile"
    & python $GtScript $Task $GtFile
    if ($LASTEXITCODE -ne 0) {
        throw "fetch_ground_truth.py failed with exit code $LASTEXITCODE"
    }
}

# Start per-run independent metering proxy
$ProxyOutFile = Join-Path $RunDir "$Tag.proxy.json"
$ProxyReadyFile = Join-Path $RunDir "$Tag.proxy.port"
$ProxyErrFile = Join-Path $RunDir "$Tag.proxy.stderr.txt"
Remove-Item $ProxyOutFile, $ProxyReadyFile, $ProxyErrFile -Force -ErrorAction SilentlyContinue

$ProxyProc = Start-Process -FilePath "python" `
    -ArgumentList @($ProxyScript, "--out", $ProxyOutFile, "--ready-file", $ProxyReadyFile) `
    -PassThru -WindowStyle Hidden -RedirectStandardError $ProxyErrFile

$ReadyDeadline = (Get-Date).AddSeconds(10)
while (-not (Test-Path $ProxyReadyFile) -and (Get-Date) -lt $ReadyDeadline) {
    Start-Sleep -Milliseconds 100
}
if (-not (Test-Path $ProxyReadyFile)) {
    try { Stop-Process -Id $ProxyProc.Id -Force -ErrorAction SilentlyContinue } catch {}
    throw "Metering proxy did not start within 10s. Check $ProxyErrFile"
}
$ProxyPort = ([System.IO.File]::ReadAllText($ProxyReadyFile, $Utf8NoBom)).Trim()
$env:ANTHROPIC_BASE_URL = "http://127.0.0.1:$ProxyPort"

$StdoutFile = Join-Path $RunDir "$Tag.ndjson"
$StderrFile = Join-Path $RunDir "$Tag.stderr.txt"
$PromptTmpFile = Join-Path $RunDir "$Tag.prompt.txt"
[System.IO.File]::WriteAllText($PromptTmpFile, $PromptText, $Utf8NoBom)
Remove-Item $StdoutFile, $StderrFile -Force -ErrorAction SilentlyContinue

# Build claude command args
$ClaudeArgs = @(
    "-p",
    "--bare",
    "--model", "claude-sonnet-5",
    "--output-format", "stream-json",
    "--verbose",
    "--strict-mcp-config",
    "--mcp-config", $McpCfg,
    "--tools", '""',
    "--allowedTools", $AllowedTools,
    "--dangerously-skip-permissions",
    "--disable-slash-commands",
    "--no-chrome",
    "--no-session-persistence",
    "--max-budget-usd", ($RunMaxBudgetUsd.ToString("0.00", [System.Globalization.CultureInfo]::InvariantCulture))
)

$Sw = [System.Diagnostics.Stopwatch]::StartNew()
$TimedOut = $false
$ExitCode = -1

try {
    Write-Output "[$Tag] Launching claude -p (arm=$Arm task=$Task proxy=127.0.0.1:$ProxyPort existing_spend=`$$([math]::Round($ExistingSpend,4)))"
    # Invoke via Start-Process with redirected stdin/stdout/stderr inside empty workdir
    $ClaudeExe = Join-Path $env:APPDATA "npm\node_modules\@anthropic-ai\claude-code\bin\claude.exe"
    if (-not (Test-Path $ClaudeExe)) { $ClaudeExe = (Get-Command claude.cmd).Source }
    $CcProc = Start-Process -FilePath $ClaudeExe `
        -ArgumentList $ClaudeArgs `
        -WorkingDirectory $WorkDir `
        -RedirectStandardInput $PromptTmpFile `
        -RedirectStandardOutput $StdoutFile `
        -RedirectStandardError $StderrFile `
        -PassThru -NoNewWindow

    $Exited = $CcProc.WaitForExit($TimeoutSec * 1000)
    if (-not $Exited) {
        $TimedOut = $true
        try { & taskkill /T /F /PID $CcProc.Id | Out-Null } catch {}
    } else {
        $CcProc.WaitForExit()
        $ExitCode = if ($null -ne $CcProc.ExitCode) { [int]$CcProc.ExitCode } else { 0 }
    }
} finally {
    $Sw.Stop()
    # Cleanly shut down proxy and flush <Tag>.proxy.json
    try {
        Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$ProxyPort/__meter__/shutdown" -TimeoutSec 5 | Out-Null
    } catch {}
    try {
        if (-not $ProxyProc.HasExited) {
            $ProxyProc.WaitForExit(3000) | Out-Null
        }
        if (-not $ProxyProc.HasExited) {
            Stop-Process -Id $ProxyProc.Id -Force -ErrorAction SilentlyContinue
        }
    } catch {}
    Remove-Item Env:ANTHROPIC_BASE_URL -ErrorAction SilentlyContinue
    Remove-Item $ProxyReadyFile -Force -ErrorAction SilentlyContinue
}

$WallSec = [math]::Round($Sw.Elapsed.TotalSeconds, 3)

# Parse NDJSON + proxy JSON + write BOM-free JSONL record using Python for exactness
$ParseOut = @'
import json, pathlib, re, sys, datetime as dt

tag, arm, task, wall_s, exit_code, timed_out = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), int(sys.argv[5]), sys.argv[6].lower() == "true"
run_dir = pathlib.Path(sys.argv[7])
stdout_file = run_dir / f"{tag}.ndjson"
stderr_file = run_dir / f"{tag}.stderr.txt"
proxy_file = run_dir / f"{tag}.proxy.json"
records_path = run_dir / "records.jsonl"
gt_file = run_dir / f"gt-{tag}.json"

QUOTA_RE = re.compile(r"(429|rate[_ ]?limit|credit balance|insufficient|quota|overloaded|billing|incomplete_turn)", re.I)

raw_out = stdout_file.read_text(encoding="utf-8", errors="replace") if stdout_file.exists() else ""
raw_err = stderr_file.read_text(encoding="utf-8", errors="replace") if stderr_file.exists() else ""

init_ev = None
result_ev = None
tools_used = []
assistant_turns = 0
models_from_assistant = []

for line in raw_out.splitlines():
    s = line.strip()
    if not s or not s.startswith("{"):
        continue
    try:
        ev = json.loads(s)
    except json.JSONDecodeError:
        continue
    etype = ev.get("type")
    if etype == "system" and ev.get("subtype") == "init":
        init_ev = ev
    elif etype == "assistant":
        assistant_turns += 1
        msg = ev.get("message") or {}
        if msg.get("model") and msg["model"] not in models_from_assistant:
            models_from_assistant.append(msg["model"])
        for blk in msg.get("content") or []:
            if isinstance(blk, dict) and blk.get("type") == "tool_use":
                tn = blk.get("name")
                if tn and tn not in tools_used:
                    tools_used.append(tn)
    elif etype == "result":
        result_ev = ev

proxy = {}
if proxy_file.exists():
    try:
        proxy = json.loads(proxy_file.read_text(encoding="utf-8"))
    except Exception:
        proxy = {}

# Claude Code usage
cc_usage = (result_ev or {}).get("usage") or {}
cc_in = int(cc_usage.get("input_tokens", 0) or 0)
cc_out = int(cc_usage.get("output_tokens", 0) or 0)
cc_cr = int(cc_usage.get("cache_read_input_tokens", 0) or 0)
cc_cw = int(cc_usage.get("cache_creation_input_tokens", 0) or 0)
cc_total = cc_in + cc_out + cc_cr + cc_cw
cc_cost = float((result_ev or {}).get("total_cost_usd", 0.0) or 0.0)
cc_turns = int((result_ev or {}).get("num_turns", 0) or 0)
cc_duration_ms = (result_ev or {}).get("duration_ms")
cc_subtype = (result_ev or {}).get("subtype")
cc_is_error = bool((result_ev or {}).get("is_error", False))
cc_result_text = (result_ev or {}).get("result") or ""
cc_model_usage = (result_ev or {}).get("modelUsage") or {}

# Proxy usage
p_in = int(proxy.get("input_tokens", 0) or 0)
p_out = int(proxy.get("output_tokens", 0) or 0)
p_cr = int(proxy.get("cache_read_input_tokens", 0) or 0)
p_cw = int(proxy.get("cache_creation_input_tokens", 0) or 0)
p_total = int(proxy.get("total_tokens", 0) or 0)
p_turns = int(proxy.get("api_turns", 0) or 0)

# Exact claude-sonnet-5 list rates verified against Claude Code modelUsage (costBasis=list):
# $2.00 input, $10.00 output, $0.20 cache_read, $2.50 5m cache_write per 1M tokens
proxy_est_cost_5m = (p_in * 2.0 + p_out * 10.0 + p_cr * 0.20 + p_cw * 2.50) / 1_000_000.0
spend_guard = max(cc_cost, proxy_est_cost_5m)

# Status classification (fast-stop rule)
combined_err = "\n".join([raw_err, str(cc_result_text if cc_is_error else ""), json.dumps(proxy.get("errors") or [])])
if proxy.get("quota_or_api_error") or (QUOTA_RE.search(combined_err) and (cc_is_error or cc_subtype != "success" or timed_out or exit_code != 0 or proxy.get("errors"))):
    status = "QUOTA_OR_API_ERROR"
elif timed_out:
    status = "TIMEOUT"
elif result_ev is None or exit_code != 0 or cc_is_error or cc_subtype != "success":
    status = "RUN_ERROR"
else:
    status = "MEASURED"

mcp_servers = (init_ev or {}).get("mcp_servers") or []
init_tools = (init_ev or {}).get("tools") or []
rec = {
    "ts": dt.datetime.now(dt.timezone.utc).isoformat(),
    "tag": tag,
    "client": "claude-code",
    "client_version": (init_ev or {}).get("claude_code_version"),
    "arm": arm,
    "task": task,
    "driver_requested": "claude-sonnet-5",
    "init_model": (init_ev or {}).get("model"),
    "api_key_source": (init_ev or {}).get("apiKeySource"),
    "models_from_assistant": models_from_assistant,
    "cc_model_usage_keys": sorted(list(cc_model_usage.keys())),
    "mcp_servers": mcp_servers,
    "init_tools_count": len(init_tools),
    "init_tools": sorted(init_tools),
    "tools_used": tools_used,
    "status": status,
    "cc_subtype": cc_subtype,
    "cc_is_error": cc_is_error,
    "exit_code": exit_code,
    "timed_out": timed_out,
    "wall_s": wall_s,
    "cc_duration_ms": cc_duration_ms,
    "cc_turns": cc_turns,
    "assistant_events": assistant_turns,
    "cc_input_tokens": cc_in,
    "cc_output_tokens": cc_out,
    "cc_cache_read_tokens": cc_cr,
    "cc_cache_write_tokens": cc_cw,
    "cc_total_tokens": cc_total,
    "cc_cost_usd": round(cc_cost, 6),
    "proxy_api_turns": p_turns,
    "proxy_input_tokens": p_in,
    "proxy_output_tokens": p_out,
    "proxy_cache_read_tokens": p_cr,
    "proxy_cache_write_tokens": p_cw,
    "proxy_total_tokens": p_total,
    "proxy_est_cost_5m_usd": round(proxy_est_cost_5m, 6),
    "spend_guard_usd": round(spend_guard, 6),
    "diff_total_cc_minus_proxy": cc_total - p_total,
    "diff_turns_cc_minus_proxy": cc_turns - p_turns,
    "proxy_has_x_api_key": proxy.get("has_x_api_key"),
    "proxy_has_bearer_auth": proxy.get("has_bearer_auth"),
    "proxy_models_seen": proxy.get("models_seen"),
    "proxy_request_tools_count": proxy.get("request_tools_count"),
    "proxy_request_tools_union": proxy.get("request_tools_union"),
    "proxy_statuses": proxy.get("statuses"),
    "proxy_errors": proxy.get("errors"),
    "proxy_quota_or_api_error": proxy.get("quota_or_api_error"),
    "gt_file": str(gt_file) if gt_file.exists() else None,
    "answer": cc_result_text,
    "stderr_tail": raw_err[-600:],
}

with records_path.open("a", encoding="utf-8", newline="\n") as f:
    f.write(json.dumps(rec, ensure_ascii=False) + "\n")

print(json.dumps({
    "tag": tag,
    "status": status,
    "wall_s": wall_s,
    "cc_turns": cc_turns,
    "proxy_turns": p_turns,
    "cc_total": cc_total,
    "proxy_total": p_total,
    "diff_total": cc_total - p_total,
    "cc_cost_usd": round(cc_cost, 6),
    "proxy_est_5m_usd": round(proxy_est_cost_5m, 6),
    "tools_used": tools_used,
    "api_key_source": rec["api_key_source"],
    "proxy_has_x_api_key": rec["proxy_has_x_api_key"],
    "proxy_has_bearer_auth": rec["proxy_has_bearer_auth"],
    "proxy_models_seen": rec["proxy_models_seen"],
    "proxy_request_tools_count": rec["proxy_request_tools_count"],
    "answer_preview": cc_result_text[:280],
    "errors": rec["proxy_errors"],
}, indent=2, ensure_ascii=False))
if status != "MEASURED":
    sys.exit(3)
'@ | python - $Tag $Arm $Task "$WallSec" "$ExitCode" "$TimedOut" $RunDir

$PyExit = $LASTEXITCODE
if ($PyExit -ne 0) {
    Write-Output "[$Tag] NON-MEASURED EXIT ($PyExit) - FAST STOP (no retries)."
    exit $PyExit
}
