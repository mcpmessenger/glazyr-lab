# Scoring

## The metric

**Tokens per correctly completed task.** A run that gives the wrong answer scores zero for that cell, no matter how cheap it was.

## Rules (frozen with fixture v1)

1. **Median of 3.** Run each fixture 3 times per harness/stack cell. Report the median, and keep all three raw totals.
2. **Calls and tokens, both.** Report tool-call count alongside tokens. A change that cuts tokens by adding turns (or the reverse) must be visible.
3. **Locked answer keys.** Correctness is graded against the answer key frozen with the fixture version — never against the runner's judgment in the moment, and never by re-grading after seeing the totals.
4. **Independent meter.** Token totals come from the driver model's router/billing record, not from the harness's self-report.
5. **No tuning to the result.** If a criterion turns out to be impossible or self-contradictory, amend it in writing, date the amendment, and re-run — do not quietly move a bar after a run.
6. **Regressions are published.** Any cell that gets worse goes in the board with the rest. A board with no red cells is a board nobody should trust.

## What a cell is

One harness × one browser stack × one fixture. A full board for one harness is 4 cells (A, B, C, D) × 3 runs each. (D joined v1 on Dec 22, 2026, before the first public board; the seed board predates it and carries A/B/C only, which its disclosure states.)
