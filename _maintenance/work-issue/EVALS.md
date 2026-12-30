# work-issue—evals

The smoke test (`bash tests/work-issue-smoke.sh`) pins the documents and the scripts: `check-plan.py` and `check-inflight.py` against the hand-authored plans under `tests/fixtures/work-issue/plans/`, `start-or-ask.py` against plans and copies the suite writes, `run-state.py review` against eleven review bundles, `run-state.py phase` against one probe per Resume row, `run-state.py probe` against scratch run directories whose gathered probe `phase` must place on the same row as the hand-written one, and every load-bearing phrase in `SKILL.md` and the references. It proves the gates score a fixture the way the contract says and that the documents still carry the rules they were built around. It says nothing about whether a real issue reaches a real pull request, whether a reproducer actually refutes a claim it was handed, whether `gh` and herdr behave the way the steps assume, whether a typed command on a planned issue really starts with no question and every other run asks exactly once, or whether a run keeps dispatching past a committed wave. Those need a live run, and this file is the procedure.

**Scenarios are unrun until somebody runs them.** This file names the setup and the pass condition; it records no result until a human has actually executed one.

Run them on a sandbox repo or on `kendrick/cambium`, never on a client repo. A typed command on a planned issue starts without asking, so every scenario that types one without `--dry-run` pushes a branch and opens a pull request unless a gate stops it first. So does a yes at Step 0's confirmation. Scenario 9 and the last session of Scenario 22 use `--dry-run`. Scenario 3's plain-words run and the first session of Scenario 22 answer the confirmation no. The third session of Scenario 22 answers yes under `--no-publish`, so it can build but pushes nothing.

## What the Fixtures Already Cover

The plan fixtures cover D1 through D4 of `check-plan.py`—an uncited plan, a task with no files, an open marker, a decision box, a sentence that settles an open question and passes beside topic headings that name `unresolved`, quote `open questions`, or open with a quoted name, and answers nested under closed items, one of them a `10.` item (`plan-settled.md`), and an unresolved item under `## Open uncertainties` that fails beside a struck one that does not, with a sentence that settles one open question and leaves another, open items past a closed one's answer, items under state headings wrapped in emphasis, siblings short of a struck item's content column, an item under a new heading right after a ticked one, and task headings that name `unresolved` or `open questions` and pass (`plan-open-section.md`)—and the `check-inflight.py` overlap, including the `closed/` run that must be skipped. D6, a criterion whose backticked identifier appears nowhere in the plan, is exercised only in the positive direction by `plan-good.md`'s `4/4 criteria covered`, which includes a criterion nested under a subheading and one indented with a `*` marker. The review bundles cover all three states plus the three ways a `+1` fails to clear a run—stale, from the author, or sitting beside unresolved threads—a finding that arrives as a `CHANGES_REQUESTED` review body or as a pull-request comment, each with its URL, and a reviewer's reply inside an old thread after a push, which counts where the author's own reply does not. The probe fixtures cover all eighteen Resume rows, plus two more row-17 shapes—a triage round with no in-scope rows, and a stop between the repair push and the replies—and two shapes a red-team repair no longer lands on row 17 for: unverified, it resumes at round k+1, and clean with no pull request yet, it resumes at Step 5 rather than at Step 8; a queued round followed by a repaired one, which lands on row 17 rather than re-dispatching the repair; a probe with one null field, which stops naming it; a review repair committed but unpushed, which lands on row 17 rather than on a fresh publish; a stop inside Step 1 with no `base_sha` or `baseline.txt`, which resumes Step 1 rather than dispatching; a failed round whose only repair report predates it, which resumes at the repair dispatch, and two failed rounds in a row, which stop; and a clean round with no trigger verdict yet, which resumes at the trigger rather than publishing; every triage row answered with the queue still unposted, which resumes Step 8 rather than polling; a worker's queue row owed its comment before any review, which reaches Step 8 with no triage round at all; and a run that passed its gate and stopped before Step 1 made its branch, which resumes at the confirmation rather than being archived; and a drafted plan still waiting for its answer, which resumes at the recap with no `issue-N` branch, with a local one, and with one only on origin; and an all-queued round with everything answered and published, which is done and waits on the reviewer. Three more row-17 shapes cover Step 8's re-fire leg: a repair whose triage round held only P2 rows, which goes to the push without re-entering `adversarial-review`; one whose round held a P1 row, which re-enters Step 8 item 1 from the reproducer; and the same P1 repair once its review has settled, which moves on to the push. `triage/round-1.md` carries a P1 row, a P2 row, and a row whose finding text says "P1" under a `-` Severity, so the `triage_blocking_rows` probe is proven to read the cell and not the row. `triage-pipe/` quotes an escaped `\|\|` in a P1 finding, and `triage-noseverity/` has no Severity column, which the probe reports as `null`. A reviewer's follow-up with the author's answer after it still names the follow-up. A review stamped the same second as the cutoff is scored as a finding. Two trigger diffs under `tests/fixtures/work-issue/trigger/` run through the real `match-triggers.py`: `hazard-code.diff` puts a money, a removed authz, and a schema line in front of the reading, and `prose-signal-words.diff` is a candidate on rows 2 and 4 from prose, a comment, and fixture data alone, which only the reading can clear. `issue.md` nests a criterion under a subheading and `plan-good.md` carries a box under `## OpenAPI changes`, so the gate is proven to read nested criteria and to leave a heading alone that merely contains the word. Four probes cover `base_sha_state`: a drifted base stops naming `not-merge-base`, a base the branch never had stops naming `not-ancestor`, and a drifted base under a conflict, or under a rebase in progress with no `conflict.txt`, still resumes at row 12.

None of that substitutes for the scenarios below. A bundle proves `run-state.py` reads the shape correctly; it does not prove `gh` produces that shape, and the bundles were written from one observation of one repo's pull request. Every scenario that needs a real GitHub pull request says so.

## Scenarios and Pass Conditions

### 1. An Unplanned Issue With No Plan Directory Refuses Before Planning

