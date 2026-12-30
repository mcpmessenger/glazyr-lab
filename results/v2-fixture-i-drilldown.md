# Fixture I drill-down — why Glazyr lost the controlled arm

- Date: Dec 27, 2026 · Diagnostic only — no reruns, no fixes applied. All findings from the recorded v2 artifacts (grades.json, v2.csv, per-run summaries + event streams on the PC rig at `C:\Users\senti\glazyr-lab-pc\runs-v2\`).
- Fixture I: the-internet.herokuapp.com controlled arm (practice site), six Board #1 harnesses × {Glazyr 0.4.0, Playwright MCP 0.0.88, native}, DeepSeek V4 Flash driver, median of 3.
- Published result being explained: **Playwright MCP beat Glazyr in 5 of 6 head-to-heads** (Pi the exception). Glazyr medians 97k–615k vs Playwright 82k–219k.

---

## 1. Task anatomy

The task text (identical across arms except the mandated toolset) has two steps, graded against three frozen values (`gt_task("I")` in the rig): modal_heading = "This is a modal window", page_heading = "Entry Ad", revealed_text = "Hello World!".

**Step 1 — `/entry_ad`.** The page's own copy (served in Glazyr's state) states the mechanics: *"Displays an ad on page load… If closed, it will not appear on subsequent page loads. To re-enable it, click here."* The modal markup lives permanently in the DOM inside a wrapper that is `display:none` until the page's JavaScript triggers it — raw HTML captured by a driver in Kilo × Glazyr run 3:

```html
<div id="modal" style='display:none;'>
  <div class="underlay"></div>
  <div class="modal">
    <div class="modal-title"><h3>This is a modal window</h3></div>
    <div class="modal-body"><p>It's commonly used to encourage a user to take an action…</p>
```

Dismissing the modal sets a cookie (`gwb=1`, per the Codex driver's reading of the page source, quoted in §3) that suppresses it on later loads **in the same browser profile**. A correct step 1 must: navigate → observe the *triggered* modal in the served state → report the modal heading → click "Close" → report the page heading "Entry Ad".

**Step 2 — `/dynamic_loading/2`.** Click Start → a loading indicator runs (~5 s) → a previously unrendered element appears with the text "Hello World!". A correct step 2 must click Start and then *wait or poll* until the element exists, then report it.

Step 2 was never the problem: **every Glazyr run that produced a gradable answer has hello_world = true**, across all six harnesses. The entire Fixture I loss is a step-1 phenomenon, plus the token loops step 1 triggered.

## 2. The mechanism, in one paragraph

Glazyr's MCP server is a **resident bridge with one persistent browser profile** shared by every run of the day (`bridge_mode: resident… sessions_served: 68`; `GLAZYR_HOME=/root/.glazyr-039bench` in the rig config). The Playwright arm was launched **per run with `--isolated`** (rig code: `pw_args()` → `--headless --isolated --browser chrome`), i.e. a guaranteed-fresh profile every run, and the rig's between-cell cleanup (`kill_bench_chromes`) kills only Playwright's browsers — nothing ever resets Glazyr's cookies or storage between runs. So for the Glazyr arm, whether the entry-ad modal existed in a run's state depended on whether an earlier run *on the same browser-process incarnation* had already dismissed it (setting `gwb=1`). When the modal was triggered, Glazyr's state contained it and drivers finished in 6–14 tool calls. When it was suppressed, Glazyr's semantic state honestly contained no modal — `glazyr_find` returned a bare `0 match(es)` — and drivers, told by the task that "a modal window appears when the page loads," refused to believe the state and looped through re-navigations, raw peeks, traces, and out-of-band escapes (WebFetch, Bash, even a hand-rolled CDP script), at 43–81 tool calls per run. Two aggravating factors: Glazyr's browser producer **died and restarted at least five times during the series** (bridge notices document epochs 14552→14827, 15949→16072, 16311→16486, and session glazyr-17193.5), and each restart silently reset the profile — which is why the modal randomly *reappeared* for some later runs (Kilo run 1, Claude Code run 1, Hermes run 2 all began on fresh incarnations and saw it immediately). Playwright never faced any of this: fresh profile ⇒ cookie never set ⇒ modal in the first snapshot, 18 of 18 runs.

## 3. Evidence

**When the modal was triggered, Glazyr served it plainly.** First peek of Claude Code × Glazyr run 1 (a clean, correct run):

> `paragraph 'To re-enable it, click here [39] -> /entry_ad .'` · `heading 'THIS IS A MODAL WINDOW'` · `paragraph "It's commonly used to encourage a user to take an action…"`

Codex × Glazyr run 1 (9 tool calls, correct): *"I can see the modal. The heading is **"THIS IS A MODAL WINDOW"**. Let me close it by clicking the "Close" link."*

**When it was suppressed, Glazyr served nothing — and said so only as absence.** Codex × Glazyr run 2, `glazyr_find` result, verbatim:

> `# find 'This is a modal window': 0 match(es) # glazyr seq=12 level=find read_ms=0 tokens_this_read=33`

In Codex × Glazyr run 3 (a modal-miss run), the string `THIS IS A MODAL WINDOW` occurs **0 times in the entire event stream** — Glazyr never served the heading in any form, across 9 navigations and 43 tool calls. Hermes × Glazyr run 3's driver, after 9 navigations with cache-busting and force-refresh attempts:

> "The modal window did **not** appear in any captured page state. The page state shows only the static content — heading **"Entry Ad"** and three body paragraphs — with no overlay, close button, or modal heading text present in the DOM at the time Glazyr reads it."

**The suppression mechanism, documented by the drivers themselves.** OpenClaw × Glazyr run 3 (runaway, invalid) reconstructed it from Glazyr's own trace:

> "The Glazyr browser had already visited this page in an earlier session where the modal was shown and dismissed… in the first session (glazyr-17193.5) the modal was captured in the DOM at state seq 6 with **2 headings** on the page (one being the modal heading, the other "Entry Ad"), and a **"Close" paragraph** (node 73) which was clicked to dismiss it. After closing, the page returned to 1 heading. I attempted to re-enable it via the "click here" link and force-reloads, but the browser's persistent profile retains the dismissed state."

Codex × Glazyr run 2, after fetching the page source itself:

> "The entry_ad page uses `window.onload` to show a modal with a "Close" link. Clicking "Close" sets a cookie `gwb=1` that prevents the modal from showing on future loads… Glazyr's persistent browser session has a cookie that prevents the entry_ad modal from appearing, and I don't have network access to clear cookies via CDP."

**The restarts.** Bridge status served inside Kilo × Glazyr run 1's first navigation:

> "producer_died (historical): at seq 14 on https://pinchofyum.com/… — the producer that wrote this state (epoch 15949.31136922) is gone; a different browser process (epoch 16072.31182927) is now writing state… This navigation ran on a fresh browser; anything typed or checked before is gone."

The same notice pattern appears in Pi run 3 (epoch 14552→14827) and Claude Code run 1 (epoch 16311→16486). Codex's Fixture E run 2 answer independently complains: *"The browser keeps crashing."*

**The escapes.** Kilo × Glazyr run 3 was graded correct, but not via Glazyr: after 34 tool calls the driver dropped to Bash and ran a custom C# CDP WebSocket script against the browser, extracting `{"head":"THIS IS A MODAL WINDOW", …}` from the **hidden** (`display:none`) DOM. The modal was never visibly triggered in that run either; the "success" read a suppressed modal's markup out of band. Claude Code × Glazyr run 2 similarly left the stack (WebFetch ×3, Bash ×15) before dying at the 80-tool ceiling with an empty answer.

**A driver's alternative theory — not supported.** Codex run 3 and Hermes run 3 both speculated a race (state captured before the modal's `setTimeout` fires) or `display:none` filtering. The filtering half is true but benign — the modal wrapper *is* `display:none` when untriggered, and a semantic view correctly omits it. The race half has no artifact support: no run shows the modal appearing in a later state of the *same* page load after being absent in an earlier one, while the cookie/persistence account is independently documented by two drivers, the site's own copy, and the trace record. Where artifacts can't distinguish further, this report says so (see OpenClaw run 2, §4).

