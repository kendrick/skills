# work-wave

Runs several GitHub issues at once, each one a `work-issue` lane in its own worktree, and merge-tests the lanes together before any of them opens a pull request.

## Why This Exists

`work-issue` advances one issue and refuses a concurrent sibling at its gate. For one issue, that's the right call. What it doesn't cover is the shape a wave actually takes: three issues, three worktrees, three agents, and one orchestrator holding everything that's true across all of them.

Run by hand, that orchestration loses the same four things every time.

A coupling between two lanes that no diff shows. In one wave, lane A relaxed a schema from strict to loose while lane C's comparison depended on the strictness. Their diffs sat in `core/` and `app/storage/`, so every ownership proof passed, and file-level disjointness was what made the wave feel safe.

The merge test, run last instead of first. Merging each branch into a scratch ref and running the suite took twenty minutes, and the lane that ran it called those the most reassuring twenty minutes of the wave. It happened after everything was pushed, because nothing asked for it sooner.

A fact one lane learned and another paid to relearn. One lane found that a CLI's two flags are mutually exclusive and exit 2. A second lane found the same thing an hour later, then spent another cycle proving what it had actually run.

A file handed back at a path the orchestrator couldn't read. Lanes reported worktree-relative paths, and each one cost a round trip.

So this skill owns the parts that are true across lanes, and hands everything else to `work-issue` unchanged.

## How It Works

An issue with no plan gets one drafted. One `opus` planner per issue writes the draft into the wave's own directory, and all the planners run at once. Before it starts any planner, the wave looks for anything that would stop it later and names every problem in one refusal: an unplanned issue whose lane already started, a `work-issue` draft still waiting for your answer, a plan directory it can't save to, or an existing tree at a lane's worktree path. The orchestrator checks each draft and gives a failing one to a fresh planner, and a draft that fails three checks stops the wave.

The footprint, coupling, and order steps below then run over drafted and existing plans together, and you see one recap. It has a summary of each issue's plan, the choices each planner made, the choices each planner wants you to confirm, and the wave's merge order, held lanes with the evidence for each hold, and set-aside plans. One yes approves every drafted plan and starts the wave. Before it saves the plans, the wave checks the lanes' worktree paths again and stops if one is taken. You can also answer:

- "114: use the existing parser", which redrafts that plan alone and shows a new recap. To change a plan the wave didn't draft, edit its file yourself.
- "hold 115", which takes that lane and every lane ordered after it out of this wave, then shows the recap again. If every other lane comes after it, the wave says so and changes nothing.
- No, which saves nothing and starts nothing. The drafts stay in the wave's directory, so the same command brings the recap back. To have an issue planned afresh, delete its draft first.

If the session ends before you answer, type the command again. The wave plans only the issues that still have no draft, then returns to the recap.

It runs `check-footprints.py --extract` on every lane's plan to write that lane's footprint, the list of paths it will own. The script reads the plan's `Files:` lines and `## Waves` table itself, so no path is copied by hand, and a line it can't read as paths stops the wave, where a hand copy would have dropped it without a word. Then it runs `check-footprints.py` over all of them at once, plus every `work-issue` run already in flight. For a lane whose `work-issue` already started, it reads the copy of the plan that run is building from, not the source plan, since an edit to the source after the run started changes nothing that run will build. A run counts as started once its copy of the plan has a `## Waves` table or its `issue-N` branch exists, locally or on origin. Before that, `work-issue` archives the run and starts over from your plan, so the wave reads your plan too. Two worktrees rewriting one file produce a rebase conflict after you've walked away, so when two lanes' plans share a file, the wave holds one of them. It keeps any lane that already started, then goes in issue order, so between two unstarted lanes the later issue is held. The held lane isn't dispatched, and the wave asks you before it goes on. An overlap still stops the wave when both lanes have already started, or when it's with an in-flight run outside the wave. So does an in-flight run that hasn't written its `## Waves` table yet. Its footprint is unknown, so the wave waits for the table, or for you to move a dead run to `closed/`. A run whose table has a path the script refuses to compare, such as one wrapped in backticks, stops the wave too. A backticked path never matches the bare spelling a lane uses, so the whole run counts as unproved until its plan spells the path bare or you move the run to `closed/`. A pass proves the lanes that will run can't lose each other's writes. It doesn't prove they're independent, so for every pair the script lists, the orchestrator reads both plans against each other and asks whether one lane's change alters what the other builds against. Each answer lands as a row in `coupling.md` with the plan lines that decided it, and the answers become a merge order in `order.md`. A pair where one lane only observes the other's change merges after it. A pair where one lane would build against what the other changes is held out of the wave. A pair where each lane carries half of one change is refused, whether or not the two share a file. A pair the orchestrator can't call becomes a question for you.