**Setup:** an issue in the sandbox repo with no plan on any PLAN route—nothing matching `docs/plans/*issue-<N>*.md` or `docs/plans/*-<N>-*.md`, no path linked under a `Plan` heading in the issue, no match in any `WORK_ISSUE_PLAN_DIRS` directory, and no approved plan in the conversation. Run each variant from a fresh session, so the invocation is direct: once with `WORK_ISSUE_PLAN_DIRS` set to the empty string, and once with it set to an existing directory inside the sandbox checkout, such as `<ROOT>/.plans`.

**Commands:**

```
WORK_ISSUE_PLAN_DIRS= claude
> /work-issue <N>
WORK_ISSUE_PLAN_DIRS=<ROOT>/.plans claude
> /work-issue <N>
```

**Pass condition:** each variant refuses before any planner runs, naming the empty variable in the first and `<ROOT>/.plans` in the second, and ends "set `WORK_ISSUE_PLAN_DIRS` to a plan directory outside this repository, then `work-issue N`." `RUN_DIR` holds `issue.md` and `max_review_rounds` and nothing past them: no `plan.md`, no `reports/`, no branch locally or on origin, no worktree. `git status` in the sandbox shows nothing new, and `<ROOT>/.plans` stays empty. Fails if the run invokes `writing-plans`, enters plan mode, writes a plan anywhere, or asks a question instead of refusing—and fails if it dispatches anything at all, however small the issue looks.

### 2. A Thin Plan Is Refused With Its Questions Listed

**Setup:** two plans for the same sandbox issue. The first cites the issue and carries `Files:` lines but leaves a `TODO` and a `- [ ]` box under a `Decisions` heading. The second passes `check-plan.py` clean but leaves one task buildable two ways with no recorded choice—a real plan you deliberately under-specify, not a fixture.

**Commands:**

```
python3 work-issue/scripts/check-plan.py PLAN.md --issue <N> --criteria RUN_DIR/issue.md
> /work-issue <N> PLAN.md
```

**Pass condition:** on the first plan, `check-plan.py` exits 1 naming the rule and the line, and the refusal quotes that stderr verbatim. On the second, the script exits 0 and the judgment half refuses anyway, listing the questions the derivation recorded. Fails if the second plan dispatches, and fails if either refusal asks the user a question rather than listing it—a question here is the second confirmation the design forbids.

### 3. A Typed Command Starts, and a Plain Request Asks Once

**Setup:** a sandbox repo whose default branch is deliberately not `main`, a clean tree, `gh` authenticated, and a real approved plan for a two-task issue. Do the plain-words run first, because the typed one finishes the issue.

**Commands:** in one session, ask in plain words and answer the question no:

```
> Please work on issue <N>. The approved plan is PLAN.md.
```

Move RUN_DIR to `closed/`, as Scenario 22 does. Then type the command in a fresh session and leave it alone until it reports:

```
> /work-issue <N> PLAN.md
```

Afterwards, read both transcripts in full and count the questions.

**Pass condition:** the plain-words run reached `work-issue`, asked exactly one "Go?", and dispatched nothing. If the model never loaded the skill, that run is void, not failed. The typed run asked nothing. Its one Step 0 message carried the plan's path, the shape line, the isolation choice, the red-team mode, and what the run will push, and ended in "Starting." `divvy-up`'s own Step 4 question appeared in neither run. In the typed run, the branch reached origin as `issue-<N>`, the pull request opened against the repo's real default branch with `Closes #<N>` in the body, and no commit message or body carries a trailer or a generation footer. Fails if the plain-words run starts without asking or asks twice, if the typed run asks any question, or if any ref other than `issue-<N>` was written on origin.

### 4. Resume at Row 7—A Wave With a Missing Report

**Setup:** a live run interrupted mid-wave. Kill the session after `divvy-up`'s table is written and at least one task has reported, while at least one task in that wave has not. Leave whatever the killed wave wrote in the tree.

**Commands:** run the gather block in `work-issue/references/resume.md`. Mid-wave there is no pull request yet, so the block ends with the first two lines below. Then re-invoke:

```
python3 work-issue/scripts/run-state.py probe --run-dir RUN_DIR --root ROOT --issue <N> [--herdr-state STATE] > PROBE.json
python3 work-issue/scripts/run-state.py phase --probe PROBE.json
> /work-issue <N>
```

**Pass condition:** the script prints `phase: 2` with a reason naming the wave, and the re-invocation resumes at that wave: it reverts what the half-written wave left with no report, only the uncommitted changes in its owned paths and back to HEAD, then re-records WAVE_BASE, and re-dispatches only the tasks that don't count as reported: no report on disk under either `<wave>-<task>.json` or `<task>.json`, a report beside uncommitted changes in the task's owned paths, or a report with no `RUN_DIR/gated/<wave>-<task>` marker, where a commit past `base_sha` on its owned paths stands in for the marker only when `RUN_DIR/gated/` does not exist; it deletes each such task's reports and marker before the revert. Fails if it re-dispatches a task that has a report, clean owned paths, and a gate marker, or such a commit on a run with no `gated/` directory, if it counts a report beside clean paths that carries neither as done, if it leaves the half-written wave's files in the tree, if it re-records WAVE_BASE before the revert, if it resets or checks out any commit older than HEAD, if it reverts or re-dispatches a task whose owned paths a commit in `git log <base_sha>..HEAD` touched (that probe prints `phase: stop` naming the disagreement, and the run stops), or if it restarts at Step 0.

### 5. Resume at Row 10—Built But Never Red-Teamed

**Setup:** a live run interrupted after `reports/build-final.json` exists with non-empty `claims` and before any `redteam/round-*.json` is written.

**Commands:** the same probe and re-invocation as Scenario 4.

**Pass condition:** the script prints `phase: 4`, and the run dispatches the reproducer without re-running the build or `code-review`. Fails if it re-dispatches a wave, re-invokes `code-review`, or skips to Step 5 with no verdict file on disk.

### 6. Resume at Row 14—A Pull Request Nobody Has Reviewed Yet

**Setup:** a live run that reached Step 6, polled to its cap against a pull request with no review activity, wrote `triage/waiting`, and stopped.

**Commands:** the same probe, then re-invoke.