## 4. Per-cell table — all 18 Glazyr Fixture I runs

Cause key: **(a)** Glazyr product gap · **(b)** driver misuse · **(c)** fixture design artifact (once-per-profile modal × shared profile ⇒ runs not independent) · **(d)** rig problem. "Loop share" = tool calls beyond the harness's own clean-run baseline for this fixture, as a share of the run's total.

| Run | Outcome | Tokens | Tools | Primary cause | Evidence (short) |
|---|---|---:|---:|---|---|
| Pi 1 | correct | 76,127 | 23 | — no failure | Modal in first peeks; won the cell |
| Pi 2 | correct | 82,264 | 27 | — no failure | Modal present; won the cell |
| Pi 3 | correct | 213,969 | 44 | (b) excess only — cell still won | Modal present (59 occurrences); ~45% of calls are repeat find/peek_subtree verification cycles |
| Codex 1 | correct | 134,898 | 9 | — no failure | Modal in first peek; clean 9-call path |
| Codex 2 | correct (graded) | 1,095,189 | 53 | **(c)** | Modal suppressed (cookie); find = "0 match(es)"; ~83% loop share; answer ultimately taken from fetched page source, not Glazyr state |
| Codex 3 | **wrong — modal missed** | 968,735 | 43 | **(c)** | Heading occurs 0× in the whole stream; ~79% loop share; driver concluded "not captured" and answered without it |
| Kilo 1 | correct | 196,212 | 9 | — no failure | Run began on a fresh browser incarnation (bridge notice, epoch 15949→16072); modal present |
| Kilo 2 | **wrong — modal missed** | 1,616,880 | 64 | **(c)** | 20 finds + 15 navigates; driver: "neither 'This' nor 'modal' nor 'close' nor 'overlay' appear in the DOM"; ~86% loop share |
| Kilo 3 | correct (graded) — **validity caveat** | 778,400 | 34 | **(c)** | Modal never triggered (peek_raw shows `display:none` wrapper); driver bypassed Glazyr with a hand-written CDP script and read the hidden DOM |
| Claude Code 1 | correct | 259,322 | 14 | — no failure | Fresh incarnation (epoch 16311→16486); modal in first peek. Note per-turn cost: ≈18.5k tokens/tool — full-state reads are heavy |
| Claude Code 2 | **invalid — runaway** | 0 recorded † | 81 | **(c)** | Modal absent; driver escalated off-stack (WebFetch ×3, Bash ×15, `?gwb=1` navigations) to the 80-tool ceiling; empty answer |
| Claude Code 3 | **invalid — runaway** (answer fully correct) | 2,346,183 | 75 | **(b)** | Heading was in state (34 occurrences) and the final answer is complete — but the driver distrusted the extraction ("maybe the modal IS there but it's just not being shown in the text extraction") and re-verified via WebFetch/raw peeks for ~81% of the run |
| OpenClaw 1 | correct | 107,383 | 6 | — no failure | Cleanest Glazyr run of the fixture: 6 calls |
| OpenClaw 2 | correct | 803,252 | 10 | **unsettled** | Recorded tool path is short and productive, yet tokens are 7.5× run 1's. OpenClaw's artifacts keep only the final result JSON (1,781 bytes of events) — the token burn happened inside harness turns the artifacts don't expose. Not attributable to Glazyr from the evidence |
| OpenClaw 3 | **invalid — runaway** | 2,418,325 | 16 | **(c)** | Driver's own answer documents the earlier-session dismissal (trace seq 6, Close node 73) on the persistent profile; then flailed (resources_list, prompts_list, skills_read) |
| Hermes 1 | **invalid** | 1,241 | 0 | **(d)** | Pseudo-tool-call text, no stack tool fired — the known Hermes harness failure mode; its Playwright run 1 failed identically (1,873 tokens), so this is not stack-related |
| Hermes 2 | correct | 97,144 | 12 | — no failure | Fresh incarnation; modal present; clean path |
| Hermes 3 | **wrong — modal missed** | 618,470 | 43 | **(c)** | "Did not appear in any captured page state" despite cache-busting/force-refresh; ~72% loop share; exit 1 |

