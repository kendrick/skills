# The merge test

One procedure, run with zero or more branches, that builds a scratch tree, merges into it in merge order, verifies, and removes it on every route out, a conflict or a red suite included. `SKILL.md` reads this file at four trigger points:

- **Baseline**, Step 4, with no branches, before any lane is dispatched.
- **Contract change**, Step 5, over every lane branch with commits, when a returned lane's `files_changed` has a path under CONTRACT_PATHS or its `contract_changed` names any path.
- **Before publish**, Step 6, over the full merge set in `order.md` order, once every unheld lane has returned, and again from Step 7 when `origin/DEFAULT` has moved past the newest green run's `base:`.
- **HEAD moved**, Step 8, re-run once more before the final report, if the HEAD of any lane in the merge set differs from the SHA the newest recorded run merged for it, or that record merged a lane that has since left the merge set. A lane outside the merge set never has its HEAD compared: a held lane has no branch, and a failed or stopped lane's SHA, which a Step 5 contract-change run may have recorded, describes a branch nobody in this wave merges.

## Why a linked worktree, never `cp -R` or `git archive`

Both alternatives are trapped by #109's reproducer, filed on PR #121's deferred-findings queue as rows 4 and 5.

`cp -R` keeps the copy's `.git` as a plain file pointing at the original tree's gitdir. #109's own reproducer staged into the issue worktree's real index while believing itself sandboxed, because a copy made this way shares an index with the tree it was copied from rather than owning one.

`git archive` leaves no `.git` at all. `divvy-up/scripts/check-waves.py`'s `repo_root_for` treats `os.path.exists(node/.git)` as marking a root, so a tree with no `.git` reads as no root, and every on-disk check `check-waves.py` runs over it is skipped rather than failed. `validate` reports the skip, printing a `skipped:` line that names the checks and ending on `OK (spelling only):` instead of `OK:`. The notice doesn't make `git archive` usable, because a merge test needs those checks to run.

`git worktree add --detach` dodges both. The tree it makes has its own gitdir and index under `<COMMON>/worktrees/`, so nothing staged inside it touches ROOT's index, and it carries its own `.git` file, so `repo_root_for` sees a real root and runs its checks against it.

## The runner

`scripts/merge-test.py` runs the Procedure below in one call, and this file is its spec:

```
python3 SKILL_DIR/scripts/merge-test.py --wave-dir WAVE_DIR --root ROOT --default DEFAULT --merge-tree MERGE_TREE --install INSTALL_CMD --verify VERIFY_CMD [--lane issue-N ...] [--baseline]
```

- `--lane` repeats in merge order, and the caller picks the set for its trigger. A `--lane` with no `issue-N` branch exits 3.
- `--baseline` takes no `--lane` and writes `merge-test/0.md` and `baseline.txt`. Otherwise k is one past the highest record, and the script prints the record's path.
- `absent` for either command runs nothing for it.
- Exit 0 on `result: green`. Exit 1 on `red` or `conflict`, with the record written. Exit 3 on usage or a git failure before any merge, with nothing written under `merge-test/`.
- A git failure after the first merge starts writes a red record with a `git failed: <command>` line, so exit 3 always means no merge started. A merge refused with no conflicted path, as a hook refuses one, writes a `merge failed: issue-N` line and `result: red`.
- On `--baseline`, a tree dirty after a passing suite is red, and `baseline.txt` records `exit: 1`. `reuse-baseline` copies that line into each lane's `baseline.txt` unread, and `divvy-up` reads the lane's baseline as green or red from it.
- It keeps the last 200 lines of the suite's output as the tail.
- Teardown runs on every route out, a SIGTERM included. SIGKILL can't be trapped, so a killed run can leave MERGE_TREE for step 1 of the next run to clear.

VERIFY_CMD's whole run blocks the call, about 20 minutes here, so run it as a background command. Reading a red result, writing `facts/wave.md`, and deciding to stop stay with you.

## Procedure