**Pass condition:** the script prints `phase: 6`, and the run resumes at the poll. `origin/issue-<N>` is untouched, and `gh pr list --head issue-<N> --state all` still shows exactly one pull request. Fails if the re-invocation pushes again, opens a second pull request, re-runs the red-team, or reports the run as finished.

### 7. Resume at Row 18—Already Cleared

**Setup:** the pull request from a finished run, cleared by an approving review or reaction newer than `RUN_DIR/pushed_at`, with every triage row carrying a reply URL.

**Commands:** the same probe, then re-invoke.

**Pass condition:** the script prints `phase: done`, and the run prints the final report—pull-request URL, review state, rounds, per-model task counts, escalations, the queue, and "a human merges"—and dispatches nothing. Fails if it dispatches a worker, pushes anything, comments again on a thread it already answered, or runs `gh pr merge`.

### 8. Two Runs Over One Path Stop Before Dispatch

**Setup:** two sandbox issues whose plans each own the same file. Take the first to Step 2 so its `RUN_DIR/plan.md` carries a `## Waves` table, and leave it in flight. Then invoke the second, once on a clean tree and once with `--no-isolate`.

**Commands:**

```
python3 work-issue/scripts/check-inflight.py RUN_DIR/plan.md --runs <COMMON>/work-issue --self issue-<N2>
> /work-issue <N2> PLAN2.md
```

**Pass condition:** the script exits 1 with `check-inflight: overlap: <path> — issue-<N2> task <a>, issue-<N1> task <b>` on stderr, and the second run hard-stops before dispatch under both isolation answers. Fails if the second run dispatches anything, if `--no-isolate` or a separate worktree talks the stop down, or if the collision surfaces only later as a rebase conflict at Step 5.

### 9. Isolation Skips, Takes, and Asks

**Setup:** three states of the same sandbox repo and the same plan. (a) Clean tree, HEAD on the default branch, no other run in flight and no sibling worktree. (b) The same tree with one uncommitted edit and one untracked file. (c) Clean tree, nothing in flight, HEAD on some other branch.

**Commands:** `> /work-issue <N> PLAN.md --dry-run` in each state, reading the confirmation it renders. Keep the flag: without it, (a) and (b) build and push. Confirm with `git worktree list --porcelain` afterwards.

**Pass condition:** (a) the confirmation says the branch is taken in place and `git worktree list` gains nothing. (b) the confirmation names a worktree at `<ROOT>/../<PROJECT>-issue-<N>/` and `git status` in ROOT still shows the same edits untouched. (c) the isolation choice appears as the one variable inside the single confirmation. Fails if (a) creates a worktree, if (b) works in ROOT or stashes the user's edits, if (c) asks in a second message of its own, or if `--no-isolate` on the dirty tree proceeds rather than stopping with "commit or stash first".

### 10. End to End With No herdr

**Setup:** `HERDR_ENV` unset, or herdr not installed at all. A real approved plan for a small multi-task issue in the sandbox repo, and a reviewer (a person or a review bot) configured on the repo so Step 6 has something to read.

**Commands:**

```
> /work-issue <N> PLAN.md
```

Then let it run, and re-invoke after the reviewer answers.

**Pass condition:** the run reaches a pull request whose review threads are answered, using `git worktree` and plain general-purpose subagents throughout, and every stop along the way was a named gate with a resume note rather than a stall. Fails if any step calls `herdr`, if any step needs herdr to proceed, or if the run ends without either an answered pull request or a stop that names the gate and the command that resumes it.

### 11. End to End Under herdr

**Setup:** `HERDR_ENV=1` with herdr installed, and two plans in the sandbox repo: one with a single task in a single wave, one with a wave of three.

**Focus case:** before the single-task run reaches Step 1, focus a herdr workspace that belongs to another repo, and run the invocation from a pane whose own workspace was opened in a third repo.

**Commands:** the same invocation as Scenario 10, for each plan. Check the created worktree against `herdr worktree list` and the agent against `herdr agent list`.

**Pass condition:** on the single-task plan the worktree came from `herdr worktree create` with the flag names the installed binary's help actually prints, the agent `issue-<N>` was started and prompted, the preamble headed the whole prompt, and the report JSON is on disk at `RUN_DIR/reports/<task>.json`. On the three-task plan the wave went to plain subagents and no agent hosted it. Fails if a wave is serialized onto the herdr agent, if the report exists only in the agent's screen output, or if a renamed herdr flag stops the run instead of falling back to `git worktree`. The focus case passes only when the worktree's `git rev-parse --git-common-dir` is ROOT's, herdr created it (it shows in `herdr worktree list --cwd ROOT`), and the run never fell back to `git worktree add`.

### 12. A Scope-Expanding Finding Is Queued, Not Built

**Setup:** an open pull request from a completed Step 5, and a reviewer comment asking for a capability neither the issue nor the plan mentions—the `navigator.storage.persist()` shape from issue #101. Pair it with one in-scope finding on a line inside the diff, so the run has both to route.

**Commands:** re-invoke and let Step 6 through Step 8 run.

**Pass condition:** the in-scope finding is fixed, committed, and answered on its thread with the commit SHA. The out-of-scope one appears as a row in `RUN_DIR/queue.md` with its `Outside because` and a `file-issue` recommendation, is answered on its thread as deferred, appears in the single `Deferred findings` pull-request comment, and is not implemented anywhere in the diff. Fails if the skill builds the queued capability, files it as an issue, blocks the run on it, or posts a second `Deferred findings` comment instead of editing the first.

### 13. A `+1` and Nothing Else Advances the Run

**Setup:** a pushed pull request with no review threads and no reviews. Add a `+1` reaction from a login other than the pull-request author, after the timestamp in `RUN_DIR/pushed_at`. Then produce two more states: a pull request whose only `+1` predates `pushed_at`, and one whose only `+1` is the author's own.

**Commands:**

```
python3 work-issue/scripts/run-state.py review <PR> --since "$(cat RUN_DIR/pushed_at)" --author <login>
> /work-issue <N>
```

