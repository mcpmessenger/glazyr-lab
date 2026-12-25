# Seed cells — Fixture D (the form)

Run December 22, 2026, after the seed board. The seed board carries fixtures A/B/C only; these cells seed fixture D ahead of the first roster board. Same rig, same rules: median of 3 runs, tokens metered from the driver model's router record, correctness graded against the fixture's locked key — for D, the httpbin confirmation echo, which must match the prompt's values field for field.

## Disclosure

- Date: December 22, 2026
- Stack: Glazyr 0.4.0 (all three harnesses)
- Driver model: claude-sonnet-5 via OpenRouter (all cells)
- Fixture: v1, task D (httpbin order form)
- Rig: the working lab that produced the seed board
- Result: 9 of 9 runs correct — every confirmation echo matched the key exactly (customer name, telephone, email, size, both toppings, delivery instructions)

## Cells

| Harness | Runs (tokens) | Median | Tool calls | Correct |
|---|---|---|---|---|
| Pi | 41,853 · 41,720 · 50,527 | **41,853** | 7–8 | 3/3 |
| Codex | 228,613 · 183,423 · 228,836 | **228,613** | 12 | 3/3 |
| Kilo Code | 292,606 · 292,689 · 292,602 | **292,606** | 10 | 3/3 |

## What D showed on its first outing

The reading fixtures mostly measure how a stack handles page weight. D measures interaction — and it separated the drivers harder than any reading fixture did. The same six-field form cost Pi about 42K tokens and Kilo about 293K, a 7× spread between harnesses on the *same* browser stack, with every answer correct. Per-step page state is the cost driver here, and how much of it a driver pulls per step is a habit, not a stack property — the Lab's standing lesson, confirmed on a new axis.
