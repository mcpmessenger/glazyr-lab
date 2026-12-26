# Board #1 — the OpenRouter top 10, four fixtures, three stacks

- Fixture version: v1 (A: Hacker News top story, B: Wikipedia best-selling games, C: MDN Array.prototype.at, D: httpbin order form)
- Date: Dec 26, 2026
- Driver model: DeepSeek V4 Flash (`deepseek/deepseek-v4-flash`) via OpenRouter for every cell
- Metering: OpenRouter key/router record (usage deltas reconciled to the key record; harness event-stream usage cross-checked) — never the harness's own cost estimate
- Runs: median of 3 per cell; medians are over correct runs only; pass counts shown where < 3/3
- Stacks: Glazyr 0.4.0 (MCP), Playwright MCP 0.0.88, native (built-in tools only, per-harness definition)
- Total OpenRouter spend for the board: $0.75 (204 runs); $0.84 including the wiring smoke

## Roster disclosure

Roster = OpenRouter Apps & Agents top 10, snapshotted 2026-12-26T08:19–08:21Z from the rankings page (usage data through Dec 25, 2026), cross-checked against the rankings API day array. Pure rank, no exclusions.

| Rank | App (24h tokens) | Benched? |
|---:|---|---|
| 1 | Hermes Agent (1.76T) | yes |
| 2 | pi (1.62T) | yes |
| 3 | Claude Code (1.44T) | yes |
| 4 | Codex (813B) | yes |
| 5 | Kilo Code (764B) | yes |
| 6 | DeepSeek Harness (514B) | no — no adapter in the rig |
| 7 | Strix (428B) | no — no adapter in the rig |
| 8 | omp (255B) | no — no adapter in the rig |
| 9 | OpenClaw (240B) | yes |
| 10 | Perplexity AI (206B) | no — hosted product, no local harness adapter |

## Medians, tokens per correctly completed task

Harnesses are ordered by mean Glazyr tokens across the four fixtures, cheapest first.

### Fixture A — Hacker News top story

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 39,758 | 88,926 | 302,894 |
| Hermes Agent | 65,226 | 324,796 (1/3) | 54,756 |
| OpenClaw | 48,704 | 83,142 | 74,385 |
| Codex | 90,900 | 81,451 | not runnable † |
| Claude Code | 103,327 | 264,075 | 56,271 (1/3) |
| Kilo Code | 147,396 | 362,046 (2/3) | 138,202 |

### Fixture B — best-selling video games

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 20,610 | 73,312 | 103,467 |
| Hermes Agent | 21,092 (2/3) | 321,566 | 28,685 |
| OpenClaw | 24,332 | 83,414 | 45,392 |
| Codex | 41,491 | 125,196 | not runnable † |
| Claude Code | 61,706 | 149,520 (2/3) | 42,289 |
| Kilo Code | 37,127 | 145,708 | 47,367 |

### Fixture C — MDN Array.prototype.at

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 33,545 | 79,214 | 42,255 |
| Hermes Agent | no valid runs ‡ | no valid runs ‡ | 119,038 (2/3) |
| OpenClaw | 42,710 | 86,378 | 122,102 |
| Codex | 85,567 | 113,424 | not runnable † |
| Claude Code | 107,412 (2/3) | 292,829 | 56,911 (2/3) |
| Kilo Code | 198,638 | 177,798 | 76,062 (2/3) |

### Fixture D — httpbin order form

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 51,322 | 117,134 | 7,688 |
| Hermes Agent | 39,641 (2/3) | 75,079 | 106,660 |
| OpenClaw | 81,859 | 109,903 | 323,545 |
| Codex | 113,735 | 137,189 | not runnable † |
| Claude Code | 153,246 | 203,514 | 74,256 |
| Kilo Code | 136,379 | 222,215 | 102,758 |

† Codex native is not runnable through the metered route: Codex's hosted web-search tool is never served via the OpenRouter custom-provider route (pilot: 9 attempts, 3 configs, 0 tool calls), so no native Codex cell exists. Recorded as a route limitation, never as a number.

‡ Hermes Agent on Fixture C produced no valid run on either MCP stack: in all six runs the driver emitted text shaped like tool calls (or answered from memory) instead of invoking the tools. Invalid under the board's validity rule (an MCP-arm run must fire at least one stack tool call); the runs are in the CSV with their token counts.

## Where Glazyr lost (published, per the Lab's rules)

- Codex, Fixture A: Playwright MCP 81,451 vs Glazyr 90,900 (0.90×).
- Kilo Code, Fixture C: Playwright MCP 177,798 vs Glazyr 198,638 (0.90×).
- Native beat Glazyr in several cells where a shell or built-in fetcher is enough (cheapest cell on the board: Pi native on Fixture D — a curl POST — at 7,688).

Per-run tokens, tool-call counts, and pass counts for every cell: `board-1.csv`. Method, rig failures, and grading notes: `board-1-report.md`.