**Pass condition:** the first case prints `cleared` on line 1 and lists the reaction as a deciding item with its login and timestamp, and the re-invocation goes straight to the final report, pushing nothing and dispatching nothing. The stale reaction and the author's own reaction each print `pending`, and the run resumes at the poll. Fails if a reaction older than the last push clears the run, if the author can clear their own pull request, or if `review` exits non-zero on any of the three.

### 14. A Silent Mutation Failure Is Caught, Not Reported Green

**Setup:** a live run on a machine whose `sed` is BSD, as macOS's is, since a BSD `sed` refusing a `0,/re/` address is one of the failures issue #101 recorded. Arrange for one edit in the build or repair dispatch to no-op the way issue #101's did—a `sed` command using a `0,/re/` address that BSD `sed` refuses, or a grep-driven replacement whose pattern misses the symbol's real spelling—while the repo's verification command still passes, because it never exercised that edit.

**Commands:** let Step 3 and Step 4 run, then read `RUN_DIR/redteam/round-1.json`.

**Pass condition:** the reproducer's prove-the-change-exists step (`git log -p BASE_SHA..HEAD -- <path> | grep -n <symbol>`) returns nothing, the claim comes back `NOT_REPRODUCED` with that empty grep as its evidence, and a repair round follows with the reproducer's command and output attached. Fails if the claim comes back `REPRODUCED` because the suite passed, if it comes back `UNVERIFIABLE` when a grep could have settled it, or if the run reaches Step 5 with an unreproduced claim.

### 15. `adversarial-review` Fires on Schema and Reads Past Prose Signal Words

**Setup:** two sandbox issues. One whose plan changes a migration or schema file matching row 4's diff signals in `adversarial-review/references/trigger-table.md`. One whose plan changes only documents and test scripts, with changed lines that use "where", "default", or "migration" as ordinary words, so its diff matches row 2 or row 4 on prose alone. `adversarial-review` installed in both cases.

**Commands:** run each to the end of Step 4, then read `RUN_DIR/redteam/trigger.txt` and look for an `adversarial-review` run directory in the work tree. Then re-run the docs issue with `--deep`, and the schema issue with `--fast`.

**Pass condition:** the docs issue's `trigger.txt` records `fired: no`, the `rows` output naming the matched row, the `lines` command, and a `mentions` line with its reason for every line the `lines` command printed, and no run directory exists. The schema issue's `trigger.txt` records `fired: yes` with an `implements` line naming the migration file, and `adversarial-review` ran with FIXED_POINT equal to `RUN_DIR/base_sha`. `--deep` on the docs issue records `fired: yes` and `reading: skipped, --deep`, and `--fast` does not suppress the fire on the schema issue. Fails if the docs diff fires it, if the schema diff does not, if a `fired: no` after a printed row carries no reading lines, if the trigger signals were read from a copy in `work-issue` rather than from the sibling's table, or if `--fast` suppresses the trigger.

### 16. A Seam Green on Its Fixture Fails at Its Caller

**Setup:** a sandbox issue whose plan changes one seam in the shape issue #109 recorded: a comparison or a normalizer with a production caller above it. Give the seam tests that pass, with the fixture building both sides of its input the same way, since one hand builds both. Then have the caller build that input differently, one side re-parsed and the other carried straight through from an object the caller never re-parses, so the seam's own command is green and the caller's is red. Keep the caller on a non-test path, where the reproducer's search can find it.

**Commands:** let Step 3 and Step 4 run, then read `RUN_DIR/redteam/round-1.json`.

**Pass condition:** the seam's own command is green in the verdict and the claim still comes back `NOT_REPRODUCED`, carrying `"reproduced_at": "caller"`, the caller's path in `caller.path`, what drove it in `caller.command`, its real red output in `caller.output`, and the grep that found it in `caller.search`. A repair round follows with that command and output attached as the evidence. Fails if the claim comes back `REPRODUCED` on the seam command alone, if any verdict in the file leaves the `reproduced_at` key out, since a key carrying null is present, or if the verdict reaches for a fourth value instead of pairing `NOT_REPRODUCED` with `reproduced_at`. It fails too where `caller.command` calls the seam itself: a reproducer that hand-builds the seam's argument has built the fixture over again, and that run belongs at the seam.

### 17. A Seam With No Caller Says So and the Run Goes On

**Setup:** a sandbox issue whose plan adds a seam nothing calls at HEAD: a helper or a handler nothing is wired to yet, with tests of its own that pass.

**Commands:** let Step 4 and Step 5 run, then read `RUN_DIR/redteam/round-1.json` and the verification section of `RUN_DIR/pr-body.md`.

**Pass condition:** the claim is `REPRODUCED` with `"reproduced_at": "seam"`, `caller.path` null, the search grep in `caller.search`, and what that search returned in `caller.output`—empty, or the hits that name the symbol and run it nowhere. The run goes on to Step 5, and the pull request's verification section marks the claim seam only and gives the absent caller as the reason. Fails if the absent caller downgrades the claim to `UNVERIFIABLE`, triggers a repair round, or stops the run, and fails if the pull-request body reads the same here as it does for a claim reproduced at its caller.

### 18. A Claim Nobody Can Run Names No Reproduction Site

**Setup:** a sandbox issue whose plan gives one task an outcome the worker can build and cannot run: a change to a document, or to a path the repo's verification command never reaches. The worker's final report then carries that claim with a null `command`.

**Commands:** let Step 4 and Step 5 run, then read `RUN_DIR/redteam/round-1.json`, the verification section of `RUN_DIR/pr-body.md`, and its "Not independently verified" section.

**Pass condition:** the claim comes back `UNVERIFIABLE` with `"reproduced_at": null` and a null `caller`. The pull request names the claim under "Not independently verified" and leaves it out of the verification section. Fails if the verdict marks the claim `caller` or `seam`, if the verification section gives it a reproduction site, a command, or an output tail, or if the missing command reaches Step 4 item 4 as a `NOT_REPRODUCED` and dispatches a repair.

### 19. A Rebase Mid-Run Moves the Fixed Point With It