Next comes one message. It names the lanes and their worktrees, each lane's plan and how it was found, the footprint result, the coupling answers, the merge order, and any held lanes. For a lane held over a shared file, it also names the file and the lane it waits for. Before that message, it checks whether any lane's worktree path already exists and refuses the wave if one does, naming every such path. `start-or-ask.py` then decides how the message ends. When every plan is settled and no choice is open, it ends with "Starting." and the wave goes ahead. The message ends with the reasons and "Go?", and waits for your yes, when any of these holds:

- A plan is a weak match: the file fits the issue, but it names no repository, or names others beside this one.
- The search of your plan directory found a plan with no `Issue: owner/name#N` line above its first `##` heading. Plan mode saves drafts there that nobody approved.
- The orchestrator couldn't call a pair's coupling, even if you've since settled it.
- A lane is held, for a shared file or for coupling.
- A lane's `work-issue` run already started, and its plan was edited after that run copied it.
- The wave drafted one of the plans, so the recap takes the place of this message.
- You passed `--dry-run`, which shows the message and stops there.

If holding leaves fewer than two lanes to run, there's no wave left. The run prints the `work-issue` command for each issue, with the held ones marked to run after the merge they wait on, and stops without dispatching anything. Below the commands it lists any plan you should check first, such as a weak match or a plan with no `Issue:` line, because `work-issue` doesn't ask about either when you type the plan's path yourself. If any plan was drafted, you get the recap first, and a yes saves the drafted plans before the commands print.

If a lane would now build a different plan from the one the wave read, the wave deletes its own notes, keeps any drafts, and begins again, because its footprints and couplings describe the old text. That happens when you dry-run, fix a plan, and type the command again. It also happens when you run `work-issue` on that issue before typing the wave command again, because the run copies the fixed plan. The wave checks for this before it asks you about any coupling, and again before the message. When the wave itself rewrites a plan's `Files:` lines so its script can read them, that doesn't count as an edit. If the wave is interrupted while it deletes its notes, type the command again.

Once the wave starts, it runs the merge test once with no branches: a detached worktree on `origin/<default>`, the install, the suite, and the removal. That baseline proves the mechanism works and records what green looks like, so a red merge later lands on a lane and not on the tree the wave inherited.

Then every lane goes out in a single message, each one a subagent told to run `work-issue <N> <plan> --isolate --no-publish --wave-baseline <path> --auto-budget 4.0 --defer-after 3 --repair-class unowned-write`. The path is the baseline the wave already recorded, so a lane at the same base SHA with the same commands skips a repeat suite run. The last three flags are the lane's ruling policy, covered under Use. Your yes, or the start without one, answers each lane's own `work-issue` confirmation in two halves. The first dispatch carries only the build half: execute every wave and commit, but don't push or open a pull request. When a lane's report shows it changed a contract path, such as a type, an interface, a schema, or a migration, the merge test runs right away over every lane branch with commits. The result lands in the wave's `facts/` directory, where lanes still building can read it and adjust. That helps only when the changing lane returns before them. Once every lane has returned, the merge test runs over the whole merge set in `order.md`'s order, one `git merge --no-ff` at a time. A conflict stops the wave naming every merged branch that touched the conflicted paths, which isn't always the one merged just before. A red suite stops it with the coupled pair named. Only a green merge test sends each lane out a second time, without `--no-publish` and with the push-and-pull-request half, and `work-issue` resumes at its own publish step. Right before that dispatch, the orchestrator fetches the default branch. If it moved since the merge test, the merge test runs again on the new tip first, because each lane rebases onto that tip before it opens its pull request.

Each lane appends what it learns to its own file under the wave's `facts/` directory, one line per fact with the command that proved it, and reads the whole directory before every worker dispatch it makes, so a sibling's discovery reaches the agents doing the work mid-run. Everything lives under the git common dir, which every lane's worktree can see. When a lane reports its worktree or run directory as a relative path, `handback.py` saves the report as a hand-back, and the wave resumes the lane to ask for its report again. Before the final report, Step 8 sends one more dispatch to each lane that stopped because `work-issue`'s review poll ran out. It sends all of those dispatches in one message, so a review that lands late reaches triage without you resuming each lane by hand. The final report gives the merge order as pull-request URLs, the held and failed lanes, the newest merge test, and the coupling table. It names each held lane as next, with what it waits on. It ends on "a human merges, in this order," or on "waiting on the reviewers" when every lane is answered but none has cleared.

## Install

```bash
npx skills add kendrick/skills --skill work-wave
```

Or by hand:

```bash
git clone git@github.com:kendrick/skills.git
cp -R skills/work-wave ~/.claude/skills/work-wave
```

