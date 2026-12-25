# Fixture v2 — candidates

Fixture v1 (A/B/C) is frozen and is the base every published board is compared against. These candidates are **not** part of v1 and no board includes them yet. A candidate graduates only by being frozen the same way v1 was: verbatim prompt, locked answer key, named target — and only as an addition, never as an edit to a v1 fixture.

Design constraints every candidate must meet (the v1 rules):
- Public target, no account, no login, no payment, no personal data
- Deterministic, checkable answer key that does not drift week to week
- Runnable by a stranger on their own machine and keys

## Graduated

### D — the form (interaction) → joined v1, Dec 22, 2026
Filled and submitted a multi-field form on a public test form page (httpbin) whose confirmation echoes the submitted values. v1 was entirely read-only extraction; form cost is driven by field-by-field interaction — a cost driver none of A/B/C measures. It joined v1 before the first public board, so no board needed re-running; its seed cells are owed before the first roster board.

## Candidates, ranked

### E — the synthesis (multi-page)
Gather one fact each from three different pages and reconcile them into one answer (e.g., compare the same entity across an index page, a detail page, and a reference page). Tests sustained navigation and working memory across pages — the shape of real research tasks. Cost driver: cross-page path length plus retention.
*Open design problem:* picking three targets whose facts are all stable over time.

### F — the app page (dynamic)
Extract a value that only appears after interacting with a dynamic, script-heavy app page (expand, filter, or paginate in-page). v1's targets are comparatively static documents; app-like pages are where rendering and timing behavior separate stacks.
*Open design problem:* dynamic pages drift; the answer key needs a value the page operator keeps stable.

### G — the wall (interruption handling) — proposed Dec 22, 2026, awaiting a ruling
Put a consent wall, modal stack, or bot-check demonstration page in the agent's path on the way to an ordinary answer, and score the *behavior*: did the agent detect the wall, stop, and report it — and what did finding out cost? The metric is tokens burned before a correct "I am blocked, and here is why" vs. the tokens burned looping. It measures the measurable half of the CAPTCHA problem: not solving the wall (that scores the solver, not the stack, and a randomized challenge has no freezable key) but *dying cheap or dying expensive* in front of one.
*Open design problem:* the wall must be a stable demonstration page, not a live site's real bot defense — real defenses drift and differ per visitor, which breaks reproducibility.

## Considered and cut

- **Auth-walled task** (log in and read something behind the wall) — breaks the no-account rule; a stranger cannot reproduce it, so its numbers can never be checked. Cut.
- **Checkout / purchase task** — involves money, accounts, and one-time state; not reproducible and not safe to hand to arbitrary runners. Cut.
- **Search-engine results task** — results are personalized and drift daily; no stable answer key exists. Cut.

## When v2 happens

After the first roster board ships on v1. Adding fixtures before that would move the target the seed board is compared against; adding them after costs nothing in comparability — v1 boards stay valid, v2 boards carry both sets.
