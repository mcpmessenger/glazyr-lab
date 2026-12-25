# Seed board — Glazyr 0.4.0 vs 0.3.9 vs Playwright MCP

- Fixture version: v1 (A: HN, B: Wikipedia games table, C: MDN Array.prototype.at)
- Dates: Dec 20–21, 2026
- Driver model: via OpenRouter (independent meter — not the harness's own count)
- Runs: median of 3 per cell, unless noted. Every answer correct in every run below.
- Source: the Dec 20–21 verification batteries for the Glazyr 0.4.0 release.

## Medians, tokens per completed task

| Harness | Task | Glazyr 0.3.9 | Glazyr 0.4.0 | Playwright MCP |
|---|---|---:|---:|---:|
| Codex | A | 410,538 | 82,713 | 186,152 |
| Codex | B | 1,457,742 | 40,403 | 107,548 |
| Codex | C | 104,359 | 158,154 | 367,592 |
| Kilo Code | B | 62,139 | 53,811 | — |
| Kilo Code | C | 116,782 | 173,469 | — |
| Pi | A | 26,161 | 32,805 | — |
| Pi | B | 25,644 | 14,152 | — |
| Pi | C | 63,606 | 59,683 | — |

## Disclosed regressions (0.4.0 vs 0.3.9)

- Codex C: +52% (104,359 → 158,154)
- Kilo Code C: +49% (116,782 → 173,469)
- Pi A: +25% (26,161 → 32,805)

All three still beat Playwright MCP where a head-to-head exists (Codex C: 158,154 vs 367,592), and every answer was correct. Post-run trace analysis attributed the cost to driver step count / path length, not to a server re-read — the traces are the receipts for that claim, and reproducing or refuting it is exactly what this repo is for.

## Separate study — cleared Mieruka totals (do not mix with the board above)

Different pin, different protocol, kept separate on purpose:

- Pin: Glazyr 0.3.3
- Totals: Glazyr 52,790 / Playwright MCP 312,403 / raw CDP 3,885,586 (5.9× / 74×)
- Disclosure that always travels with these totals: in edition 2026-12-03-hosted-3, scenario S3 on Glazyr failed. Never cite the totals without the pin and the study name.