Needs a git repo with an `origin` remote and Python 3 for the bundled scripts, which are stdlib-only. Needs `gh` authenticated too, since the gate can't read the issues without it. Each lane invokes `work-issue` by name, so install that skill as well. `writing-plans` and `eli5` are optional. Where `writing-plans` is installed, the planners use it, and where it isn't, they work from the bundled brief alone and the recap says so. Where `eli5` is installed, it writes each plan's summary in the recap, and where it isn't, the orchestrator writes them.

## Use

Type its name with two or more issues, as issue numbers, plan paths, or a mix. It never fires on its own.

**On a wave of planned issues, typing the command builds, pushes, and opens pull requests with no further question.** To see the message first, add `--dry-run`.

```
> /work-wave 113 114 115
> /work-wave 113 docs/plans/issue-114.md /tmp/plan-115.md
> /work-wave 113 114 --plan 113=docs/plans/issue-113.md --plan 114=/tmp/plan-114.md
> /work-wave 113 114 115 --lane-model fable
> /work-wave 113 114 115 --review-loop
> /work-wave 113 114 115 --dry-run
```

A plan path counts as the issue the plan is for. A plan that cites no issue can't be a lane, so the wave sets it aside, runs the rest, and tells you to run `divvy-up <path>` after the wave merges.

The wave looks for each issue's plan the way `work-issue` does, and takes the first of these that turns one up:

1. A plan path in the arguments, or `--plan N=PATH`. The wave refuses a `--plan` file that is for another issue or repository, or that cites no issue.
2. `docs/plans/` in this repo. A file there with an `Issue:` line matches only the issue that line names. A file without one matches issue N when N stands alone in the filename, outside a leading date, and the text cites N.
3. A path the issue links under a `Plan` heading. The wave refuses a linked plan that cites no issue, or that is for another issue or repository.
4. The plan directories in `WORK_ISSUE_PLAN_DIRS`, a colon-separated list. Unset, it means `~/.claude/plans` where that exists. Set to the empty string, it turns this search off.

An issue that none of these covers gets a drafted plan. Your yes saves it as `<owner>-<name>-<N>-<slug>.md` in the first `WORK_ISSUE_PLAN_DIRS` entry, or in `~/.claude/plans` when that variable is unset. The save never overwrites a file, and it saves every drafted plan or none. That directory has to exist outside the repo, so with the search turned off the wave refuses an unplanned issue.

`--lane-model fable` runs the lanes on `fable` instead of the default `opus`. `--review-loop[=<comment>]` goes on every lane's `work-issue` run, so each lane posts the comment on its pull request after every push and keeps repairing past the usual review round cap, until the reviewer clears it or the review budget or poll cap stops it. The comment defaults to `@codex review`. `--auto-budget <ratio>`, `--defer-after <k>`, and `--repair-class <class>` go on every lane's `work-issue` run too, so a lane rules on its own budget stops, late triage rounds, and failed red-team rounds where it would otherwise wait for you. Any of the three you leave out takes the lane default, which makes the full set `--auto-budget 4.0 --defer-after 3 --repair-class unowned-write`. A lane writes each ruling to `policy.log` in its run directory, and `lane-policy.py` copies those lines into the wave's `facts/wave.md` as each lane reports. `--dry-run` runs every step through the message, then dispatches nothing, makes no worktree, and pushes nothing. It drafts nothing either: where an issue has no plan and no draft from an earlier run, it lists every such issue and stops there. A draft that fails its check also stops the run, and the file stays as it is. To resume, type the same invocation again, plan paths included. The run works out where it stopped from what's on disk, down to which returned lanes it had finished checking.

## What's Here

```
work-wave/
├── SKILL.md                  # the skill — gate, footprint, couple and order, confirm, dispatch, gate a lane, merge test, publish, report
├── references/
│   ├── drafting.md             # how the wave plans the missing issues, shows the recap, and acts on your answer
│   ├── planner-brief.md        # copied from work-issue: the prompt each planner receives
│   ├── lane-brief.md           # the prompt each lane receives, and the report contract it returns
│   └── merge-test.md           # the scratch-tree merge test, its four trigger points, and why a linked worktree
└── scripts/
    ├── find-plan.py            # copied from work-issue: sorts the arguments into issues and plans, and searches docs/plans/ and the plan directories
    ├── drafts.py               # picks where a drafted plan is saved, checks each draft, prints the recap's fixed parts, and saves the plans on a yes
    ├── check-plan.py           # copied from work-issue: the plan check drafts.py runs on each draft
    ├── start-or-ask.py         # decides whether Step 3 starts the wave, asks "Go?", stops with fewer than two lanes, or restarts on an edited plan
    ├── check-footprints.py     # extracts each lane's footprint from its plan, proves the footprints disjoint or holds a lane that shares a file, and lists the pairs to answer for coupling
    ├── check-worktrees.py      # Step 3's collision check: refuses a lane whose worktree path exists, but not a started lane's own tree, mid-rebase included
    ├── handback.py             # saves what a lane returns as its report, or as an interim hand-back, and says whether to resume it
    ├── lane-policy.py          # renders the ruling policy each lane runs under, and copies each lane's rulings into facts/wave.md
    ├── merge-test.py           # runs the merge test's seven steps in one call and writes the record and baseline.txt
    ├── order.py                # builds order.md from coupling.md, and holds every lane ordered after one that leaves
    ├── gate-lane.py            # Step 5's router: names a build report's contract change and route, and writes its gate record
    ├── wave-state.py           # probe reads WAVE_DIR and git into JSON, phase answers which step to resume at
    ├── resume_checks.py        # vendored from work-issue: replays the write order against wave-state.py
    └── wave-order.json         # the order the wave writes its artifacts, and where each crash must resume
```

