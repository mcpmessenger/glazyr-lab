# Runners — known traps

One adapter per harness. Read your harness's traps before your first run; each one below cost real time in the working lab.

## What's in this directory

- `bench.ps1` — the ecosystem bench (OpenClaw + Hermes arms, Anthropic driver).
- `bench-039.ps1`, `bench-039-claude.ps1`, `bench-039-cc.ps1` — the bench scripts the Lab v1–v3 boards and the 0.4 seed board were produced with.
- `configs/` — per-harness MCP configs: Claude Code (`cc-mcp-*.json`), Codex (`codex-config.toml`), Kilo (`kilo.jsonc`), Pi (`pi-mcp.json`), OpenClaw (`oc-*.json`). Rig-specific values (a WSL distro name, local checkout paths) are replaced with `<PLACEHOLDERS>` — substitute your own. The load-bearing settings are untouched: timeouts, approval modes, and the model pins.

**Roster, not library:** which harnesses get benched is decided by the roster rule in the top-level README (OpenRouter top 10 at board time — pure rank, no name exclusions). This directory is the adapter library the roster draws from.
- `meter/` — the metering code. The token meter is the driver model's router record, never the harness's own summary: `anthropic_meter_proxy.py` (metering proxy) and `hermes_usage*.py` (Hermes usage readers).

The reference runners are Windows PowerShell — that is what the working lab runs on. The fixtures and the Python scoring code are portable.

## Kilo Code CLI
- The MCP timeout is configured in **milliseconds** — 120,000, not 180. A seconds-shaped value silently kills long tool calls.
- Realistic cell cost from Lab v3: ~$1.78.

## Codex CLI (headless)
- Headless runs hang forever on stdin unless stdin is redirected from NUL / closed in the launcher.
- MCP tool calls are refused under a never-approve policy unless the server's config sets its tool-approval mode to approve.
- Realistic cell cost from Lab v3: ~$3.25.

## Pi
- Realistic cell cost from Lab v3: ~$1.14.

## Claude Code
- Headless verification runs need an explicit permission mode that allows MCP tool use, or the runner — not the product under test — fails the cell. Label any such failure as a rig failure in the board, never as a product result.

## All harnesses
- The token meter is the driver model's router record (e.g. OpenRouter), never the harness's own summary.
- Driver habits decide cells as much as the server does: two harnesses on the same stack can differ by an order of magnitude purely in step count. Report step/call counts so that effect stays visible.
- Kill leftover browser processes between cells — a stale browser holding the debug port will wedge the next cell while serving old state as if it were live.
