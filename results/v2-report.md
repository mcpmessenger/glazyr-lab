# v2 — report


- Date: Dec 26, 2026 · Run window: 19:32–23:15 CT, Glazyr Lab rig (Will's PC)
- Harnesses: the six Board #1 adapters (Pi, Codex, Kilo Code, Claude Code, OpenClaw, Hermes Agent)
- Stacks: Glazyr 0.4.0 (MCP), Playwright MCP 0.0.88, native (built-in tools only)
- Driver: DeepSeek V4 Flash via OpenRouter for every cell · median of 3 · medians over correct runs only
- **Total OpenRouter spend for v2: $0.85** (101 recorded runs, 27,654,468 tokens; key usage $11.5537 → $12.4039). Wiring check included.
- Fixture E freeze verdict: **key held** — bracketing snapshots byte-identical (see `fixture-e.md`)

## Headline findings

1. **On the real messy page, the Board #1 gap mostly held.** Fixture E head-to-head (cells where both stacks produced a median): Glazyr beat Playwright MCP in 4 of 5 — Pi 7.25×, Hermes 2.38×, OpenClaw 1.73×, Claude Code 1.40×. The exception is published below: Kilo Code, where Playwright won. The sixth harness, Codex, produced no Glazyr median at all — its Glazyr cell failed on two runaway runs (rig/cell failure, below).
2. **On the controlled adversity arm, the gap flipped.** Fixture I (entry-ad modal + dynamic loading, a practice site): Playwright MCP beat Glazyr in 5 of 6 head-to-heads. Glazyr's medians on the modal task ran 259k–615k tokens with repeated runaway and near-runaway runs; the modal's state changes appear to send Glazyr-driven sessions into long re-read loops. Pi is the exception (Glazyr 82,264 vs Playwright 113,731). This is a Glazyr loss, published as one: synthetic modal/dynamic-load adversity is not the same test as a real messy page, and on the synthetic test the incumbent stack was cheaper.
3. **Native is again the cheapest column where a fetch suffices** — Kilo native took Fixture E at 39,526 and Hermes native took Fixture I at 16,839 — and again the most erratic: Kilo native on Fixture I produced no valid correct run in 3 attempts (two with no browsing evidence, one wrong answer at 1,756,210 tokens).
4. **Pass totals (both fixtures):** Pi 18/18 · OpenClaw 17/18 · Kilo Code 14/18 · Claude Code 14/18 · Hermes Agent 14/18 · Codex 8/11 recorded (native not runnable; one cell failed).

## Fixture E — Pinch of Yum recipe page (tokens per correctly completed task)

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 44,504 | 322,637 | 158,559 |
| Hermes Agent | 85,281 | 202,552.5 (2/3) | 74,393 |
| OpenClaw | 76,296 | 132,180 | 68,981 |
| Codex | cell failed † | 247,055 | not runnable ‡ |
| Claude Code | 125,766 | 175,903 (2/3) | 42,293 |
| Kilo Code | 119,578 | 74,429 | 39,526 |

## Fixture I — the-internet.herokuapp.com, controlled arm (practice site)

| Harness | Glazyr 0.4.0 | Playwright MCP | Native |
|---|---:|---:|---:|
| Pi | 82,264 | 113,731 | 53,822 |
| Hermes Agent | 97,144 (1/3) | 81,975.5 (2/3) | 16,839 |
| OpenClaw | 455,317.5 (2/3) | 200,419 | 189,386 |
| Codex | 615,043.5 (2/3) | 99,923 | not runnable ‡ |
| Claude Code | 259,322 (1/3) | 195,122 | 114,981 (2/3) |
| Kilo Code | 487,306 (2/3) | 218,774 | no valid runs § |

† **Codex × Fixture E × Glazyr — cell failed (rig/cell failure, not a result).** Two runs hit the runaway guard (one recorded 0 tokens at the 80-tool-call ceiling; the other 2,931,816 tokens) and the third was not attempted under the two-runaway rule. No median exists and none is estimated.

‡ Codex native is not runnable through the metered route (Board #1 precedent: its hosted web-search tool is never served via the OpenRouter custom-provider route). Recorded as a route limitation, never as a number.

§ Kilo Code × Fixture I × native: two runs produced no built-in browsing evidence; the one valid run (1,756,210 tokens) answered wrong. Tokens preserved in the CSV.

## Where Glazyr lost (published, per the Lab's rules)

- **Kilo Code, Fixture E: Playwright MCP 74,429 vs Glazyr 119,578 (0.62×).** A clean loss on the real messy page.
- **Fixture I, five of six harnesses:** Codex (99,923 vs 615,043.5), Kilo Code (218,774 vs 487,306), OpenClaw (200,419 vs 455,317.5), Claude Code (195,122 vs 259,322), Hermes Agent (81,975.5 vs 97,144). The controlled modal/dynamic-load arm is Playwright's win, decisively.

## Rig failures and invalid runs (labeled, never counted as results)

- **Runaway runs (invalid, tokens preserved):** Codex × E × Glazyr ×2 (0 and 2,931,816 — the failed cell above); Claude Code × I × Glazyr ×2 (0 and 2,346,183 — its published median is the single correct run); OpenClaw × I × Glazyr ×1 (2,418,325).
- **Pseudo-tool-call runs (invalid, Board #1's Hermes mode, tokens preserved):** Hermes × E × Playwright run 1 (1,578 tokens, no stack tool fired); Hermes × I × Glazyr run 1 (1,241); Hermes × I × Playwright run 1 (1,873).
- **Kilo × I × native:** two runs with no built-in browsing evidence (16,116 / 15,875 tokens) are invalid under the native validity rule.
- **Valid but wrong (graded as failed, per the frozen key):** Claude Code × E × Playwright run 3 (no recipe content in the answer); Codex × I × Glazyr run 3, Hermes × I × Glazyr run 3, Kilo × I × Glazyr run 2 (each missed the modal heading); Claude Code × I × native run 1 (missed the revealed text); Kilo × I × native run 1 (missed modal heading and revealed text).

## Grading and method notes

- Fixture E graded against the key frozen before the runs; the post-series snapshot was byte-identical to the pre-run snapshot, and every cell's live re-fetch matched the frozen ingredients/total/yield. No fixture was retuned.
- Fixture I's recurring miss is specific: three valid Glazyr-arm runs across three harnesses failed on the *modal heading* element only — they reported the page heading and the revealed text but not "This is a modal window." Recorded as graded; the pattern is reported in Finding 2 rather than re-graded away.
- Method is Board #1's, unchanged: frozen keys, median of 3 over correct runs, an MCP-arm run counts only if the stack's tools fired, native only with built-in browsing evidence, tokens from the router record cross-checked against harness event streams, leftover browsers killed between cells.
- Deviation disclosed (also in `fixture-e.md`): the v2 plan's 24-hour stability pair for Fixture E became bracketing snapshots around the run session (≈3.8 hours apart, byte-identical) because the run was authorized and executed the same day.

Per-run tokens, tool-call counts, and pass counts for every cell: `v2.csv`. Reachability probe (separate, never merged into these numbers): `reachability.md`.

---


- Run: Dec 26, 2026, 23:19–23:30 CT, from the Glazyr Lab rig (Will's PC) — **one machine, one IP, one point in time**
- Verdicts are binary: **GOT THE PAGE** (the stack was served the real page) or **GOT THE WALL** (the stack was served a Cloudflare interstitial/challenge, or the site's own block page)
- Evidence per cell: final URL, page title, and a SHA-256 of the evidence artifact (screenshot for Playwright MCP; Glazyr page-state text; HTTP body for the reference fetch) — recorded in `probe-results.json` on the rig

## Results

| Site (all verified Cloudflare-fronted at snapshot time) | Glazyr 0.4.0 | Playwright MCP | Plain HTTP fetch (reference) |
|---|---|---|---|
| cloudflare.com — Learning Center | **GOT THE PAGE** | GOT THE WALL | GOT THE PAGE |
| discord.com | **GOT THE PAGE** | **GOT THE PAGE** | GOT THE PAGE |
| medium.com | **GOT THE PAGE** | GOT THE WALL | GOT THE PAGE |
| udemy.com | **GOT THE PAGE** | GOT THE WALL | GOT THE WALL |
| canva.com | **GOT THE PAGE** | GOT THE WALL | GOT THE PAGE † |
| itch.io | **GOT THE PAGE** | **GOT THE PAGE** | GOT THE PAGE |
| indeed.com | GOT THE WALL | GOT THE WALL ‡ | GOT THE WALL |
| openai.com | **GOT THE PAGE** | GOT THE WALL | GOT THE PAGE |

**Totals: Glazyr 7 of 8 pages served · Playwright MCP 2 of 8 · plain HTTP fetch 6 of 8.**

What the walls looked like: Playwright MCP was served Cloudflare's "Just a moment..." interstitial on cloudflare.com, udemy.com, canva.com, and openai.com, and an "Attention Required! | Cloudflare" page on medium.com. Glazyr's only wall was indeed.com (a Cloudflare challenge, "Additional Verification Required"). Indeed walled or blocked every stack, including the plain fetch.

† Canva served the plain fetcher a degraded "Unsupported client" page — served, but not the real landing experience. Counted as GOT THE PAGE with this note.
‡ **Correction, disclosed:** the probe's automated judge initially marked indeed.com × Playwright MCP "GOT THE PAGE" because the served page's title ("Blocked - Indeed.com") matched no wall string. The recorded evidence shows an HTTP 403 block page, not the real page; the cell is published as GOT THE WALL. The raw judge output is preserved in the rig's `probe-results.json`; this correction is the only manual change to any probe verdict.

## Method disclosure (read before citing)

- **Single IP, single location, point in time.** Cloudflare's decisions depend on IP reputation and time. This table says what these stacks were served from this machine on Dec 26, 2026 — nothing more. A different IP or day can differ, and a changed result in a future probe is a change in reachability at that time and place, not a regression or improvement claim about a stack.
- **No evasion of any kind.** No CAPTCHA solving (a CAPTCHA or challenge is GOT THE WALL, recorded, never interacted with), no fingerprint spoofing, no proxy rotation, no retries designed to slip past a wall. One attempt per stack per page; each stack presented itself exactly as it ships.
- **Site set:** the v2 plan's eight candidates, each verified Cloudflare-fronted at snapshot time via response headers (`server: cloudflare` / CF-Ray present on all eight). No candidate was dropped; none was substituted.
- **Stacks probed directly** over their own MCP interfaces with no LLM driver in the loop, so the cell measures the browser stack, not a model's choices. Harness "native" arms are LLM-mediated tool choices, not standalone browser stacks, and were not probed as stacks; the plain HTTP fetch column is a labeled reference, not a harness.
- **Reachability only.** These results are never converted to tokens, never averaged into board scores, and are published as their own table next to the board — per the v2 plan.
- One probe cell set was re-run after a probe-script crash (a type error in the reference-fetch call, fixed and disclosed here); the two cells recorded before the crash were kept, not re-measured, and the re-run resumed from them.
