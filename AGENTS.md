# AGENTS.md

How to work on sailfish-disk-utility. What it is: `README.md`. Rules follow Lautta's and Piirit's. User's words in chat beat this file.

## Ground rules

- App never touches system: no read for change, no write, no mount change on internal storage, not even by mistake or crafted request. Only USB drives and SD cards.
  - Allowlist: device positively identified as USB drive or SD card, else refused. Unknown = refused.
  - Lives in `diskutil-core`, enforced inside each call that starts an operation, checked again right before each destructive step. Hidden in UI ≠ enforced. No flag, env var, config or cargo feature relaxes it.
  - No root helper. polkit rule in package, if any: USB drives and SD cards only.
  - Refused too: removable medium system runs from (root, home, swap, mounted system path), layers (device-mapper, LUKS, LVM, loop) over internal storage, device node reused after replug.
  - Change to this check → tests for every refused case, mutation check clean, own paragraph in PR body.
- Don't know how to proceed → say "I don't know", stop, ask. Mark guesses as guesses. Unknown beats confident wrong.
- Bugs: find root cause, state it. Symptom fix ≠ fix.
- Measure twice, cut once. YAGNI: fight scope creep; meet user's intent minimally, realistically. No gold-plating, no unasked refactors.
- Rule here fights task → say so loudly, get user's sign-off before breaking it.
- Options → lay them out, recommend one with reasons. Implement nothing until user clearly picks.

## Done means

In this order; later step only once earlier ones hold:

1. Change implemented.
2. Tests added for it (regression test per bug).
3. Tests proven to bite: each fails with change reverted or mutated. Report how (e.g. "22/22 mutations caught"); name what headless tests can't prove. Change touches a mutated file (`make -s mutants-paths`) → `make mutants-diff MUTANTS_DIFF=<diff>` clean, here or in PR's mutation job.
4. `make check` green locally.
5. PR CI green: CI, SonarQube (quality gate, new-code coverage, zero open issues or hotspots: `tools/sonar_issues.py`), CodeQL.
6. Device: run RPM on test phone (see "Device tests"); give user RPM and evidence.
7. With RPM: outline briefly what merging this PR risks and how you mitigated it.

PR opens as draft on first push. Mark ready for review only once steps 1–7 hold and their evidence is posted (visual: project thread; text: PR body).

No phone run when change can't show on phone: docs, CI, build scripts (RPM contents unchanged), tests only. Steps 6–7 skipped; PR says why.

User tests RPM on phone; that test judges feel, lag, transitions. Say exactly what to check on device.

## Device tests

- Destructive operation (format, partition, wipe, restore): loop devices, images, mocks. Real card or drive only when user says that one may be erased, each time.
- Test reaches loop device or image below allowlist check, from test code only. Shipped call given loop device refuses: own test.
- Test phone: on the local SFOS test host via the harness's `local/run.sh` (`muhnschein-sfos-harness`, see its `local/README.md`). Its AGENTS.md rules every phone run (baseline, no blind taps, reboot, language, `clean_slate`). Test accounts only. Never run fork or others' PR code there: any run can root phone.
- Every run starts from named state (`clean`, `fixture:NAME`, `upgrade:FROM`); `state.txt` records it plus RPM name and sha256. `upgrade:FROM` required when change touches stored data or settings.
- Before/after: same start state, same steps.
- Privacy: user stays muhnschein, nothing more. Harness output leaves test host only scrubbed, through its `local/publish.sh`; its AGENTS.md "Privacy". Never type identifiers in: drive serials, volume labels and UUIDs of real media included.
- Harness proves function and frame timing. Feel, lag, transitions stay user's call on device.

## Local checks

- Host deps (Ubuntu 24.04): `./tools/ci/install-host-deps.sh` (Qt 5, pinned Rust), cargo-nextest 0.9.148; cargo-llvm-cov 0.6.16, cargo-mutants 25.0.1, cargo-deny 0.20.2 for their jobs.
- `make check` = comment lint, test-wait lint, changelog fragments, tests of `tools/`; with `Cargo.toml` also rustfmt, clippy (`-D warnings`), host tests. No `Cargo.toml` → Rust steps skipped, here and in CI.
- Every crate: `[lints] workspace = true`; workspace denies `unsafe_code`, `clippy::all`, `unwrap_used`, `expect_used`, `panic`. `diskutil-qt` and binary may allow `unsafe_code` (Qt glue), rest stays denied.
- Mutated on changed lines: `crates/diskutil-core/src` (`MUTANTS_PATHS`). Logic goes there, not into Qt glue.
- `make check` needs cargo-nextest once `Cargo.toml` exists. Mutation, coverage, cargo-deny, RPM may be left to CI: say which.
- `make rpm` = cross-build plus RPM in Sailfish SDK container (docker, `libc6-i386`); `make check-rpm` = no library search path, TLS alignment for libhybris, `main` exported for silica-qt5 booster (`-Wl,--export-dynamic-symbol=main`), installs in target, libraries resolve. Expects `rpm/sailfish-disk-utility.spec` packaging `prebuilt/sailfish-disk-utility`, cargo feature `sailfish` in binary crate. CI job "Sailfish OS 5.2 aarch64 RPM" runs both, keeps RPM as artifact `sailfish-disk-utility-aarch64`.
- Local failure → rerun on untouched `main` before calling it environment.
- Iterating → run only what change touches. Before every push: full `make check`. Docs-only PR: no build or test jobs (`tools/ci/changes.sh`).
- Gate red → fix code, never loosen gate.
- Mutant exclusion (`.cargo/mutants.toml`) only with proof it changes no observable behaviour, in commit body and PR.
- New dependency must earn its keep: well maintained, widely used, more than someone's pet project, builds at Rust 1.95, pure Rust preferred, `cargo deny --locked check` clean (new licence, second version, ignored advisory only with reason in `deny.toml`). Say why in PR.
- New CI action: pinned to commit, version beside it (`# v1.2.3`: Dependabot updates both).

