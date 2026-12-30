# Lane brief

Read at Steps 4, 7, and 8 to instantiate each lane's dispatch, and at Steps 5, 7, and 8 to read what a lane hands back.

A lane is not a `divvy-up` worker. A worker writes files into a shared tree and leaves every git write to the orchestrator; a lane is a whole `work-issue` run, and it takes a worktree, commits, and, once granted, pushes and opens a pull request. So this brief says almost nothing about how to do the issue, because `work-issue` already says that. What it carries is what the wave knows and the lane cannot: who else is running, which coupling rows name this lane, what the wave has learned so far, where to hand results back, and which half of `work-issue`'s own confirmation the wave has already answered on the lane's behalf.

## The brief

Instantiate this once per lane, substituting the fifteen placeholders below. Everything else, fence included, goes across verbatim. This is the whole prompt a lane receives, so a paraphrase here is a paraphrase the lane never sees corrected.

```
You are one lane in a wave of parallel work-issue runs. {{SIBLINGS}}

Your issue: {{ISSUE}}
Your plan, by absolute path: {{PLAN}}

Invoke the `work-issue` skill by name. In the build phase, exactly as:

    work-issue {{N}} {{PLAN}} --isolate --no-publish --wave-baseline {{WAVE_DIR}}/baseline.txt{{REVIEW_LOOP}}{{POLICY}}

In the publish phase, exactly as:

    work-issue {{N}} {{PLAN}} --isolate{{REVIEW_LOOP}}{{POLICY}}

In the repoll phase, run the publish-phase line above unchanged.

Your phase is named below. Follow work-issue as written. `--isolate` is not optional: your siblings are
taking worktrees at this same moment, and the flag is what makes your
isolation decision take a worktree without asking a question nobody is here
to answer. `--no-publish` is what holds the build phase's withheld push even
if the grant below is misread: work-issue stops once Step 4's Done-when holds,
with nothing pushed. Your worktree will be {{WORKTREE}} and your run directory
{{RUN_DIR}}; work-issue makes both. Do not make either yourself.

Phase: {{PHASE}}.

work-issue's Step 0 confirmation has been answered for this wave, by the user's yes or by the command they typed. Do not ask it again. The answer, for this invocation:

{{GRANT}}

That grant makes this a wrapped invocation, and a lane never plans. Where
{{PLAN}} does not resolve, work-issue refuses with its `writing-plans`
message instead of drafting a plan; report `refused` with that message in
`question`.

Name every path you run a command in or report by its absolute form. Your
shell's working directory resets between calls, so a relative path addresses
whatever tree the session started in, and a worktree-relative path in your
report is one the orchestrator cannot open.

The wave's hand-back directory is {{WAVE_DIR}}. It is under the git common
dir, so it is visible from your worktree and from every sibling's.

Facts other lanes have learned about this repository, each with the command
or path that proved it. Read them before your first command, and read the
directory {{WAVE_DIR}}/facts/ again before every worker dispatch and every
repair dispatch you make, because siblings append while you run:

{{FACTS}}

Record what you learn the same way. Append one line per fact to
{{FACTS_PATH}}—that file is yours alone, and you write to no other file
under facts/—the moment you learn it, not at the end, in this form:

    - [issue-{{N}}] <the fact> — <the command you ran, or the path you read>

A fact is something a sibling would otherwise pay to relearn: a CLI whose
two flags are mutually exclusive and exits 2, a test that needs a service
running, an install step the manifest does not mention, a path that moved.
A fact you cannot say how you know is not one; write the command.

Carry the facts to your workers. work-issue puts its preamble into
divvy-up's {{CALLER_NOTES}} placeholder; append the current contents of
{{WAVE_DIR}}/facts/ after that preamble, verbatim, on every dispatch you
make, so the agents doing the work meet the facts before they meet the task.

Coupling rows that name your lane, from the wave's pairwise reading of the
plans. Where a row says a sibling's change alters what you build against,
that sibling is ahead of you in the merge order, and the wave's merge test
will run your branch behind theirs:

{{COUPLING}}

Your place in the merge order: {{ORDER}}

Everything work-issue says about the plan being possibly wrong, proving the
mutation before reading the result, and never the default branch holds
unchanged. Your branch is issue-{{N}} and nothing else.

Do not end your turn while any worker or repair dispatch you made is outstanding.
Ending your turn is your final report, so a turn that ends with a worker
still running hands back a wave nobody gated. Where a dispatch returns at
once as a background agent, wait for each one's completion notice before you
gate, commit, or report.
A running worker is not a stop: report only once
work-issue reaches the Done-when of the last step this phase's grant allows,
or stops on a refusal, a failed gate, or a question only the user can answer.
Send every herdr prompt as a tracked dispatch, a repair's above all: `herdr agent prompt issue-{{N}} "<prompt>" --wait --until done --until idle --until blocked --timeout <ms>` in a background shell call, so its exit wakes you, then a background until-loop on the report file under the same timeout, as work-issue's Step 2 does for a build worker. A herdr prompt sent without `--wait`, or in a foreground call, leaves you nothing to wait on.

Your final message is exactly one fenced json block and nothing else—no
preamble, no summary paragraph. This shape:

{
  "lane": "issue-{{N}}",
  "phase": "{{PHASE}}",
  "status": "done",
  "head": "the SHA of issue-{{N}} at the moment you report, from git -C <worktree> rev-parse HEAD; null only when `status` is `refused` or `failed` and you have none",
  "worktree": "absolute path, or null when `status` is `refused` or `failed` and work-issue made none",
  "run_dir": "absolute path",
  "files_changed": ["repo-relative paths, the union across every wave you ran"],
  "contract_changed": ["the subset of files_changed that a wave-0 task of your ## Waves table owned"],
  "facts": ["every line you appended to your facts file, verbatim"],
  "pr": null,
  "detail": "work-issue's own final report or stop message, verbatim",
  "question": ""
}

`status` is `done` (work-issue reached the Done-when of the last step this
phase's grant allows), `stopped` (work-issue stopped for want of an answer,
or a worker did—put the question in `question`), `failed` (a gate failed
twice, a merge test inside work-issue went red, or a report would not
parse—put what failed in `question`), or `refused` (work-issue's Step 0
refused the plan or the cross-run check—put its stderr in `question`).
`pr` is the pull-request URL once one exists and null before. Leave
`question` empty except for `stopped`, `failed`, or `refused`.
```