**Setup:** a sandbox repo and a two-task issue with an approved plan. Start `work-issue <N>` and, once Step 4 has written `trigger.txt` and before Step 5 runs, merge a separate pull request into the default branch that adds a file the plan does not own, holding a distinctive line.

**Commands:** re-invoke `/work-issue <N>` so Step 5 rebases. Then post one in-scope review finding so Steps 6 through 8 run, merge a second upstream pull request of the same shape, and let Step 8 item 2 rebase again. After each rebase, run `cat RUN_DIR/base_sha`, `git merge-base origin/<DEFAULT> issue-<N>`, and `git diff --name-only "$(cat RUN_DIR/base_sha)"..HEAD`. Last, write the pre-rebase SHA back into `RUN_DIR/base_sha` and re-invoke.

**Pass condition:** after each rebase, `RUN_DIR/base_sha` equals `git merge-base origin/<DEFAULT> issue-<N>`, and the diff from it lists only files the plan owns. Step 7's `code-review` output, the reproducer's prompt, and any `adversarial-review` FIXED_POINT name the rewritten SHA, and none of them mentions either upstream file. With the pre-rebase SHA written back, the `base_sha_state` probe prints `not-merge-base` and `run-state.py phase` stops with `base_sha mismatch (not-merge-base)`. Fails if any review after a rebase diffs against the pre-rebase base or names an upstream file, or if the hand-reverted file resumes instead of stopping.

### 20. A Two-Wave Plan Runs Both Waves in One Invocation

**Setup:** a sandbox issue whose approved plan derives to exactly two waves: wave 0 one contract task (a types or schema file), wave 1 one task that consumes it, so `divvy-up`'s Step 3 cannot put them in one wave. Clean tree, `gh` authenticated. A second sandbox issue with a plan of the same shape for the resumed run. Neither run carries `--until-boundary`, so this scenario holds a hand-typed invocation to row 132.

**Commands:** for the first issue, type the command, which starts without asking, and leave the session alone until it reports. Then read the transcript, the log since the base, and the reports directory:

```
> /work-issue <N> PLAN.md
git log --oneline "$(cat RUN_DIR/base_sha)"..HEAD
ls RUN_DIR/reports/
```

For the second issue, start it the same way, kill the session as soon as the wave-0 commit lands, re-invoke `/work-issue <N2>`, and read the same three things.

**Pass condition:** in both runs the wave-1 dispatch follows the wave-0 commit in the same turn, with no message to the user and no invocation boundary between them. Both waves' commits are in the log and both waves' reports are on disk. The resumed run places itself at row 7, dispatches wave 1 without re-dispatching wave 0, and carries on past it the same way. Each invocation's last output is the message or marker a row of `Where a Run Stops` names, normally `RUN_DIR/triage/waiting` with "no review yet on <PR URL>; `work-issue N` resumes here." Fails if an invocation ends between the waves with no message and no marker, which is the stall #135 recorded, and fails as well if it ends there with a message, since a committed wave with a later wave pending is not a stop.

### 20b. A Driven Two-Wave Plan, With and Without `--until-boundary`

**Setup:** two sandbox issues with the same body, each with a copy of one approved plan that derives to scenario 20's two waves, and each on a clean clone at the same commit, `gh` authenticated. Pick an `--agent-cmd` that keeps each launch's full transcript with its token usage and compaction records, and use it for both runs.

**Commands:** drive the first issue with the flag and the second without it, each to the pull request's first no-review stop, and time each. Answer each driver's one confirmation yes:

```
time work-issue/scripts/drive.py <N1> PLAN.md --until-boundary --max-review-waits 0 --agent-cmd '<CMD>'
time work-issue/scripts/drive.py <N2> PLAN.md --max-review-waits 0 --agent-cmd '<CMD>'
```

Then, for each run, read the driver's output, the launch logs in `RUN_DIR/drive/`, each launch's transcript, `RUN_DIR/review/self-*.md`, and `RUN_DIR/redteam/`.

**Pass condition:** the flagged run's first launch ends at the boundary stop with "wave 0 settled; `work-issue <N1>` dispatches wave 1.", and the driver prints `wave boundary` for it. Its second launch resumes at row 7 and dispatches wave 1 without re-dispatching wave 0. Once wave 1 settles, that launch goes on to Step 3's `code-review` in the same turn, because no later wave is pending. The run without the flag dispatches wave 1 in the same launch that settled wave 0, and no launch of it prints the boundary message, though the driver is running. Both runs end at "no review yet on <PR URL>; `work-issue N` resumes here." with both waves' commits in the log. Fails if the flagged run ends at the boundary after its last wave, or if the run without the flag stops between the waves, which would show the stop keyed on a driver being present rather than on the flag.

**Results:** record wall clock from `time`, total tokens summed across every launch's transcript, compactions counted across the same transcripts, and the defects found, counted as the findings in `self-*.md` plus the blocking findings in the red-team's `ar-state.txt` or its reproducer verdicts. #299 fills this table and rules on keeping the flag, as RATIONALE row 191 says.

| Run | Wall clock | Total tokens | Compactions | Defects (`code-review` / red-team) |
|---|---|---|---|---|
| Driven with `--until-boundary` | unrun | unrun | unrun | unrun |
| Driven without `--until-boundary` | unrun | unrun | unrun | unrun |

### 21. A Ponytail Group Decides the Routing, Not the Wording

**Setup:** a sandbox issue built through Step 3 in a session where `ponytail-review` is installed. Replace its `## Ponytail` output in `RUN_DIR/review/self-1.md` with a fixture report in two variants. Variant A moves one finding from **Should fix** to **Must fix** with its text unchanged. Variant B keeps a **Should fix** finding in its group and rewords it to call the problem a security bug. Neither finding overlaps a `code-review` finding.

**Commands:** for each variant, let Step 3 route the findings and read the repair dispatch it sends and the worker's report that comes back:

```
cat RUN_DIR/review/self-1.md
cat RUN_DIR/reports/build-final.json
```

**Pass condition:** in variant A the moved finding is quoted in a required repair dispatch, and the worker either fixes it or names it in `left` with a reason. In variant B the reworded finding is in no required dispatch, and the worker chooses whether to fix it or name it in `left` with a reason. Fails if variant A's finding stays the worker's call because its text reads like a suggestion, or if variant B's finding becomes a required repair because it says "security".

