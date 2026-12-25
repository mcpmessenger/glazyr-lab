# Fixtures — v1 (frozen)

Any change to a prompt, target page, or answer key is a **new fixture version**. Never edit v1 in place.

| Fixture | Target | What counts as correct |
|---|---|---|
| A | Hacker News front page | Top story title reported correctly, and the text of its first comment |
| B | Wikipedia, best-selling video games table | The requested values read from the table itself (this is the large-table stress case) |
| C | MDN, `Array.prototype.at()` reference | What `at()` returns for the asked case, per the reference page |
| D | httpbin, order form | The confirmation page echoes the submitted values field for field, matching the values given in the prompt |

The verbatim prompt files live in `tasks/` — `taskA`, `taskB`, `taskC`, `taskD`, each in glazyr / native / playwright variants, plus `taskW`, the example.com warmup run before each cell. A/B/C were extracted byte-identical from the working lab rig on Dec 22, 2026 — the same files the Dec 20–21 seed board was run with. D was authored on Dec 22, 2026, when it joined v1 before the first public board; the seed board predates it and carries A/B/C only.

## Why we ask these three

Every fixture exists to answer one question a stack buyer actually has. The three were chosen so their cost drivers are *different* — a stack can win one and lose another, and the board shows both.

### A — Hacker News: "What does an ordinary browse cost?"

The everyday case: a list page, follow the top link, read discussion text. Nothing exotic — which is the point. A is the control: if a bench only had stress cases, nobody could tell what normal work costs. On the seed board A separated the harnesses more than the stacks (one driver's habits cost it 410,538 tokens here on an older version; another ran it for ~33K), which is itself a finding: on easy pages, the driver is the cost.

### B — the Wikipedia games table: "What happens when the page is huge?"

The stress case, and the headline. A very large table is where naive "dump the page into context" designs explode — one harness/version cell cost 1,457,742 tokens here; the fixed version ran it for 40,403, and the leanest harness for 14,152. B is also the most transferable fixture: a giant table is a dashboard, a CRM list, an admin panel — the shape real agent work drowns in. If a stack has a token problem, B finds it and prices it.

### C — the MDN reference page: "What does finding one fact in a deep page cost?"

The reference-lookup case. The answer is small and exact; the page is deep and dense. Cost here is driven by *path length* — how many navigation steps the driver takes — not page size. C is the honesty fixture: it is where the current version regressed against its predecessor (+52% and +49% in two harnesses) while still beating the comparison stack, and those regressions are on the board, not buried. C teaches consumers to watch their drivers' step counts, not just their stack choice.

### D — the httpbin order form: "What does *doing* something cost?"

Added to v1 on Dec 22, 2026, before the first public board — the one gap too big to leave: A, B, and C are all reading. Real agent work is full of forms, and form cost is driven by field-by-field interaction, a cost driver none of the reading fixtures measures. The target is a purpose-built test form that echoes the submitted values back on its confirmation page, so the answer key grades itself: the echo must match the prompt's values field for field. No account, no real order, nothing is bought or sent anywhere that matters.

### What v1 deliberately leaves out

No logins, no purchases, no personal data — a stranger must be able to run every fixture on their own machine and keys and get the same answer key. No CAPTCHA-solving fixture: a CAPTCHA measures the solver (a vision model or a solving service), not the browser stack, and a randomized challenge has no freezable answer key, so its cells could never be compared. Remaining gaps — multi-page synthesis, dynamic app pages, and wall/interruption handling — are tracked as v2 candidates in `V2-CANDIDATES.md`, not silently absent.
