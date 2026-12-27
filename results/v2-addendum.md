# v2 addendum — Fixture E (the messy site), Fixture I (controlled arm), and the reachability probe

- Fixture version: v2 (E: Pinch of Yum recipe page; I: the-internet.herokuapp.com controlled arm, a practice site)
- Date: Dec 26, 2026
- Driver model: DeepSeek V4 Flash (`deepseek/deepseek-v4-flash`) via OpenRouter for every cell
- Metering: OpenRouter key/router record (usage deltas reconciled to the key record; harness event-stream usage cross-checked) — never the harness's own cost estimate
- Runs: median of 3 per cell; medians are over correct runs only; pass counts shown where < 3/3
- Stacks: Glazyr 0.4.0 (MCP), Playwright MCP 0.0.88, native (built-in tools only, per-harness definition)
- Harnesses: Board #1's six adapters (Pi, Codex, Kilo Code, Claude Code, OpenClaw, Hermes Agent)
- Total OpenRouter spend for v2: $0.85 (101 runs, 27,654,468 tokens)
- Fixture E key: frozen before the runs; post-run bracketing snapshot byte-identical — the key held
- Reachability probe: single machine, single IP, point in time (Dec 26, 2026) — reachability only, never merged into token scores

## Fixture E — Pinch of Yum recipe page

A real messy page: consent machinery, ad stack, popups, and the recipe card (9 ingredients, total time, servings) buried under a long scroll. Key frozen before the runs and verified byte-identical after them.

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 44,504 | 322,637 | 158,559 |
| Hermes Agent | 85,281 | 202,552.5 (2/3) | 74,393 |
| OpenClaw | 76,296 | 132,180 | 68,981 |
| Codex | cell failed † | 247,055 | not runnable ‡ |
| Claude Code | 125,766 | 175,903 (2/3) | 42,293 |
| Kilo Code | 119,578 | 74,429 | 39,526 |

## Fixture I — the-internet.herokuapp.com (controlled arm)

A practice site, labeled as one: an entry-ad modal to close and report, then a dynamic-loading page whose revealed text must be reported after the load finishes. This arm isolates popup and dynamic-load handling; it does not claim to be a real messy site.

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 82,264 | 113,731 | 53,822 |
| Hermes Agent | 97,144 (1/3) | 81,975.5 (2/3) | 16,839 |
| OpenClaw | 455,317.5 (2/3) | 200,419 | 189,386 |
| Codex | 615,043.5 (2/3) | 99,923 | not runnable ‡ |
| Claude Code | 259,322 (1/3) | 195,122 | 114,981 (2/3) |
| Kilo Code | 487,306 (2/3) | 218,774 | no valid runs § |

## Reachability probe — Cloudflare-fronted pages

From one machine on one IP, each stack attempted each page once: GOT THE PAGE means it was served the real page; GOT THE WALL means it was served a Cloudflare interstitial/challenge or the site's own block page. No CAPTCHA solving, no evasion techniques, no fingerprint spoofing, no proxy rotation — a stack passed only by being served the page as it presents itself. All eight sites were verified Cloudflare-fronted at snapshot time via response headers. The plain HTTP fetch column is a labeled reference, not a harness. Per-cell evidence (final URL, page title, artifact hash) is in the run record.

| Site | Glazyr 0.4.0 | Playwright MCP | Plain HTTP fetch (reference) |
|---|---|---|---|
| cloudflare.com — Learning Center | GOT THE PAGE | GOT THE WALL | GOT THE PAGE |
| discord.com | GOT THE PAGE | GOT THE PAGE | GOT THE PAGE |
| medium.com | GOT THE PAGE | GOT THE WALL | GOT THE PAGE |
| udemy.com | GOT THE PAGE | GOT THE WALL | GOT THE WALL |
| canva.com | GOT THE PAGE | GOT THE WALL | GOT THE PAGE ¶ |
| itch.io | GOT THE PAGE | GOT THE PAGE | GOT THE PAGE |
| indeed.com | GOT THE WALL | GOT THE WALL ‖ | GOT THE WALL |
| openai.com | GOT THE PAGE | GOT THE WALL | GOT THE PAGE |

## Where Glazyr lost (published, per the Lab's rules)

- Kilo Code, Fixture E: Playwright MCP 74,429 vs Glazyr 119,578 (0.62×) — a clean loss on the real messy page.
- Fixture I, five of six harnesses: Codex (99,923 vs 615,043.5), Kilo Code (218,774 vs 487,306), OpenClaw (200,419 vs 455,317.5), Claude Code (195,122 vs 259,322), Hermes Agent (81,975.5 vs 97,144). On the controlled modal/dynamic-load arm, Playwright MCP was cheaper almost everywhere; Glazyr-driven sessions looped on the modal state, with repeated runaway runs.
- Reachability cuts the other way and is reported separately, never as tokens: Glazyr was served 7 of 8 pages, Playwright MCP 2 of 8.

## Notes

- † Codex × Fixture E × Glazyr — cell failed: two runs hit the runaway guard (0 tokens recorded at the tool-call ceiling; 2,931,816 tokens) and the third was not attempted under the two-runaway rule. A failed cell, not a result; no median exists.
- ‡ Codex native is not runnable through the metered route: Codex's hosted web-search tool is never served via the OpenRouter custom-provider route (Board #1 precedent). Recorded as a route limitation, never as a number.
- § Kilo Code × Fixture I × native: two runs had no built-in browsing evidence; the one valid run (1,756,210 tokens) answered wrong.
- ¶ Canva served the plain fetcher a degraded "Unsupported client" page — served, but not the real landing experience; counted as GOT THE PAGE with this note.
- ‖ Correction, disclosed: the probe's automated judge first marked indeed.com × Playwright MCP "GOT THE PAGE" (the block page's title matched no wall string). The recorded evidence is an HTTP 403 block page, not the real page; the cell is published as GOT THE WALL. The raw judge output is preserved in the run record.
- Invalid runs are preserved with their token counts in `results/v2.csv`: runaways (Claude Code × I × Glazyr ×2, OpenClaw × I × Glazyr ×1) and Hermes' pseudo-tool-call runs (E × Playwright ×1, I × Glazyr ×1, I × Playwright ×1).
- Deviation disclosed: the v2 plan asked for Fixture E stability snapshots 24 hours apart; the run was authorized and executed the same day, so the freeze rests on bracketing snapshots around the run session (≈3.8 hours apart, byte-identical). The verdict standard — any key drift invalidates the fixture — was applied unchanged.
- The messy-site question that prompted Fixture E came from Eugene Kadzin (Facebook, Vibe Coding group), asked the day Board #1 posted. Credit recorded in `fixtures/FIXTURE-E.md`.

Per-run tokens, tool-call counts, and pass counts for every cell: `results/v2.csv`. Method, rig failures, and grading notes: `results/v2-report.md`. Fixture definition and frozen key: `fixtures/FIXTURE-E.md`.