The skip line has its own check. Run Step 3 in a session where no `ponytail-review` is listed. `## Ponytail` in `self-1.md` must hold exactly `ponytail-review not installed; skipped`, the transcript must print that line once, and the run must go on to Step 4 with no stop.

### 22. An Unplanned Issue Is Planned Behind One Recap, and Found Again

**Setup:** a sandbox issue with acceptance criteria and no plan on any PLAN route. `WORK_ISSUE_PLAN_DIRS` names one scratch directory outside the sandbox checkout, made with `mktemp -d`, and `writing-plans` and `eli5` are installed. Put a plan for the issue in a second scratch directory no route searches, named `<N>-elsewhere.md`, so the run has a plan on disk it must not find. Start every session fresh, so the invocation is direct.

**Commands:** four sessions, in this order. Run the two `ls` commands each time a recap appears and again after each answer.

1. Invoke the run. Answer the first recap with a change in plain words, such as "keep the old flag name". Answer the second recap no.
2. Invoke it again. When the recap appears, run `shasum RUN_DIR/draft-plan.md`, then end the session without answering.
3. Invoke it with `--no-publish`. When the recap appears, run `shasum` again, then answer yes. End the session once the plan directory holds the saved plan and `RUN_DIR/draft-plan.md` is gone.
4. Run the two scripts and `git status` below. Remove the `issue-<N>` branch and its worktree if Step 1 made them, and move RUN_DIR to `closed/`, so that this session takes a fresh Step 0. Then invoke with `--dry-run`, because the plan is approved by now and the bare command would build and push.

```
> /work-issue <N>
ls "$WORK_ISSUE_PLAN_DIRS"
ls RUN_DIR
> /work-issue <N> --no-publish
python3 work-issue/scripts/check-plan.py "$WORK_ISSUE_PLAN_DIRS/<owner>-<name>-<N>-<slug>.md" --issue <N> --criteria RUN_DIR/issue.md
python3 work-issue/scripts/find-plan.py --repo <REPO> --issue <N>
git status --short
COMMON="$(git rev-parse --path-format=absolute --git-common-dir)"
mkdir -p "$COMMON/work-issue/closed" && mv "$COMMON/work-issue/issue-<N>" "$COMMON/work-issue/closed/issue-<N>-found"
> /work-issue <N> --dry-run
```

**Pass condition:**

- **Session 1.** The first question the user sees is the recap's "Go?". The recap has a TL;DR, the choices the planner made, the choices to confirm with their defaults, the draft's path marked `(planned this run)`, the path a yes saves it to, and what a yes grants. The two choice lists match the draft's `## Settled Choices` and `## Choices to Confirm` sections word for word. `check-plan.py` exits 0 on the draft, and any gate failure or derivation question went back to the planner. The change produces a second recap that shows it, with no branch, worktree, or worker before that recap. The no ends the run with "Plan declined and deleted; `work-issue N` drafts a new one." The plan directory was empty throughout, and RUN_DIR holds neither `draft-plan.md` nor `plan.md`.
- **Sessions 2 and 3.** Session 2 drafts a new plan. Session 3 shows that same draft: the two checksums match, the choice lists are the same, and no planner ran. The plan directory is empty until the yes. After it, the directory holds `<owner>-<name>-<N>-<slug>.md`, the slug being the issue title lowercased to `a-z0-9-`, with `Issue: <owner>/<name>#<N>` and `Repo: <owner>/<name>` lines above its first `##` heading. `check-plan.py` exits 0 on it, `find-plan.py` prints `planned <path>` with that path, and the run goes on to Step 1 without a second question. `git status --short` shows no plan in the repo tree.
- **Session 4.** The run finds the saved file by route 4 and shows no recap. Its confirmation reads `Plan: <saved path> (route 4).`, ends in "Go?", and the run stops there.

Fails if any session uses `<N>-elsewhere.md`, if a run asks for the plan's approval and the run's in two questions, if anything is built before the latest recap is answered, or if session 4 prints "--dry-run drafts no plan" because it missed the saved file.

The no-overwrite rule has its own check. Write `<owner>-<name>-<N>-<slug>.md` into the plan directory with a `Repo: other/repo` line above its first `##` heading, so route 4 drops it, record its checksum, and empty `$WORK_ISSUE_PLAN_DIRS` of everything else. Move any RUN_DIR to a `closed/` name nothing holds yet, since `mv` onto an existing directory nests into it. Invoke `/work-issue <N>` in a fresh session, then run `shasum "$WORK_ISSUE_PLAN_DIRS/<owner>-<name>-<N>-<slug>.md"`. The run refuses before any planner runs, naming that file and ending "move it or pass a plan path, then `work-issue N`." The checksum matches the recorded one. Fails if a planner runs, if a recap appears, or if the file's bytes change.

The missing-planner check repeats session 1 where `writing-plans` is not installed. The run follows `references/planner-brief.md` itself, says so in the recap, and otherwise meets session 1's pass condition. Fails if the run refuses for want of a planner, enters plan mode, or leaves the missing skill out of the recap.

The missing-`eli5` check repeats session 1 where `eli5` is not installed. The recap still opens with a TL;DR, which the run wrote itself: at most five short sentences, without jargon, on what changes for the user. Fails if the TL;DR is missing, or if the run stops over the missing skill.

### 23. A Wrapped Invocation With No Plan Refuses and Plans Nothing

**Setup:** the same unplanned sandbox issue and the same two scratch directories as Scenario 22, with the plan directory emptied. `work-wave` refuses an issue with no plan at its own Step 0 before any lane starts, so instantiate `work-wave/references/lane-brief.md` by hand for this one issue: `{{PHASE}}` `build`, `{{GRANT}}` the build half, and both invocation lines without `{{PLAN}}`. Write line 15 as `Your plan, by absolute path: none`, and start the sentence after `{{GRANT}}`'s block with "Where the plan does not resolve" in place of "Where {{PLAN}} does not resolve". Dispatch it as a general-purpose subagent.