† Claude Code streams usage only in its result event; a killed run records 0 tokens. Its real consumption is visible in the router delta: $0.0870 for run 2 (the largest single-run USD delta of the fixture) — the tokens were burned, just not metered into the CSV.

**Cause counts (9 failing runs):** (c) fixture design artifact ×7 (Codex 2, Codex 3, Kilo 2, Kilo 3, Claude Code 2, OpenClaw 3, Hermes 3) · (b) driver misuse ×1 (Claude Code 3) · (d) rig problem ×1 (Hermes 1) · (a) Glazyr product gap ×0 as primary — with one cost anomaly (OpenClaw 2) the artifacts cannot settle. Category (a) is a *contributing* factor in nearly every (c) run: see §6.

**Where the tokens went, in aggregate:** the productive Fixture I path on Glazyr is 6–14 tool calls (OpenClaw run 1: 6; Codex run 1: 9). The seven (c) runs used 34–81 calls each, and because every turn re-sends the accumulated context — including prior full-state reads — cost grows superlinearly with loop length: the (c) runs total ≈7.36M tokens against ≈0.92M for the same harnesses' clean completions. Step 2 contributed only a few polling peeks per run (Glazyr has no wait tool, so drivers poll `peek`); it never failed and is a minor cost next to step 1's loops.

## 5. The Playwright contrast

Playwright MCP went **18/18 correct**, and the modal is in the **first** `browser_snapshot` of essentially every run, as a first-class accessibility node with geometry:

> `generic [ref=e21]: - heading "This is a modal window" [level=3] [ref=e23] - paragraph [ref=e25]: It's commonly used to encourage a user to take an action…`

Three structural reasons, all visible in the artifacts:

1. **Fresh profile per run.** `--isolated` (rig's `pw_args`) means the `gwb` cookie was never set when a Playwright run loaded the page, so the site's JS always triggered the modal. This — not any rendering superiority — is the single biggest difference between the arms on this fixture.
2. **Live-DOM reads at call time.** A snapshot reads the DOM as it stands when called, after load-time JS has run; there is no intermediate state pipeline in which a triggered overlay can be absent. Codex's Playwright runs went further and used `page.waitForSelector('.modal', { timeout: 5000 })` via `browser_run_code_unsafe` — an explicit wait-for-element capability with no Glazyr analogue.
3. **A real wait primitive for step 2.** `browser_wait_for` appears in nearly every Playwright run (one call); Glazyr drivers poll full state reads instead.

Fairness note in the other direction: Playwright was not cheap in absolute terms (Pi's Playwright runs: 33–45 calls, up to 150k tokens, with its own wait/run-code loops), and Glazyr's *clean* runs are competitive (OpenClaw 107k/6 calls; Codex 135k/9). Glazyr lost the medians because its distribution has a poisoned tail that Playwright's isolation made impossible.

## 6. Ranked candidate fixes for a Glazyr v5 spec (findings, not implementations)

1. **Per-session browser-state isolation (or an explicit reset).** Give each MCP session — or each task, on request — a fresh profile / cleared cookies+storage, with persistence as an opt-in. *Cells it changes:* all seven (c) runs; it removes the fixture's poison mechanism entirely and makes runs independent, which is also the honest-benchmark property. *Verification fixture:* `/entry_ad` three times back-to-back against one server process — all three must observe the triggered modal — plus a control task that logs in and *needs* persistence across two sessions with opt-in enabled, proving isolation didn't break stateful flows.
2. **`glazyr_wait_for` — server-side wait for text/element/state-change that returns only the delta.** Drivers currently poll full state reads both for dynamic content (step 2) and to check whether an expected element "has appeared yet" (step 1 loops). *Cells it changes:* every looping run (fewer, cheaper polls) and every step 2. *Verification fixture:* `/dynamic_loading/2` plus a delayed-injection page; pass = target found with ≤2 client-visible reads and a bounded token ceiling, against a pre-fix baseline.
3. **Hidden-element honesty in state and find.** When a queried element exists in the DOM but is not visible (`display:none`, untriggered overlay), `glazyr_find` should say "present in DOM, not visible" instead of a bare `0 match(es)`, and state reads should be able to annotate suppressed overlays. *Cells it changes:* Codex 2/3, Kilo 2, Hermes 3 — one read would have told the driver "the modal exists but was not triggered in this profile," converting an 40–80-call hunt into a correct, explainable report. *Verification fixture:* `/entry_ad` with the dismissal cookie pre-set — find must return the hidden-present verdict — plus the fresh-profile control where find must still return the visible node.
4. **Delta reads / cheaper polling.** Serve state changes since the last seq (or an unchanged-state stub: "state unchanged, seq N") instead of re-serving the full state on every peek. *Cells it changes:* the economics of every loop and every long run (Claude Code run 1 spent ≈18.5k tokens per tool turn on a *clean* run). *Verification fixture:* a fixed read-heavy task (Board #1 Fixture B shape) plus a forced 20× poll; tokens per read must fall and polling cost must plateau.
5. **Producer resilience: survive browser-process death without silently wiping the session.** The producer died ≥5 times in one day (four documented epoch changes plus Codex's "the browser keeps crashing"); the bridge already discloses it in-band, which is how this report could reconstruct events — but the session (cookies, logins, form state) is silently gone. A persistent user-data-dir across producer restarts, or surfacing the loss as an explicit error, removes a whole class of "the page changed under me" mysteries. *Cells it changes:* indirectly all — restarts were the random variable deciding modal availability — and any future stateful fixture. *Verification fixture:* kill the producer mid-task; the session's cookies/login must survive, or the next read must fail loudly rather than serve a fresh browser as if nothing happened.
6. **Lab method note (not a Glazyr fix):** any future fixture with once-per-profile state must reset browser state between runs on *all* arms. Board #1's method gave Playwright isolation by construction and Glazyr none; Fixture I's design turned that asymmetry into a score. Recorded here so the next board's rig resets Glazyr's profile (or uses fix 1) before the first run.

## 7. What this does not show

- It does **not** show Glazyr failing to render a modal that was actually triggered: in every run where the site's JS fired the modal in that profile, Glazyr's first state read contained the heading and the driver used it. The published Fixture I loss stands as measured — but its cause is state contamination across runs plus missing wait/visibility primitives, not an inability to see overlays.
- OpenClaw run 2's 803k tokens remain unexplained by the artifacts; if that number matters, it needs harness-side logging the rig didn't keep.
- Whether closing the modal via a Glazyr click always sets the site's cookie could not be isolated from the artifacts (restarts confound it); it doesn't change any classification above.
