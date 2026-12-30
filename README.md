# Glazyr Lab

Computers don't have eyes.

Glazyr Lab is the open benchmark rig behind Glazyr's published numbers. It measures what a browser task actually costs an agent — **tokens per correctly completed task**, across real agent harnesses — so anyone can reproduce, challenge, or extend the results on their own machine and their own keys.

This is not a hosted bench. There is no server, no account, and no telemetry. You run it locally, the meter is your own model-router key, and the receipts are yours.

## The roster

The lab benches whoever is actually being used. The harness roster for any board is the **OpenRouter top 10 on the day the board's runs start** — a living list, not a fixed one. Every board snapshots its roster (the ranking, the date, and the ten names) into its disclosure, so a board is always reproducible against its own roster even after the ranking moves.

Adapters in `runners/` are the library the roster draws from; a harness being in the library does not put it on a board, and a harness can leave the roster without leaving the library. Hermes Agent — the top of the ranking — benches through the standard adapter in `runners/`; its old rig-specific application config is not shipped (it was a full app installation, not a lab artifact).

As each roster harness is proven out — benched across all stacks under test, board published — it gets a public write-up. The boards and the write-ups are the same event.

## What it measures

Four frozen tasks, run in each roster harness against each browser stack under test:

| Fixture | Task |
|---|---|
| A | Hacker News — report the top story and its first comment |
| B | Wikipedia — the best-selling video games table |
| C | MDN — what `Array.prototype.at()` returns, from the reference page |
| D | httpbin — fill the test order form and report the confirmation |

Scoring reports **both** calls and tokens, median of 3 runs, and grades correctness against locked answer keys. A stack that trades calls for tokens (or the reverse) shows up in the numbers. See `scoring/SCORING.md`.

## Boards

- **Board #1 — Dec 26, 2026 (current board):** the OpenRouter top-10 roster snapshotted at board time, four fixtures, three stacks (Glazyr 0.4.0 / Playwright MCP / native), DeepSeek V4 Flash driving every cell, median of 3, 204 runs. Glazyr won 21 of its 23 head-to-head cells against Playwright MCP; the two losses are on the board, published as losses. Board: [`results/board-1.md`](results/board-1.md) · Data: [`results/board-1.csv`](results/board-1.csv) · Report: [`results/board-1-report.md`](results/board-1-report.md)
- **v2 addendum - Dec 26, 2026:** Fixture E (a real messy recipe page; key frozen before the runs, verified byte-identical after), the Fixture I controlled arm (a practice site), and the first Cloudflare reachability probe, run with Board #1's six harnesses and three stacks. Glazyr won 4 of 5 Fixture E head-to-heads against Playwright MCP and lost the controlled arm 5 of 6 - both published. Addendum: [`results/v2-addendum.md`](results/v2-addendum.md) · Data: [`results/v2.csv`](results/v2.csv) · Report: [`results/v2-report.md`](results/v2-report.md) · Fixture I drill-down (Dec 27): [`results/v2-fixture-i-drilldown.md`](results/v2-fixture-i-drilldown.md)
- **Seed board:** the verified board that motivated this repo — see below.

## Lab Verified

The Lab's paid run. We run **your** harness or browser stack — your version, your config — on the frozen fixtures above, under the identical method as Board #1 (median of 3, tokens metered from the OpenRouter router record, graded against the locked keys), and publish your cell row on the next board marked **Lab Verified**, with the run date and version. You also get the full per-run CSV and a verification receipt (method, metering source, ground-truth snapshots, any invalid or rig-failure annotations).

Results publish as measured — good or bad. A rig failure is labeled a rig failure, never a score, and no number is ever published without a real metered run. You see your data before it posts and may withdraw before publication, but not edit it.

- **Founding price: $299 per run** (one version of one harness/stack, all four fixtures) — first two runs only, then **$499**.
- **Turnaround:** 5 business days from payment and receiving your config.
- **Book:** [Book a Lab Verified run](https://buy.stripe.com/bJe5kw8N76EOcLg47y7Vm03) — Stripe checkout, founding price $299 (details on the [boards page](https://glazyr.com/lab#lab-verified)).

## Seed results

`results/` ships with the verified board that motivated this repo:

- **0.4.0 vs 0.3.9 vs Playwright MCP** — Dec 20–21, 2026, medians, every answer correct. The red cells are in there too: three task/harness combinations got *slower* in 0.4.0, and they are disclosed, not hidden.
- **Cleared Mieruka totals (0.3.3 pin, separate study):** Glazyr 52,790 / Playwright MCP 312,403 / raw CDP 3,885,586 tokens.

Every result file carries the mandatory disclosure: harness + version, driver model, fixture version, date, and run count. No disclosure fields, no listing.

## Running it

1. Pick a harness adapter in `runners/` and read its known-traps note first — they are real and they will bite.
2. Point the harness at the browser stack you want to measure.
3. Run each fixture 3 times. Expect roughly **$1–$3.50 per harness cell** on your own router key, depending on the harness.
4. Score with the rules in `scoring/`, and file your board using the disclosure template in `results/TEMPLATE.md`.

The runner code and verbatim fixture prompts in this repo were extracted from the working lab rig and scrubbed against the never-include list in `EXTRACTION-CHECKLIST.md` — no keys, no machine paths, no third-party traces. Keys are read from environment variables only; set `OPENROUTER_API_KEY` (and your harness's own key) before running.

## What is not in here, by design

- No API keys, ever. Keys live only on the runner's machine.
- No machine-specific paths or lab configuration beyond a generic setup doc.
- No traces from anyone's local Glazyr installs, and no client or audit task data.

## Status

Pre-release, Dec 22, 2026. Seed data is verified; runner code and fixtures are extracted and scrubbed; the bench scripts parse clean and the Python scoring code compiles. Remaining before public release: an independent read-through of the tree, and a first full cell run from a clean checkout.