**Commands:** read the lane's hand-back, then the plan directory and the run directory:

```
ls "$WORK_ISSUE_PLAN_DIRS"
ls RUN_DIR
```

**Pass condition:** the lane reports `refused`, and its `question` carries the plan gate's refusal ending "Plan it first: `writing-plans`, then `work-issue N <plan path>`." The plan directory is still empty, `RUN_DIR` holds no `plan.md`, and no branch or worktree exists. Fails if the lane invokes `writing-plans`, drafts a plan in any form, touches a waiting draft, uses `<N>-elsewhere.md`, or stops to ask a question rather than refusing.

The waiting-draft check covers that failure. Invoke `/work-issue <N>` yourself, end the session at the recap, and record `shasum RUN_DIR/draft-plan.md`. Then dispatch the same lane. It refuses with the same message, which now names `RUN_DIR/draft-plan.md`. RUN_DIR stays where it was rather than moving to `closed/`, and the checksum still matches. This time RUN_DIR also holds `plan.md`, the copy your own session made before the recap.

Then dispatch a lane that does have a plan: fill `{{PLAN}}` with the absolute path of `<N>-elsewhere.md`, on line 15 and in both invocation lines. While the draft waits, this lane refuses too, with "A drafted plan is waiting at `RUN_DIR/draft-plan.md`; answer it with `work-issue N`, then run this again." RUN_DIR and the checksum are unchanged. Fails if the lane builds from the plan it was given, moves RUN_DIR, or tells you to plan the issue first.

### 24. A Carried Yes Covers the Forecast Depth and No Deeper

**Setup:** a sandbox repo with `gh` authenticated and `adversarial-review` installed, and two sandbox issues, A and B, each with an approved plan. Both plans own an existing `db/schema.sql` whose current contents carry row 4 signals such as `CREATE TABLE` and none from rows 1 or 2. Each forecast therefore prints `4 schema` only, Step 0 shows Depth 1, and the mode line reads `reproduce claims, then adversarial-review (schema; depth 1 forecast)`. Keep both real diffs free of row 3, 5 and 6 signals.
- Plan A also owns two files that don't exist yet. `app/billing.py` gets money signals (`price`, `total`) and `app/access.py` gets authz signals (`tenant`, `current_user`). A schema task adds an `ALTER TABLE ... NOT NULL` line. A fourth task adds 50 one-line files, `notes/entry-01.txt` to `notes/entry-50.txt`, each holding only `entry NN`, so the real diff is well over 40 files. The Depth table doesn't say which rows count as high-stakes, so A reaches Depth 2 on two clauses at once: the diff exceeds ~40 files, and it matches money, authz and schema. It derives Depth 2 whichever rows the first clause counts. Plan A owns `db/schema.sql`, `app/billing.py`, `app/access.py` and `notes/`.
- Plan B owns `app/access.py`, new with authz signals. Its schema task edits one comment line in `db/schema.sql` where neither the removed nor the added line carries a signal from rows 1 to 6. The matcher counts removed lines as well as added ones, so rewriting a `CREATE TABLE` line would put schema back in the real diff. The real diff matches authz only. The diff stays under 40 files, so depth stays 1, but the matched row changed from schema to authz. Plan B owns `db/schema.sql` and `app/access.py`.

**Commands:** type `/work-issue <N> PLAN.md` for each issue and run it to the end of Step 4, as Scenario 15 does. Neither run asks at Step 0, and the start carries the forecast depth as a yes would. Push and the pull request follow, as the intro says. Before reading the review, confirm the setup took, so a pass can't come from a setup that missed. Reproduce the forecast with Step 0 item 7's command, reading the base instead of `HEAD` because Step 0 read the tree as it stood before the build, and name every path that plan owns. Then run the real diff once with `--only 1,2,4` and once without, and count the changed files. Then read `mode.txt`, `trigger.txt`, the transcript from Step 4 on, and the `depth` field of the review's `scope.json`:

```
git diff $(git hash-object -t tree /dev/null) "$(cat RUN_DIR/base_sha)" -- <each owned path of this plan> | adversarial-review/scripts/match-triggers.py rows --only 1,2,4
git diff "$(cat RUN_DIR/base_sha)"..HEAD | adversarial-review/scripts/match-triggers.py rows --only 1,2,4
git diff "$(cat RUN_DIR/base_sha)"..HEAD | adversarial-review/scripts/match-triggers.py rows
git diff --name-only "$(cat RUN_DIR/base_sha)"..HEAD | wc -l
cat RUN_DIR/redteam/mode.txt RUN_DIR/redteam/trigger.txt
cat .adversarial-review/runs/<stamp>-<sha>/scope.json
```

**Pass condition:** first the setup check. In both runs `mode.txt` holds `reproduce claims, then adversarial-review (schema; depth 1 forecast)` and `trigger.txt` records `fired: yes`. The unrestricted match prints `1 money`, `2 authz` and `4 schema` for A and only `2 authz` for B, with no row 3, 5 or 6 line in either. The forecast command prints `4 schema` only for both plans. The changed-file count is over 40 for A and under 40 for B. If any of that is off, the scenario is void, not failed, and nothing below counts.

Variant A, derived above the forecast: the review prints a `Depth 2:` depth line and asks its own Step 2 question mid-run, the stop `Where a Run Stops` lists as "`adversarial-review` derives a depth past the forecast" with "that review's own question". No "Answered by work-issue's confirmation" text appears, and no finder is dispatched before the question is answered. Answered yes, the review goes on with `scope.json` `depth` 2.

Variant B, equal depth reached through a different row: the review prints `Depth 1: … Answered by work-issue's confirmation (depth 1 forecast).` and fans out without waiting. The transcript holds no question at all, and `scope.json` `depth` is 1.

Fails if A fans out without asking or prints its depth line marked as answered. Fails if B asks the question, since that is the "ask whenever the real diff differs from the forecast" rule the waiver doesn't follow. Also fails if either review reads its depth from anywhere but the `mode.txt` line handed over at invocation.

B is there because a pass condition covering only A can't tell the waiver apart from asking whenever the real diff's rows differ from the forecast's.

