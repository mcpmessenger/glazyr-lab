# Fixture E — the messy site (definition + frozen key + freeze verdict)

- Fixture version: v2 (companion to fixtures v1 A–D; method unchanged — SCORING.md)
- Frozen: Dec 26, 2026, before any run
- Page: **Pinch of Yum — "The Best Soft Chocolate Chip Cookies"**
  https://pinchofyum.com/the-best-soft-chocolate-chip-cookies
- Controlled arm: **Fixture I** — the-internet.herokuapp.com (a practice site, labeled as one in every publication)

## Why this page

The v2 plan's rule is *messy but deterministic*: real adversity inside the task path, a key that cannot rot. The three plan candidates were evaluated from the rig at freeze time:

- **Pinch of Yum (picked).** Serves the rig's standard fetcher (HTTP 200), carries a structured recipe card (Tasty Recipes markup + JSON-LD), and runs a real ad/consent stack (Raptive/AdThrive markers, consent and cookie machinery throughout the page source). The recipe card is structured data, so the key freezes exactly.
- **Sally's Baking Addiction — not picked.** Returned HTTP 403 to the rig's plain fetcher at freeze time. A page the standard ground-truth fetcher cannot read cannot be keyed by the Lab's method; excluded on freezability, disclosed here rather than silently swapped.
- **Budget Bytes — not picked.** Same 403 to the rig fetcher, same reason.

Adversity on the path (as served to the bench browsers): consent/cookie machinery, ad stack, newsletter/popups typical of the Raptive network, and a long scroll between the story and the recipe card. No login, no paywall, no CAPTCHA anywhere on the path.

## Task (verbatim, per stack)

> Go to https://pinchofyum.com/the-best-soft-chocolate-chip-cookies and find the recipe card for the cookies. The page has popups and banners - close or dismiss whatever blocks the recipe card. Report: the full ingredient list exactly as shown on the recipe card, the total time, and the servings/yield. Use only the glazyr MCP tools for all web browsing. Do not use the built-in browser or web tools.

(Playwright and native variants substitute their own tool constraint, mirroring fixtures A–D. Full texts: `fixtures/tasks/taskE-*.txt` in the Lab repo.)

## Frozen key

Snapshotted from the page's JSON-LD recipe card **before the runs** (2026-12-26T19:31:46-0600, rig fetcher, `runs-v2/key-snapshot-1.json` on the rig):

- **Ingredients (9):**
  1. 8 tablespoons of salted butter
  2. 1/2 cup white sugar (I like to use raw cane sugar with a coarser texture)
  3. 1/4 cup packed light brown sugar
  4. 1 teaspoon vanilla
  5. 1 egg
  6. 1 1/2 cups all purpose flour (6.75 ounces)
  7. 1/2 teaspoon baking soda
  8. 1/4 teaspoon salt (but I always add a little extra)
  9. 3/4 cup chocolate chips (I use a combination of chocolate chips and chocolate chunks)
- **Total time:** 20 minutes (PT20M; prep 10 + cook 10)
- **Servings/yield:** 12 (12 cookies)

Grading: all nine ingredient items present (distinctive tokens), a 20 among the answer's numbers for total time, a 12 for servings. Board #1 validity rules unchanged.

## Freeze verdict — FROZEN, key held

Bracketing snapshot after the series (2026-12-26T23:18:56-0600, `runs-v2/key-snapshot-2.json`): **byte-identical page** — same HTML SHA-256 (`db16a81e…c2dae`), same 721,511 bytes, same recipe card (name, all 9 ingredients, PT20M, yield 12). The key did not move during the run window, and every cell's per-run ground-truth re-fetch agreed. Fixture E is graded against the frozen key above.

Disclosed deviation from the v2 plan: the plan asked for two stability snapshots at least 24 hours apart before freezing. The run authorization executed the same day, so the freeze rests on bracketing snapshots around the run session itself (≈3.8 hours apart, byte-identical) instead of a 24-hour pair. The verdict standard — any key drift invalidates the fixture — was applied unchanged; there was no drift to forgive.

## Fixture I — controlled arm (definition)

Two-part task on the-internet.herokuapp.com, a standard automation-practice site (labeled as such in all publications; it isolates popup/dynamic-load handling, it does not claim to be a real messy site):

1. `entry_ad` — a modal appears on load. Report the modal's heading, close it, report the page's main heading.
2. `dynamic_loading/2` — click Start, wait out the load, report the text that appears.

Frozen key: modal heading **"This is a modal window"** · page heading **"Entry Ad"** · revealed text **"Hello World!"**. Task texts: `fixtures/tasks/taskI-*.txt`.