## Gotchas

- **It only runs when you type it.** A misfire during ordinary planning spends a whole fan-out, while a missed trigger costs you one word, so the skill is user-invoked. No sibling skill calls it.
- **A plan held only in the conversation doesn't count.** A fresh lane subagent can't see it, so the wave drafts a new plan for that issue. To use yours, save it to a file and pass the path.
- **Fewer than two issues isn't a wave.** The run stops and prints one command per item: `work-issue N` for the issue, and `divvy-up <path>` for a plan that cites none.
- **It creates no worktrees for the lanes.** Each lane's `work-issue --isolate` makes its own. A tree already sitting at a lane's worktree path would put that lane on `work-issue`'s isolation question, which an unattended lane can't answer, so the confirmation step refuses the wave when one exists. The exception is a lane `work-issue` already started, whose tree holds its own `issue-N`, even stopped mid-rebase on a conflict. `scripts/check-worktrees.py` makes the call, so nobody compares paths by hand.
- **Lanes build first and publish later, on the strength of a withheld grant.** The build dispatch tells each lane the push half is a no and passes `--no-publish`, which stops `work-issue` after its red-team with nothing pushed. Step 5 then asks GitHub whether a pull request exists on the lane's branch, whatever the report says. Either a pull-request URL in the build report or one from `gh pr list` stops the wave, and whether that pull request stays open is your call. A lane that drops the flag can still publish early, and GitHub sees that pull request only once it's open, so the wave stops after the fact.
- **Coupling is the orchestrator's call.** The script proves that the lanes it keeps have disjoint footprints. Whether two lanes are independent comes from the orchestrator reading two plans against each other, and the merge test is what catches a pair it called wrong. When the merge test goes red, the pair's row in `coupling.md` is corrected and the wave stops.
- **A failed lane isn't retried or reverted.** Its writes sit on its own branch in its own worktree, so there's nothing to revert, and `work-issue` already retried inside the lane. It leaves the merge set, lanes ordered after it are held, and every other lane proceeds.
- **A lane that hands back mid-run gets resumed, twice at most.** A lane's turn can end while a worker or repair it dispatched is still running, and then its message holds no report. `handback.py` saves that message as an interim report, and the wave resumes the lane without asking you. A third hand-back in the same phase stops the wave and names every interim report.
- **A red merge test publishes nothing.** A conflict or a failing suite in the merge test before publishing stops the wave and names the branches involved, and the repair isn't routed back to a lane, because which issue owns it is your call.
- **Lanes run on `opus` or `fable`, never lower.** A lane runs `divvy-up`'s gate, `code-review`, and a red-team on whatever model it was dispatched at, and those are judgment calls.
- **It never merges.** The final report hands you the order. If a repair round moved the HEAD of any lane it's handing you after the last merge test, it runs the merge test again first, so the order you merge in was tested at the commits you'll merge.

## Maintainers

The decision ledger and eval suite live in [`_maintenance/work-wave/`](../_maintenance/work-wave/). Every contested choice has a row in [RATIONALE.md](../_maintenance/work-wave/RATIONALE.md), including everything deliberately left out. Smoke test: `bash tests/work-wave-smoke.sh` from the repo root. It runs `resume_checks.py`'s `crash-points`, `invariants` and `liveness` over `wave-order.json`, then reintroduces each of the four resume holes from PR #141 in a scratch copy and requires a check to catch it. Expect one to two minutes on a loaded machine. `crash-points` replays every progress vector in a scratch repo and takes most of that, while `invariants` and `liveness` each finish in under a second. [EVALS.md](../_maintenance/work-wave/EVALS.md) carries the live end-to-end scenarios.

## License

MIT, per the [collection license](../LICENSE). This skill is part of the [skills collection](..).