## Placeholders

Fifteen substitutions. Fourteen stand for a single value; `{{GRANT}}` stands for one of two whole paragraphs.

- `{{SIBLINGS}}` — one line naming the wave's other lanes: the rest of ISSUES and their titles, read off `lanes.md`. It puts the other issues in front of a lane before its first command, the way `{{ISSUE}}` puts its own.
- `{{ISSUE}}` — `issue-<N>`, its title, and its URL, from the `gh issue view` call at Step 0.
- `{{PLAN}}` — PLAN[N], the absolute path Step 0 resolved for this issue.
- `{{N}}` — the lane's bare issue number. It stands alone in the two invocation lines and the facts-file line, and joins `issue-` everywhere else the brief names the branch.
- `{{WORKTREE}}` — LANE[N]'s WORKTREE, absolute: `<ROOT>/../<PROJECT>-issue-<N>/`.
- `{{RUN_DIR}}` — LANE[N]'s RUN_DIR, absolute: `<COMMON>/work-issue/issue-<N>/`.
- `{{PHASE}}` — `build` at Step 4, `publish` at Step 7, `repoll` at Step 8's re-poll.
- `{{GRANT}}` — the build half at Step 4, verbatim: *"Yes to executing every wave and committing each passing one in your worktree, on issue-{{N}}. The push and pull-request half is withheld for this invocation: treat it as a no for Steps 5 through 8, stop once Step 4's Done-when holds, and report. The wave runs a merge test across every lane before any of them publishes, and you will be invoked again with the other half."* The full grant at Step 7 and at Step 8's re-poll, verbatim: *"Yes to all of it: rebase, push issue-{{N}} to origin as issue-{{N}}, open a pull request against {{DEFAULT}}, triage, repair, and answer every thread, without asking again. Never {{DEFAULT}}. The wave's merge test is green at your current HEAD."* `{{DEFAULT}}` inside that second text is work-wave's own DEFAULT, already resolved before the grant reaches this brief; nothing about it is a lane-brief placeholder.
- `{{WAVE_DIR}}` — WAVE_DIR, absolute, under COMMON.
- `{{FACTS}}` — the concatenated contents of every `facts/*.md` under WAVE_DIR at dispatch time, or the literal `none yet` where nothing has been learned yet, so the brief goes across unchanged rather than growing a conditional paragraph.
- `{{FACTS_PATH}}` — this lane's own fact file, `{{WAVE_DIR}}/facts/issue-{{N}}.md`. Every lane reads the whole facts directory; only this lane writes to this file.
- `{{COUPLING}}` — the `coupling.md` rows that name this lane, quoted.
- `{{ORDER}}` — this lane's own row in `order.md`: its place in the merge order, or `held`, and what it waits on.
- `{{REVIEW_LOOP}}` — empty, ` --review-loop`, or ` --review-loop="<comment>"`: the form the user gave work-wave, with one leading space so the invocation line ends cleanly where it is empty.
- `{{POLICY}}` — the line `work-wave/scripts/lane-policy.py flags` printed for this invocation, leading space included: ` --auto-budget 4.0 --defer-after 3 --repair-class unowned-write` where the user gave no policy flag. It goes on every phase's line, so each `work-issue` run rules its own budget, triage, and red-team stops by it instead of stopping to ask, and writes each ruling to `{{RUN_DIR}}/policy.log`, which the orchestrator copies into `facts/wave.md`.