## New tests

Every added or changed test, before push:

- Honest: fails when behaviour its name claims breaks; "Done means" step 3 proves it. No assert that cannot fail: tautology, check of own setup, assert in branch or loop that may not run, discarded result, timeout read as answer.
- Waits on signal or condition only. No sleep, wall-clock assert. Timeout = hang guard: seconds for work of milliseconds. Fixed wait only for "nothing happens", where no event exists; test name says so.
- `make check` runs `tools/test_waits.py`: sleep, `pump(N)`, `spin(N)` in test code only in shared helpers (`crates/<crate>/tests/wait/mod.rs`, `tests/qml/wait.js`), on a paused tokio clock, or in function whose name has `nothing`, `never`, `no`, `not`, `none`, `stay`, `stays`, `only`.
- Parallel-safe: passes alone and among 32 others. Own tempdir; no fixed port or path, shared HOME/XDG, env or cwd change, global state across tests.
- Runner stalls any thread any time for hundreds of ms: test still passes.

## UI and words

- Silica stock components, built like Jolla's own pages. Feature reference: gnome-disk-utility.
- "Design first" / "no PR yet" → artboard on design canvas, wait for approval, then code.
- Every string `qsTrId()` with `//%` engineering English. A count in a text → one `%n` plural string, never "(s)".
- Destructive action names drive and what is lost, and needs its own confirmation.
- Host QML tests have no Silica: looks and gestures unproven until device test. Say so.
- Phone = battery: no always-running animations, timers, polling. Idle in background = 0 % CPU.

## Comments and docs

- Caveman-full = drop articles, filler, pleasantries, hedging. Fragments OK, short words. Identifiers, paths, code, errors exact.
- No code comments: no why, no issue reference, no TODO, no doc comment, no commented-out code, in any source, build or config file. Names and tests say what code does. `make check` runs `tools/no_comments.py`; `--fix` removes them.
- No workarounds for this rule: no comment archive, no comment text hidden in strings or names.
- Kept, because a tool reads them: shebang; SPDX line 1 (line 2 after shebang); `//%` lupdate source text; bare `// NOSONAR`; `/// # Safety` section right above a `pub unsafe fn`; version beside a pinned action. Not checked: `third_party/`, fixtures, `doc/`, `store/`, `translations/`, Markdown.
- SPDX `GPL-3.0-or-later` on every source file.
- `doc/*.md`, this file: caveman-full. What is true now and why; keep constraints. No changelog, history, story (git's job).
- `README.md`, `CHANGELOG.md`, `changelog.d/`, release notes, forum posts: plain prose for users, as short and to the point as possible.
- User-visible change → own file `changelog.d/<PR number>.md`, same PR. Number: push, open draft PR, read its number, add fragment in next commit; never guess. One `- ` line per change, plain prose, no `([#N])` link: `tools/changelog.py --collect` adds it. Never edit `CHANGELOG.md` outside a release.
- No plans, research notes, scratch files in repo.

## Git and PRs

- One branch, one PR per task. Stacked PR only when asked. PR's base changed → close and reopen it: else checks of old base stand.
- Unrelated finding → tell user; separate PR or issue, not this PR.
- Commit and PR titles: Conventional Commits, plain language, say outcome: `fix(format): a FAT label keeps its accents`. Types `feat` `fix` `perf` `refactor` `test` `docs` `ci` `build` `chore`; scope = app area or subsystem. Body says why, plain prose; brief, to the point. CI checks PR title and changelog fragment (`tools/ci/pr-rules.sh`).
- PR body: the problem in a sentence or two, then how you fixed it. End with the model and harness that did the work. Describes PR as it is now: no history, no earlier rounds.
- Final diff: no debug logging, no leftovers.
- Evidence shown, not just described: UI → before/after device screenshots; motion → GIF or mp4; non-visual proof (tests, mutations, logs) → text. Visual in project thread, text in PR body, never on GitHub: no `evidence/` branches, no uploads, no assets in any branch.
- Flaky test → find and fix cause. Never add retries, never re-run CI until green, never skip test or loosen assert. One re-run OK only for infra failure before any test ran (runner lost, apt mirror timeout); say so.
- Merge only on user's explicit go. Merge commit, not squash/rebase.
- Before asking for merge go: `main` moved since PR's last green run → merge `main` in, CI green again.

## Releases

- Only on user's go. Latest `main` commit green first, Sonar included: check main, not just PR.
- Strict semver: nothing breaking → minor. Version in `rpm/*.spec`, `Cargo.toml`, `sonar-project.properties`.
- Release PR (`chore(release): X.Y.Z`): `python3 tools/changelog.py --collect`, then `## Unreleased` → `## X.Y.Z`. `changelog.d/` empty at tag.

## Subagents

- Models: only ones on cost/intelligence Pareto frontier ([Artificial Analysis](https://artificialanalysis.ai/), [Slopalytics](https://slopalytics.com/)). Cheapest frontier model that does the job well. If user names model for task, use that.
- Delegate only with tight, written scope. Cheap-model output gets strong-model review.

## Reporting

- Replies to user: caveman-full (see Comments and docs).
- Lead with result. Say what was verified, what wasn't, what is guess.
- Non-green step → name it and why. Never hide.
- Bug report → search GitHub issues first, link match.
