# Board #1 — report

**Run:** Dec 26, 2026, 02:50–04:52 CT, on the Glazyr Lab rig (Will's PC).
**Board:** 6 harnesses × 4 fixtures (v1) × 3 stacks, median of 3 runs per cell, driver DeepSeek V4 Flash via OpenRouter for every cell.
**Result:** 204 runs executed, 186 passed, **total OpenRouter spend $0.75** for the board itself ($0.84 including the wiring smoke) — against the pilot's ≈$2 extrapolation (range $1.65–$2.22) and a $5.00 hard cap. Full table: `board-1.md` / `board-1.csv`.

## Headline findings

1. **Glazyr won 21 of the 23 head-to-head cells against Playwright MCP.** Per-harness Playwright:Glazyr cost ratios (geometric mean across fixtures): Hermes 5.24×, Pi 2.56×, Claude Code 2.18×, OpenClaw 2.00×, Kilo Code 1.94×, Codex 1.44×. The pilot's pattern held at board scale: with a budget driver, the verbose stack's step count is what costs money, and Glazyr's medians stayed in the same band as its Sonnet-driven seed numbers (Codex B: 41,491 vs seed 40,403).
2. **The two Glazyr losses are published, not buried.** Codex on Fixture A (Playwright 81,451 vs Glazyr 90,900) and Kilo Code on Fixture C (Playwright 177,798 vs Glazyr 198,638). Both are 0.90× — inside run-to-run noise for single cells, but they are on the board as losses.
3. **The harness matters as much as the stack.** Pi and OpenClaw passed 36/36 runs; Codex 24/24 (native not runnable); Kilo 34/36; Claude Code 31/36; Hermes 25/36. The cheapest cell on the board is Pi × Glazyr on B (20,610); the most expensive passing cell is Kilo × Playwright on A (362,046). Same driver, same fixtures — a 17× spread driven by harness behavior.
4. **Native is a real third column, not a strawman.** Where a built-in fetcher or a shell suffices, native wins outright: Pi native took Fixture D at 7,688 tokens — a `curl` POST to httpbin, verified in the event stream — 6.7× cheaper than the best browser-stack cell. But native is also the most erratic column (Pi native on A: 302,894; OpenClaw native on D: 323,545), and one harness's native arm doesn't exist through this route at all (Codex, below).

## Rig failures and not-runnable cells (labeled, never counted as results)

- **Codex × native — not runnable (all 4 fixtures).** Codex's hosted web-search tool is never served through the OpenRouter custom-provider route; with no MCP attached it answers from memory. Established in the pilot (9 attempts, 3 configs, 0 tool calls); carried into this board as a recorded route limitation, not re-investigated and never assigned a number.
- **Hermes × Fixture C, both MCP stacks — no valid runs.** In all six runs the driver emitted text *shaped like* tool calls (`<function>glazyr_fetch…>`, a fenced `tool_calls` JSON block, even a fabricated `<function result>` claiming a successful fetch) or answered from memory, instead of invoking the tools. One run stated it did not have Playwright tools available and answered from training data. Under the board's validity rule (an MCP-arm run must fire ≥1 stack tool call), all six are invalid; their token counts (1,171–2,906) are in the CSV and no median exists. The same failure mode took single runs out of Hermes A-playwright (2 of 3), B-glazyr (1 of 3), and D-glazyr (1 of 3). This is a driver×harness interaction — DeepSeek V4 Flash emitting pseudo-tool-calls inside Hermes' tool-discovery indirection — not a stack result, and it is reported as such.
- **Claude Code route — rig fix during smoke (disclosed).** CC initially failed every call with OpenRouter's "provider.only permits only: anthropic" 400. Root cause, isolated by capture-proxy: with Will's logged-in `~/.claude`, CC presents its Anthropic OAuth identity and OpenRouter pins the provider to Anthropic. A clean `CLAUDE_CONFIG_DIR` + `ANTHROPIC_AUTH_TOKEN` routes correctly. Two side effects during diagnosis: one CC run looped into an unrelated hallucinated task (45 tool calls, ~2.27M tokens incl. cache reads, ≈$0.05) before the tool-call runaway guard was added; both incidents are inside the $0.84 smoke-inclusive total.
- **Hermes × Playwright wiring — rig fix during smoke (disclosed).** The generated Hermes Playwright config passed `node` twice (`command: node`, args starting with `"node"`), so the server never started and the smoke run hallucinated markup. Fixed before the board ran; the board's Hermes × Playwright cells are real (except the Fixture C validity failures above, which are the separate pseudo-tool-call mode).
- **OpenClaw exit codes.** OC runs end with exit=1 because the runner kills the process tree once the result JSON lands (the bench.ps1 pattern). Results were read from the result JSON + usage record; no OC run was lost to this.

## Grading notes (locked keys, disclosed judgment calls)

- **Fixture A ground truth churns.** HN's API `kids[0]` changed between the pre-cell and post-cell snapshots in 4 of 18 cells (three different "first comments" appeared across the afternoon: hn_submit, NetOpWibby, Lithuanian). Per the registered bracketing rule, A was graded against either bracketing snapshot (title, points ±15%/±10, comment text). One correction to the registered plan, disclosed: an early grader draft also required the first comment's *author*, which the frozen task text does not ask for; grading follows the frozen task (title, points, comment text). Remaining A failures are genuine: two Claude Code native runs paraphrased the first comment instead of reporting its text; one Kilo Playwright run quoted a comment that matched neither bracket.
- **Two correct-in-substance answers failed the literal key, and the grades stand.** Claude Code × B × Playwright run 3 answered in Chinese with sales in 亿 units (5.2亿 = 520M) and the publisher as "多个" (Various); Claude Code × C × Glazyr run 2 answered in Chinese and missed the key's English "negative" wording. The frozen key is the key (SCORING.md rule 3) — both are recorded as fails, and the substance is disclosed here rather than silently re-graded.
- **Fixture B's frozen key still matches the live page** (Tetris 520 / Minecraft 425 / GTA V 235 / Various) in every cell's ground-truth snapshot; Fixture C's key likewise. No fixture was retuned.
- One Kilo C native run failed the C semantics check on phrasing ("count back from the last item" vs the key's expected phrasing family) — recorded as graded; two other C fails (CC native, Hermes native) never produced the requested `at(index)` syntax line at all, which the task explicitly asks for.

## Spend reconciliation

- OpenRouter key usage at board baseline: $10.711974. At BOARD1_DONE: $11.552730. **Total operation: $0.8408.**
- Of that: wiring smoke + rig diagnosis $0.0916; the 204 board runs **$0.7492**.
- 22,712,215 tokens consumed across all board runs (passing, failing, and invalid).
- Pilot extrapolation for the full bench was ≈$2 (range $1.65–$2.22). Actual came in at ~37% of the point estimate: the pilot's per-cell average was inflated by its own failed/retry runs, and several harnesses (Hermes native, Pi native) run far cheaper than the pilot's two-harness average suggested. The $5.00 cap was never approached; no cell was cut for budget. Zero runaways in the board proper (the 2M-token guard and the 80-tool-call guard never fired during the series).

## Roster

OpenRouter Apps & Agents top 10, snapshotted 2026-12-26T08:19–08:21Z (usage through Dec 25): 1 Hermes Agent (1.76T), 2 pi (1.62T), 3 Claude Code (1.44T), 4 Codex (813B), 5 Kilo Code (764B), 6 DeepSeek Harness (514B), 7 Strix (428B), 8 omp (255B), 9 OpenClaw (240B), 10 Perplexity AI (206B). Benched: the six with rig adapters (Hermes, pi, Claude Code, Codex, Kilo Code, OpenClaw). Not benched: DeepSeek Harness, Strix, omp (no adapter in the rig — not silently invented), Perplexity AI (hosted product; no local harness to bench).

## Method in one paragraph

Frozen fixtures v1 and locked answer keys; ground truth re-fetched per cell (A bracketed pre/post); median of 3 runs, medians computed over correct runs only; a run counts only if the stack's tools actually fired (MCP arms) or built-in browsing is evidenced (native arms); tokens from the OpenRouter router record, cross-checked against harness event streams; leftover browser processes killed between cells; nothing published.
