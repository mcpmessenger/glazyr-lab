# Extraction & scrub checklist — final pre-publish step

Source rig: the working lab on Will's PC (`glazyr-lab-pc`). This step runs in a session that can reach the PC — it cannot be done from a background session.

## Extract — done Dec 22, 2026
- [x] Fixture prompt files (taskA / taskB / taskC / taskW, per stack variant) — byte-identical to the files the seed board was run with
- [x] Fixture D prompt files (taskD, per stack variant) — authored Dec 22, 2026 when D joined v1; its seed cells are owed before the first roster board, not for the seed board itself
- [x] Runner adapters / configs for Kilo, Pi, Codex, Claude Code, plus the ecosystem bench (Hermes + OpenClaw arms). Roster rule (Will, Dec 22, 2026): the OpenRouter **top 10** at board time — pure rank, no name exclusions (Hermes and OpenClaw both in by rank), snapshotted per board
- [x] Scoring code — the acceptance-battery driver and ground-truth fetcher are in `scoring/`; metering code in `runners/meter/`

## Scrub — the never-include list (all must be zero before publish) — verified Dec 22, 2026
- [x] No API keys or tokens of any kind — the rig reads keys from environment variables only; the one file-based key read was rewritten to an env var
- [x] No PC-specific paths, home-directory paths, tailnet addresses, or hostnames — rig paths replaced with env vars / `<PLACEHOLDERS>`
- [x] No SSH / Tailscale / remote-access details
- [x] No Nadia traces, no client/audit task data, no traces from local Glazyr installs
- [x] Banned-figure scan returns zero — the banned list lives in the internal plan on file with Muse, not in this repo; checked Dec 22, 2026, and no claim in the repo is built on those figures
- [x] Seed data uses only cleared totals, with pin + study named wherever they appear

## Verify before publish
- [x] Automated verification of the scrubbed tree: full-text scans for keys / paths / banned figures all zero; Python code compiles; JSON configs parse; the four bench scripts parse clean under the PowerShell parser (checked on a Windows machine, Dec 22, 2026)
- [x] Independent human read-through of the full repo tree against this list (the builder does not verify their own scrub) — Will's read-through, Dec 22, 2026
- [x] A full cell run from a clean checkout reproduces a board row — Dec 22, 2026: the package was staged as a clean copy, the Pi harness home was assembled from the package's own config (documented placeholders substituted), and Pi + Glazyr on fixture B ran 25,489 / 20,326 / 14,204 (median 20,326 vs the seed board's 14,152; same range, answers correct against ground truth)
- [x] Fixture D seed cells — Dec 22, 2026: Codex / Kilo / Pi on Glazyr 0.4.0, median of 3, 9/9 correct against the echo key; recorded in `results/seed-cells-fixture-d.md`
- [x] Repo home: `mcpmessenger` on GitHub (Will's default account) — decided Dec 22, 2026
- [x] Publishing itself is Will's step, or his explicit go for Muse to drive it — Will's explicit go given Dec 24, 2026; published by Muse via bundle → clone → scheduled-task push. An MIT LICENSE (Magnetar Sentient L.L.C.) was added at publish time — the Lab's design has other tools vendoring its fixtures, which needs a permissive license to work as intended.