1. **Clear the ground.** MERGE_TREE must not already exist. If it does, `git worktree remove --force MERGE_TREE`, then `git worktree prune`.
2. **Build the tree.** `git -C ROOT fetch origin DEFAULT`, then `git -C ROOT worktree add --detach MERGE_TREE origin/DEFAULT`. Record `base: origin/<DEFAULT> <sha>` from `git -C MERGE_TREE rev-parse HEAD`. Step 7 compares that SHA with a fresh fetch before any lane publishes, because every lane's rebase lands on whatever `origin/DEFAULT` is by then, and a run over an older base tested a different tree.
3. **Merge in order.** For each branch in `order.md` order that has commits: record `issue-N <sha>`, the full SHA from `git -C ROOT rev-parse issue-N`, then `git -C MERGE_TREE merge --no-ff --no-edit <sha>` with that recorded SHA, not the branch name, because a lane still running can advance its branch after the SHA was read. Sequential, never octopus, so a conflict names the one branch that failed to merge and the branches it hit rather than an N-way tangle, and the order is the order the human will merge in by hand. On conflict, before aborting, take the conflicted paths from `git -C MERGE_TREE diff --name-only --diff-filter=U`, and for each branch issue-M already merged into MERGE_TREE in this run, its own paths from `git -C ROOT diff --name-only <base>...issue-M`, with `<base>` the `base:` SHA and issue-M's recorded SHA in place of its name. Record `conflict: issue-N with <issue-M, ...> — <paths>`, listing every issue-M whose paths include a conflicted one, or `conflict: issue-N with DEFAULT — <paths>` where none does. The branch merged just before issue-N is not the culprit by position: with three lanes, issue-C can conflict with issue-A across an issue-B that touched none of its paths. Then run `git -C MERGE_TREE merge --abort` and go to step 7.
4. **Verify.** INSTALL_CMD, then VERIFY_CMD, saving its exit status and the tail of its output.
5. **Check for a dirty tree.** `git -C MERGE_TREE diff --stat HEAD` and `git -C MERGE_TREE ls-files --others --exclude-standard`. Either non-empty is `dirty after verify:` and red, with the untracked paths listed. The first catches a tracked file INSTALL_CMD or VERIFY_CMD changed, staged or not; the second catches a non-ignored file either one created, which `diff` never shows. Checked this way, never with `git status`: the status read that once reported clean over an index already staged into ran in a copied tree whose index was shared with the tree it was copied from, the #109 hazard the linked worktree exists to keep out, and `ls-files --others` reads MERGE_TREE's own index, the one its linked worktree owns.
6. **Record the run.** Write `WAVE_DIR/merge-test/<k>.md`, in this order: the `base:` line, one `issue-N <sha>` line per merged branch in merge order, any conflict, `merge failed:`, `git failed:`, or dirty-tree line, a `result: <green|red|conflict>` line, and VERIFY_CMD's saved tail. The result line comes before the tail so nothing the suite prints is read in its place. `wave-state.py probe` reads a record with no `base:` or `result:` line as unreadable and stops the wave on it, never as green. On the Baseline trigger, write `WAVE_DIR/baseline.txt` first, with four header lines in this order, `exit: <status>`, the same `base:` line, `install: <INSTALL_CMD>`, and `verify: <VERIFY_CMD>`, then the saved tail. Each command is the resolved text, or `absent`. `work-issue`'s `run-state.py reuse-baseline` reads the lines by position, so the order is part of the format.
7. **Tear down.** `git worktree remove --force MERGE_TREE`, on every route out: a clean pass, a conflict, or a red suite alike.

## Reading the result

- **Red baseline.** DEFAULT was already red before any lane touched it. A later run red at the same failures is inherited, not caused by a lane.
- **Conflict.** A lane wrote outside the footprint it declared; its own `divvy-up` gate should have caught this, and resolving it is a judgment call no unattended run makes.
- **Red after a green baseline, no conflict.** The cross-lane coupling the footprint proof cannot see: read the failing output against `coupling.md` and correct whichever row called the pair `independent`.
- **Green, and both of step 5's checks empty.** The sentence the final report quotes.