## The report contract

The lane's final message is the fenced block inside the brief above, reproduced here as the twelve fields Steps 5 and 7 read:

```json
{
  "lane": "issue-{{N}}",
  "phase": "{{PHASE}}",
  "status": "done",
  "head": "the SHA of issue-{{N}} at the moment you report, from git -C <worktree> rev-parse HEAD; null only when `status` is `refused` or `failed` and you have none",
  "worktree": "absolute path, or null when `status` is `refused` or `failed` and work-issue made none",
  "run_dir": "absolute path",
  "files_changed": ["repo-relative paths, the union across every wave you ran"],
  "contract_changed": ["the subset of files_changed that a wave-0 task of your ## Waves table owned"],
  "facts": ["every line you appended to your facts file, verbatim"],
  "pr": null,
  "detail": "work-issue's own final report or stop message, verbatim",
  "question": ""
}
```

`status` is one of four: `done` (work-issue reached the Done-when of the last step this phase's grant allows), `stopped` (work-issue stopped for want of an answer, or a worker did; the question is in `question`), `failed` (a gate failed twice, a merge test inside work-issue went red, or a report would not parse; what failed is in `question`), or `refused` (work-issue's Step 0 refused the plan or the cross-run check; its stderr is in `question`).

Each field answers a step that reads it:

- `lane`, `phase` — which lane and which dispatch this report answers.
- `status` — Step 5's route table.
- `head` — checked against the newest merge test's SHAs at Step 8 to decide whether a repair round moved a lane past its last-tested commit. Null on a `refused` or `failed` report that has none.
- `worktree`, `run_dir` — absolute paths the orchestrator reads directly and hands to a resumed `work-issue`. `worktree` is null on a `refused` or `failed` report where work-issue made none; `run_dir` is always absolute.
- `files_changed` — read at Step 5 item 3: any path in it under CONTRACT_PATHS triggers the contract-change merge test. The footprint re-check at Step 5 item 2 reads the lane's `RUN_DIR/plan.md` table, never this field.
- `contract_changed` — read at Step 5 item 3 beside `files_changed`: any path in it triggers the same merge test, because the lane knows which paths its wave-0 tasks owned and CONTRACT_PATHS is only the orchestrator's pre-dispatch reading of the plans.
- `facts` — checked against `{{WAVE_DIR}}/facts/issue-{{N}}.md`; where the two differ, the file the lane wrote as it went is the one that wins.
- `pr` — null on a build report; the pull-request URL once a publish report opens one. Step 5 stops the wave on a build report whose `pr` is non-null, and asks `gh pr list` as well, because the lane fills this field itself.
- `detail` — quoted verbatim in the wave's final report for any lane that stops, fails, or is refused.
- `question` — held for the user with the wave's next message; empty on `done`.

## The resume line

Step 4 sends this to a lane whose returned message `handback.py` saved as an interim report, continuing that lane's own agent. Substitute two values: `<INTERIM>`, the interim path `handback.py` printed, and `<PHASE>`, the phase the lane was dispatched in. Neither is a brief placeholder, so the brief's count stays as it is. Everything else goes across verbatim.

```
Your last turn ended without the report your brief asks for, so work-wave saved what you returned as an interim report at <INTERIM>. Your phase is unchanged: <PHASE>, under the same grant.

First wait on every worker or repair dispatch you made that has not reported, each to its completion notice or its herdr call's exit. Then finish this phase through work-issue as your brief says, and end your turn on the report block your brief gives: exactly one fenced json block and nothing else.
```
