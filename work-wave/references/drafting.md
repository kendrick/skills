# Drafting the Missing Plans

Read this at Step 0 item 2 when routes 1 to 4 of PLAN[N] miss an issue, and at Step 3 when a lane's word is `drafted`. A yes to the recap approves every drafted plan and the wave together, so the user is asked once. Only the orchestrator talks to the user.

## Refuse First

Planning is the expensive part, so find every reason not to run before any planner starts. Run Step 0 item 4's lookup now, then check each of these and refuse the wave naming every hit at once:

- An unplanned issue whose lane is already started. Its run is building a plan no route can find: name its `RUN_DIR/plan.md`, and say to pass the source with `--plan N=PATH`.
- Any issue, planned or not, whose RUN_DIR holds `draft-plan.md` and no `base_sha`. Its lane would refuse while that draft waits: "Answer it with `work-issue N`, then type this command again."
- `work-wave/scripts/drafts.py where --repo REPO --root ROOT --issue N --title TITLE` exiting 1 for an unplanned issue. Quote its stderr. On exit 0, keep the path it prints as SAVE[N].
- A collision from Step 3's `check-worktrees.py` command, run over every lane.

Under `--dry-run`, where an unplanned issue has no `WAVE_DIR/drafts/issue-<N>.md`, stop here with the list: "No plan for #8, #9. --dry-run drafts none; `work-wave <ISSUES>` without it plans them behind one recap." Add the `weak:` paths route 4 kept for each. Where every unplanned issue has a draft, go on, and Step 3 shows their recap.

## Draft

1. Save each unplanned issue's title, a blank line, and its body to `WAVE_DIR/issues/issue-<N>.md`.
2. For each one with no draft, fill [planner-brief.md](planner-brief.md) and dispatch it to a fresh `opus` subagent, all of them in one message. A draft already there is kept as it is.

   | Placeholder | Fill with |
   |---|---|
   | `{{ISSUE_FILE}}` | `WAVE_DIR/issues/issue-<N>.md` |
   | `{{OWNER_NAME}}`, `{{N}}` | REPO, N |
   | `{{PLAN_OUT}}` | `WAVE_DIR/drafts/issue-<N>.md` |
   | `{{CHECK}}` | `<absolute path of work-wave/scripts/drafts.py> check WAVE_DIR/drafts/issue-<N>.md --repo REPO --issue N --criteria WAVE_DIR/issues/issue-<N>.md` |
   | `{{NOTES}}` | empty |

   Every path is absolute. Where `writing-plans` is installed, tell the planner to use it.
3. Check every draft yourself, one from an earlier invocation included: a planner cut off mid-write leaves a file. Run its `{{CHECK}}` command, then derive its tasks as `divvy-up` Step 1 does. A task that could be built two ways, with no choice recorded for it, fails. A draft nobody has approved that is byte-identical to `WAVE_DIR/plans/issue-<N>.md` already passed that reading, so run only its `{{CHECK}}`.
4. Under `--dry-run`, a failing draft stops the run, quoting what failed, and stays as it is. Otherwise give a failing draft to a fresh planner, with the stderr lines or the questions as `{{NOTES}}`, and check it again. A draft that fails a third check stops the wave, quoting what failed. Every draft stays in `WAVE_DIR/drafts/`.

Each draft is now PLAN[N] by route 5, and Step 0 goes on at item 3.

## Recap

Step 3 runs as written, with these differences while any lane is `drafted`:

- **`unclear` couplings** go in the recap. Settle each row's Resolution on the default you recommend, `order:`, `hold:`, or `none`, put the question in its Evidence, and leave its Answer `unclear`.
- **`stop`** prints nothing yet. Skip the collision check and show the recap, which says a yes saves the plans and starts nothing.

Print the fixed parts:

```
work-wave/scripts/drafts.py recap --wave-dir WAVE_DIR --default DEFAULT --lane issue-N=<word>:PLAN[N] [--lane ...] --save issue-N=SAVE[N] [--save ...] [--aside PATH ...] '--lane-flags={{REVIEW_LOOP}}{{POLICY}}'
```

Write a `'` inside the review-loop comment as `'\''`.

Pass one `--lane` per issue, one `--save` per `drafted` lane, and one `--aside` per plan set aside. On a resume, run `where` again for each SAVE[N]. Exit 1 sends the named draft back through **Draft** item 4, and exit 3 stops the wave with stderr quoted.

The message, in this order:

1. Step 3's opening: the lane count, the worktrees, and the footprint clause. Leave it out on a `stop`.
2. Where `writing-plans` is not installed, one line saying so.
3. `drafts.py recap`'s output, whole and unedited, with a TL;DR under each `## Issue N` heading, a planned issue's included. Invoke `eli5` by name on PLAN[N] and paste what it returns. Where it is not installed, write at most five short sentences on what changes for the user.
4. Under each drafted issue, any `weak:` path route 4 kept, which the user can name to build that file instead.
5. The reasons from `start-or-ask.py`'s last line where it printed `ask`, then "Go?".

Stop there under `--dry-run`. Otherwise wait.

## Answers

- **Yes.** Run `start-or-ask.py` again with the same flags. `restart` means a plan changed after the recap: take the restart, and show the new recap. On `ask`, which leaves two or more unheld lanes, run Step 3's collision check next: a hit stops the wave with nothing saved. Then, on `ask` or `stop`, save every draft:

  ```
  work-wave/scripts/drafts.py save --wave-dir WAVE_DIR --repo REPO --save issue-N=SAVE[N] [--save ...]
  ```

  A non-zero exit saved nothing: stop, quoting stderr. On exit 0 each SAVE[N] is PLAN[N] with the word `planned`. Two or more unheld lanes go on to Step 4. With fewer, run `start-or-ask.py` once more on the saved paths and act on its `stop` as Step 3 says.
- **A change to a drafted plan,** such as "114: use the existing parser". Dispatch a fresh planner for that issue alone, with the user's words as `{{NOTES}}`. Check it as **Draft** items 3 and 4 do, then run Step 3 from its top. The draft no longer matches the wave's copy, so the wave restarts, keeps every draft, and ends at a new recap.
- **A change to a plan the wave didn't draft.** Name the file for the user to edit, and wait. After the edit, run Step 3 from its top.
- **Hold a lane,** such as "hold 115". Let A be the first other placed lane in `order.md` that doesn't come after 115, directly or through another lane, so `order.py build` holds the lanes that do along with it. Where every other placed lane comes after 115, change nothing and tell the user that holding it leaves no lane to run. Otherwise set the Resolution of their pair to `hold: issue-115 until issue-A merges — the user asked`, run `order.py build`, and show the recap again. After a restart in this session, write the hold again at Step 2.
- **A different answer to an `unclear` coupling.** Rewrite that row's Resolution, run `order.py build`, and show the recap again.
- **A `weak:` path.** Treat it as `--plan N=PATH` for the rest of this session, but keep its word `weak`, so the wave still asks, and run Step 3 from its top. The draft stays, unused.
- **No.** Save nothing and dispatch nothing. Stop with "Nothing saved or started. The drafts are in `WAVE_DIR/drafts/`; the same command shows this recap again, and deleting a draft first plans that issue afresh."