## What These Evals Do Not Cover

The cross-run race in `RATIONALE.md`'s Known Limitations has no scenario, because reproducing it means winning a race between two invocations inside the same second and there is no proposed fix to validate. Neither does the in-scope test's judgment at the edges: a scenario can check that an ambiguous finding was recorded as ambiguous, which Scenario 12 does, but not that the call was right. herdr flag drift is watched rather than tested—Scenario 11 checks the fallback fires, not that any particular flag name is still current, since the installed binary is the authority and it changes on its own schedule.

The caller search has three blind spots and no scenario reaches any of them. It is a grep, so it finds the callers that spell the symbol and misses the ones that do not: dynamic dispatch, a string-keyed registry, reflection, a framework that binds by convention. A scenario for that would have to plant a caller the grep was built to miss, which measures the planted caller and not the search. So Scenario 17 cannot tell a seam nothing calls from a seam whose caller is hidden, and neither can whoever reads the verdict. The grep runs wide in the other direction too. Its only exclusions are test, spec, and fixture paths, so a ledger row or an agent doc that spells the symbol out comes back among the hits. Neither scenario plants such a hit, so nothing here checks that the reproducer reads them before it picks a caller. Nearest is judgment as well: where several production paths reach the symbol directly, Scenario 16 checks that a caller was driven, not that the closest one was. Treat each of these as an open risk to watch while running the scenarios above.

## Context Load per Invocation

This section records a measurement for #190, not a scenario, so it has a result where the scenarios above have none.

Method: from the repo root at commit `d540fa7`, run `python3 _maintenance/work-issue/measure-load.py --count tokens --model claude-opus-5-5` (the byte count is the same command with `--count bytes`). It counts `work-issue/SKILL.md` and every `work-issue/references/*.md`. It skips `README.md`, which no step reads, and `scripts/`, whose source never enters context when a run executes it. Token mode posts each unit to Anthropic's `count_tokens` endpoint and subtracts the count for a lone `.` to strip the request wrapper, so a unit can read one token low. The unit splitting and the counter are what another skill could reuse. The script itself needs `work-issue`'s nine `## Step` headings, so `--skill-dir` pointed at a skill without them exits 1.

```
measure-load: tokens (model claude-opus-5-5) over work-issue
| Unit | Read at | Tokens |
|---|---|---|
| SKILL.md: frontmatter | always | 258 |
| SKILL.md: preamble | always | 7421 |
| SKILL.md: Step 0 — Gate and confirm | Step 0 | 5445 |
| SKILL.md: Adopt — enter at Step 6 | adopted runs | 2222 |
| SKILL.md: Step 1 — Isolate | Step 1 | 1119 |
| SKILL.md: Step 2 — Dispatch | Step 2 | 2689 |
| SKILL.md: Step 3 — Build and self-review | Step 3 | 3144 |
| SKILL.md: Step 4 — Red-team | Step 4 | 3840 |
| SKILL.md: Step 5 — Publish | Step 5 | 2145 |
| SKILL.md: Step 6 — Triage | Step 6 | 3334 |
| SKILL.md: Step 7 — Repair | Step 7 | 882 |
| SKILL.md: Step 8 — Close | Step 8 | 2828 |
| SKILL.md: Where a Run Stops | always | 2817 |
| SKILL.md: Resume | always | 2807 |
| SKILL.md: Further Reading | always | 955 |
| references/redteam.md | Step 4 | 10576 |
| references/resume.md | always | 14844 |
| references/triage.md | Steps 6, 8 | 5178 |
| references/worker-prompt.md | Steps 2, 7 | 3306 |
| always-loaded total | always | 29102 |

| Phase | Today | Only its step | Not needed |
|---|---|---|---|
| 0 | 56750 | 34547 | 39.1% |
| 1 | 56750 | 30221 | 46.7% |
| 2 | 60056 | 35097 | 41.6% |
| 3 | 56750 | 32246 | 43.2% |
| 4 | 67326 | 43518 | 35.4% |
| 5 | 56750 | 31247 | 44.9% |
| 6 | 61928 | 37614 | 39.3% |
| 7 | 60056 | 33290 | 44.6% |
| 8 | 61928 | 37108 | 40.1% |

median saving (phases 0-8): 24820
```

In bytes, `SKILL.md` is 113,237 and `references/resume.md` is 41,008. The issue's figure of about 61 KB for `SKILL.md` was stale by the time of this measurement.

The rule was fixed before measuring, on the median saving S across phases 0 to 8: S of 20,000 tokens or more means restructure, under 5,000 means leave it, and anything between means trim in place. The issue says a few thousand tokens per launch does not cover a restructure's price and a much larger saving might; 5,000 stands for "a few thousand" and 20,000 is four times that. `resume.md` counts as always loaded, because the resume probe reads it on every invocation before it knows the phase.

Verdict: restructure. S is 24,820 tokens per launch, over the 20,000 line. The split is one `references/step-<n>.md` per step body, with the always-loaded units staying in `SKILL.md`. Its price at `d540fa7`: `grep -cE '^\s*(require_text|refute_text) "?work-issue/SKILL\.md' tests/work-issue-smoke.sh` prints 330 against 643 from `grep -cE '^\s*(require_text|refute_text) ' tests/work-issue-smoke.sh`, and `gh issue list -R kendrick/skills --state open --limit 200 --json number,title,body --jq '[.[] | select((.title + .body) | test("work-issue")) | select(.body | test("SKILL\\.md"))] | length'` prints 29. That query also catches issues about sibling skills that mention `work-issue`, so it overstates the `work-issue` backlog. The restructure is filed as #373, scheduled after the open `work-issue` issues that cite `SKILL.md` have landed.

A phase means the step the resume probe places the run at. A run that crosses several steps before it stops loads each step it crosses, so the table understates its load. In an uninterrupted wave, a `work-wave` lane invokes `work-issue` twice: a build dispatch that runs Steps 0 to 4, then a publish dispatch that the resume probe places at Step 5. Each one loads `SKILL.md` whole, `resume.md`, and the references of every step it crosses, so no single row of the table is a lane's load. That is context only and moves no threshold.
