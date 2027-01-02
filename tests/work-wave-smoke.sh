#!/usr/bin/env bash
# Pin the work-wave skill's load-bearing behavior. The skill fans N work-issue
# runs out at once and holds their push grants back until a merge test is green,
# so the rules that make that safe have to survive every edit to every document
# a lane's dispatch is built from. Many assertions below are refutes, because
# each mechanism this design cut is a reasonable-sounding idea somebody will
# propose again.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

require_file() {
  [[ -f "$1" ]] || {
    echo "missing required file: $1" >&2
    exit 1
  }
}

require_text() {
  local file="$1"
  local text="$2"
  grep -Fq -- "$text" "$file" || {
    echo "missing expected text in $file: $text" >&2
    exit 1
  }
}

# The trailing `return 0` matters: under `set -e`, a function ending on a failed
# grep aborts the script.
refute_text() {
  local file="$1"
  local text="$2"
  grep -Fq -- "$text" "$file" && {
    echo "unexpected text in $file: $text" >&2
    exit 1
  }
  return 0
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

skill=work-wave/SKILL.md
brief=work-wave/references/lane-brief.md
merge_test=work-wave/references/merge-test.md
script=work-wave/scripts/check-footprints.py
ledger=_maintenance/work-wave/RATIONALE.md
fixtures=tests/fixtures/work-wave

# --- Inventory: every document and script the skill ships, plus the fixtures
# the functional section drives. ---

require_file "$skill"
require_file work-wave/README.md
require_file "$brief"
require_file "$merge_test"
require_file "$script"
require_file "$ledger"
require_file _maintenance/work-wave/EVALS.md

require_file "$fixtures/lane-a.md"
require_file "$fixtures/lane-b.md"
require_file "$fixtures/lib-noslash.md"
require_file "$fixtures/lib-slash.md"
require_file "$fixtures/backtick.md"
require_file "$fixtures/empty.md"
require_file "$fixtures/plan-waves.md"
require_file "$fixtures/plan-badwaves.md"
require_file "$fixtures/runs/issue-7/plan.md"
require_file "$fixtures/runs-tableless/issue-8/plan.md"
# Its table owns `src/a.py` in backticks, which lane-a owns bare.
require_file "$fixtures/runs-malformed/issue-6/plan.md"
# The closed run overlaps lane-a on purpose. Without it on disk, the check that
# closed/ is ignored passes because there is nothing to ignore.
require_file "$fixtures/runs/closed/issue-9/plan.md"
# #404: issue's task block, and excerpts of real plan shapes, for --extract.
require_file "$fixtures/extract-files.md"
require_file "$fixtures/extract-shapes.md"
require_file work-wave/scripts/handback.py
require_file "$fixtures/handback/terminal-build.txt"
require_file "$fixtures/handback/midrun-build.txt"

[[ "$(find work-wave -maxdepth 1 -type f | wc -l | tr -d ' ')" == "2" ]] || {
  echo "work-wave/ must ship only SKILL.md and README.md at top level" >&2
  exit 1
}

# --- Frontmatter. User-invoked is deliberate: a misfire during ordinary
# planning spends a whole fan-out, and no sibling skill calls this one, so
# AGENTS.md's reachability condition does not apply. ---

require_text "$skill" "name: work-wave"
require_text "$skill" 'description: "Run N GitHub issues at once, one work-issue run per issue in its own worktree, with the footprints proved disjoint, the cross-lane coupling question answered and recorded, the merge order fixed, and the branches merged together and verified before any lane opens a pull request. Use ONLY when the user explicitly invokes work-wave. It drafts a plan for each issue that has none and asks about all of them once. It never merges, and never advances a single issue: for one issue, use work-issue."'
require_text "$skill" "argument-hint: '<issue | plan path> <issue | plan path> [...] [--plan N=PATH ...] [--lane-model opus|fable] [--review-loop[=<comment>]] [--auto-budget <ratio>] [--defer-after <k>] [--repair-class <class>] [--dry-run]'"
require_text "$skill" "disable-model-invocation: true"

# --- The steps. A dropped heading is a dropped step, and the resume table
# jumps to these by number. ---

require_text "$skill" "## Step 0 — Gate"
require_text "$skill" "## Step 1 — Footprint"
require_text "$skill" "## Step 2 — Couple and order"
require_text "$skill" "## Step 3 — Confirm"
require_text "$skill" "## Step 4 — Baseline and dispatch"
require_text "$skill" "## Step 5 — Gate a lane"
require_text "$skill" "## Step 6 — Merge test before publish"
require_text "$skill" "## Step 7 — Publish"
require_text "$skill" "## Step 8 — Report"
require_text "$skill" "## Resume"
require_text "$skill" "## Further Reading"

# The steps use these constants by name. A constant that loses its definition
# line still appears downstream, where it reads as a word rather than a value.
for constant in ISSUES REPO DEFAULT ROOT COMMON PROJECT WAVE_ID WAVE_DIR HANDBACK "PLAN[N]" "LANE[N]" LANE_MODEL MERGE_TREE VERIFY_CMD INSTALL_CMD CONTRACT_PATHS FLAGS; do
  require_text "$skill" "**$constant**"
done

# The resume table reads first match wins. Lose the clause and two rows that
# both match pick a step by whichever a reader happens to see first.
require_text "$skill" "The world outranks WAVE_DIR, and WAVE_DIR outranks memory."
require_text "$skill" "WAVE_DIR says only what this skill has already produced. First match wins:"

# --- The safety property. These are the assertions the whole design rests on. ---

# A disjointness check run after the lanes start finds an overlap only as a
# rebase conflict, after the user has walked away.
require_text "$skill" "proved by a script before anything is dispatched"
require_text "$skill" "A non-zero exit is a hard stop, not a warning."

# Two plans sharing a file hold one lane (#550).
# Without --hold and --started, an overlap stops the wave, or holds the lane already running.
require_text "$skill" "--runs <COMMON>/work-issue --hold [--started issue-N ...]"
# order.py refuses a hold: line that no coupling row carries.
require_text "$skill" "Copy the \`hold:\` line whole into that pair's Resolution"
# Without --held, Step 5's re-check stops every wave that held a lane.
require_text "$skill" "\`--held issue-N\` for each lane a \`hold:\` line of \`footprint/check.txt\` holds"
# An unread stop: answer dispatches a wave of one.
require_text "$skill" "On \`stop: <commands>\`"
# Otherwise a stopped wave never says which file the two plans share.
require_text "$skill" "such as \`after 113 merges; both own src/a.py\`"
# Unread, a weak or unapproved plan starts the moment the user types the command.
require_text "$skill" "the reasons after \`check first:\`"
# Without the second condition this line contradicts the stop bullet.
require_text "$skill" "once no plan has changed since the wave read it and at least two lanes are left"
# The ledger rows keep someone from undoing either rule as an oddity.
require_text "$ledger" "Two lanes that own the same file hold one of them"
require_text "$ledger" "A wave with fewer than two lanes left stops"

# The lanes' own check-inflight.py gates race each other, so this skill's
# proof is the one that counts. Losing the reason invites someone to delete
# the script as redundant.
require_text "$skill" "that script skips a sibling whose table is not there yet"
# Codex finding 1 on PR #141: skipping a tableless sibling here recreated the
# very race this step exists to close.
require_text "$skill" "A tableless in-flight sibling stops the wave until it writes its table, or until the user moves its run directory to \`<COMMON>/work-issue/closed/\` because the run is dead."
# Codex finding 1 of the third review on PR #141: dropping a sibling's
# malformed entry and counting the run as checked passed a backticked twin of
# a lane's path.
require_text "$skill" "An in-flight sibling with no parseable \`## Waves\` table, or whose table carries an entry the script rejects as malformed, prints an \`unchecked:\` line and exits 1"

# Step 2 exists because disjoint paths do not make two lanes independent.
require_text "$skill" "Disjoint paths prove two lanes cannot lose each other's writes. They do not prove the two lanes are independent"

# One dispatch per message serializes the wave, and it looks identical in the
# transcript to the real thing.
require_text "$skill" "Dispatch every lane in a SINGLE message so they run concurrently"
require_text "$skill" "Name LANE_MODEL on every dispatch."

# --isolate keeps an unattended lane off work-issue's isolation ask row, which
# nobody is there to answer.
require_text "$skill" "told to invoke \`work-issue\` by name with \`<N> <PLAN[N]> --isolate --no-publish\`"

# Step 3's collision check refuses before dispatch rather than letting a lane
# meet the ask row, and the exemption keeps a wave that includes an
# already-started issue passable.
require_text "$skill" "Any hit refuses the wave here, naming every such path at once."
require_text "$skill" "A lane already started (Step 0 item 4) is exempt when the tree at its WORKTREE holds its own \`issue-N\`, checked out or mid-rebase"

# The orchestrator's git boundary. A wave that commits or pushes on a lane's
# branch races the lane doing the same.
require_text "$skill" "This skill itself never commits, never pushes, and never touches \`issue-N\` or DEFAULT."

# The merge test's four trigger points, each by the sentence that fires it. A
# one-word pin like "baseline" would pass on any prose that mentions one.
require_text "$skill" "Run the merge test once with no branches"
require_text "$skill" "triggers a merge test now over every lane branch that has commits, returned or not"
require_text "$skill" "Run the merge test per [references/merge-test.md](references/merge-test.md) over the merge set in \`order.md\`'s order"
require_text "$skill" "run the merge test once more, in order, before anything is reported"
require_text "$skill" "Merge test: baseline now, on any contract change, before any pull request, and before the final report."
require_text "$skill" "git worktree add --detach MERGE_TREE origin/DEFAULT"

# git status once read a copied tree as clean over a staged index. diff --stat
# HEAD compares against the commit, which the index can't hide, but it never
# lists an untracked file, so a suite that writes a non-ignored file read as
# clean until ls-files joined it (Codex finding 2 of the second review on PR
# #141).
require_text "$skill" "Green, with \`git -C MERGE_TREE diff --stat HEAD\` and \`git -C MERGE_TREE ls-files --others --exclude-standard\` both empty, proceeds."
require_text "$skill" "either non-empty is \`dirty after verify:\` and red, the untracked paths listed"

# Codex finding 3 of the second review on PR #141: with three lanes, a branch
# can conflict with any branch already merged, and blaming the one merged just
# before it corrects the wrong coupling row.
require_text "$skill" "each branch already merged in this run whose own diff against the \`base:\` touches a conflicted path, or DEFAULT where none does."

# Codex finding 1 of the second review on PR #141: a started lane's resume
# builds from its cached copy, and the script skips its lane-named run dir, so
# proving it on PLAN[N] let an edited source plan hide the copy's overlap.
require_text "$skill" "A lane already started (Step 0 item 4) is proved on its \`RUN_DIR/plan.md\`, the copy its own \`work-issue\` builds from, never on PLAN[N]"
# A tableless copy passed straight to the script reads as a bare path list and
# passes a real overlap, so the instruction to pass the derived file instead is
# the half of this rule that does the work.
require_text "$skill" "Where it has none yet, run \`--extract\` on the copy, save its output as \`footprint/issue-<N>.md\`, and pass that file instead, never the tableless copy"
# #404: a hand-copied footprint let a missed path pass the proof until Step 5.
require_text "$skill" "For each lane, run \`work-wave/scripts/check-footprints.py --extract PLAN[N]\` and, on exit 0 only, save its stdout to \`WAVE_DIR/footprint/issue-<N>.md\`."
require_text "$skill" "A non-zero \`--extract\` exit stops Step 1: quote its stderr and name the plan."
# The hand copy itself is the cut (Deliberately Not Built): both sentences that
# asked for one, the per-lane copy and the tableless-copy derivation.
refute_text "$skill" "For each lane, read PLAN[N] and write"
refute_text "$skill" "from the copy's \`Files:\` lines"
# The lane fills in pr itself, so a check on the field alone passes a lane
# that opened a pull request and reported pr as null. gh pr list asks GitHub
# instead (#224, ledger row 40).
require_text "$skill" "| a \`build\` report whose \`pr\` is non-null, or for which \`gh pr list --head issue-<N> --state all --json url --jq '.[].url'\` prints a URL | The lane published before the merge test"
require_text "$skill" "gh pr list --head issue-<N> --state all"
# A failed gh call recorded as a stop would re-stop every resume under a label
# saying a pull request exists. With no gate record the resume re-runs the
# check instead (ledger row 40).
require_text "$skill" "A non-zero exit stops the wave with its stderr quoted and writes no gate record for that report"

# The orchestrator writes its merge-test line into its own facts file. Writing
# into a lane's file breaks the single-writer rule the facts log rests on.
require_text "$skill" "\`WAVE_DIR/facts/wave.md\`, the one facts file the orchestrator owns"

# Codex finding 2 on PR #141: a build report on disk proves the lane returned,
# not that Step 5 gated it. Without the record and its resume row, a crash
# between the two skips the pr check, the re-check, and the merge test.
require_text "$skill" "\`reports/issue-<N>-<phase>.json\`, \`gate/issue-<N>.md\`, \`baseline.txt\`"
require_text "$skill" "5. **Gate record.** Last, after items 1 through 4, write \`WAVE_DIR/gate/issue-<N>.md\`"
# The gate row sits ahead of the re-dispatch row. With the re-dispatch row
# first, a crash that leaves one lane's report ungated while another lane is
# still building sends the wave to Step 4. Step 5 fires as a report returns,
# the saved one never returns again, and it reaches Step 6 ungated.
require_text "$skill" "| 6 | \`merge-test/0.md\`; some saved build report has no \`gate/issue-<N>.md\`, or some gate record recorded a stop | Step 5 for the ungated reports only, then probe again; a recorded stop stops the wave again, naming the lane and its pull-request URL or the re-check's stderr lines, until the user rules on it |"
require_text "$skill" "| 7 | \`merge-test/0.md\`; some unheld lane has no \`reports/issue-N-build.json\` | Step 4 for those lanes only, in one message;"
require_text "$skill" "Enter when every unheld lane has returned, every build report in the merge set has its \`gate/issue-<N>.md\`, and no gate record is a recorded stop; otherwise go back to Step 5."

# A probe that asks only whether a gate record exists sends a record of a
# failed re-check straight to Step 6. The route row and the recorded-stop
# definition make what the record says count.
require_text "$skill" "| the footprint re-check (item 2) exited non-zero | Stop the wave with the script's stderr lines quoted, the way Step 1 stops on a non-zero exit. Nothing proceeds to Step 6. |"
require_text "$skill" "A gate record whose route is the early-publish stop or the failed re-check stop is a recorded stop, and the resume probe stops the wave again on it."

# Resume row 4 reads any check.txt as a passed proof, so a failing Step 1
# must never write one.
require_text "$skill" "Save the output to \`WAVE_DIR/footprint/check.txt\` on exit 0 only. A non-zero exit's output goes to \`WAVE_DIR/footprint/check-failed.txt\`"

# Codex finding 2 of the third review on PR #141: Step 0 item 3 creates
# WAVE_DIR, so a probe that asked only for WAVE_DIR resumed an interrupted
# Step 0 at Step 1 with no siblings found and no commands harvested.
require_text "$skill" "6. Last, after items 1 through 5, write \`WAVE_DIR/harvest.md\`"
require_text "$skill" "| 2 | no WAVE_DIR, or WAVE_DIR with \`lanes.md\` or \`harvest.md\` missing | Step 0 |"
require_text "$skill" "| 3 | \`lanes.md\` and \`harvest.md\`; no \`footprint/check.txt\` | Step 1 |"

# Codex finding 3 of the third review on PR #141: Step 6 records SHAs for the
# merge set alone, so a probe comparing every lane's HEAD looped back to Step 6
# forever once a lane was held or failed.
require_text "$skill" "| 8 | every gate record; some lane in the merge set has no \`reports/issue-N-publish.json\`, and the newest \`merge-test/<k>.md\` with k > 0 whose recorded branches are exactly the merge set, each at its current HEAD, is missing or not green | Step 6, which stops again on a red or conflicted record |"
require_text "$skill" "Before the report, probe as the Resume section runs it and tell the answers apart by the reason \`phase\` prints: \`row 10:\` is the re-poll above, \`row 11:\` the re-test, and \`row 12:\` the report."
# merge-test.md restates Step 8's HEAD check, and its copy drifted from the
# left-the-merge-set case Step 8 and row 11 both carry (#414).
require_text "$merge_test" "or that record merged a lane that has since left the merge set"
require_text "$ledger" "| 77 | Steps 7 and 8 read the resume probe's \`phase\` for the base check and the HEAD check."
# Without row 78, the copied lookup reads as duplication to fold back into prose.
require_text "$ledger" "| 78 | Arguments and plans are read by a copy of \`work-issue\`'s \`find-plan.py\`"
# Without row 79, starting with no question reads as a dropped safety step.
require_text "$ledger" "| 79 | A wave with every plan settled and no open choice starts without \"Go?\""
# Without row 80, deleting WAVE_DIR looks like lost state rather than a stale proof.
require_text "$ledger" "| 80 | A plan edited after the wave read it restarts the wave"
# Without rows 81 to 84, each rule reads as one step too many and gets simplified away.
require_text "$ledger" "| 81 | A lane counts as started only when its \`work-issue\` run would build its own copy"
require_text "$ledger" "| 82 | A restart renames WAVE_DIR before it deletes anything"
require_text "$ledger" "| 83 | Step 1's own repair of a plan refreshes the wave's copy"
require_text "$ledger" "| 84 | \`wave-order.json\` ends a restart as a terminal outcome"
# Without rows 85 and 86, the globs look simpler and the linked-plan check looks redundant.
require_text "$ledger" "| 85 | Route 2 runs the shared lookup"
require_text "$ledger" "| 86 | A plan linked from the issue is checked as a pair"
# Without row 89, drafting inside the wave reads as the planning row 25 ruled out.
require_text "$ledger" "A wave drafts the plans its issues lack and asks once"
# Without row 90, removing WAVE_DIR whole looks simpler and takes the drafts with it.
require_text "$ledger" "A restart deletes only what the wave derived from its plans"
require_text _maintenance/work-wave/EVALS.md "### 19. An Edited Plan Restarts the Wave"
refute_text "$skill" "every lane's current HEAD"
refute_text "$ledger" "**The Resume table is prose the orchestrator walks by hand.**"
require_text "$ledger" "| 51 | The Resume table is executable"

# Codex finding 3 on PR #141: each lane rebases before it publishes, so a
# merge test over a stale base tested a tree nobody will merge.
require_text "$skill" "Check the base before any dispatch: \`git -C ROOT fetch origin DEFAULT\`, then run \`work-wave/scripts/wave-state.py probe\` and \`wave-state.py phase\` on its output as the Resume section runs them, and dispatch only when \`phase\` prints \`phase: 7\`."
require_text "$skill" "Step 7 for those lanes only, when the fetched \`origin/DEFAULT\` equals that merge test's \`base:\`; where it differs, Step 6, then Step 7"
# The re-run proves the combined tree, and the published SHAs are rebased
# ones no merge test recorded. Claiming more would hide the gap the ledger's
# Known Limitations carries.
require_text "$skill" "A merge onto the current tip tests the combined tree the lanes' clean rebases produce, not the SHAs they will publish"
require_text "$ledger" "**The published SHAs are rebased SHAs that no merge test recorded.**"

# A report path the orchestrator cannot open costs a round trip, which is one
# of #113's four measured losses. handback.py catches it before a report is
# saved, since a saved one can't be replaced by a re-prompt's answer.
require_text "$skill" "| A contract field missing (\`facts\` excepted) or of the wrong type, \`worktree\` or \`run_dir\` not absolute, or \`head\` not a SHA, where only a \`refused\` or \`failed\` report may leave \`worktree\` and \`head\` null | Never reaches this step: \`handback.py\` catches it at Step 4 and saves the message as a hand-back"
require_text "$skill" "a \`refused\` or \`failed\` report may carry a null \`worktree\`, which reports no location"

# Fewer than two issues is work-issue's job, and a plan held only in the
# conversation is unreachable from a fresh lane subagent.
require_text "$skill" "Fewer than two issues stops the run and prints one command per item"
require_text "$skill" "Its route 5—the plan held in the conversation—is unreachable from a fresh subagent"

# Without this call, a plan path typed as an argument is never sorted into a lane or set aside.
require_text "$skill" "work-wave/scripts/find-plan.py --repo REPO --targets"
# Without the pair check, another issue's plan passed as --plan reaches the lane before anyone notices.
require_text "$skill" "work-wave/scripts/find-plan.py --repo REPO --single --targets N PATH"
# Without this call, nothing decides between asking and starting.
require_text "$skill" "work-wave/scripts/start-or-ask.py --wave-dir WAVE_DIR"
# A rewritten Answer would let a resumed wave start without showing the choice made in it.
require_text "$skill" "leave its Answer \`unclear\`"
# Without this, a wave with nothing to ask still waits for a yes.
require_text "$skill" "On \`start\`, end the message with \"Starting.\""
# A plan set aside has no lane, so without the command nobody knows it still has to run.
require_text "$skill" "run \`divvy-up <path>\` after the wave merges"
# Without this search, an issue whose plan sits only in the plan directory refuses the wave.
require_text "$skill" "work-wave/scripts/find-plan.py --repo REPO --issue N\` prints"
# A glob matches issue 546's plan for issue 5, and the wave would build it.
require_text "$skill" "2. the plan \`work-wave/scripts/find-plan.py --repo REPO --issue N --docs <ROOT>/docs/plans\` prints as \`given\`"
refute_text "$skill" "*issue-<N>*.md"
refute_text "$skill" "*-<N>-*.md"
# Unchecked, a linked plan that cites no issue starts the wave and is refused later by the lane's check-plan.py.
require_text "$skill" "3. a path linked from the issue under a \`Plan\` heading, checked with \`work-wave/scripts/find-plan.py --repo REPO --single --targets N PATH\` as route 1 checks \`--plan\`. Anything but \`issue N <path>\` refuses the wave, naming the issue and the linked path and quoting stderr."
# Without this copy, start-or-ask.py exits 3 on every wave. A copy of PLAN[N] for a started lane would restart the wave forever once that plan is edited.
require_text "$skill" "Then copy the file Step 1 proves each lane on, byte for byte, to \`WAVE_DIR/plans/issue-<N>.md\`, before any later step reads a plan: the lane's \`RUN_DIR/plan.md\` where the lane is already started (item 4), else PLAN[N]"
# work-issue archives a tableless, branchless run and builds PLAN[N], so counting it as started proves the wrong plan.
require_text "$skill" "An \`issue-N/\` for an N in ISSUES is a lane already started when it holds a \`plan.md\` and either that file has a \`## Waves\` heading or the branch \`issue-N\` exists, locally or on origin."
# Without the copy, Step 1's own repair reads as somebody's edit and restarts the wave.
require_text "$skill" "copy the repaired file over \`WAVE_DIR/plans/issue-<N>.md\`, then run \`--extract\` again"
# Without the cmp, that same copy would bless an edit the wave never read.
require_text "$skill" "On exit 1, somebody else edited the plan after the wave read it: repair nothing and take Step 3's restart now."
# Step 3 compares a started lane's plan with the run's copy, so a repair made only in the run's copy asks about an edit nobody made.
require_text "$skill" "- On exit 0, copy the repaired file over PLAN[N] first, then over the wave's copy."
# Copied over regardless, the repair would overwrite the user's own edit.
require_text "$skill" "- On exit 1, somebody edited PLAN[N] after the run copied it: leave PLAN[N] as it is, and Step 3 asks about that edit."
# Passing the wave's copy as --lane would hide every edit made since the wave read the plan.
require_text "$skill" "a copy compared with itself always matches"
# Left in place, the old order.md brings Step 0's resume probe straight back to Step 3 with the stale proof. The start-or-ask.py cases run the command line itself.
require_text "$skill" "On \`restart: <reasons>\`, print the reasons, delete what the wave derived from its plans with the line below, and run Step 0 again"
# Removing WAVE_DIR whole would delete the drafts the user is being asked about.
refute_text "$skill" "ASIDE"
# Asked first, the user answers questions about a plan that has since changed.
require_text "$skill" "Act on a \`restart\` or an exit 3 before any \`ask\` row reaches the user"

# The skill ends by handing a human the merge order, and merges nothing itself.
require_text "$skill" "\"a human merges, in this order\""

# --- The references. The brief is the whole prompt a lane receives, so every
# placeholder, report field, and status the gate reads has to be in it. ---

for placeholder in SIBLINGS ISSUE PLAN N WORKTREE RUN_DIR PHASE GRANT WAVE_DIR FACTS FACTS_PATH COUPLING ORDER REVIEW_LOOP POLICY; do
  require_text "$brief" "- \`{{$placeholder}}\` —"
done

for field in lane phase status head worktree run_dir files_changed contract_changed facts pr detail question; do
  require_text "$brief" "  \"$field\": "
done

require_text "$brief" "\`status\` is one of four: \`done\` (work-issue reached the Done-when"
require_text "$brief" "\`stopped\` (work-issue stopped for want of an answer, or a worker did"
require_text "$brief" "\`failed\` (a gate failed twice, a merge test inside work-issue went red"
require_text "$brief" "\`refused\` (work-issue's Step 0 refused the plan or the cross-run check"

# Without --isolate a lane meets work-issue's isolation ask row, and nobody is
# there to answer it.
require_text "$brief" "\`--isolate\` is not optional: your siblings are"

# #224: the build line's --no-publish holds the withheld push when a lane
# misreads the grant. The publish line has to go without it, or no lane ever
# reaches work-issue's Step 5.
require_text "$brief" "In the publish phase, exactly as:"
# grep -F matches the build line as a substring, so pin the publish line whole.
publish_line="$(grep -F -A2 "In the publish phase, exactly as:" "$brief" | tail -1)"
[ "$publish_line" = "    work-issue {{N}} {{PLAN}} --isolate{{REVIEW_LOOP}}{{POLICY}}" ] || {
  echo "publish line in $brief is not exactly: work-issue {{N}} {{PLAN}} --isolate{{REVIEW_LOOP}}{{POLICY}}" >&2
  exit 1
}
require_text "$skill" "again, with \`--no-publish\` dropped"

# #230: a hand-written \`echo 99 >\` into seven run dirs is what the flag
# replaces. Each pin ties the forwarding to a place a lane can be reached:
# the flag line, and a resumed wave's next dispatch.
require_text "$skill" "\`--review-loop[=<comment>]\` goes on every lane's \`work-issue\` invocation this run dispatches"
require_text "$skill" "A wave re-invoked with \`--review-loop\` passes it on the next dispatch of every merge-set lane whose RUN_DIR is still open"
# #361: Step 8 re-polls a lane stopped at work-issue's review poll cap, once,
# with the record written before the dispatch and ahead of the re-test.
require_text "$skill" "A merge-set lane whose open RUN_DIR holds \`triage/waiting\` and that has no \`WAVE_DIR/repoll/issue-<N>\` is re-polled once."
require_text "$skill" "Write every such lane's \`WAVE_DIR/repoll/issue-<N>\` before the dispatch,"
require_text "$skill" "a resumed wave never re-polls a lane twice"
require_text "$skill" "The re-polls run before the merge-test re-check below"
require_text "$skill" "Step 8 re-polls it once before the report."
refute_text "$skill" "until #361 lands"
require_text "$brief" "In the repoll phase, run the publish-phase line above unchanged."
require_text "$brief" "- \`{{PHASE}}\` — \`build\` at Step 4, \`publish\` at Step 7, \`repoll\` at Step 8's re-poll."
# A failed gh check writes no gate record, so resume runs it again rather than reading a record that says none.
require_text "$skill" "the wave stops with no gate record for that report"

# A wave with nothing open starts from the typed command, so a lane told the user was asked would be told something false.
require_text "$brief" "work-issue's Step 0 confirmation has been answered for this wave, by the user's yes or by the command they typed."
refute_text "$brief" "has been put to the user"

# A lane that ends its turn with background workers running hands back a wave nobody gated, as issue-165's lane did in #198.
require_text "$brief" "Do not end your turn while any worker or repair dispatch you made is outstanding."

# The seam that carries facts past the lane agent to the workers who would
# otherwise relearn them. Losing it makes decision 3's row false.
require_text "$brief" "divvy-up's {{CALLER_NOTES}} placeholder; append the current contents of"

# One writer per facts file. Concurrent lanes appending to one file race.
require_text "$brief" "{{FACTS_PATH}}—that file is yours alone, and you write to no other file"

# The build grant is the one lever that holds the merge test ahead of every
# pull request. Reword it loosely and a lane publishes early.
require_text "$brief" "The push and pull-request half is withheld for this invocation: treat it as a no for Steps 5 through 8, stop once Step 4's Done-when holds, and report."
require_text "$brief" "Yes to all of it: rebase, push issue-{{N}} to origin as issue-{{N}}, open a pull request against {{DEFAULT}}"

require_text "$brief" "Your final message is exactly one fenced json block and nothing else"

require_text "$merge_test" "- **Baseline**, Step 4, with no branches, before any lane is dispatched."
require_text "$merge_test" "- **Contract change**, Step 5, over every lane branch with commits"
require_text "$merge_test" "- **Before publish**, Step 6, over the full merge set in \`order.md\` order"
require_text "$merge_test" "- **HEAD moved**, Step 8, re-run once more before the final report"
require_text "$merge_test" "git -C ROOT worktree add --detach MERGE_TREE origin/DEFAULT"
require_text "$merge_test" "Record \`base: origin/<DEFAULT> <sha>\` from \`git -C MERGE_TREE rev-parse HEAD\`."
require_text "$merge_test" "6. **Record the run.** Write \`WAVE_DIR/merge-test/<k>.md\`, in this order: the \`base:\` line"
require_text "$merge_test" "Sequential, never octopus, so a conflict names the one branch that failed to merge and the branches it hit"
require_text "$merge_test" "for each branch issue-M already merged into MERGE_TREE in this run, its own paths from \`git -C ROOT diff --name-only <base>...issue-M\`"
require_text "$merge_test" "Record \`conflict: issue-N with <issue-M, ...> — <paths>\`, listing every issue-M whose paths include a conflicted one, or \`conflict: issue-N with DEFAULT — <paths>\` where none does."
require_text "$merge_test" "\`git -C MERGE_TREE diff --stat HEAD\` and \`git -C MERGE_TREE ls-files --others --exclude-standard\`. Either non-empty is \`dirty after verify:\` and red, with the untracked paths listed."
require_text "$merge_test" "Checked this way, never with \`git status\`"
require_text "$merge_test" "\`git worktree remove --force MERGE_TREE\`, on every route out"

# Every commit message, pull request body, and dispatch these documents shape
# goes out without an attribution trailer or a generated-by footer. The
# ledger's Deliberately Not Built table carries the row, and says why this
# refute alone reaches past SKILL.md.
for doc in "$skill" "$brief" "$merge_test"; do
  refute_text "$doc" "Co-Authored-By"
  refute_text "$doc" "Generated with"
done

# --- The cut features, one per Deliberately Not Built row in the ledger.
# They run against SKILL.md alone, because merge-test.md, the README, and the
# ledger name `cp -R` and `git archive` in order to refuse them, and a refute
# there would fail on the row that justifies it. ---

# Row 6: a copied tree's .git file points at the original gitdir, and an
# archived tree has no .git, so check-waves.py skips every on-disk check.
refute_text "$skill" "cp -R"
refute_text "$skill" "git archive"

# Row 6: an N-way conflict names no branch it hit, and no human merges that way.
refute_text "$skill" "octopus"
refute_text "$skill" "branch before"
refute_text "$merge_test" "branch before"

# Row 8: SKILL.md names the retry in order to refuse it, so the pin is the
# refusing sentence rather than a refute.
require_text "$skill" "no rung-up retry, because \`work-issue\` has already applied \`divvy-up\`'s retry inside the lane and LANE_MODEL is already the rung a retry would reach"

# Rows 12 and 21: one shared file races under concurrent appends.
refute_text "$skill" "facts.md"

# Row 15: a phase note outlives the crash that invalidates it.
refute_text "$skill" "phase.txt"
require_text "$skill" "nothing in it says which step the wave believes it reached"

# Row 11: a lane runs gates whose judgment divvy-up keeps on the session model.
refute_text "$skill" "sonnet"
refute_text "$skill" "haiku"
require_text "$skill" "Never lower"

# Row 9: order.md's After column carries the dependency, and a second column
# would restate it until the two drift.
refute_text "$skill" "Dependencies"

# Row 1: a tree pre-made at a lane's own path lands it on work-issue's ask row.
require_text "$skill" "nothing about its worktree, its branch, or its run directory is made here"
refute_text "$skill" "worktree add -b"

# #113's third Non-Goal: a human merges.
refute_text "$skill" "gh pr merge"

# #551: an issue without a plan is drafted, not refused.
refute_text "$skill" "Plan them first"
drafting=work-wave/references/drafting.md
require_file "$drafting"
require_text "$skill" "Where routes 1 to 4 all miss an issue, it needs a draft: follow [references/drafting.md](references/drafting.md)"
# Without the handover, Step 3 asks about couplings, then again about the plans.
require_text "$skill" "Where a lane's word is \`drafted\`, a recap replaces this step's message"
# A draft that outranked a saved plan would ask again about a plan already approved.
require_text "$skill" "Routes 1 to 4 outrank it, so a saved plan replaces its draft."
# A planner that runs before the refusals spends a plan on a wave that can't start.
require_text "$drafting" "find every reason not to run before any planner starts"
require_text "$drafting" "--dry-run drafts none"
# Redrafting a good draft changes a plan the user has already read.
require_text "$drafting" "A draft already there is kept as it is."
require_text "$drafting" "Dispatch a fresh planner for that issue alone"
require_text "$drafting" "- **No.** Save nothing and dispatch nothing."
# A lane whose own draft still waits for an answer refuses after the planners are paid for.
require_text "$drafting" "whose RUN_DIR holds \`draft-plan.md\` and no \`base_sha\`"
# With no cap, a draft that can't pass keeps buying planners while nobody watches.
require_text "$drafting" "A draft that fails a third check stops the wave"
# A dry run would pay for a planner and rewrite the draft.
require_text "$drafting" "Under \`--dry-run\`, a failing draft stops the run, quoting what failed, and stays as it is."
# A second reading can fail a draft the user didn't touch, and redraft it.
require_text "$drafting" "already passed that reading, so run only its \`{{CHECK}}\`"
# Held until a lane that waits on it, a lane's own order: row is lost. The order.py cases below show what that runs.
require_text "$drafting" "that doesn't come after 115, directly or through another lane"
require_text "$drafting" "Where every other placed lane comes after 115, change nothing"
# Settled without a rebuild, the answer never reaches the merge order.
require_text "$drafting" "Rewrite that row's Resolution, run \`order.py build\`, and show the recap again."
# Recorded as given, a weak match the user only named would start the wave without a yes.
require_text "$drafting" "but keep its word \`weak\`, so the wave still asks"
require_text "$skill" "except a weak match the user named at the recap, which stays \`weak\`"
# A resume at the recap skips Refuse First, so this is its only collision check.
require_text "$drafting" "run Step 3's collision check next: a hit stops the wave with nothing saved"
# Without it, a wave whose draft was deleted has no file to compare and no step to go to.
require_text "$skill" "an issue that has no PLAN[N] any more, its draft deleted for one, takes Step 3's restart"

# #224's first Non-Goal: whether an early pull request stays open is the
# user's call, so the wave stops and leaves it open.
refute_text "$skill" "gh pr close"

# A description that lists the workflow becomes the shortcut the model takes
# instead of reading the body.
refute_text "$skill" "description: \"Step"

# #198's second Non-Goal: Step 5 holds a stopped lane's question for the user.
# The #198 orchestrator resumed its stopped lanes by hand with SendMessage, so
# an automatic route would likely name it too.
refute_text "$skill" "SendMessage"
require_text "$skill" "The lane's question is held for the user with the wave's next message."

# --- Maintenance ledger. A ledger without its section headings is prose nobody
# can navigate under time pressure. ---

require_text "$ledger" "## Where This Came From"
require_text "$ledger" "## Decision Ledger"
require_text "$ledger" "## Deliberately Not Built"
require_text "$ledger" "## Known Limitations"
# #230: the work-wave half of the review-loop ledger row.
require_text "$ledger" "work-wave forwards \`--review-loop[=<comment>]\` on every lane dispatch"
# #361: the re-poll ledger row.
require_text "$ledger" "Step 8 re-polls each merge-set lane stopped at \`work-issue\`'s review poll cap once"
require_text "$ledger" "| 40 | The build dispatch runs \`work-issue <N> <PLAN> --isolate --no-publish\`, and Step 5 runs \`gh pr list --head issue-<N> --state all\` for every build report"
# The root README carries this skill's own install flag, in the map table's
# third column. The command form around it is pinned once, in
# repo-docs-smoke.sh.
require_text README.md "--skill work-wave"

# --- The vendored block. check-footprints.py carries paths_overlap,
# owns_entry_problem, path_within, and the table parser out of
# check-inflight.py byte for byte. Extracted by function and constant names
# rather than line numbers, since both files reflow as their skills grow. ---

require_text "$script" "Vendored verbatim from work-issue/scripts/check-inflight.py"
# The header wraps between "Upstream is" and "authoritative", so the pin
# takes the rule from the half of the sentence that holds it.
require_text "$script" "authoritative: fix a bug there first, then re-copy"

extract_vendored() {
  local file="$1"
  sed -n '/^def paths_overlap/,/^    return path\.startswith(prefix)$/p' "$file"
  sed -n '/^COLUMNS = /,/^Row = collections\.namedtuple/p' "$file"
  sed -n '/^def split_row/,/^    return rows, problems$/p' "$file"
}

extract_vendored work-issue/scripts/check-inflight.py > "$tmp/upstream.txt"
extract_vendored "$script" > "$tmp/vendored.txt"

# Two empty extractions `cmp` clean against each other, so a renamed function
# would read as a passing identity check. The line floor catches that first.
[[ "$(wc -l < "$tmp/upstream.txt" | tr -d ' ')" -gt 200 ]] || {
  echo "the vendored-block markers matched almost nothing in check-inflight.py; fix the markers, not the floor" >&2
  exit 1
}

# owns_entry_problem's invisible-character test holds four zero-width code
# points in a string literal: U+200B, U+200C, U+200D, U+FEFF. A transcript copy
# drops them, and the function then looks identical in every editor while
# rejecting nothing. Checked before `cmp` so that failure gets named for what
# it is, rather than reported as generic drift a maintainer "fixes" by
# re-copying the same stripped transcript.
zero_width="$(printf '\xe2\x80\x8b\xe2\x80\x8c\xe2\x80\x8d\xef\xbb\xbf')"
LC_ALL=C grep -Fq -- "$zero_width" "$script" || {
  echo "check-footprints.py lost the zero-width characters in owns_entry_problem; re-copy with sed from check-inflight.py, never from a transcript" >&2
  exit 1
}

cmp "$tmp/upstream.txt" "$tmp/vendored.txt" || {
  echo "check-footprints.py's vendored functions have drifted from work-issue/scripts/check-inflight.py" >&2
  exit 1
}

# #404: --extract keys on check-plan.py's markers. The upstream line is read at
# run time, so a move in either copy fails here.
require_text "$script" "Vendored verbatim from work-issue/scripts/check-plan.py (FILES_LINE_RE)."
upstream_files_re="$(grep '^FILES_LINE_RE = ' work-issue/scripts/check-plan.py || true)"
[[ -n "$upstream_files_re" ]] || {
  echo "work-issue/scripts/check-plan.py has no FILES_LINE_RE line; fix the pin's marker" >&2
  exit 1
}
grep -Fqx -- "$upstream_files_re" "$script" || {
  echo "check-footprints.py's FILES_LINE_RE has drifted from work-issue/scripts/check-plan.py" >&2
  exit 1
}

# A SyntaxWarning prints on every invocation, as noise a caller cannot silence.
python3 -W error::SyntaxWarning -c "import ast; ast.parse(open('$script').read())" || {
  echo "check-footprints.py raises a SyntaxWarning" >&2
  exit 1
}

# --- Functional checks. Cheap, deterministic, no subagents. Every exit code is
# asserted as the exact number the contract promises: Step 1 branches on it,
# and a "non-zero" assertion would pass a script that exits 3 on an overlap. ---

# Runs the script, capturing stdout, stderr, and the exit code apart, since
# the pass lines go to stdout and every problem line to stderr.
footprints() {
  set +e
  python3 "$script" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

expect_status() {
  local want="$1"
  local what="$2"
  [[ "$status" == "$want" ]] || {
    echo "$what should exit $want, got $status: stdout: $out stderr: $err" >&2
    exit 1
  }
}

expect_line() {
  local stream="$1"
  local line="$2"
  local what="$3"
  grep -Fxq -- "$line" <<<"$stream" || {
    echo "$what should print the whole line '$line', got: $stream" >&2
    exit 1
  }
}

# --extract's stdout is saved straight to a footprint file, so it is compared
# whole, and a failing run must print nothing a caller could save.
expect_out() {
  local want="$1"
  local what="$2"
  [[ "$out" == "$want" ]] || {
    echo "$what should print exactly '$want' on stdout, got: '$out' (stderr: $err)" >&2
    exit 1
  }
}

# Step 2's worklist is the pair: lines, one per pair of lanes and no fewer, so
# the coupling record cannot skip one.
expect_pairs() {
  local want="$1"
  local what="$2"
  local got
  got="$(grep -c '^pair: ' <<<"$out" || true)"
  [[ "$got" == "$want" ]] || {
    echo "$what should print exactly $want pair: lines, got $got: $out" >&2
    exit 1
  }
}

footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$fixtures/lane-b.md"
expect_status 0 "two disjoint lanes"
expect_pairs 1 "two disjoint lanes"
expect_line "$out" "pair: issue-1 issue-2" "two disjoint lanes"
expect_line "$out" "OK: 2 lanes disjoint (checked 0 in-flight runs)" "two disjoint lanes"

# The third lane is a plan with a ## Waves table, so this also proves the
# script reads the post-build shape Step 5 hands it, every wave included.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$fixtures/lane-b.md" --lane issue-3="$fixtures/plan-waves.md"
expect_status 0 "three disjoint lanes"
expect_pairs 3 "three disjoint lanes"
expect_line "$out" "footprint: issue-2 1 path" "three disjoint lanes"
expect_line "$out" "footprint: issue-3 3 paths" "three disjoint lanes"
expect_line "$out" "OK: 3 lanes disjoint (checked 0 in-flight runs)" "three disjoint lanes"

# #162: `src/lib` and `src/lib/` are one territory spelled two ways, and the
# predicate once answered no.
footprints --lane issue-1="$fixtures/lib-noslash.md" --lane issue-2="$fixtures/lib-slash.md"
expect_status 1 "the #162 pair"
expect_line "$err" "check-footprints: overlap: src/lib — issue-1 owns src/lib, issue-2 owns src/lib/" "the #162 pair"

# A backticked path differs from a peer's bare spelling of the same file, so
# it is refused rather than compared.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$fixtures/backtick.md"
expect_status 1 "a backticked entry"
expect_line "$err" "check-footprints: malformed: issue-2: '\`src/x.py\`': backtick; write the path bare, without markdown decoration" "a backticked entry"

# A lane that owns nothing overlaps nothing, so it would pass the proof
# vacuously.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$fixtures/empty.md"
expect_status 1 "an empty lane"
expect_line "$err" "check-footprints: empty: issue-2 owns no paths" "an empty lane"

footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$fixtures/lane-b.md" --runs "$fixtures/runs"
expect_status 1 "a lane overlapping an in-flight run"
expect_line "$err" "check-footprints: overlap: src/b.py — issue-2 owns src/b.py, in-flight issue-7 task t7 owns src/b.py" "a lane overlapping an in-flight run"

# One tabled run that overlaps nothing, and a closed run that overlaps lane-a.
# The closed run is ignored without a word, so stderr stays empty.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-3="$fixtures/plan-waves.md" --runs "$fixtures/runs"
expect_status 0 "a tabled run and a closed run"
expect_line "$out" "OK: 2 lanes disjoint (checked 1 in-flight run)" "a tabled run and a closed run"
[[ -z "$err" ]] || {
  echo "a tabled run and a closed run should print nothing on stderr, got: $err" >&2
  exit 1
}
if grep -Fq "issue-9" <<<"$out$err"; then
  echo "a run under closed/ must be ignored silently, got: $out $err" >&2
  exit 1
fi
# The closed run sits one level down, so a script that stops excluding closed/
# never reaches issue-9. It reads closed/ itself as a tableless run and says
# so on stderr, and the issue-9 check above can't see that.
if grep -Fq "closed" <<<"$err"; then
  echo "closed/ must be skipped without a stderr line, got: $err" >&2
  exit 1
fi

# Ledger row 22, Codex finding 1 on PR #141. issue-8's plan says only
# `Files: src/a.py`, which lane-a owns. Skipping it passed that overlap, so a
# tableless run fails the proof even though every compared path is disjoint.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-3="$fixtures/plan-waves.md" --runs "$fixtures/runs-tableless"
expect_status 1 "a tableless in-flight run"
expect_line "$err" "check-footprints: unchecked: issue-8 has no ## Waves table; wait for it to write one, or move its run dir to closed/ if the run is dead" "a tableless in-flight run"
# The skip lived in this script, so its refute runs here rather than against
# SKILL.md with the other cuts.
refute_text "$script" "skipped:"

# Ledger row 36, Codex finding 1 of the third review on PR #141. issue-6's
# table owns `src/a.py` in backticks beside lane-a's bare src/a.py. Dropping
# the bad entry exited 0 and counted the run as checked, so the whole run is
# unchecked instead.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$fixtures/lane-b.md" --runs "$fixtures/runs-malformed"
expect_status 1 "an in-flight run with a malformed entry"
expect_line "$err" "check-footprints: unchecked: issue-6 has a malformed entry: '\`src/a.py\`': backtick; write the path bare, without markdown decoration; its footprint cannot be proved" "an in-flight run with a malformed entry"
refute_text "$script" "owns_entry_problem(entry) is None"

# Ledger row 27: at the Step 5 re-check a lane's own RUN_DIR sits under --runs
# while its plan.md is passed as --lane, and without the exclusion a lane
# always overlaps itself.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-7="$fixtures/runs/issue-7/plan.md" --runs "$fixtures/runs"
expect_status 0 "a lane whose own run sits under --runs"
expect_line "$out" "OK: 2 lanes disjoint (checked 0 in-flight runs)" "a lane whose own run sits under --runs"

# Ledger row 34, Codex finding 1 of the second review on PR #141. issue-7 is
# already started, so it is proved on its cached copy, which owns src/b.py
# beside lane-b. Proved on a source plan edited since (lane-a), it passed.
footprints --lane issue-7="$fixtures/runs/issue-7/plan.md" --lane issue-2="$fixtures/lane-b.md" --runs "$fixtures/runs"
expect_status 1 "an already-started lane proved on its cached copy"
expect_line "$err" "check-footprints: overlap: src/b.py — issue-2 owns src/b.py, issue-7 task t7 owns src/b.py" "an already-started lane proved on its cached copy"

# The same lane before its copy has a table: Step 1 extracts the footprint
# from the copy's Files: line. Its tableless run dir is the lane itself, so it
# must not also print unchecked:, which would stop the wave on a run already
# proved.
footprints --extract "$fixtures/runs-tableless/issue-8/plan.md"
expect_status 0 "--extract on a tableless copy"
expect_out "src/a.py" "--extract on a tableless copy"
printf '%s\n' "$out" >"$tmp/footprint-issue-8.md"
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-8="$tmp/footprint-issue-8.md" --runs "$fixtures/runs-tableless"
expect_status 1 "an already-started lane whose copy has no table"
expect_line "$err" "check-footprints: overlap: src/a.py — issue-1 owns src/a.py, issue-8 owns src/a.py" "an already-started lane whose copy has no table"
if grep -Fq "unchecked:" <<<"$err"; then
  echo "a lane's own tableless run dir must not print unchecked:, got: $err" >&2
  exit 1
fi

footprints --lane issue-1="$fixtures/lane-a.md"
expect_status 3 "one lane"

footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-1="$fixtures/lane-b.md"
expect_status 3 "a lane named twice"

footprints --lane issue-1 --lane issue-2="$fixtures/lane-b.md"
expect_status 3 "a malformed --lane"

# An unreadable footprint read as empty text would own nothing and pass.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-2="$tmp/does-not-exist.md"
expect_status 3 "an unreadable lane path"

# An unparseable table read as no entries would likewise own nothing.
footprints --lane issue-1="$fixtures/lane-a.md" --lane issue-4="$fixtures/plan-badwaves.md"
expect_status 3 "a lane plan whose ## Waves table will not parse"

# --- #404, --extract. Step 1 once had the conductor hand-copy each plan's
# Files lines, and a path it missed never reached the proof. ---

# The issue's task block. `### Resume` sits in a parenthetical and the prose
# paragraph's path sits outside any block, so taking every span on a line, or
# every span in the file, would print them.
footprints --extract "$fixtures/extract-files.md"
expect_status 0 "--extract on the issue's task block"
expect_out "$(printf 'tests/work-wave-smoke.sh\nwork-wave/SKILL.md\nwork-wave/scripts/wave-state.py')" "--extract on the issue's task block"

# Falsifier, the key: moved into its parenthetical, a path leaves the output.
sed -e 's#`work-wave/scripts/wave-state.py`, `tests/work-wave-smoke.sh`#`work-wave/scripts/wave-state.py` (beside `tests/work-wave-smoke.sh`)#' \
  -e 's#^- Test: `tests/work-wave-smoke.sh`$#- Test: `work-wave/SKILL.md` (covered by `tests/work-wave-smoke.sh`)#' \
  "$fixtures/extract-files.md" >"$tmp/extract-moved.md"
grep -Fq '(covered by `tests/work-wave-smoke.sh`)' "$tmp/extract-moved.md" || {
  echo "the parenthetical perturbation's sed matched nothing" >&2
  exit 1
}
footprints --extract "$tmp/extract-moved.md"
expect_status 0 "--extract with the path moved into a parenthetical"
expect_out "$(printf 'work-wave/SKILL.md\nwork-wave/scripts/wave-state.py')" "--extract with the path moved into a parenthetical"

# Falsifier, the nearest wrong key: a path-shaped span inside the
# parenthetical, beside `### Resume`, still stays out.
sed 's#(the Resume table and#(the Resume table, `work-wave/README.md`, and#' \
  "$fixtures/extract-files.md" >"$tmp/extract-paren-path.md"
grep -Fq 'table, `work-wave/README.md`, and' "$tmp/extract-paren-path.md" || {
  echo "the parenthetical-path perturbation's sed matched nothing" >&2
  exit 1
}
footprints --extract "$tmp/extract-paren-path.md"
expect_status 0 "--extract with a path inside a parenthetical"
expect_out "$(printf 'tests/work-wave-smoke.sh\nwork-wave/SKILL.md\nwork-wave/scripts/wave-state.py')" "--extract with a path inside a parenthetical"

# Real plan shapes: one item per comma with its own parenthetical, a
# semicolon join, a `none` item, and a marker quoted in backticks.
footprints --extract "$fixtures/extract-shapes.md"
expect_status 0 "--extract on real plan shapes"
expect_out "$(printf 'shapes/README.md\nshapes/SKILL.md\nshapes/lib/core.py\nshapes/scripts/run.py\ntests/fixtures/shapes/\ntests/shapes-smoke.sh')" "--extract on real plan shapes"

# The table's header reads `Files owned`, which the marker regex matches.
footprints --extract "$fixtures/plan-waves.md"
expect_status 0 "--extract on a plan with a table"
expect_out "$(printf 'lib/\ntests/c.sh\ntools/run.py')" "--extract on a plan with a table"

printf '**Files:**\n- Modify: the scripts directory\n' >"$tmp/extract-unparsed.md"
footprints --extract "$tmp/extract-unparsed.md"
expect_status 1 "--extract on an item with no span"
expect_line "$err" "check-footprints: unparsed: - Modify: the scripts directory" "--extract on an item with no span"
expect_out "" "--extract on an item with no span"

# Self-review of e168108: each of these printed a partial footprint and exited
# 0, so the dropped path never reached the overlap proof.
printf '**Files:** `a.py`, src/b.py\n' >"$tmp/extract-mixed.md"
footprints --extract "$tmp/extract-mixed.md"
expect_status 1 "--extract on a bare path beside a backticked one"
expect_line "$err" "check-footprints: unparsed: **Files:** \`a.py\`, src/b.py" "--extract on a bare path beside a backticked one"
expect_out "" "--extract on a bare path beside a backticked one"

printf '**Files:**\n- Modify: `a.py`\n  continuation `zzz.py`\n- Test: `t.sh`\n' >"$tmp/extract-wrapped.md"
footprints --extract "$tmp/extract-wrapped.md"
expect_status 1 "--extract on a wrapped list item"
expect_line "$err" "check-footprints: unparsed: continuation \`zzz.py\`" "--extract on a wrapped list item"
expect_out "" "--extract on a wrapped list item"

printf 'Files: src/a.py.\n' >"$tmp/extract-period.md"
footprints --extract "$tmp/extract-period.md"
expect_status 1 "--extract on bare text ending in a period"
expect_line "$err" "check-footprints: unparsed: Files: src/a.py." "--extract on bare text ending in a period"
expect_out "" "--extract on bare text ending in a period"

# PR #492 review: stripping every leading `*` after the marker turned the glob
# in `Files: *.py` into `.py`, which owns_entry_problem accepts, and the proof
# passed. Only the marker's own `**` and colon go; the bold forms still read.
printf 'Files: *.py\n' >"$tmp/extract-glob.md"
footprints --extract "$tmp/extract-glob.md"
expect_status 1 "--extract on a bare glob after the marker"
expect_line "$err" "check-footprints: malformed: *.py: glob character '*'; an entry is a literal path, and a pattern here would own nothing" "--extract on a bare glob after the marker"
expect_out "" "--extract on a bare glob after the marker"

printf '**Files:** `a.py`\n' >"$tmp/extract-bold.md"
footprints --extract "$tmp/extract-bold.md"
expect_status 0 "--extract after a bold marker"
expect_out "a.py" "--extract after a bold marker"

printf 'Files: src/a.py\n' >"$tmp/extract-bare.md"
footprints --extract "$tmp/extract-bare.md"
expect_status 0 "--extract on a bare path"
expect_out "src/a.py" "--extract on a bare path"

printf '**Files owned:** `b.py`\n' >"$tmp/extract-bold-owned.md"
footprints --extract "$tmp/extract-bold-owned.md"
expect_status 0 "--extract after a bold Files owned marker"
expect_out "b.py" "--extract after a bold Files owned marker"

# Every wave 3 plan's task block. Read as bare text it is a path that matches
# nothing, and the proof passes over the lane.
printf '### Task 1\n\n**Files:** the owned files above.\n' >"$tmp/extract-prose.md"
footprints --extract "$tmp/extract-prose.md"
expect_status 1 "--extract on a prose Files line"
expect_line "$err" "check-footprints: unparsed: **Files:** the owned files above." "--extract on a prose Files line"
expect_out "" "--extract on a prose Files line"

# A blank line between a marker and its list ends the block, so the marker
# owns nothing and fails closed.
printf '**Files:**\n\n- Modify: `src/a.py`\n' >"$tmp/extract-gap.md"
footprints --extract "$tmp/extract-gap.md"
expect_status 1 "--extract on a marker with no items"
expect_line "$err" "check-footprints: unparsed: **Files:**" "--extract on a marker with no items"
expect_out "" "--extract on a marker with no items"

printf '# Plan\n\nProse naming `src/a.py`.\n' >"$tmp/extract-none.md"
footprints --extract "$tmp/extract-none.md"
expect_status 1 "--extract on a plan with no marker and no table"
expect_line "$err" "check-footprints: empty: $tmp/extract-none.md has no ownership line and no ## Waves table" "--extract on a plan with no marker and no table"
expect_out "" "--extract on a plan with no marker and no table"

# Both bad paths in one run: every problem is named before the exit.
printf '**Files:**\n- Modify: `src/*.py`\n- Create: `./src/b.py`\n' >"$tmp/extract-malformed.md"
footprints --extract "$tmp/extract-malformed.md"
expect_status 1 "--extract on a glob and a ./ path"
expect_line "$err" "check-footprints: malformed: src/*.py: glob character '*'; an entry is a literal path, and a pattern here would own nothing" "--extract on a glob"
expect_line "$err" "check-footprints: malformed: ./src/b.py: '.' segment; write the path without './'" "--extract on a ./ path"
expect_out "" "--extract on a glob and a ./ path"

footprints --extract "$fixtures/extract-files.md" --lane issue-1="$fixtures/lane-a.md"
expect_status 3 "--extract beside --lane"
expect_line "$err" "check-footprints: --extract runs alone; drop --lane and --runs" "--extract beside --lane"

footprints --extract "$fixtures/extract-files.md" --runs "$fixtures/runs"
expect_status 3 "--extract beside --runs"

footprints --extract "$tmp/does-not-exist.md"
expect_status 3 "--extract on an unreadable plan"

footprints --extract "$fixtures/plan-badwaves.md"
expect_status 3 "--extract on a plan whose ## Waves table will not parse"

footprints --lanes issue-1="$fixtures/lane-a.md"
expect_status 3 "a mistyped flag"

# --- wave-state.py. The Resume table is executable through probe and phase,
# and RESUME_ROWS is the table's copy, so the prose and the script can't drift
# apart without this section failing. ---

wave_state=work-wave/scripts/wave-state.py
require_file "$wave_state"

# The two record lines the probe parses. Lose either from the prose and the
# orchestrator writes records the probe reads as unreadable, so every resume
# stops.
require_text "$skill" "Its first line is \`route: <done|stopped|failed|refused|early-publish|recheck-failed>\`"
require_text "$merge_test" "a \`result: <green|red|conflict>\` line, and VERIFY_CMD's saved tail"

# #359: the baseline's header order is a format work-issue's reuse-baseline reads by position.
require_text "$merge_test" "\`exit: <status>\`, the same \`base:\` line, \`install: <INSTALL_CMD>\`, and \`verify: <VERIFY_CMD>\`"
require_text "$skill" "saved to \`WAVE_DIR/baseline.txt\` with \`exit: <status>\`, the \`base:\` line, \`install: <INSTALL_CMD>\`, and \`verify: <VERIFY_CMD>\` ahead of its tail"
require_text "$skill" "plus \`--wave-baseline <WAVE_DIR>/baseline.txt\`"
require_text "$brief" "    work-issue {{N}} {{PLAN}} --isolate --no-publish --wave-baseline {{WAVE_DIR}}/baseline.txt{{REVIEW_LOOP}}{{POLICY}}"
require_text "$ledger" "| 60 | The no-branch baseline records \`exit:\`, \`base:\`, \`install:\` and \`verify:\` lines, and every build lane is handed it as \`--wave-baseline\`"
require_text "$skill" "Then \`work-wave/scripts/wave-state.py probe --wave-dir WAVE_DIR --root ROOT --default DEFAULT [--pr-bundle FILE]\`"
require_text "$skill" "Exit 1 is a stop: report its reason and every null field the probe's stderr names, and stop the wave."

# The table pin. RESUME_ROWS is copied from SKILL.md, never edited to match
# phase_of, and phase_of answers every row it copies.
python3 - "$skill" "$wave_state" <<'PY' || exit 1
import ast, importlib.util, re, sys
skill, script = sys.argv[1:]
lines = open(skill, encoding="utf-8").read().split("\n")
heads = [i for i, line in enumerate(lines) if line == "| # | Probe | Resume at |"]
if len(heads) != 1:
    sys.exit(f"{skill}: expected one | # | Probe | Resume at | table, found {len(heads)}")
rows = []
for line in lines[heads[0] + 2:]:
    if not line.startswith("|"):
        break
    cells = [c.strip() for c in line.strip()[1:-1].split("|")]
    rows.append((int(cells[0]), cells[1], cells[2]))
spec = importlib.util.spec_from_file_location("wave_state", script)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
if tuple(module.RESUME_ROWS) != tuple(rows):
    for want, got in zip(rows, module.RESUME_ROWS):
        if want != got:
            print(f"RESUME_ROWS differs from {skill} at row {want[0]}:\n  table: {want}\n  copy:  {got}", file=sys.stderr)
            break
    sys.exit(f"RESUME_ROWS must equal {skill}'s Resume table cell for cell ({len(rows)} rows in the table, {len(module.RESUME_ROWS)} in the copy)")
func = next(n for n in ast.parse(open(script, encoding="utf-8").read()).body if isinstance(n, ast.FunctionDef) and n.name == "phase_of")
answered = set()
for node in ast.walk(func):
    if isinstance(node, ast.Return) and isinstance(node.value, ast.Tuple) and len(node.value.elts) == 2:
        reason = node.value.elts[1]
        if isinstance(reason, ast.Constant) and isinstance(reason.value, str):
            match = re.match(r"row ([0-9]+):", reason.value)
            if match:
                answered.add(int(match.group(1)))
missing = [n for n, _, _ in rows if n not in answered]
if missing:
    sys.exit(f"phase_of has no return whose reason starts row <n>: for rows {missing}")
PY

# The cases below call wave-state.py through python3, which hides a missing executable bit the Resume section's direct invocation needs (PR #347 review).
[[ -x work-wave/scripts/wave-state.py ]] || {
  echo "wave-state.py is not executable: work-wave/scripts/wave-state.py" >&2
  exit 1
}

# Runs wave-state.py, capturing stdout, stderr, and the exit code apart.
wave_state() {
  set +e
  python3 "$wave_state" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

# A full probe: every bool false and every count 0, then the overrides, as
# name=json pairs. `-name` drops a field.
make_probe() {
  local file="$1"
  shift
  python3 - "$wave_state" "$file" "$@" <<'PY'
import importlib.util, json, sys
script, file, *pairs = sys.argv[1:]
spec = importlib.util.spec_from_file_location("wave_state", script)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
probe = {name: False if kind == "bool" else 0 for name, kind, _ in module.PROBE_FIELDS}
for pair in pairs:
    if pair.startswith("-"):
        del probe[pair[1:]]
    else:
        name, value = pair.split("=", 1)
        probe[name] = json.loads(value)
json.dump(probe, open(file, "w"))
PY
}

expect_null() {
  python3 - "$tmp/probe.json" "$1" <<'PY' || exit 1
import json, sys
probe = json.load(open(sys.argv[1]))
if probe[sys.argv[2]] is not None:
    sys.exit(f"{sys.argv[2]} should be null, got {probe[sys.argv[2]]!r}")
PY
}

expect_prefix() {
  local line="$1"
  local what="$2"
  [[ "$out" == "$line"* ]] || {
    echo "$what should print a line starting '$line', got: $out stderr: $err" >&2
    exit 1
  }
}

make_probe "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_status 0 "a probe with no WAVE_DIR"
expect_prefix "phase: 0 reason: row 2:" "a probe with no WAVE_DIR"

through_baseline=(wave_dir=true lanes_md=true harvest_md=true footprint_check=true coupling_md=true order_md=true baseline_test=true)
make_probe "$tmp/probe.json" "${through_baseline[@]}" gate_stops=1
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "a recorded stop"
expect_prefix "phase: stop reason: row 6:" "a recorded stop"

# #361: the re-poll ranks ahead of the re-test, and a null count stops rather
# than reading as 0 and skipping the re-poll.
make_probe "$tmp/probe.json" "${through_baseline[@]}" merge_test_matches=true merge_test_green=true base_current=true heads_moved=true merge_set_size=2 repoll_due=1
wave_state phase --probe "$tmp/probe.json"
expect_status 0 "a re-poll due with a HEAD moved"
expect_prefix "phase: 8 reason: row 10:" "a re-poll due with a HEAD moved"
make_probe "$tmp/probe.json" "${through_baseline[@]}" merge_test_matches=true merge_test_green=true base_current=true heads_moved=true merge_set_size=2 repoll_due=null
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "an unreadable repoll_due"
expect_prefix "phase: stop reason: unknown probe fields: repoll_due" "an unreadable repoll_due"

make_probe "$tmp/probe.json" -heads_moved
wave_state phase --probe "$tmp/probe.json"
expect_status 3 "a probe missing heads_moved"
grep -Fq "heads_moved" <<<"$err" || {
  echo "a probe missing heads_moved should name it on stderr, got: $err" >&2
  exit 1
}

# A null must stop. Row 1's lane count read as 0 would answer done over a
# closed wave whose lanes nobody could count.
make_probe "$tmp/probe.json" wave_closed=true lane_run_dirs_open=null
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "a closed wave with an unreadable lane count"
expect_prefix "phase: stop reason: unknown probe fields: lane_run_dirs_open" "a closed wave with an unreadable lane count"

wave_state phase
expect_status 3 "phase without --probe"

mkdir "$tmp/not-a-repo"
wave_state probe --wave-dir "$tmp/not-a-repo/wave-7-8" --root "$tmp/not-a-repo" --default main
expect_status 3 "probe on a ROOT that isn't a repo"

# A scratch repo with a bare origin, the shape the orchestrator probes.
repo="$tmp/repo"
git init -q -b main "$repo"
git -C "$repo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init
git clone -q --bare "$repo" "$tmp/origin.git"
git -C "$repo" remote add origin "$tmp/origin.git"
git -C "$repo" fetch -q origin main
wd="$repo/.git/work-wave/wave-7"

wave_state probe --wave-dir "$wd" --root "$repo" --default main
expect_status 0 "probe with no WAVE_DIR"
python3 - "$wave_state" "$tmp/out" <<'PY' || exit 1
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("wave_state", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
probe = json.load(open(sys.argv[2]))
missing = [name for name, _, _ in module.PROBE_FIELDS if name not in probe]
if missing:
    sys.exit(f"probe printed no {', '.join(missing)}")
if probe["wave_dir"] is not False:
    sys.exit(f"probe with no WAVE_DIR should say wave_dir false, got {probe['wave_dir']!r}")
PY

# Ledger row 43: a gate record without its route: line is unreadable. Read as
# done, it would carry an early publish or a failed re-check on to Step 6.
mkdir -p "$wd/footprint" "$wd/merge-test" "$wd/reports" "$wd/gate"
touch "$wd/lanes.md" "$wd/harvest.md" "$wd/footprint/check.txt" "$wd/merge-test/0.md" "$wd/reports/issue-7-build.json"
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$wd/coupling.md"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling; number order |\n' >"$wd/order.md"
printf 'footprint re-check: exit 0\n' >"$wd/gate/issue-7.md"
wave_state probe --wave-dir "$wd" --root "$repo" --default main
expect_status 0 "probe over a gate record with no route: line"
cp "$tmp/out" "$tmp/probe.json"
expect_null gate_stops
grep -Fq "gate/issue-7.md" <<<"$err" || {
  echo "a gate record with no route: line should be named on stderr, got: $err" >&2
  exit 1
}
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "phase over a gate record with no route: line"
expect_prefix "phase: stop" "phase over a gate record with no route: line"

# Ledger row 43: a merge-set lane whose branch is missing. Its HEAD can't be
# compared, so whether the merge test matches is unknown rather than no.
printf 'route: done\nfootprint re-check: exit 0\n' >"$wd/gate/issue-7.md"
base_sha="$(git -C "$repo" rev-parse origin/main)"
printf 'base: origin/main %s\nissue-7 %s\nresult: green\n' "$base_sha" "$base_sha" >"$wd/merge-test/1.md"
wave_state probe --wave-dir "$wd" --root "$repo" --default main
expect_status 0 "probe over a merge-set lane with no branch"
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_test_matches
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "phase over a merge-set lane with no branch"
expect_prefix "phase: stop" "phase over a merge-set lane with no branch"

# Ledger row 43's other half: a merge test without its result: line is never
# green. With the branch in place, only the missing line can null the field.
git -C "$repo" branch issue-7
printf 'base: origin/main %s\nissue-7 %s\n' "$base_sha" "$base_sha" >"$wd/merge-test/1.md"
wave_state probe --wave-dir "$wd" --root "$repo" --default main
expect_status 0 "probe over a merge test with no result: line"
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_test_green
grep -Fq "merge-test/1.md" <<<"$err" || {
  echo "a merge test with no result: line should be named on stderr, got: $err" >&2
  exit 1
}
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "phase over a merge test with no result: line"

# And with the line back, the same wave reads as ready to publish, so the
# nulls above came from the missing pieces and nothing else.
printf 'base: origin/main %s\nissue-7 %s\nresult: green\n' "$base_sha" "$base_sha" >"$wd/merge-test/1.md"
printf '{"issue-7": []}\n' >"$tmp/bundle.json"
wave_state probe --wave-dir "$wd" --root "$repo" --default main --pr-bundle "$tmp/bundle.json"
expect_status 0 "probe over a green merge test at the current HEAD"
[[ -z "$err" ]] || {
  echo "probe over a readable wave should print nothing on stderr, got: $err" >&2
  exit 1
}
cp "$tmp/out" "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_status 0 "phase over a green merge test at the current HEAD"
expect_prefix "phase: 7 reason: row 9:" "phase over a green merge test at the current HEAD"

# A note after the result token, and a VERIFY tail that prints `issue-<N> <sha>`,
# must neither null the record nor add a lane to its set. The wave that wrote
# this suite annotated its own record "result: green (only baseline's ... failure)".
printf 'base: origin/main %s\nissue-7 %s\nresult: green (only baseline'"'"'s failure)\nissue-9 %s\n' "$base_sha" "$base_sha" "$base_sha" >"$wd/merge-test/1.md"
wave_state probe --wave-dir "$wd" --root "$repo" --default main --pr-bundle "$tmp/bundle.json"
expect_status 0 "probe over a result line with a trailing note"
[[ -z "$err" ]] || {
  echo "a result line with a trailing note should read cleanly, got: $err" >&2
  exit 1
}
cp "$tmp/out" "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_prefix "phase: 7 reason: row 9:" "phase over a result line with a trailing note"
# The note never rescues an unknown token.
printf 'base: origin/main %s\nissue-7 %s\nresult: greenish (looks fine)\n' "$base_sha" "$base_sha" >"$wd/merge-test/1.md"
wave_state probe --wave-dir "$wd" --root "$repo" --default main --pr-bundle "$tmp/bundle.json"
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_test_green
printf 'base: origin/main %s\nissue-7 %s\nresult: green\n' "$base_sha" "$base_sha" >"$wd/merge-test/1.md"

# PR #347 review: a red re-test at the SHAs and base a green one passed is Step
# 6's stop. A crash before Step 6 stops must not let the older green publish.
printf 'base: origin/main %s\nissue-7 %s\nresult: red\n' "$base_sha" "$base_sha" >"$wd/merge-test/2.md"
wave_state probe --wave-dir "$wd" --root "$repo" --default main --pr-bundle "$tmp/bundle.json"
expect_status 0 "probe over a red record newer than a green one"
cp "$tmp/out" "$tmp/probe.json"
python3 -c 'import json,sys; p=json.load(open(sys.argv[1])); sys.exit(0 if (p["merge_test_matches"], p["merge_test_green"], p["base_current"]) == (True, False, False) else 1)' "$tmp/probe.json" || {
  echo "a red record newer than a green one at the same SHAs should probe matches true, green false, base_current false, got: $(cat "$tmp/probe.json")" >&2
  exit 1
}
wave_state phase --probe "$tmp/probe.json"
expect_prefix "phase: 6 reason: row 8:" "phase over a red record newer than a green one"
rm "$wd/merge-test/2.md"

# Issue #414's Rule, first perturbation: origin/DEFAULT moves one commit past a
# green record's base:. Steps 7 and 8 lean on the probe for this, so it has to
# answer 6 from row 9, not 7.
# commit-tree, not commit: HEAD must stay put for the cases below.
moved_sha="$(git -C "$repo" -c user.name=t -c user.email=t@t commit-tree -p "$base_sha" -m "base moves" "$base_sha^{tree}")"
git -C "$repo" update-ref refs/remotes/origin/main "$moved_sha"
wave_state probe --wave-dir "$wd" --root "$repo" --default main --pr-bundle "$tmp/bundle.json"
expect_status 0 "probe after origin/main moved past a green record's base"
cp "$tmp/out" "$tmp/probe.json"
python3 -c 'import json,sys; p=json.load(open(sys.argv[1])); sys.exit(0 if (p["merge_test_matches"], p["merge_test_green"], p["base_current"]) == (True, True, False) else 1)' "$tmp/probe.json" || {
  echo "a green record whose base is behind origin/main should probe matches true, green true, base_current false, got: $(cat "$tmp/probe.json")" >&2
  exit 1
}
wave_state phase --probe "$tmp/probe.json"
expect_prefix "phase: 6 reason: row 9:" "phase after origin/main moved past a green record's base"
git -C "$repo" update-ref refs/remotes/origin/main "$base_sha"

# PR #347 review: a failed lane and its held successor leave an empty merge set,
# which no publish report or green record can ever satisfy. Step 8's report,
# not the unmatched stop.
wd2="$repo/.git/work-wave/wave-7-8"
mkdir -p "$wd2/footprint" "$wd2/merge-test" "$wd2/reports" "$wd2/gate"
touch "$wd2/lanes.md" "$wd2/harvest.md" "$wd2/footprint/check.txt"
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$wd2/coupling.md"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling |\n| held | issue-8 | issue-7 | hold: issue-8 until issue-7 merges |\n' >"$wd2/order.md"
printf 'base: origin/main %s\nresult: green\n' "$base_sha" >"$wd2/merge-test/0.md"
printf '{"lane": "issue-7", "status": "failed"}\n' >"$wd2/reports/issue-7-build.json"
printf 'route: failed\nfootprint re-check: exit 0\n' >"$wd2/gate/issue-7.md"
wave_state probe --wave-dir "$wd2" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_status 0 "phase over an empty merge set"
expect_prefix "phase: 8 reason: row 12:" "phase over an empty merge set"

# PR #347 review: an order.md torn after issue-7's row. Read as complete, issue-8
# had no build or hold and still answered row 12, so it must null and stop.
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling |\n' >"$wd2/order.md"
wave_state probe --wave-dir "$wd2" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_set_size
expect_null unheld_unreported
grep -Fq "order.md has no row for issue-8" <<<"$err" || {
  echo "an order.md missing issue-8 should say so on stderr, got: $err" >&2
  exit 1
}
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "phase over an order.md missing a lane"
expect_prefix "phase: stop" "phase over an order.md missing a lane"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling |\n| held | issue-8 | issue-7 | hold |\n| 2 | issue-8 | — | again |\n' >"$wd2/order.md"
wave_state probe --wave-dir "$wd2" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_set_size
grep -Fq "order.md names issue-8 2 times" <<<"$err" || {
  echo "an order.md naming issue-8 twice should say so on stderr, got: $err" >&2
  exit 1
}
wave_state phase --probe "$tmp/probe.json"
expect_prefix "phase: stop" "phase over an order.md naming a lane twice"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling |\n| held | issue-8 | issue-7 | hold |\n| 2 | issue-9 | — | not this wave |\n' >"$wd2/order.md"
wave_state probe --wave-dir "$wd2" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_set_size
grep -Fq "order.md names issue-9, not a lane of wave-7-8" <<<"$err" || {
  echo "an order.md naming a lane outside the wave should say so on stderr, got: $err" >&2
  exit 1
}

# PR #347 review: Step 7 routes a publish report by Step 5's table, so a lane
# that failed publishing leaves the merge set even though its gate said done.
wd3="$repo/.git/work-wave/wave-17-18"
mkdir -p "$wd3/footprint" "$wd3/merge-test" "$wd3/reports" "$wd3/gate"
touch "$wd3/lanes.md" "$wd3/harvest.md" "$wd3/footprint/check.txt"
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$wd3/coupling.md"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-17 | — | no coupling |\n| 2 | issue-18 | — | no coupling |\n' >"$wd3/order.md"
printf 'base: origin/main %s\nresult: green\n' "$base_sha" >"$wd3/merge-test/0.md"
git -C "$repo" branch issue-17
git -C "$repo" branch issue-18
for n in 17 18; do
  printf '{"lane": "issue-%s", "status": "done"}\n' "$n" >"$wd3/reports/issue-$n-build.json"
  printf 'route: done\nfootprint re-check: exit 0\n' >"$wd3/gate/issue-$n.md"
done
printf 'base: origin/main %s\nissue-17 %s\nissue-18 %s\nresult: green\n' "$base_sha" "$base_sha" "$base_sha" >"$wd3/merge-test/1.md"
printf '{"lane": "issue-17", "status": "done"}\n' >"$wd3/reports/issue-17-publish.json"
printf '{"lane": "issue-18", "status": "failed"}\n' >"$wd3/reports/issue-18-publish.json"
# The newest record still merged issue-18, so Step 8 re-tests over issue-17.
wave_state probe --wave-dir "$wd3" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_prefix "phase: 8 reason: row 11:" "phase after a lane failed publishing"
printf 'base: origin/main %s\nissue-17 %s\nresult: green\n' "$base_sha" "$base_sha" >"$wd3/merge-test/2.md"
wave_state probe --wave-dir "$wd3" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_status 0 "phase over a green re-test of the publish survivors"
expect_prefix "phase: 8 reason: row 12:" "phase over a green re-test of the publish survivors"
# A publish report with no status is unknown, never in the set or out of it.
printf '{"lane": "issue-18"}\n' >"$wd3/reports/issue-18-publish.json"
wave_state probe --wave-dir "$wd3" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
expect_null merge_set_size
wave_state phase --probe "$tmp/probe.json"
expect_status 1 "phase over a publish report with no status"

# PR #347 review: a lane that fails publishing holds the lanes ordered after
# it, as at Step 5. Without the order.md rewrite issue-18 stays in the set and
# Step 8 re-tests it alone, without the lane it waits on.
wd4="$repo/.git/work-wave/wave-18-17"
mkdir -p "$wd4/footprint" "$wd4/merge-test" "$wd4/reports" "$wd4/gate"
touch "$wd4/lanes.md" "$wd4/harvest.md" "$wd4/footprint/check.txt"
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$wd4/coupling.md"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-17 | — | no coupling |\n| 2 | issue-18 | issue-17 | reads what issue-17 adds |\n' >"$wd4/order.md"
printf 'base: origin/main %s\nresult: green\n' "$base_sha" >"$wd4/merge-test/0.md"
for n in 17 18; do
  printf '{"lane": "issue-%s", "status": "done"}\n' "$n" >"$wd4/reports/issue-$n-build.json"
  printf 'route: done\nfootprint re-check: exit 0\n' >"$wd4/gate/issue-$n.md"
done
printf 'base: origin/main %s\nissue-17 %s\nissue-18 %s\nresult: green\n' "$base_sha" "$base_sha" "$base_sha" >"$wd4/merge-test/1.md"
printf '{"lane": "issue-18", "status": "done"}\n' >"$wd4/reports/issue-18-publish.json"
# Step 7 writes order.md before issue-17's report, so a crash between the two
# merge-tests issue-17 alone and runs Step 7 for it again.
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-17 | — | no coupling |\n| held | issue-18 | issue-17 | issue-17 failed publishing |\n' >"$wd4/order.md"
wave_state probe --wave-dir "$wd4" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
wave_state phase --probe "$tmp/probe.json"
expect_prefix "phase: 6 reason: row 8:" "phase with a successor held and the failed lane unreported"
printf '{"lane": "issue-17", "status": "failed"}\n' >"$wd4/reports/issue-17-publish.json"
wave_state probe --wave-dir "$wd4" --root "$repo" --default main
cp "$tmp/out" "$tmp/probe.json"
python3 - "$tmp/probe.json" <<'PY' || exit 1
import json, sys
probe = json.load(open(sys.argv[1]))
if probe["merge_set_size"] != 0 or probe["heads_moved"] is not False:
    sys.exit(f"a failed lane and its held successor should leave an empty set, got merge_set_size={probe['merge_set_size']!r} heads_moved={probe['heads_moved']!r}")
PY
wave_state phase --probe "$tmp/probe.json"
expect_status 0 "phase after a lane failed publishing and its successor was held"
expect_prefix "phase: 8 reason: row 12:" "phase after a lane failed publishing and its successor was held"

# #361: a merge-set lane whose open RUN_DIR holds triage/waiting and that has no
# WAVE_DIR/repoll/issue-<N> is re-polled once. The rule keys on the file, never on
# the publish report's status.
wd5="$repo/.git/work-wave/wave-27-28"
mkdir -p "$wd5/footprint" "$wd5/merge-test" "$wd5/reports" "$wd5/gate"
touch "$wd5/lanes.md" "$wd5/harvest.md" "$wd5/footprint/check.txt"
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$wd5/coupling.md"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-27 | — | no coupling |\n| 2 | issue-28 | — | no coupling |\n' >"$wd5/order.md"
printf 'base: origin/main %s\nresult: green\n' "$base_sha" >"$wd5/merge-test/0.md"
git -C "$repo" branch issue-27
git -C "$repo" branch issue-28
for n in 27 28; do
  printf '{"lane": "issue-%s", "status": "done"}\n' "$n" >"$wd5/reports/issue-$n-build.json"
  printf 'route: done\nfootprint re-check: exit 0\n' >"$wd5/gate/issue-$n.md"
done
printf 'base: origin/main %s\nissue-27 %s\nissue-28 %s\nresult: green\n' "$base_sha" "$base_sha" "$base_sha" >"$wd5/merge-test/1.md"
printf '{"status": "done"}\n' >"$wd5/reports/issue-27-publish.json"
printf '{"status": "stopped"}\n' >"$wd5/reports/issue-28-publish.json"
mkdir -p "$repo/.git/work-issue/issue-28/triage"
touch "$repo/.git/work-issue/issue-28/triage/waiting"

# CASE WANT_REPOLL_DUE. Probes wd5 and checks repoll_due; the caller checks phase.
probe_repoll() {
  wave_state probe --wave-dir "$wd5" --root "$repo" --default main
  cp "$tmp/out" "$tmp/probe.json"
  python3 -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))["repoll_due"] == int(sys.argv[2]) else 1)' "$tmp/probe.json" "$2" || {
    echo "$1 should probe repoll_due $2, got: $(cat "$tmp/probe.json") stderr: $err" >&2
    exit 1
  }
  wave_state phase --probe "$tmp/probe.json"
}
probe_repoll "case A, waiting with no record" 1
expect_prefix "phase: 8 reason: row 10:" "case A, waiting with no record"
mkdir -p "$wd5/repoll"
printf 'dispatched: 2026-11-18T00:00:00Z\n' >"$wd5/repoll/issue-28"
probe_repoll "case B, waiting with the record" 0
expect_prefix "phase: 8 reason: row 12:" "case B, waiting with the record"
# A lane stopped for a question has no triage/waiting, so it leaves the merge set,
# isn't re-polled, and row 11 re-tests without it.
rm "$wd5/repoll/issue-28" "$repo/.git/work-issue/issue-28/triage/waiting"
probe_repoll "case C, stopped with no triage/waiting" 0
[[ "$out" != "phase: 8 reason: row 10:"* ]] || {
  echo "case C, stopped with no triage/waiting, should not re-poll, got: $out" >&2
  exit 1
}
expect_prefix "phase: 8 reason: row 11:" "case C, stopped with no triage/waiting"
printf '{"status": "done"}\n' >"$wd5/reports/issue-28-publish.json"
probe_repoll "case D, done with no triage/waiting" 0
expect_prefix "phase: 8 reason: row 12:" "case D, done with no triage/waiting"
# A closed RUN_DIR still counts as done for the merge set (ledger row 55), but
# work-issue N can't resume a finished run, so the lane isn't re-polled.
printf '{"status": "stopped"}\n' >"$wd5/reports/issue-28-publish.json"
rm -r "$repo/.git/work-issue/issue-28"
mkdir -p "$repo/.git/work-issue/closed/issue-28/triage"
touch "$repo/.git/work-issue/closed/issue-28/triage/waiting"
probe_repoll "case E, triage/waiting only under closed/" 0
expect_prefix "phase: 8 reason: row 12:" "case E, triage/waiting only under closed/"

printf '{"issue-7": "not a list"}\n' >"$tmp/bundle.json"
wave_state probe --wave-dir "$wd" --root "$repo" --default main --pr-bundle "$tmp/bundle.json"
expect_status 3 "probe with a malformed --pr-bundle"

wave_state probe --wave-dir "$wd" --root "$repo"
expect_status 3 "probe without --default"

# --- resume_checks.py, vendored. The checker replays the wave's write order
# against wave-state.py, and it's a byte-for-byte copy of work-issue's, so a fix
# made here alone would be lost at the next re-copy. ---

checks=work-wave/scripts/resume_checks.py
wave_model=work-wave/scripts/wave-order.json
require_file "$checks"
require_file "$wave_model"
require_text "$checks" "fix a bug there first, then re-copy"
cmp work-issue/scripts/resume_checks.py "$checks" || {
  echo "$checks has drifted from work-issue/scripts/resume_checks.py; fix the upstream, then cp it across" >&2
  exit 1
}

# find-plan.py carries no marked block, so repo-docs-smoke.sh can't see it drift.
cmp work-issue/scripts/find-plan.py work-wave/scripts/find-plan.py || {
  echo "work-wave/scripts/find-plan.py has drifted from work-issue/scripts/find-plan.py; fix the upstream, then cp it across" >&2
  exit 1
}

# Runs the vendored checker, capturing stdout, stderr, and the exit code apart.
resume_checks() {
  set +e
  python3 "$checks" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

# Vectors multiply per lane, and the 2-3 lane bound keeps `crash-points` to tens of seconds.
# A one-lane block is a model typo, so it exits 3 before any replay.
python3 - "$wave_model" "$tmp/one-lane.json" <<'PY'
import json, sys
model = json.load(open(sys.argv[1]))
seq = model["sequences"][0]
block = next(e for e in seq["entries"] if "interleave" in e)
block["interleave"] = block["interleave"][:1]
json.dump(model, open(sys.argv[2], "w"))
PY
resume_checks crash-points --model "$tmp/one-lane.json"
expect_status 3 "crash-points over a one-lane interleave block"
grep -Eq "^resume_checks: sequence main#[0-9]+: interleave needs 2 or 3 lane lists, got 1$" <<<"$err" || {
  echo "a one-lane block should be named on stderr, got: $err" >&2
  exit 1
}

# --- The three checks over the whole wave model. Each hole they found in the
# Resume table (ledger rows 48-50) is a sequence or an invariant here, so a
# table edit that reopens one fails this section. ---

# CHECKS SUBCOMMAND MODEL OUT, the shape tests/work-issue-smoke.sh uses. No
# subshell body, so the trap's `pkill -P` reaches python itself.
logic_run() {
  local status=0
  python3 "$1" "$2" --model "$3" >"$4.out" 2>"$4.err" || status=$?
  echo "$status" >"$4.status"
}
logic_run "$checks" liveness "$wave_model" "$tmp/live" &
# A check failing before the `wait` would leave liveness running past the
# suite's exit. Each kill carries `|| true` because `set -e` holds in a trap.
trap 'for job in $(jobs -p); do pkill -P "$job" || true; kill "$job" 2>/dev/null || true; done; rm -rf "$tmp"' EXIT

logic_run "$checks" invariants "$wave_model" "$tmp/inv"
[[ "$(cat "$tmp/inv.status")" == "0" ]] && [[ ! -s "$tmp/inv.err" ]] \
  && [[ "$(tail -n 1 "$tmp/inv.out")" =~ ^probes:\ [0-9]+\ leaves,\ [0-9]+\ pruned$ ]] || {
  echo "invariants over wave-order.json should exit 0 with only a probes: line, got $(cat "$tmp/inv.status"):" >&2
  cat "$tmp/inv.out" "$tmp/inv.err" >&2
  exit 1
}

resume_checks crash-points --model "$wave_model"
expect_status 0 "crash-points over wave-order.json"
[[ "$(tail -n 1 "$tmp/out")" == "rows covered: 1 2 3 4 5 6 7 8 9 10 11 12" ]] || {
  echo "crash-points over wave-order.json should cover rows 1-12, got: $out stderr: $err" >&2
  exit 1
}

# No checker compares an effect with SKILL.md's Done when, so a step that gains
# an artifact or an ending can leave the model describing the old one.
python3 - "$wave_model" <<'PY' || exit 1
import json, sys
model = json.load(open(sys.argv[1]))
effects = {e["step"]: e for e in model["effects"]}
if "plans/" not in effects[0]["done_when"]:
    sys.exit("wave-order.json: Step 0's done_when lacks the plan copies")
for step in (1, 3):
    if not any(o["name"].startswith("restarted:") and o.get("terminal") for o in effects[step]["outcomes"]):
        sys.exit(f"wave-order.json: Step {step} has no restarted outcome")
if "restart" not in [s["name"] for s in model["sequences"]]:
    sys.exit("wave-order.json: no sequence replays a restart")
PY

# --- The four PR #141 holes as falsifiers (ledger row 51). Each copies work-wave/
# outside any repo, rewrites the copy's wave-state.py with ast to reintroduce
# one hole, and expects the matching check to fail with the stated line. A
# rewrite that matched nothing exits 2 here, because a falsifier that changed
# nothing would leave the check passing for the wrong reason. ---

cat >"$tmp/rewrite.py" <<'PY'
import ast, sys

kind, path = sys.argv[1], sys.argv[2]
src = open(path).read()
tree = ast.parse(src)
hits = 0


def is_call(node, fn, field):
    return (
        isinstance(node, ast.Call)
        and isinstance(node.func, ast.Name)
        and node.func.id == fn
        and len(node.args) == 2
        and isinstance(node.args[1], ast.Constant)
        and node.args[1].value == field
    )


class Swap(ast.NodeTransformer):
    def __init__(self, fn, field, value):
        self.fn, self.field, self.value = fn, field, value

    def visit_FunctionDef(self, node):
        if node.name != "phase_of":
            return node
        return self.generic_visit(node)

    def visit_Call(self, node):
        global hits
        if is_call(node, self.fn, self.field):
            hits += 1
            return ast.copy_location(ast.Constant(self.value), node)
        return self.generic_visit(node)


# Module level only: the Wave class has a merge_set method that delegates to it.
def all_lanes(module):
    global hits
    for node in module.body:
        if isinstance(node, ast.FunctionDef) and node.name == "merge_set":
            for stmt in ast.walk(node):
                if isinstance(stmt, ast.Return):
                    stmt.value = ast.parse("[lane for order, lane in order_rows]", mode="eval").body
                    hits += 1
    return module


# Wave.repoll_due's `not self.has(...)` becomes `not False`, so the record never
# stops a second re-poll (#361).
def ignore_repoll_record(module):
    global hits
    for cls in module.body:
        if isinstance(cls, ast.ClassDef) and cls.name == "Wave":
            for fn in cls.body:
                if isinstance(fn, ast.FunctionDef) and fn.name == "repoll_due":
                    for node in ast.walk(fn):
                        if (
                            isinstance(node, ast.UnaryOp)
                            and isinstance(node.op, ast.Not)
                            and isinstance(node.operand, ast.Call)
                            and isinstance(node.operand.func, ast.Attribute)
                            and node.operand.func.attr == "has"
                        ):
                            node.operand = ast.Constant(False)
                            hits += 1
    return module


if kind == "ignore-ungated":
    tree = Swap("count", "build_ungated", 0).visit(tree)
elif kind == "ignore-stop":
    tree = Swap("count", "gate_stops", 0).visit(tree)
elif kind == "ignore-harvest":
    tree = Swap("flag", "harvest_md", True).visit(tree)
elif kind == "merge-set-all-lanes":
    tree = all_lanes(tree)
elif kind == "ignore-repoll-record":
    tree = ignore_repoll_record(tree)
else:
    sys.exit(f"unknown falsifier {kind}")
if hits == 0:
    print(f"falsifier {kind}: the ast rewrite matched nothing", file=sys.stderr)
    sys.exit(2)
open(path, "w").write(ast.unparse(ast.fix_missing_locations(tree)) + "\n")
PY

# The merge-set falsifier needs a model holding main and out-of-set only, so
# crash-points names the one sequence a held-and-failed lane breaks.
python3 - "$wave_model" "$tmp/two-seq.json" <<'PY'
import json, sys
model = json.load(open(sys.argv[1]))
model["sequences"] = [q for q in model["sequences"] if q["name"] in ("main", "out-of-set")]
assert len(model["sequences"]) == 2
json.dump(model, open(sys.argv[2], "w"))
PY
# The re-poll falsifier likewise needs only main and publish-waiting.
python3 - "$wave_model" "$tmp/waiting-seq.json" <<'PY'
import json, sys
model = json.load(open(sys.argv[1]))
model["sequences"] = [q for q in model["sequences"] if q["name"] in ("main", "publish-waiting")]
assert len(model["sequences"]) == 2
json.dump(model, open(sys.argv[2], "w"))
PY

# NAME CHECK MODEL. Leaves NAME.{out,err,status,cmp} in $tmp.
falsifier() {
  local name="$1" check="$2" model="$3" copy="$tmp/fals-$1" status=0
  mkdir -p "$copy"
  cp -R work-wave "$copy/work-wave"
  cp "$model" "$copy/work-wave/scripts/model.json"
  cp "$copy/work-wave/scripts/wave-state.py" "$copy/before.py"
  python3 "$tmp/rewrite.py" "$name" "$copy/work-wave/scripts/wave-state.py" >"$copy.rewrite" 2>&1 || status=$?
  if [[ "$status" != 0 ]]; then
    echo "$status" >"$copy.status"
    cp "$copy.rewrite" "$copy.err"
    : >"$copy.out"
    return 0
  fi
  if cmp -s "$copy/before.py" "$copy/work-wave/scripts/wave-state.py"; then
    echo 98 >"$copy.status"
    echo "falsifier $name left wave-state.py byte-identical" >"$copy.err"
    : >"$copy.out"
    return 0
  fi
  python3 "$copy/work-wave/scripts/resume_checks.py" "$check" --model "$copy/work-wave/scripts/model.json" >"$copy.out" 2>"$copy.err" || status=$?
  echo "$status" >"$copy.status"
}

falsifier ignore-ungated invariants "$wave_model" &
falsifier ignore-stop invariants "$wave_model" &
falsifier ignore-harvest invariants "$wave_model" &
falsifier merge-set-all-lanes crash-points "$tmp/two-seq.json" &
falsifier ignore-repoll-record crash-points "$tmp/waiting-seq.json" &

# Subpaths pin: the WAVE_DIR bullet and the model's subpath labels name the same
# artifacts, so a write the skill documents can't go unmodeled and a modeled
# write can't go undocumented. Placeholders match anything; the world-side
# names label edits the probe can see but WAVE_DIR doesn't hold.
cat >"$tmp/subpaths.py" <<'PY'
import json, re, sys

skill, model_path = sys.argv[1], sys.argv[2]
WORLD = {"branch", "commit", "origin", "lane-run-dir", "closed"}
bullet = next(l for l in open(skill).read().split("\n") if l.startswith("- **WAVE_DIR**"))
listed = re.findall(r"`([^`]+)`", bullet.split("Subpaths:")[1].split("A finished wave")[0])
problems = []
if len(listed) < 11:
    problems.append(f"the WAVE_DIR bullet lists {len(listed)} subpaths, expected at least 11")


def pattern(sub):
    return re.compile("".join(".+" if part.startswith("<") else re.escape(part) for part in re.split(r"(<[^>]+>)", sub)))


model = json.load(open(model_path))
entries = []


def walk(es):
    for e in es:
        if "interleave" in e:
            for lane in e["interleave"]:
                walk(lane)
        else:
            entries.append(e)


for seq in model["sequences"]:
    walk(seq.get("setup", []))
    walk(seq["entries"])
labels = {e["subpath"] for e in entries}
for sub in listed:
    if not any(pattern(sub).fullmatch(l) for l in labels):
        problems.append(f"WAVE_DIR lists {sub} but no model entry writes it")
for l in sorted(labels - WORLD):
    if not any(pattern(sub).fullmatch(l) for sub in listed):
        problems.append(f"the model writes {l} but the WAVE_DIR bullet does not list it")
for e in entries:
    if "blind" in e and not str(e["blind"]).strip():
        problems.append(f"entry {e['subpath']} is blind with no reason")
for p in problems:
    print(p, file=sys.stderr)
sys.exit(1 if problems else 0)
PY
python3 "$tmp/subpaths.py" "$skill" "$wave_model" || {
  echo "the WAVE_DIR subpaths and wave-order.json disagree" >&2
  exit 1
}
# The pin must bite: with every harvest.md entry gone, it fails naming harvest.md.
python3 - "$wave_model" "$tmp/no-harvest.json" <<'PY'
import json, sys
model = json.load(open(sys.argv[1]))
def strip(es):
    out = []
    for e in es:
        if "interleave" in e:
            e["interleave"] = [strip(l) for l in e["interleave"]]
        elif e.get("subpath") == "harvest.md":
            continue
        out.append(e)
    return out
for seq in model["sequences"]:
    seq["entries"] = strip(seq["entries"])
    if "setup" in seq:
        seq["setup"] = strip(seq["setup"])
json.dump(model, open(sys.argv[2], "w"))
PY
if python3 "$tmp/subpaths.py" "$skill" "$tmp/no-harvest.json" 2>"$tmp/pin.err"; then
  echo "the subpaths pin passed over a model with no harvest.md entry" >&2
  exit 1
fi
grep -Fq "WAVE_DIR lists harvest.md but no model entry writes it" "$tmp/pin.err" || {
  echo "the subpaths pin should name harvest.md, got: $(cat "$tmp/pin.err")" >&2
  exit 1
}

wait

# Each falsifier must fail its check with the stated line, never exit 2 or 98,
# which mean the rewrite matched nothing or changed nothing.
expect_falsified() {
  local name="$1" stream="$2" pattern="$3"
  [[ "$(cat "$tmp/fals-$name.status")" == "1" ]] || {
    echo "falsifier $name should make its check exit 1, got $(cat "$tmp/fals-$name.status"):" >&2
    cat "$tmp/fals-$name.out" "$tmp/fals-$name.err" >&2
    exit 1
  }
  grep -Eq -- "$pattern" "$tmp/fals-$name.$stream" || {
    echo "falsifier $name should print a line matching $pattern on $stream, got:" >&2
    cat "$tmp/fals-$name.out" "$tmp/fals-$name.err" >&2
    exit 1
  }
}
expect_falsified ignore-ungated err '^step-6-needs-every-report-gated: 6 row 8 on'
expect_falsified ignore-stop err '^step-6-never-past-a-recorded-stop: 6 row 8 on'
expect_falsified ignore-harvest err '^step-1-needs-harvest: 1 row 3 on'
expect_falsified merge-set-all-lanes out '^out-of-set#[0-9@.]+[^:]*: expected 7 row 9, got 6 row 8'
expect_falsified ignore-repoll-record out '^publish-waiting#[0-9]+ end: expected 8 row 12, got 8 row 10'

[[ "$(cat "$tmp/live.status")" == "0" ]] && [[ ! -s "$tmp/live.err" ]] \
  && [[ "$(tail -n 1 "$tmp/live.out")" =~ ^paths:\ [0-9]+$ ]] || {
  echo "liveness over wave-order.json should exit 0 with only a paths: line, got $(cat "$tmp/live.status"):" >&2
  cat "$tmp/live.out" "$tmp/live.err" >&2
  exit 1
}

# --- merge-test.py (#383). The runner is merge-test.md's procedure as a script,
# so every check below reads what git and the record say, never the script's own
# arithmetic. ---

runner=work-wave/scripts/merge-test.py
require_file "$runner"
require_text "$runner" "TAIL_LINES = 200"
require_text "$skill" "as one background call to \`scripts/merge-test.py --baseline\`"
require_text "$skill" "triggers a merge test now over every lane branch that has commits, returned or not, as one \`scripts/merge-test.py\` call with a \`--lane\` per branch"
require_text "$skill" "as one \`scripts/merge-test.py\` call with a \`--lane\` per branch, which does one"
require_text "$skill" "as one \`scripts/merge-test.py\` call over the merge set"
require_text "$skill" "- [scripts/merge-test.py](scripts/merge-test.py) — run at Steps 4, 5, 6, and 8"
require_text "$merge_test" "\`scripts/merge-test.py\` runs the Procedure below in one call"
require_text "$merge_test" "Exit 3 on usage or a git failure before any merge, with nothing written under \`merge-test/\`."
require_text "$merge_test" "a \`git failed: <command>\` line"
require_text "$merge_test" "a \`merge failed: issue-N\` line"
require_text "$merge_test" "It keeps the last 200 lines of the suite's output as the tail."
require_text "$merge_test" "VERIFY_CMD's whole run blocks the call"
# stdlib only: any import outside this set is a dependency the skill can't carry.
python3 - "$runner" <<'PY' || exit 1
import ast, sys
allowed = set(sys.stdlib_module_names)
bad = [n for node in ast.walk(ast.parse(open(sys.argv[1]).read()))
       for n in ([a.name for a in node.names] if isinstance(node, ast.Import)
                 else [node.module] if isinstance(node, ast.ImportFrom) else [])
       if n.split(".")[0] not in allowed]
sys.exit(f"merge-test.py imports outside the stdlib: {bad}" if bad else 0)
PY

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
mt="$tmp/mt"
mkdir -p "$mt"
mrepo="$mt/repo"
git init -q -b main "$mrepo"
printf 'x0\n' >"$mrepo/x"
printf 'y0\n' >"$mrepo/y"
printf 'z0\n' >"$mrepo/z"
git -C "$mrepo" add -A
git -C "$mrepo" -c commit.gpgsign=false commit -q -m init
git clone -q --bare "$mrepo" "$mt/origin.git"
git -C "$mrepo" remote add origin "$mt/origin.git"
git -C "$mrepo" fetch -q origin main
mk_branch() { # name file content
  git -C "$mrepo" checkout -q -b "$1" main
  printf '%s\n' "$3" >"$mrepo/$2"
  git -C "$mrepo" -c commit.gpgsign=false commit -q -am "$1"
  git -C "$mrepo" checkout -q main
}
mk_branch issue-1 x "x from A"
mk_branch issue-2 y "y from B"
mk_branch issue-3 x "x from C"
mk_branch issue-4 z "z from D"
mk_branch issue-5 z "z from A2"
mkdir -p "$mt/wave-7"

mtree="$mt/merge-tree"
merge_test() { # args after the fixed ones: VERIFY_CMD then lanes/flags
  local verify="$1"; shift
  python3 "$runner" --wave-dir "$mt/wave-7" --root "$mrepo" --default main \
    --merge-tree "$mtree" --install absent --verify "$verify" "$@" >"$mt/out" 2>"$mt/err"
}
expect_gone() { # the merge tree is neither registered nor on disk
  [[ ! -e "$mtree" ]] || { echo "$1: MERGE_TREE still exists" >&2; exit 1; }
  ! git -C "$mrepo" worktree list --porcelain | grep -Fq "$mtree" || {
    echo "$1: MERGE_TREE still in worktree list" >&2; exit 1; }
}
expect_record() { # description, pattern
  grep -Eq -- "$3" "$2" || { echo "$1: record lacks $3:" >&2; cat "$2" >&2; exit 1; }
}

# Green: record k=1, lanes in order, result line, probe-readable, tree gone.
merge_test 'echo suite ok' --lane issue-1 --lane issue-2
rec="$(cat "$mt/out")"
[[ "$rec" == "$mt/wave-7/merge-test/1.md" ]] || { echo "green run should print merge-test/1.md, got $rec" >&2; exit 1; }
expect_record "green run" "$rec" '^base: origin/main [0-9a-f]{40}$'
expect_record "green run" "$rec" '^issue-1 [0-9a-f]{40}$'
expect_record "green run" "$rec" '^issue-2 [0-9a-f]{40}$'
expect_record "green run" "$rec" '^result: green$'
expect_gone "green run"

# VERIFY_CMD exits non-zero: red record, exit 1, tree gone.
set +e; merge_test 'echo boom; exit 4' --lane issue-1; st=$?; set -e
[[ $st -eq 1 ]] || { echo "a red suite should exit 1, got $st" >&2; exit 1; }
rec="$(cat "$mt/out")"
[[ "$rec" == "$mt/wave-7/merge-test/2.md" ]] || { echo "k should be one past the highest record, got $rec" >&2; exit 1; }
expect_record "red run" "$rec" '^result: red$'
expect_record "red run" "$rec" '^boom$'
expect_gone "red run"

# The rule (row 35): A and C both change x, B only y. C conflicts with A across
# B, and B, the branch merged just before C, is never named.
set +e; merge_test 'echo never' --lane issue-1 --lane issue-2 --lane issue-3; st=$?; set -e
[[ $st -eq 1 ]] || { echo "a conflict should exit 1, got $st" >&2; exit 1; }
rec="$(cat "$mt/out")"
expect_record "conflict run" "$rec" '^conflict: issue-3 with issue-1 — x$'
expect_record "conflict run" "$rec" '^result: conflict$'
! grep -Eq '^conflict:.*issue-2' "$rec" || { echo "the conflict line names the neighbor issue-2" >&2; exit 1; }
expect_gone "conflict run"

# A VERIFY_CMD that leaves an untracked, non-ignored file is red and names it.
set +e; merge_test 'touch stray.txt' --lane issue-2; st=$?; set -e
[[ $st -eq 1 ]] || { echo "a dirty tree should exit 1, got $st" >&2; exit 1; }
rec="$(cat "$mt/out")"
expect_record "dirty run" "$rec" '^dirty after verify: untracked — stray.txt$'
expect_record "dirty run" "$rec" '^result: red$'
expect_gone "dirty run"

# A tracked file the suite changed is the other half of the dirty check.
set +e; merge_test 'echo more >>y' --lane issue-2; st=$?; set -e
[[ $st -eq 1 ]] || { echo "a tracked change should exit 1, got $st" >&2; exit 1; }
expect_record "tracked dirty run" "$(cat "$mt/out")" '^dirty after verify: tracked changes — y$'

# A lane with no branch exits 3, writes no record, and leaves nothing behind.
before="$(ls "$mt/wave-7/merge-test" | wc -l)"
set +e; merge_test 'echo ok' --lane issue-2 --lane issue-99; st=$?; set -e
[[ $st -eq 3 ]] || { echo "a --lane with no branch should exit 3, got $st" >&2; exit 1; }
[[ "$(ls "$mt/wave-7/merge-test" | wc -l)" == "$before" ]] || { echo "exit 3 wrote a record" >&2; exit 1; }
expect_gone "unknown lane"
set +e; merge_test 'echo ok' --baseline --lane issue-2; st=$?; set -e
[[ $st -eq 3 ]] || { echo "--baseline with --lane should exit 3, got $st" >&2; exit 1; }

# The probe reads every record the runner wrote. A tail that prints
# `result: green` and `issue-7 <sha>` after a red run still probes false.
tailverify='echo "result: green"; echo "issue-7 $(git rev-parse HEAD)"; exit 1'
rm -rf "$mt/wave-7/merge-test"
git -C "$mrepo" branch -q -f issue-7 issue-2
set +e
python3 "$runner" --wave-dir "$mt/wave-7" --root "$mrepo" --default main --merge-tree "$mtree" \
  --install absent --verify "$tailverify" --lane issue-7 >"$mt/out" 2>"$mt/err"
st=$?
set -e
[[ $st -eq 1 ]] || { echo "a red run with a lying tail should exit 1, got $st" >&2; exit 1; }
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$mt/wave-7/coupling.md"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling; number order |\n' >"$mt/wave-7/order.md"
python3 "$wave_state" probe --wave-dir "$mt/wave-7" --root "$mrepo" --default main >"$mt/probe.json" 2>"$mt/perr"
python3 - "$mt/probe.json" <<'PY' || { cat "$mt/perr" >&2; exit 1; }
import json, sys
p = json.load(open(sys.argv[1]))
if p["merge_test_green"] is not False:
    sys.exit(f"a red record whose tail prints result: green should probe merge_test_green false, got {p['merge_test_green']!r}")
PY
python3 "$runner" --wave-dir "$mt/wave-7" --root "$mrepo" --default main --merge-tree "$mtree" \
  --install absent --verify 'echo ok' --lane issue-7 >"$mt/out" 2>"$mt/err"
python3 "$wave_state" probe --wave-dir "$mt/wave-7" --root "$mrepo" --default main >"$mt/probe.json" 2>"$mt/perr"
python3 - "$mt/probe.json" <<'PY' || { cat "$mt/perr" >&2; exit 1; }
import json, sys
p = json.load(open(sys.argv[1]))
if p["merge_test_green"] is not True:
    sys.exit(f"the runner's green record should probe merge_test_green true, got {p['merge_test_green']!r}")
PY

# --baseline: the four header lines in order, then run-state accepts it.
rm -rf "$mt/wave-7/merge-test"
python3 "$runner" --wave-dir "$mt/wave-7" --root "$mrepo" --default main --merge-tree "$mtree" \
  --install absent --verify 'echo base ok' --baseline >"$mt/out" 2>"$mt/err"
[[ "$(cat "$mt/out")" == "$mt/wave-7/merge-test/0.md" ]] || { echo "--baseline should write merge-test/0.md" >&2; exit 1; }
header="$(head -n 4 "$mt/wave-7/baseline.txt" | cut -d: -f1 | tr '\n' ' ')"
[[ "$header" == "exit base install verify " ]] || { echo "baseline.txt header should be exit/base/install/verify, got: $header" >&2; exit 1; }
bsha="$(sed -n 's/^base: origin\/main //p' "$mt/wave-7/baseline.txt")"
mkdir -p "$mt/run"
python3 work-issue/scripts/run-state.py reuse-baseline --wave-baseline "$mt/wave-7/baseline.txt" \
  --base-sha "$bsha" --install absent --verify 'echo base ok' --out "$mt/run/baseline.txt" >"$mt/out" 2>"$mt/err" || {
  echo "run-state reuse-baseline should accept the runner's baseline.txt:" >&2; cat "$mt/err" >&2; exit 1; }
expect_gone "baseline run"

# Falsifier: a runner that blames the branch merged just before must fail the
# A/B/C case above. Cut loose from the repo's git before the copy runs anything.
fals="$mt/fals"
mkdir -p "$fals"
python3 - "$runner" "$fals/merge-test.py" <<'PY'
import sys
s = open(sys.argv[1]).read()
old = "        if theirs & set(conflicted):\n"
assert old in s, "falsifier matched nothing"
open(sys.argv[2], "w").write(s.replace(old, "        if other == merged[-1]:\n"))
PY
rm -rf "$mt/wave-7/merge-test"
set +e
python3 "$fals/merge-test.py" --wave-dir "$mt/wave-7" --root "$mrepo" --default main --merge-tree "$mtree" \
  --install absent --verify 'echo never' --lane issue-1 --lane issue-2 --lane issue-3 >"$mt/out" 2>"$mt/err"
set -e
! grep -Fxq 'conflict: issue-3 with issue-1 — x' "$(cat "$mt/out")" || {
  echo "falsifier: blaming the branch merged just before should break the A/B/C case" >&2; exit 1; }
grep -Fxq 'conflict: issue-3 with issue-2 — x' "$(cat "$mt/out")" || {
  echo "falsifier: the neighbor-blaming copy should name issue-2" >&2; exit 1; }
git -C "$mrepo" worktree prune

# Perturb what the rule keys on, the other way: with A touching z, C meets no
# merged branch and nothing conflicts at all. issue-5 stands in for that A.
set +e; merge_test 'echo ok' --lane issue-5 --lane issue-2 --lane issue-3; st=$?; set -e
[[ $st -eq 0 ]] || { echo "A(z), B(y), C(x) should merge clean and exit 0, got $st" >&2; exit 1; }
! grep -q '^conflict:' "$(cat "$mt/out")" || { echo "A(z), B(y), C(x) should record no conflict" >&2; exit 1; }
expect_gone "A(z) perturbation"

# A merge that fails with no unmerged path (a hook here) is red with its own
# line, never a conflict that sends the conductor hunting for overlapping paths.
printf '#!/bin/sh\necho refused >&2\nexit 1\n' >"$mrepo/.git/hooks/pre-merge-commit"
chmod +x "$mrepo/.git/hooks/pre-merge-commit"
set +e; merge_test 'echo never' --lane issue-2; st=$?; set -e
rm -f "$mrepo/.git/hooks/pre-merge-commit"
[[ $st -eq 1 ]] || { echo "a failed merge with no conflict should exit 1, got $st" >&2; exit 1; }
rec="$(cat "$mt/out")"
expect_record "merge failed" "$rec" '^merge failed: issue-2$'
expect_record "merge failed" "$rec" '^result: red$'
! grep -q '^conflict:' "$rec" || { echo "a hook refusal should not record a conflict" >&2; exit 1; }
expect_gone "merge failed"

# A git failure after merging has started is a red record, never exit 3, which
# is reserved for failures before any merge. VERIFY_CMD breaks the tree's .git.
set +e; merge_test 'rm .git' --lane issue-2; st=$?; set -e
rec="$(cat "$mt/out")"
[[ -n "$rec" && -f "$rec" ]] || { echo "a git failure after the first merge should write a record, got none" >&2; exit 1; }
[[ $st -eq 1 ]] || { echo "a git failure after the first merge should exit 1, got $st" >&2; exit 1; }
expect_record "git failed" "$rec" '^git failed: git '
expect_record "git failed" "$rec" '^result: red$'
expect_gone "git failed"

# A baseline red only because the suite dirtied the tree writes a non-zero
# exit:, since reuse-baseline copies that line to each lane and divvy-up reads it.
python3 "$runner" --wave-dir "$mt/wave-7" --root "$mrepo" --default main --merge-tree "$mtree" \
  --install absent --verify 'touch stray.txt' --baseline >"$mt/out" 2>"$mt/err" && {
  echo "a dirty baseline should exit 1" >&2; exit 1; }
[[ "$(head -n 1 "$mt/wave-7/baseline.txt")" == "exit: 1" ]] || {
  echo "a dirty baseline should write exit: 1, got: $(head -n 1 "$mt/wave-7/baseline.txt")" >&2; exit 1; }
expect_record "dirty baseline" "$mt/wave-7/merge-test/0.md" '^result: red$'

# SIGTERM mid-suite still removes MERGE_TREE. SIGKILL can't be trapped and is
# not covered.
python3 "$runner" --wave-dir "$mt/wave-7" --root "$mrepo" --default main --merge-tree "$mtree" \
  --install absent --verify 'sleep 30' --lane issue-2 >/dev/null 2>&1 &
runner_pid=$!
for _ in $(seq 100); do [[ -e "$mtree/.git" ]] && break; sleep 0.1; done
[[ -e "$mtree/.git" ]] || { echo "SIGTERM case: the merge tree never appeared" >&2; kill "$runner_pid" 2>/dev/null; exit 1; }
sleep 0.3
kill -TERM "$runner_pid"
set +e; wait "$runner_pid"; st=$?; set -e
[[ $st -eq 143 ]] || { echo "a SIGTERM should exit 143, got $st" >&2; exit 1; }
expect_gone "SIGTERM"

# A lane that has not returned can advance its branch after build() captured
# the SHA. The record names the captured commit, so that commit is what must be
# merged. A post-checkout hook, which `worktree add` fires, moves issue-2 once.
old2="$(git -C "$mrepo" rev-parse issue-2)"
cat >"$mrepo/.git/hooks/post-checkout" <<HOOK
#!/bin/sh
rm -f "$mrepo/.git/hooks/post-checkout"
g="git --git-dir=$mrepo/.git"
blob=\$(echo moved | \$g hash-object -w --stdin)
tree=\$({ \$g ls-tree issue-2; printf '100644 blob %s\tmoved\n' "\$blob"; } | \$g mktree)
new=\$(\$g commit-tree "\$tree" -p issue-2 -m moved)
\$g update-ref refs/heads/issue-2 "\$new"
HOOK
chmod +x "$mrepo/.git/hooks/post-checkout"
merge_test 'git rev-parse HEAD^2 >"'"$mt"'/tested"' --lane issue-2
rm -f "$mrepo/.git/hooks/post-checkout"
[[ "$(git -C "$mrepo" rev-parse issue-2)" != "$old2" ]] || { echo "moved-branch case: the hook never moved issue-2" >&2; exit 1; }
rec="$(cat "$mt/out")"
expect_record "moved branch" "$rec" "^issue-2 $old2\$"
[[ "$(cat "$mt/tested")" == "$old2" ]] || { echo "moved branch: tested $(cat "$mt/tested"), recorded $old2" >&2; exit 1; }
expect_record "moved branch" "$rec" '^result: green$'
expect_gone "moved branch"
git -C "$mrepo" branch -q -f issue-2 "$old2"

# Perturb what the rule keys on: with A touching z instead, C no longer meets
# any merged branch, so the line names DEFAULT. issue-5 stands in for that A.
git -C "$mrepo" checkout -q -b issue-6 main
printf 'x from D2\n' >"$mrepo/x"
git -C "$mrepo" -c commit.gpgsign=false commit -q -am issue-6
git -C "$mrepo" checkout -q main
# issue-6 alone changes x on top of DEFAULT; make DEFAULT itself carry an x
# change on origin, so a conflict has to name DEFAULT.
git -C "$mrepo" checkout -q -b bump main
printf 'x from main\n' >"$mrepo/x"
git -C "$mrepo" -c commit.gpgsign=false commit -q -am bump
git -C "$mrepo" push -q origin bump:main
git -C "$mrepo" checkout -q main
git -C "$mrepo" branch -q -D bump
set +e; merge_test 'echo never' --lane issue-5 --lane issue-6; st=$?; set -e
[[ $st -eq 1 ]] || { echo "a DEFAULT conflict should exit 1, got $st" >&2; exit 1; }
rec="$(cat "$mt/out")"
expect_record "DEFAULT conflict" "$rec" '^conflict: issue-6 with DEFAULT — x$'
expect_gone "DEFAULT conflict"


# --- check-worktrees.py: Step 3's collision check (#391). A lane that stopped
# on a Step 5 rebase conflict has a detached HEAD, so its porcelain entry has
# no branch line, and a hand comparison refused the wave over its own lane. ---

wtscript=work-wave/scripts/check-worktrees.py
require_file "$wtscript"

# The vendored block. find_tree and the helpers it calls come out of
# work-issue/scripts/run-state.py byte for byte. Extracted by name, since
# run-state.py reflows as work-issue grows. Each function in the block has no
# blank line inside it, so the first blank line ends the extraction.
require_text "$wtscript" "Vendored verbatim from work-issue/scripts/run-state.py"
require_text "$wtscript" "Upstream is authoritative: fix it there, then re-copy."

extract_tree_block() {
  local file="$1"
  sed -n '/^GIT_TIMEOUT = /p' "$file"
  local name
  for name in run_git git_failure read_text chomp rebasing_branch; do
    sed -n "/^def $name(/,/^\$/p" "$file"
  done
  # find_tree's docstring holds a blank line, so it ends on its last statement.
  sed -n '/^def find_tree(/,/^    return root, None$/p' "$file"
}

extract_tree_block work-issue/scripts/run-state.py > "$tmp/tree-upstream.txt"
extract_tree_block "$wtscript" > "$tmp/tree-vendored.txt"

# Two empty extractions `cmp` clean, so a renamed function would read as a
# passing identity check. The floor fails first.
[[ "$(wc -l < "$tmp/tree-upstream.txt" | tr -d ' ')" -gt 45 ]] || {
  echo "the find_tree markers matched almost nothing in run-state.py; fix the markers, not the floor" >&2
  exit 1
}
for fn in run_git git_failure read_text chomp rebasing_branch find_tree; do
  grep -q "^def $fn(" "$tmp/tree-vendored.txt" || {
    echo "check-worktrees.py is missing vendored $fn" >&2
    exit 1
  }
done
cmp "$tmp/tree-upstream.txt" "$tmp/tree-vendored.txt" || {
  echo "check-worktrees.py's vendored find_tree block has drifted from work-issue/scripts/run-state.py" >&2
  exit 1
}

# Stdlib only, so the skill stays copy-in portable.
python3 - "$wtscript" <<'PY' || { echo "check-worktrees.py imports outside the standard library" >&2; exit 1; }
import ast, sys
tree = ast.parse(open(sys.argv[1]).read())
for node in ast.walk(tree):
    names = []
    if isinstance(node, ast.Import):
        names = [a.name for a in node.names]
    elif isinstance(node, ast.ImportFrom):
        names = [node.module or ""]
    for name in names:
        if name.split(".")[0] not in sys.stdlib_module_names:
            sys.exit(1)
PY
python3 -W error::SyntaxWarning -c "import ast; ast.parse(open('$wtscript').read())" || {
  echo "check-worktrees.py raises a SyntaxWarning" >&2
  exit 1
}

check_worktrees() {
  set +e
  python3 "$wtscript" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

wgit() { git -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }

# A scratch ROOT at $tmp/wt/<name>/skills with branches issue-7 and main that
# edit one line of f differently, so a rebase of issue-7 onto main conflicts.
make_wt_repo() {
  local root="$tmp/wt/$1/skills"
  mkdir -p "$root"
  git init -q -b main "$root"
  printf 'base\n' >"$root/f"
  wgit -C "$root" add f
  wgit -C "$root" commit -q -m base
  wgit -C "$root" branch issue-7
  wgit -C "$root" checkout -q issue-7
  printf 'from issue\n' >"$root/f"
  wgit -C "$root" commit -q -am issue
  wgit -C "$root" checkout -q main
  printf 'from main\n' >"$root/f"
  wgit -C "$root" commit -q -am main
  echo "$root"
}

# The lane's own tree, `issue-7` checked out, then a rebase onto main that
# stops on the conflict and leaves HEAD detached.
make_rebasing_tree() {
  local root="$1"
  wgit -C "$root" worktree add -q "$root/../skills-issue-7" issue-7
  set +e
  wgit -C "$root/../skills-issue-7" rebase main >/dev/null 2>&1
  local st=$?
  set -e
  [[ $st -ne 0 ]] || { echo "the scratch rebase should stop on a conflict" >&2; exit 1; }
  [[ -d "$root/../skills-issue-7/.git" || -f "$root/../skills-issue-7/.git" ]]
  grep -Fxq detached <<<"$(git -C "$root" worktree list --porcelain)" || {
    echo "the scratch tree should be detached mid-rebase" >&2
    exit 1
  }
}

# Criterion: an already-started lane mid-rebase of issue-N exits 0, with
# WORKTREE spelled the way Step 0 derives it, `..` and a trailing slash,
# while porcelain prints the resolved path.
r1="$(make_wt_repo midrebase)"
make_rebasing_tree "$r1"
check_worktrees --root "$r1" --lane "issue-7=$r1/../skills-issue-7/" --started issue-7
expect_status 0 "a started lane mid-rebase of its own branch, WORKTREE spelled with .. and a slash"
refute_text "$tmp/err" "collision:"

# The same tree, but the lane isn't passed as --started: the exemption keys on
# the lane being started, so a tree on issue-N for any other lane collides.
check_worktrees --root "$r1" --lane "issue-7=$r1/../skills-issue-7/"
expect_status 1 "an unstarted lane whose tree holds its own branch"
expect_line "$err" "collision: issue-7 $(cd "$r1/../skills-issue-7" && pwd -P)" "an unstarted lane on its own branch"

# A tree on its branch normally, no rebase, is exempt too.
wgit -C "$r1/../skills-issue-7" rebase --abort
check_worktrees --root "$r1" --lane "issue-7=$r1/../skills-issue-7" --started issue-7
expect_status 0 "a started lane with issue-7 checked out"
expect_line "$out" "OK: 1 lane, 1 exempt" "an exempted started lane"

# Criterion: the same tree with `other` checked out collides, mid-rebase's
# neighbor on the exemption's key.
wgit -C "$r1/../skills-issue-7" checkout -q -b other
check_worktrees --root "$r1" --lane "issue-7=$r1/../skills-issue-7" --started issue-7
expect_status 1 "a started lane whose tree has other checked out"
expect_line "$err" "collision: issue-7 $(cd "$r1/../skills-issue-7" && pwd -P)" "a started lane on other"

# A tree mid-rebase of some other branch is no one's own lane either.
r2="$(make_wt_repo otherrebase)"
wgit -C "$r2" branch issue-8 issue-7
make_rebasing_tree "$r2"
check_worktrees --root "$r2" --lane "issue-8=$r2/../skills-issue-7" --started issue-8
expect_status 1 "issue-8's WORKTREE pointing at a tree mid-rebase of issue-7"

# A stale directory nothing registered is a hit, started or not.
r3="$(make_wt_repo plaindir)"
mkdir "$r3/../skills-issue-7"
check_worktrees --root "$r3" --lane "issue-7=$r3/../skills-issue-7" --started issue-7
expect_status 1 "a started lane whose WORKTREE is an unregistered directory"
check_worktrees --root "$r3" --lane "issue-7=$r3/../skills-issue-9"
expect_status 0 "a lane whose WORKTREE does not exist"
expect_line "$out" "OK: 1 lane, 0 exempt" "a clean single lane"
# --started names a lane whose tree is gone: nothing to exempt, nothing to
# collide with, so the count says 0 rather than counting the flag.
check_worktrees --root "$r3" --lane "issue-7=$r3/../skills-issue-9" --started issue-7
expect_status 0 "a started lane whose WORKTREE does not exist"
expect_line "$out" "OK: 1 lane, 0 exempt" "a started lane with no tree"

# A prunable entry, registered with its directory gone, is still a hit.
r4="$(make_wt_repo prunable)"
wgit -C "$r4" worktree add -q "$r4/../skills-issue-7" issue-7
rm -rf "$r4/../skills-issue-7"
check_worktrees --root "$r4" --lane "issue-7=$r4/../skills-issue-7"
expect_status 1 "a prunable registered WORKTREE"

# A lane whose WORKTREE is ROOT itself is never exempted by find_tree's ROOT
# fallback, which answers ROOT for a branch that doesn't exist locally.
check_worktrees --root "$r4" --lane "issue-99=$r4" --started issue-99
expect_status 1 "a started lane whose WORKTREE is ROOT"

# A lane whose branch is local but checked out nowhere has no tree to exempt.
r5="$(make_wt_repo nowhere)"
mkdir "$r5/../skills-issue-7"
check_worktrees --root "$r5" --lane "issue-7=$r5/../skills-issue-7" --started issue-7
expect_status 1 "a started lane with issue-7 checked out in no worktree"

# Criterion: two colliding lanes print two collision lines in one run, so one
# refusal names every hit.
r6="$(make_wt_repo twohits)"
mkdir "$r6/../skills-issue-8" "$r6/../skills-issue-9"
check_worktrees --root "$r6" --lane "issue-9=$r6/../skills-issue-9" --lane "issue-8=$r6/../skills-issue-8" --lane "issue-7=$r6/../skills-issue-7"
expect_status 1 "two colliding lanes beside a clear one"
[[ "$(grep -c '^collision: ' "$tmp/err")" == 2 ]] || {
  echo "two colliding lanes should print two collision lines, got: $err" >&2
  exit 1
}
[[ "$(grep '^collision: ' "$tmp/err" | head -1)" == "collision: issue-8 "* ]] || {
  echo "collision lines should print in ascending issue order, got: $err" >&2
  exit 1
}

# Exit 3: usage errors and a failed `git worktree list`, each before any lane
# is judged.
check_worktrees --root "$r6" --lane "issue-7"
expect_status 3 "a --lane with no ="
check_worktrees --root "$r6" --lane "feature=$r6/../x"
expect_status 3 "a --lane not named issue-N"
check_worktrees --root "$r6" --lane "issue-7=$r6/../a" --lane "issue-7=$r6/../b"
expect_status 3 "a lane named twice"
check_worktrees --root "$r6" --lane "issue-7=$r6/../a" --started issue-8
expect_status 3 "a --started lane with no matching --lane"
check_worktrees --root "$r6" --lane "issue-7=$r6/../a" --started feature
expect_status 3 "a malformed --started"
check_worktrees --root "$r6"
expect_status 3 "no lanes"
check_worktrees --lane "issue-7=$r6/../a"
expect_status 3 "a missing --root"
check_worktrees --root "$r6" --lane "issue-7=$r6/../a" --bogus
expect_status 3 "an unknown flag"
# Collisions are problems, so they go to stderr with the other validators'.
check_worktrees --root "$r6" --lane "issue-8=$r6/../skills-issue-8"
refute_text "$tmp/out" "collision:"
check_worktrees --root "$tmp/not-a-repo" --lane "issue-7=$tmp/not-a-repo/../x"
expect_status 3 "a ROOT that isn't a repo"
grep -Fq "worktree list" <<<"$err" || {
  echo "a failed git worktree list should name the command on stderr, got: $err" >&2
  exit 1
}

# Step 3 and its ledger rows name the script and the widened exemption.
require_text "$skill" "work-wave/scripts/check-worktrees.py --root ROOT --lane issue-N=WORKTREE"
require_text "$skill" "is exempt when the tree at its WORKTREE holds its own \`issue-N\`, checked out or mid-rebase"
refute_text "$skill" "is exempt when its WORKTREE is registered in \`git worktree list --porcelain\` on its own \`issue-N\` branch"
require_text "$skill" "line per hit on stderr"
require_text "$skill" "A held lane gets neither flag, since the script exits 3 on a \`--started\` with no \`--lane\`."
require_text work-wave/README.md "check-worktrees.py"
require_text "$ledger" "| 64 | \`check-worktrees.py\` runs Step 3's collision check"
require_text "$ledger" "when the tree at its WORKTREE holds \`issue-N\`, checked out or mid-rebase of it"
require_text "$ledger" "| Judging the already-started exemption by the porcelain's \`branch\` line |"

# --- order.py: Step 2's order.md, built from coupling.md, and Steps 5 and 7's
# hold (#397). Sorted by hand, the order nothing checked was the order Step 6
# merged, and an ask that Step 3 settled into order: never reached it. ---

oscript=work-wave/scripts/order.py
require_file "$oscript"
[[ -x "$oscript" ]] || {
  echo "order.py is not executable: $oscript" >&2
  exit 1
}

python3 - "$oscript" <<'PY' || { echo "order.py imports outside the standard library" >&2; exit 1; }
import ast, sys
tree = ast.parse(open(sys.argv[1]).read())
for node in ast.walk(tree):
    names = []
    if isinstance(node, ast.Import):
        names = [a.name for a in node.names]
    elif isinstance(node, ast.ImportFrom):
        names = [node.module or ""]
    for name in names:
        if name.split(".")[0] not in sys.stdlib_module_names:
            sys.exit(1)
PY

order_py() {
  set +e
  python3 "$oscript" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

# A repo of its own, so the probe's git reads can't meet the other sections'
# branches.
orepo="$tmp/orepo"
git init -q -b main "$orepo"
git -C "$orepo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init

# The consumer check: what order.py writes is right only if the probe reads a
# merge set from it. A byte comparison alone passes a table the probe nulls.
order_probes() {
  local dir="$1"
  local what="$2"
  wave_state probe --wave-dir "$dir" --root "$orepo" --default main
  expect_status 0 "probe over $what"
  python3 - "$tmp/out" "$what" <<'PY' || exit 1
import json, sys
probe = json.load(open(sys.argv[1]))
if probe["merge_set_size"] is None:
    sys.exit(f"probe over {sys.argv[2]} read merge_set_size as null")
PY
}

# The Order and Lane columns top to bottom, as one line.
order_lanes() {
  python3 - "$1/order.md" <<'PY'
import sys
rows = [l for l in open(sys.argv[1]).read().split("\n") if l.startswith("| ")][1:]
print(" ".join(f"{r.split('|')[1].strip()}:{r.split('|')[2].strip()}" for r in rows))
PY
}

expect_lanes() {
  local dir="$1"
  local want="$2"
  local what="$3"
  local got
  got="$(order_lanes "$dir")"
  [[ "$got" == "$want" ]] || {
    echo "$what should order $want, got: $got" >&2
    exit 1
  }
}

coupling_header='| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n'
ow="$orepo/.git/work-wave/wave-113-114-115"
mkdir -p "$ow"

# The rule's falsifier, first half: the order: row is what moves issue-113.
printf "$coupling_header"'| issue-113 issue-114 | independent | nothing shared | none |\n| issue-113 issue-115 | directional 115→113 | 113 tests what 115 adds | order: issue-113 after issue-115 |\n| issue-114 issue-115 | independent | nothing shared | none |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 0 "build with order: issue-113 after issue-115"
expect_lanes "$ow" "1:issue-114 2:issue-115 3:issue-113" "build with order: issue-113 after issue-115"
require_text "$ow/order.md" "| 3 | issue-113 | issue-115 | order: issue-113 after issue-115 |"
require_text "$ow/order.md" "| 1 | issue-114 | — | no coupling; number order |"
order_probes "$ow" "a built order.md"
cp "$ow/order.md" "$tmp/order-forward.md"

# Second half: the nearest wrong key is the row order in coupling.md, so
# reversing it must leave the bytes alone.
printf "$coupling_header"'| issue-114 issue-115 | independent | nothing shared | none |\n| issue-113 issue-115 | directional 115→113 | 113 tests what 115 adds | order: issue-113 after issue-115 |\n| issue-113 issue-114 | independent | nothing shared | none |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 0 "build over reversed coupling rows"
cmp "$tmp/order-forward.md" "$ow/order.md" || {
  echo "reversing coupling.md's rows changed order.md" >&2
  exit 1
}
# A lane behind two others joins both Resolutions into Why, and an order
# taken from the rows would flip that join when they're reversed.
printf "$coupling_header"'| issue-113 issue-115 | directional 113→115 | reads 113 | order: issue-115 after issue-113 |\n| issue-114 issue-115 | directional 114→115 | reads 114 | order: issue-115 after issue-114 |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 0 "build with issue-115 after two lanes"
require_text "$ow/order.md" "| 3 | issue-115 | issue-113, issue-114 | order: issue-115 after issue-113; order: issue-115 after issue-114 |"
cp "$ow/order.md" "$tmp/order-forward.md"
printf "$coupling_header"'| issue-114 issue-115 | directional 114→115 | reads 114 | order: issue-115 after issue-114 |\n| issue-113 issue-115 | directional 113→115 | reads 113 | order: issue-115 after issue-113 |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
cmp "$tmp/order-forward.md" "$ow/order.md" || {
  echo "reversing two order: rows for one lane changed order.md" >&2
  exit 1
}

printf "$coupling_header"'| issue-113 issue-114 | independent | nothing shared | none |\n| issue-113 issue-115 | independent | nothing shared | none |\n| issue-114 issue-115 | independent | nothing shared | none |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 0 "build with the order: row dropped"
expect_lanes "$ow" "1:issue-113 2:issue-114 3:issue-115" "build with the order: row dropped"
order_probes "$ow" "an uncoupled order.md"

# A hold: row holds its lane with After naming what it waits on, and a lane
# ordered after the held one leaves with it, as Step 5 holds a failed lane's
# successors.
printf "$coupling_header"'| issue-113 issue-114 | directional 113→114 | 114 writes against 113 | hold: issue-114 until issue-113 merges |\n| issue-113 issue-115 | independent | nothing shared | none |\n| issue-114 issue-115 | directional 114→115 | 115 reads 114 | order: issue-115 after issue-114 |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 0 "build with a hold: row"
expect_lanes "$ow" "1:issue-113 held:issue-114 held:issue-115" "build with a hold: row"
require_text "$ow/order.md" "| held | issue-114 | issue-113 | hold: issue-114 until issue-113 merges |"
require_text "$ow/order.md" "| held | issue-115 | issue-114 |"
order_probes "$ow" "an order.md with held lanes"

# hold on a held lane changes nothing, and a lane outside the table is usage.
cp "$ow/order.md" "$tmp/order-held.md"
order_py hold --wave-dir "$ow" --lane issue-114 --why "again"
expect_status 0 "hold on a lane already held"
cmp "$tmp/order-held.md" "$ow/order.md" || {
  echo "hold on a held lane rewrote order.md" >&2
  exit 1
}
order_py hold --wave-dir "$ow" --lane issue-9 --why "not here"
expect_status 3 "hold on a lane order.md doesn't name"
grep -Fq "issue-9" <<<"$err" || {
  echo "hold on a missing lane should name it on stderr, got: $err" >&2
  exit 1
}

# hold goes by Order position: issue-115 has no After and is still held, and
# issue-114 keeps Order 3 across the gap. A hold that followed After edges or
# renumbered would write another table; see the ledger's matching DNB rows.
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-113 | — | no coupling; number order |\n| 3 | issue-114 | — | no coupling; number order |\n| 4 | issue-115 | — | no coupling; number order |\n' >"$ow/order.md"
order_py hold --wave-dir "$ow" --lane issue-114 --why "issue-114 failed"
expect_status 0 "hold across a gap in Order"
expect_lanes "$ow" "1:issue-113 3:issue-114 held:issue-115" "hold --lane issue-114 across a gap"
order_probes "$ow" "an order.md with a gap after hold"

# refuse and a two-lane cycle exit 1 naming the lanes, and write nothing.
rm -f "$ow/order.md"
printf "$coupling_header"'| issue-113 issue-114 | mutual | each half of one change | refuse |\n| issue-113 issue-115 | independent | nothing shared | none |\n| issue-114 issue-115 | independent | nothing shared | none |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 1 "build with a refuse row"
{ grep -Fq "issue-113" <<<"$err" && grep -Fq "issue-114" <<<"$err"; } || {
  echo "a refuse row should name both lanes on stderr, got: $err" >&2
  exit 1
}
[[ ! -e "$ow/order.md" ]] || { echo "a refused build wrote order.md" >&2; exit 1; }

printf "$coupling_header"'| issue-113 issue-114 | directional | loop | order: issue-114 after issue-113 |\n| issue-113 issue-115 | directional | after the loop | order: issue-115 after issue-114 |\n| issue-114 issue-113 | directional | loop | order: issue-113 after issue-114 |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 1 "build over a two-lane cycle"
{ grep -Fq "issue-113" <<<"$err" && grep -Fq "issue-114" <<<"$err"; } || {
  echo "a cycle should name both lanes on stderr, got: $err" >&2
  exit 1
}
# issue-115 waits on the cycle without being in it.
if grep -Fq "issue-115" <<<"$err"; then
  echo "a cycle named issue-115, which only waits on it: $err" >&2
  exit 1
fi
[[ ! -e "$ow/order.md" ]] || { echo "a cyclic build wrote order.md" >&2; exit 1; }

# Exit 3: no coupling.md, no table in it, a lane outside the wave, a
# Resolution it can't read, and a WAVE_DIR whose name names no lanes.
rm -f "$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 3 "build with no coupling.md"
printf 'no table here\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 3 "build over a coupling.md with no table"
printf "$coupling_header"'| issue-113 issue-114 | directional | reads | order: issue-114 after issue-9 |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 3 "build naming a lane outside the wave"
grep -Fq "issue-9" <<<"$err" || {
  echo "a Resolution naming a lane outside the wave should name it on stderr, got: $err" >&2
  exit 1
}
printf "$coupling_header"'| issue-113 issue-114 | directional | reads | merge them somehow |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 3 "build over an unreadable Resolution"
# none and ask match as whole words, so a Resolution like nonexistent exits 3.
printf "$coupling_header"'| issue-113 issue-114 | directional | reads | nonexistent |\n' >"$ow/coupling.md"
order_py build --wave-dir "$ow"
expect_status 3 "build over a Resolution that only starts with none"
mkdir -p "$orepo/.git/work-wave/not-a-wave"
cp "$ow/coupling.md" "$orepo/.git/work-wave/not-a-wave/coupling.md"
order_py build --wave-dir "$orepo/.git/work-wave/not-a-wave"
expect_status 3 "build in a WAVE_DIR not named wave-<N>"
[[ ! -e "$ow/order.md" ]] || { echo "a build that exited 3 wrote order.md" >&2; exit 1; }

# The model's tables, read at run time so a hand copy can't drift from them.
# build on main's Step 2 coupling.md writes main's Step 2 order.md byte for
# byte, and so does the asks sequence's ask row, which counts as none until
# Step 3 settles it. hold --lane issue-7 on that table writes
# publish-failed-holds' Step 7 order.md, Why aside.
wm="$orepo/.git/work-wave/wave-7-8"
mkdir -p "$wm"
python3 - "$wave_model" "$tmp" <<'PY' || exit 1
import json, sys
model = json.load(open(sys.argv[1]))
seqs = {s["name"]: s for s in model["sequences"]}
def write(seq, step, path):
    hits = [e for e in seqs[seq]["entries"] if e.get("step") == step and e.get("path") == path and e.get("op") == "write"]
    if len(hits) != 1:
        sys.exit(f"wave-order.json: {seq} has {len(hits)} step {step} writes of {path}")
    return hits[0]["content"]
for name, text in (
    ("main-coupling.md", write("main", 2, "coupling.md")),
    ("main-order.md", write("main", 2, "order.md")),
    ("asks-coupling.md", write("asks", 2, "coupling.md")),
    ("held-order.md", write("publish-failed-holds", 7, "order.md")),
):
    open(f"{sys.argv[2]}/{name}", "w").write(text)
PY
cp "$tmp/main-coupling.md" "$wm/coupling.md"
order_py build --wave-dir "$wm"
expect_status 0 "build on wave-order.json's Step 2 coupling.md"
cmp "$tmp/main-order.md" "$wm/order.md" || {
  echo "build on wave-order.json's Step 2 coupling.md differs from its Step 2 order.md" >&2
  exit 1
}
order_probes "$wm" "the model's Step 2 order.md, as built"
cp "$tmp/asks-coupling.md" "$wm/coupling.md"
order_py build --wave-dir "$wm"
expect_status 0 "build over an ask row"
cmp "$tmp/main-order.md" "$wm/order.md" || {
  echo "build over an ask row should write the uncoupled order" >&2
  exit 1
}
order_py hold --wave-dir "$wm" --lane issue-7 --why "issue-7 failed publishing here"
expect_status 0 "hold --lane issue-7 on the model's Step 2 order.md"
order_probes "$wm" "the model's order.md after hold"
python3 - "$tmp/held-order.md" "$wm/order.md" <<'PY' || exit 1
import sys
def masked(path):
    out = []
    for line in open(path).read().split("\n"):
        cells = line.split("|")
        if len(cells) > 4 and cells[1].strip() == "held":
            line = "|".join(cells[:4] + [" WHY "] + cells[5:])
        out.append(line)
    return out
want, got = masked(sys.argv[1]), masked(sys.argv[2])
if want != got:
    sys.exit(f"hold --lane issue-7 should write publish-failed-holds' table, Why aside:\nwant {want}\ngot  {got}")
PY
require_text "$wm/order.md" "| held | issue-8 | issue-7 | issue-7 failed publishing here |"

# The prose that routes the conductor through the script, and its ledger rows.
require_text "$skill" "After every \`ask\` row is settled, run \`work-wave/scripts/order.py build --wave-dir WAVE_DIR\` again"
require_text "$skill" "work-wave/scripts/order.py hold --wave-dir WAVE_DIR --lane issue-N --why TEXT"
require_text work-wave/README.md "order.py"
require_text "$ledger" "| 65 | \`order.py\` writes \`order.md\`"
require_text "$ledger" "| 66 | A lane whose \`order:\` row puts it after a held lane is held"
require_text "$ledger" "| 67 | \`hold\` stays positional"
# Row 67's two cuts, refuted where either would have to be stated or built.
for f in "$skill" "$oscript"; do
  refute_text "$f" "whose \`After\` names"
  refute_text "$f" "renumber"
done

# --- start-or-ask.py, run for real. A wrong "start" dispatches every lane with
# nobody asked, so each case changes one thing from the wave that starts. ---
# The script reads the repository from WAVE_DIR's path, so the fixture is a real
# one, with an origin the branch cases can push to and then break.
so_repo="$tmp/so-repo"
so_common="$so_repo/.git"
so="$so_common/work-wave/wave-7-8"
git init -q --bare "$tmp/so-origin.git"
git init -q -b main "$so_repo"
git -C "$so_repo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init
git -C "$so_repo" remote add origin "$tmp/so-origin.git"
git -C "$so_repo" push -q origin main
git -C "$so_repo" fetch -q origin
mkdir -p "$so/plans"
printf '# Plan\n\nIssue: you/app#7\n\n## Task 1\n\nBuild it.\n' >"$so/plans/issue-7.md"
printf '# Plan\n\nIssue: you/app#8\n\n## Task 1\n\nBuild it.\n' >"$so/plans/issue-8.md"
cp "$so/plans/issue-7.md" "$tmp/so-7.md"
cp "$so/plans/issue-8.md" "$tmp/so-8.md"
so_coupling() {
  printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n| issue-7 issue-8 | %s | read both | %s |\n' "$1" "$2" >"$so/coupling.md"
}
so_order() {
  printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-7 | — | no coupling |\n| %s | issue-8 | %s | no coupling |\n' "$1" "${2:-—}" >"$so/order.md"
}
so_expect() {
  local name="$1" want_status="$2" want="$3" status=0 out
  shift 3
  out="$(work-wave/scripts/start-or-ask.py --wave-dir "$so" "$@" 2>"$tmp/so.err")" || status=$?
  [[ "$status" == "$want_status" && "$out" == "$want" ]] || {
    echo "start-or-ask $name: exit $status, printed: $out" >&2
    echo "  wanted exit $want_status: $want" >&2
    cat "$tmp/so.err" >&2
    exit 1
  }
}
so_7=(--lane "issue-7=planned:$tmp/so-7.md")
so_8=(--lane "issue-8=given:$tmp/so-8.md")

so_coupling independent none
so_order 2
so_expect "every plan settled" 0 "start" "${so_7[@]}" "${so_8[@]}"
so_expect "a weak match" 0 "ask: issue-8's plan is a weak match, so check that $tmp/so-8.md is this repository's" \
  "${so_7[@]}" --lane "issue-8=weak:$tmp/so-8.md"
so_expect "a dry run" 0 "ask: --dry-run shows the question and starts nothing" "${so_7[@]}" "${so_8[@]}" --dry-run

so_coupling unclear "ask: which loads first?"
so_expect "an ask row" 0 "ask: the coupling of issue-7 issue-8 is the user's call" "${so_7[@]}" "${so_8[@]}"
# order.py builds an `ask` row as `none` whatever its Answer says.
so_coupling "directional 7→8" "ask: does 8 read it?"
so_expect "an ask row with another answer" 0 "ask: the coupling of issue-7 issue-8 is the user's call" "${so_7[@]}" "${so_8[@]}"
# Settling the row must not turn a resumed wave into one that starts by itself.
so_coupling unclear none
so_expect "an ask row since settled" 0 "ask: the coupling of issue-7 issue-8 is the user's call" "${so_7[@]}" "${so_8[@]}"
so_coupling Unclear none
so_expect "an Answer with a capital" 0 "ask: the coupling of issue-7 issue-8 is the user's call" "${so_7[@]}" "${so_8[@]}"
# A pair nobody answered for has no row to read as `unclear`.
printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$so/coupling.md"
so_expect "a pair with no row" 3 "" "${so_7[@]}" "${so_8[@]}"
grep -qF "coupling.md answers 0 of 1 lane pairs" "$tmp/so.err" || {
  echo "start-or-ask a pair with no row: stderr names no counts: $(cat "$tmp/so.err")" >&2
  exit 1
}
so_coupling "directional 7→8" "hold: issue-8 until issue-7 merges"
so_order held issue-7
so_expect "a held lane that leaves one" 0 "stop: work-issue 7 $tmp/so-7.md; work-issue 8 $tmp/so-8.md once issue-7 merges" "${so_7[@]}" "${so_8[@]}"
# A typed path is a given plan to work-issue, which then asks about neither of these.
so_stop="stop: work-issue 7 $tmp/so-7.md; work-issue 8 $tmp/so-8.md once issue-7 merges — check first: issue-7's plan is a weak match, so check that $tmp/so-7.md is this repository's"
so_expect "a stop with a weak match" 0 "$so_stop" --lane "issue-7=weak:$tmp/so-7.md" "${so_8[@]}"
printf '# Plan\n\n## Task 1\n\nBuild it.\n' | tee "$tmp/so-bare.md" >"$so/plans/issue-8.md"
so_expect "a stop with a plan that has no Issue: line" 0 \
  "stop: work-issue 7 $tmp/so-7.md; work-issue 8 $tmp/so-bare.md once issue-7 merges — check first: $tmp/so-bare.md has no \`Issue:\` line, so it may be a draft nobody approved" \
  "${so_7[@]}" --lane "issue-8=planned:$tmp/so-bare.md"
so_expect "a stop with two plans to check, on a dry run" 0 \
  "${so_stop/so-8.md/so-bare.md}; $tmp/so-bare.md has no \`Issue:\` line, so it may be a draft nobody approved" \
  --lane "issue-7=weak:$tmp/so-7.md" --lane "issue-8=planned:$tmp/so-bare.md" --dry-run
cp "$tmp/so-8.md" "$so/plans/issue-8.md"
so_coupling independent none
so_order 2

# --- --hold: an overlap holds a lane instead of stopping the wave (#550). Which
# lane has to follow from issue order, or two runs over one wave would differ. ---
hd="$tmp/hold" && mkdir -p "$hd/runs"
printf 'src/a.py\n' >"$hd/a.md"
printf 'src/b.py\n' >"$hd/b.md"
printf 'src/a.py\nsrc/b.py\n' >"$hd/ab.md"
expect_holds() {
  local want="$1" what="$2" got
  got="$(grep '^hold: ' <<<"$out" || true)"
  [[ "$got" == "$want" ]] || {
    echo "$what should hold exactly '$want', got: '$got' (stderr: $err)" >&2
    exit 1
  }
}
footprints --hold --lane issue-115="$hd/b.md" --lane issue-114="$hd/ab.md" --lane issue-113="$hd/a.md"
expect_status 0 "a middle lane sharing a file with each neighbour"
expect_holds "hold: issue-114 until issue-113 merges — both own src/a.py
hold: issue-114 until issue-115 merges — both own src/b.py" "a middle lane sharing a file with each neighbour"
expect_pairs 3 "a wave with a held lane"
expect_line "$out" "OK: 2 lanes disjoint, 1 held (checked 0 in-flight runs)" "a wave with a held lane"
two=(--lane issue-113="$hd/a.md" --lane issue-114="$hd/a.md")
footprints --hold "${two[@]}"
expect_status 0 "two lanes sharing a file"
expect_holds "hold: issue-114 until issue-113 merges — both own src/a.py" "two lanes sharing a file"
footprints --hold --started issue-114 "${two[@]}"
expect_holds "hold: issue-113 until issue-114 merges — both own src/a.py" "a started lane kept ahead of issue order"
footprints --hold --started issue-113 --started issue-114 "${two[@]}"
expect_status 1 "two started lanes that overlap"
expect_line "$err" "check-footprints: overlap: src/a.py — issue-113 owns src/a.py, issue-114 owns src/a.py" "two started lanes that overlap"
# Two held lanes that share a file would collide again in the next wave.
footprints --hold "${two[@]}" --lane issue-115="$hd/a.md"
expect_holds "hold: issue-114 until issue-113 merges — both own src/a.py
hold: issue-115 until issue-113 merges — both own src/a.py
hold: issue-115 until issue-114 merges — both own src/a.py" "two held lanes sharing a file"
# Naming the wider path too would claim the lanes share the whole directory.
printf 'src/lib/\n' >"$hd/dir.md"
printf 'src/lib\n' >"$hd/dir-bare.md"
printf 'src/lib/x.py\n' >"$hd/in-dir.md"
footprints --hold --lane issue-113="$hd/dir.md" --lane issue-114="$hd/dir-bare.md"
expect_holds "hold: issue-114 until issue-113 merges — both own src/lib/" "one directory spelled two ways"
footprints --hold --lane issue-113="$hd/dir.md" --lane issue-114="$hd/in-dir.md"
expect_holds "hold: issue-114 until issue-113 merges — both own src/lib/x.py" "a directory against a file inside it"
# Holding is Step 1's. Step 5 checks lanes that already built.
footprints "${two[@]}"
expect_status 1 "an overlap without --hold"
mkdir "$hd/runs/issue-9"
printf '## Waves\n\n| Wave | Task | Files owned | Model | Done when | Constraints |\n|---|---|---|---|---|---|\n| 0 | t | src/b.py | opus | x | |\n' >"$hd/runs/issue-9/plan.md"
footprints --hold --lane issue-113="$hd/a.md" --lane issue-114="$hd/ab.md" --runs "$hd/runs"
expect_status 1 "a lane to hold that also overlaps a run outside the wave"
rm -r "$hd/runs/issue-9"
# The held lane's own leftover run directory, tableless, isn't somebody else's run.
mkdir "$hd/runs/issue-114" && printf 'old\n' >"$hd/runs/issue-114/plan.md"
footprints --held issue-114 "${two[@]}" --lane issue-115="$hd/b.md" --runs "$hd/runs"
expect_status 0 "the re-check of a wave with a held lane"
# Nothing compared the held lane, so counting it as disjoint would claim a proof nobody ran.
expect_line "$out" "OK: 2 lanes disjoint, 1 held (checked 0 in-flight runs)" "the re-check of a wave with a held lane"
footprints --held issue-114 "${two[@]}" --lane issue-115="$hd/a.md" --runs "$hd/runs"
expect_status 1 "a re-check where two lanes that ran overlap"
# A held lane never ran, so a run that has since taken its file is no concern of this wave.
mkdir "$hd/runs/issue-9"
printf '## Waves\n\n| Wave | Task | Files owned | Model | Done when | Constraints |\n|---|---|---|---|---|---|\n| 0 | t | src/c.py | opus | x | |\n' >"$hd/runs/issue-9/plan.md"
printf 'src/a.py\nsrc/c.py\n' >"$hd/ac.md"
footprints --held issue-114 --lane issue-113="$hd/a.md" --lane issue-114="$hd/ac.md" --lane issue-115="$hd/b.md" --runs "$hd/runs"
expect_status 0 "a re-check where an outside run took the held lane's file"
for bad in "--started issue-113" "--hold --held issue-113" "--held issue-7" "--hold --started issue-7"; do
  # shellcheck disable=SC2086
  footprints $bad "${two[@]}"
  expect_status 3 "check-footprints.py $bad"
done

# A hold: line the coupling record drops would dispatch both lanes.
hw="$tmp/hold-wave/wave-113-114-115" && mkdir -p "$hw/footprint"
footprints --hold "${two[@]}" --lane issue-115="$hd/b.md"
printf '%s\n' "$out" >"$hw/footprint/check.txt"
hold_line="$(grep '^hold: ' <<<"$out")"
hold_coupling() {
  printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n| issue-113 issue-114 | overlap | src/a.py | %s |\n| issue-113 issue-115 | independent | x | none |\n| issue-114 issue-115 | independent | x | none |\n' "$1" >"$hw/coupling.md"
}
hold_coupling none
status=0; python3 work-wave/scripts/order.py build --wave-dir "$hw" 2>"$tmp/err" || status=$?
out="" err="$(cat "$tmp/err")"
expect_status 3 "build with a hold: line coupling.md lacks"
[[ ! -e "$hw/order.md" ]] || { echo "a dropped hold: line still wrote order.md" >&2; exit 1; }
# The lane is still held, but Step 3's message would no longer name the file.
hold_coupling "hold: issue-114 until issue-113 merges"
status=0; python3 work-wave/scripts/order.py build --wave-dir "$hw" 2>"$tmp/err" || status=$?
out="" err="$(cat "$tmp/err")"
expect_status 3 "build with a hold: row that lost its files"
rm -f "$hw/order.md"
hold_coupling "\`$hold_line\`"
python3 work-wave/scripts/order.py build --wave-dir "$hw"
hold_coupling "$hold_line"
python3 work-wave/scripts/order.py build --wave-dir "$hw"
grep -qF "| held | issue-114 | issue-113 | $hold_line |" "$hw/order.md" || {
  echo "order.md should hold issue-114 and name the shared file: $(cat "$hw/order.md")" >&2
  exit 1
}

# A lane held on two others needs both rows, or it is released when the first merges.
cp "$hw/footprint/check.txt" "$tmp/check-one.txt"
printf 'hold: issue-114 until issue-115 merges — both own src/b.py\n' >>"$hw/footprint/check.txt"
status=0; python3 work-wave/scripts/order.py build --wave-dir "$hw" 2>"$tmp/err" || status=$?
out="" err="$(cat "$tmp/err")"
expect_status 3 "build with one of a lane's two hold: lines missing"
cp "$tmp/check-one.txt" "$hw/footprint/check.txt"

# A wave with a held lane always asks, and one left with a single lane stops.
mkdir -p "$hw/plans"
sa_lanes=()
for n in 113 114 115; do
  printf 'Issue: you/app#%s\n' "$n" | tee "$hd/$n.md" >"$hw/plans/issue-$n.md"
  sa_lanes+=(--lane "issue-$n=given:$hd/$n.md")
done
got="$(work-wave/scripts/start-or-ask.py --wave-dir "$hw" "${sa_lanes[@]}")"
[[ "$got" == "ask: issue-114 is held: $hold_line" ]] || { echo "a held lane should ask, naming the file: $got" >&2; exit 1; }
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-113 | — | x |\n| held | issue-114 | issue-113 | x |\n| held | issue-115 | issue-113 | x |\n' >"$hw/order.md"
got="$(work-wave/scripts/start-or-ask.py --wave-dir "$hw" "${sa_lanes[@]}")"
[[ "$got" == "stop: work-issue 113 $hd/113.md; work-issue 114 $hd/114.md once issue-113 merges; work-issue 115 $hd/115.md once issue-113 merges" ]] || {
  echo "one lane left should stop with a command per issue: $got" >&2
  exit 1
}
printf 'edited\n' >>"$hd/114.md"
got="$(work-wave/scripts/start-or-ask.py --wave-dir "$hw" "${sa_lanes[@]}")"
[[ "$got" == restart:* ]] || { echo "an edited plan should restart ahead of a stop: $got" >&2; exit 1; }

# Below the first `##` the line is an example of the format, not a header.
printf '# Plan for #7\n\n## Task 1\n\nIssue: you/app#7\n' >"$tmp/so-draft.md"
cp "$tmp/so-draft.md" "$so/plans/issue-7.md"
so_expect "found by its filename alone" 0 "ask: $tmp/so-draft.md has no \`Issue:\` line, so it may be a draft nobody approved" \
  --lane "issue-7=planned:$tmp/so-draft.md" "${so_8[@]}"
so_expect "given, with no header" 0 "start" --lane "issue-7=given:$tmp/so-draft.md" "${so_8[@]}"

# A dry run leaves check.txt and coupling.md behind, and they describe the plan
# as it was. Asking would put that stale proof in front of the user.
so_expect "a plan edited after the wave read it" 0 "restart: $tmp/so-7.md is not the plan the wave read for issue-7" \
  "${so_7[@]}" "${so_8[@]}" --dry-run
# A lane whose run started before the wave read its plans was proved on the
# run's copy, so the wave's copy starts out equal to it.
so_run="$so_common/work-issue/issue-7"
mkdir -p "$so_run"
cp "$tmp/so-7.md" "$so/plans/issue-7.md"
{ cat "$tmp/so-7.md"; printf '\n## Waves\n\n| Wave |\n'; } >"$so_run/plan.md"
so_expect "a started lane" 0 "start" "${so_7[@]}" "${so_8[@]}"
printf '# Plan\n\nIssue: you/app#7\n\n## Task 1\n\nBuild it differently.\n' >"$tmp/so-edited.md"
so_expect "a started lane whose plan was edited" 0 "ask: $tmp/so-edited.md changed after issue-7's run copied it, and that run builds the copy" \
  --lane "issue-7=planned:$tmp/so-edited.md" "${so_8[@]}"
# A dry run, an edit, then `work-issue 7`: the run copies the edited plan, so
# the source and the run agree while the wave's proof describes the old text.
{ cat "$tmp/so-edited.md"; printf '\n## Waves\n\n| Wave |\n'; } >"$so_run/plan.md"
so_expect "a run that began on an edited plan" 0 "restart: $so_run/plan.md is not the plan the wave read for issue-7" \
  --lane "issue-7=planned:$tmp/so-edited.md" "${so_8[@]}"
# The restart copies the run's file, table included, and must not restart again.
{ cat "$tmp/so-7.md"; printf '\n## Waves\n\n| Wave |\n'; } >"$so_run/plan.md"
cp "$so_run/plan.md" "$so/plans/issue-7.md"
so_expect "a started lane after the restart" 0 "start" "${so_7[@]}" "${so_8[@]}"

sed 's/Build it/Guild it/' "$tmp/so-7.md" >"$tmp/so-same-length.md"
so_expect "a started lane whose plan kept its length" 0 "ask: $tmp/so-same-length.md changed after issue-7's run copied it, and that run builds the copy" \
  --lane "issue-7=planned:$tmp/so-same-length.md" "${so_8[@]}"
# A plan cut short is still the copy's opening, but the run builds the rest.
printf '# Plan\n\nIssue: you/app#7\n' >"$tmp/so-cut.md"
so_expect "a started lane whose plan was cut short" 0 "ask: $tmp/so-cut.md changed after issue-7's run copied it, and that run builds the copy" \
  --lane "issue-7=planned:$tmp/so-cut.md" "${so_8[@]}"
{ cat "$tmp/so-7.md"; printf '\n## Waves\n\n| Wave |\n\n## Task 2\n\nMore.\n'; } >"$so_run/plan.md"
cp "$so_run/plan.md" "$so/plans/issue-7.md"
so_expect "a run copy holding a task the plan dropped" 0 "ask: $tmp/so-7.md changed after issue-7's run copied it, and that run builds the copy" \
  "${so_7[@]}" "${so_8[@]}"

# Without a table, work-issue builds the run's copy only where issue-7 exists.
# With no branch it archives the run and starts over from the edited plan, so an
# `ask` here would promise the older copy and the lane would build the edit.
cp "$tmp/so-7.md" "$so/plans/issue-7.md"
cp "$tmp/so-7.md" "$so_run/plan.md"
so_edited_7=(--lane "issue-7=planned:$tmp/so-edited.md")
so_asks="ask: $tmp/so-edited.md changed after issue-7's run copied it, and that run builds the copy"
so_expect "a tableless copy with no branch" 0 "restart: $tmp/so-edited.md is not the plan the wave read for issue-7" \
  "${so_edited_7[@]}" "${so_8[@]}"
git -C "$so_repo" branch issue-7
so_expect "a tableless copy with a local branch" 0 "$so_asks" "${so_edited_7[@]}" "${so_8[@]}"
git -C "$so_repo" push -q origin issue-7
git -C "$so_repo" branch -q -D issue-7
git -C "$so_repo" update-ref -d refs/remotes/origin/issue-7
so_expect "a tableless copy with the branch only on origin" 0 "$so_asks" "${so_edited_7[@]}" "${so_8[@]}"
git -C "$so_repo" push -q origin --delete issue-7
# Taking silence for "no branch" would pick a plan on a dropped connection.
git -C "$so_repo" remote set-url origin "$tmp/so-no-origin.git"
so_expect "a tableless copy and an origin that can't answer" 3 "" "${so_edited_7[@]}" "${so_8[@]}"
grep -qF "git ls-remote --exit-code --heads origin issue-7: exit 128" "$tmp/so.err" || {
  echo "start-or-ask an origin that can't answer: stderr names no command: $(cat "$tmp/so.err")" >&2
  exit 1
}
# work-issue's has_waves allows the indent. A table settles it without git, so
# the broken origin must not matter.
{ cat "$tmp/so-7.md"; printf '\n  ## Waves\n\n| Wave |\n'; } >"$so_run/plan.md"
so_expect "an indented table heading" 0 "$so_asks" "${so_edited_7[@]}" "${so_8[@]}"
git -C "$so_repo" remote set-url origin "$tmp/so-origin.git"
rm -r "$so_run"

# --- Step 1's repair of a plan's ownership lines, then Step 3's restart, each
# interrupted where it can be. The restart runs SKILL.md's own command line. ---
so_wave_phase() {
  python3 work-wave/scripts/wave-state.py probe --wave-dir "$so" --root "$so_repo" --default main >"$tmp/so-probe.json"
  python3 work-wave/scripts/wave-state.py phase --probe "$tmp/so-probe.json"
}
so_expect_phase() {
  local got
  got="$(so_wave_phase)"
  [[ "$got" == "$2"* ]] || { echo "wave-state $1: wanted $2, got $got" >&2; exit 1; }
}
printf '# Plan\n\nIssue: you/app#7\n\n## Task 1\n\nFiles: the src a file (new thing)\n' >"$tmp/so-7.md"
cp "$tmp/so-7.md" "$so/plans/issue-7.md"
if work-wave/scripts/check-footprints.py --extract "$tmp/so-7.md" >/dev/null 2>&1; then
  echo "--extract should refuse the ownership line Step 1 repairs" >&2
  exit 1
fi
cmp "$tmp/so-7.md" "$so/plans/issue-7.md"
printf '# Plan\n\nIssue: you/app#7\n\n## Task 1\n\nFiles: `src/a.py`\n' >"$tmp/so-7.md"
# Interrupted before the copy, the wave can't tell its own repair from an edit.
so_expect "a repair interrupted before its copy" 0 "restart: $tmp/so-7.md is not the plan the wave read for issue-7" "${so_7[@]}" "${so_8[@]}"
cp "$tmp/so-7.md" "$so/plans/issue-7.md"
[[ "$(work-wave/scripts/check-footprints.py --extract "$tmp/so-7.md")" == "src/a.py" ]]
so_expect "a repaired plan copied back" 0 "start" "${so_7[@]}" "${so_8[@]}"
# A started lane is repaired in its run's copy, and its plan follows.
cp "$tmp/so-7.md" "$tmp/so-fixed.md"
printf '# Plan\n\nIssue: you/app#7\n\n## Task 1\n\nFiles: the src a file (new thing)\n' >"$tmp/so-broken.md"
git -C "$so_repo" branch issue-7
mkdir -p "$so_run"
cp "$tmp/so-broken.md" "$tmp/so-7.md"
cp "$tmp/so-broken.md" "$so/plans/issue-7.md"
cp "$tmp/so-fixed.md" "$so_run/plan.md"
cp "$tmp/so-fixed.md" "$tmp/so-7.md"
so_expect "a started lane's repair interrupted before the wave's copy" 0 "restart: $so_run/plan.md is not the plan the wave read for issue-7" "${so_7[@]}" "${so_8[@]}"
cp "$tmp/so-fixed.md" "$so/plans/issue-7.md"
so_expect "a started lane's repair copied to its plan" 0 "start" "${so_7[@]}" "${so_8[@]}"
{ cat "$tmp/so-broken.md"; printf '\nAlso drop the cache.\n'; } >"$tmp/so-7.md"
so_expect "a started lane's repair beside somebody's edit" 0 "ask: $tmp/so-7.md changed after issue-7's run copied it, and that run builds the copy" "${so_7[@]}" "${so_8[@]}"
cp "$tmp/so-fixed.md" "$tmp/so-7.md"
rm -r "$so_run"
git -C "$so_repo" branch -q -D issue-7
# An edit the wave never read has to show in the cmp that Step 1 runs first.
printf '\nAlso drop the cache.\n' >>"$tmp/so-7.md"
if cmp -s "$tmp/so-7.md" "$so/plans/issue-7.md"; then
  echo "cmp should tell somebody else's edit from the plan the wave read" >&2
  exit 1
fi
so_restarts="restart: $tmp/so-7.md is not the plan the wave read for issue-7"
so_expect "somebody else's edit before the repair" 0 "$so_restarts" "${so_7[@]}" "${so_8[@]}"

# A live run sent Step 0 along with a delete the harness then refused, which left
# old checks beside new plans, and start-or-ask.py can't see that.
require_text "$skill" "wait for its exit 0 before you start anything else"
so_line="$(grep -E '^ *rm -f "WAVE_DIR/order.md" && ' "$skill")" || {
  echo "SKILL.md Step 3 has no restart command line of its own" >&2
  exit 1
}
so_line="${so_line//WAVE_DIR/$so}"
: >"$so/lanes.md"
: >"$so/harvest.md"
mkdir -p "$so/footprint" "$so/drafts"
: >"$so/footprint/check.txt"
echo "a draft" >"$so/drafts/issue-8.md"
cp -R "$so" "$tmp/so-whole"
# Cut off after each delete in turn. Every stop has to resume at a step that
# leads back to this restart, and harvest.md goes last: gone first, Step 0 would
# run over the old check.txt and order.md, and the wave would start on them.
so_cut=0
so_done=""
while read -r so_part; do
  so_cut=$((so_cut + 1))
  so_done="${so_done:+$so_done && }$so_part"
  rm -r "$so"
  cp -R "$tmp/so-whole" "$so"
  bash -c "$so_done"
  case "$so_cut" in
    1 | 2) so_row="phase: 2 reason: row 4:" ;;
    3) so_row="phase: 1 reason: row 3:" ;;
    4) so_row="phase: 0 reason: row 2:" ;;
  esac
  so_expect_phase "with a restart cut off after delete $so_cut" "$so_row"
  cmp "$tmp/so-whole/plans/issue-7.md" "$so/plans/issue-7.md"
  cmp "$tmp/so-whole/drafts/issue-8.md" "$so/drafts/issue-8.md"
  if ((so_cut < 4)); then
    # Resumed, the wave derives the missing files and runs Step 3 again.
    cp "$tmp/so-whole/coupling.md" "$tmp/so-whole/order.md" "$so/"
    so_expect "a restart cut off after delete $so_cut" 0 "$so_restarts" "${so_7[@]}" "${so_8[@]}"
  fi
done < <(sed 's/^ *//; s/ && /\n/g' <<<"$so_line")
[[ "$so_cut" == 4 && ! -e "$so/order.md" && ! -e "$so/coupling.md" && ! -e "$so/footprint" ]] || {
  echo "a finished restart should leave nothing derived from the plans" >&2
  exit 1
}
# Step 0 copies the plans before it writes harvest.md, so a crash between is still row 2.
cp "$tmp/so-7.md" "$so/plans/issue-7.md"
so_expect_phase "with Step 0 rerun as far as the plans" "phase: 0 reason: row 2:"
: >"$so/harvest.md"
so_expect_phase "with Step 0 rerun" "phase: 1 reason: row 3:"
cp "$tmp/so-whole/coupling.md" "$tmp/so-whole/order.md" "$so/"
so_expect "a wave after its restart" 0 "start" "${so_7[@]}" "${so_8[@]}"

# A draft has an Issue: line and no open question, so only its word says nobody
# has approved it.
cp "$tmp/so-8.md" "$so/drafts/issue-8.md"
so_drafted=(--lane "issue-8=drafted:$so/drafts/issue-8.md")
so_expect "a drafted plan" 0 "ask: issue-8's plan was drafted for this wave, so a yes approves it" "${so_7[@]}" "${so_drafted[@]}"
# Saved on a yes, the same text starts: the user isn't asked twice.
so_expect "a draft once saved" 0 "start" "${so_7[@]}" --lane "issue-8=planned:$tmp/so-8.md"
echo "Use the existing parser." >>"$so/drafts/issue-8.md"
so_expect "a draft changed after the recap" 0 "restart: $so/drafts/issue-8.md is not the plan the wave read for issue-8" "${so_7[@]}" "${so_drafted[@]}"
# One lane left: the command names the draft. drafting.md shows the recap instead of
# this line, and prints the commands after a yes has saved the plans.
cp "$tmp/so-8.md" "$so/drafts/issue-8.md"
so_order held issue-7
so_expect "a drafted plan in a wave left with one lane" 0 "stop: work-issue 7 $tmp/so-7.md; work-issue 8 $so/drafts/issue-8.md once issue-7 merges" "${so_7[@]}" "${so_drafted[@]}"
cp "$tmp/so-whole/order.md" "$so/order.md"

so_expect "a lane left out" 3 "" "${so_7[@]}"
so_expect "a lane named twice" 3 "" "${so_7[@]}" "${so_7[@]}" "${so_8[@]}"
so_expect "an unknown state" 3 "" "${so_7[@]}" --lane "issue-8=unplanned:$tmp/so-8.md"
so_expect "a plan that is gone" 3 "" "${so_7[@]}" --lane "issue-8=given:$tmp/so-gone.md"
rm "$so/order.md"
so_expect "no order.md" 3 "" "${so_7[@]}" "${so_8[@]}"

# --- drafts.py: the plans a wave writes for its unplanned issues (#551). A yes
# approves every plan the recap shows, so a choice it drops is one nobody saw. ---
cmp work-issue/references/planner-brief.md work-wave/references/planner-brief.md || {
  echo "work-wave/references/planner-brief.md has drifted from work-issue's; fix the upstream, then cp it across" >&2
  exit 1
}
cmp work-issue/scripts/check-plan.py work-wave/scripts/check-plan.py || {
  echo "work-wave/scripts/check-plan.py has drifted from work-issue's; fix the upstream, then cp it across" >&2
  exit 1
}
df="$tmp/drafts"
df_wave="$df/repo/.git/work-wave/wave-7-8-9"
df_plans="$df/plans"
mkdir -p "$df_wave/drafts" "$df_plans"
df_run() {
  local name="$1" want="$2" status=0
  shift 2
  WORK_ISSUE_PLAN_DIRS="${df_dirs-$df_plans}" work-wave/scripts/drafts.py "$@" >"$df/out" 2>"$df/err" || status=$?
  [[ "$status" == "$want" ]] || {
    echo "drafts.py $name: exit $status, wanted $want" >&2
    cat "$df/out" "$df/err" >&2
    exit 1
  }
}
df_says() {
  grep -Fq -- "$2" "$df/$1" || { echo "drafts.py $3: $1 lacks: $2" >&2; cat "$df/out" "$df/err" >&2; exit 1; }
}
df_where() { df_run "$1" "$2" where --repo you/app --root "$df/repo" --issue 8 --title "Fix: the Login!"; }

df_where "where" 0
[[ "$(cat "$df/out")" == "$df_plans/you-app-8-fix-the-login.md" ]] || { echo "drafts.py where: $(cat "$df/out")" >&2; exit 1; }
# A plan saved inside the repo would land in a lane's pull request.
mkdir -p "$df/repo/plans"
df_dirs="$df/repo/plans" df_where "a plan directory inside the repo" 1
df_dirs="" df_where "the search turned off" 1
df_dirs="$df/gone" df_where "a missing plan directory" 1
# Accepted here, it fails only at save, after every planner ran and the user said yes.
# Root ignores the mode bits, so the case can't fail as root.
if [[ "$(id -u)" == 0 ]]; then
  echo "work-wave smoke: running as root, skipping the read-only plan directory case"
else
  mkdir "$df/readonly"
  chmod 555 "$df/readonly"
  df_dirs="$df/readonly" df_where "a plan directory nobody can write to" 1
  df_says err "$df/readonly is not writable" "a plan directory nobody can write to"
  chmod 755 "$df/readonly"
fi
: >"$df_plans/you-app-8-fix-the-login.md"
df_where "a path already taken" 1
rm "$df_plans/you-app-8-fix-the-login.md"
# Uncapped, where accepts this path and the save fails on it after the yes.
df_run "a 250-character title" 0 where --repo you/app --root "$df/repo" --issue 8 --title "$(printf 'a%.0s' {1..250})"
df_long="$(cat "$df/out")"

df_draft() {
  printf '# Plan %s\n\nIssue: you/app#%s\nRepo: you/app\n\n- Verify with: `true`\n\n## Settled Choices\n\n- Settled %s.\n\n## Choices to Confirm\n\n- Confirm %s?\n\n## Task 1: Build\n\n**Files:** `src/%s.py`\n' "$1" "$1" "$1" "$1" "$1" >"$df_wave/drafts/issue-$1.md"
}
df_draft 8
df_draft 9
printf '# An issue\n\n## Acceptance\n\n- [ ] it works\n' >"$df/issue.md"
df_check() { df_run "$1" "$2" check "$df/draft.md" --repo you/app --issue 8 --criteria "$df/issue.md"; }
cp "$df_wave/drafts/issue-8.md" "$df/draft.md"
df_check "a good draft" 0
# Each break fails alone, so the planner hears about every kind of fault.
sed '/^Repo:/d' "$df_wave/drafts/issue-8.md" >"$df/draft.md"
df_check "no Repo: line" 1
df_says err "needs the line \`Repo: you/app\`" "no Repo: line"
sed '/^- Confirm/d' "$df_wave/drafts/issue-8.md" >"$df/draft.md"
df_check "an empty choices section" 1
df_says err "needs a \`## Choices to Confirm\` section" "an empty choices section"
sed 's/^- Settled.*/- TBD/' "$df_wave/drafts/issue-8.md" >"$df/draft.md"
df_check "an open marker" 1
df_says err "D3" "an open marker"
sed 's/^\*\*Files.*/Files: the src a file (new thing)/' "$df_wave/drafts/issue-8.md" >"$df/draft.md"
df_check "an ownership line Step 1 can't read" 1
rm "$df/draft.md"
df_check "no draft" 3

printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n| issue-7 issue-8 | unclear | Which loads first? | order: issue-8 after issue-7 |\n| issue-7 issue-9 | overlap | both own src/a.py; 7 builds against parse(), which 9 changes | hold: issue-9 until issue-7 merges — both own src/a.py |\n| issue-8 issue-9 | independent | read both | none |\n' >"$df_wave/coupling.md"
work-wave/scripts/order.py build --wave-dir "$df_wave"
df_save=(--save "issue-8=$df_plans/you-app-8-eight.md" --save "issue-9=$df_plans/you-app-9-nine.md")
df_lanes=(--lane "issue-9=drafted:$df_wave/drafts/issue-9.md" --lane issue-7=planned:/p/7.md --lane "issue-8=drafted:$df_wave/drafts/issue-8.md")
df_run "recap" 0 recap --wave-dir "$df_wave" --default main "${df_lanes[@]}" "${df_save[@]}" --aside /p/loose.md --lane-flags=" --review-loop"
cat >"$df/want" <<EOF
## Issue 7

Plan: \`/p/7.md\` (planned).

## Issue 8

Plan: \`$df_wave/drafts/issue-8.md\` (drafted this run), saved to \`$df_plans/you-app-8-eight.md\` on yes.

Choices the planner made:

- Settled 8.

Choices to confirm, where a yes takes the default:

- Confirm 8?

## Issue 9

Plan: \`$df_wave/drafts/issue-9.md\` (drafted this run), saved to \`$df_plans/you-app-9-nine.md\` on yes.

Choices the planner made:

- Settled 9.

Choices to confirm, where a yes takes the default:

- Confirm 9?

## The Wave

Merge order: issue-7, issue-8 (after issue-7).

Held, out of this wave:

- issue-9, until issue-7 merges. hold: issue-9 until issue-7 merges — both own src/a.py
  - Evidence for issue-7 issue-9: both own src/a.py; 7 builds against parse(), which 9 changes

Couplings to confirm, where a yes takes the default:

- issue-7 issue-8: Which loads first? Default: order: issue-8 after issue-7.

Set aside, each citing no issue. Run these after the wave merges:

- \`divvy-up /p/loose.md\`

On yes: save each drafted plan to its path above. Each lane in the merge order runs \`work-issue N <plan> --isolate --no-publish --review-loop\` unattended through its red-team, then, once the merge test is green, runs again without \`--no-publish\` to push \`issue-N\` and open a pull request against \`main\`, without asking again. Never \`main\`.
EOF
diff "$df/want" "$df/out" >&2 || { echo "drafts.py printed the wrong recap" >&2; exit 1; }
# The command as drafting.md spells it. A comment holds spaces, and in double quotes its own quotes split the flags.
df_line="$(grep '^work-wave/scripts/drafts.py recap ' "$drafting")"
df_flags=" --review-loop=\"@codex review, don't wait\" --auto-budget 4.0"
df_line="${df_line//WAVE_DIR/$df_wave}"
df_line="${df_line/--default DEFAULT/--default main}"
df_line="${df_line/--lane issue-N=<word>:PLAN\[N\] \[--lane ...\]/${df_lanes[*]}}"
df_line="${df_line/--save issue-N=SAVE\[N\] \[--save ...\]/${df_save[*]}}"
df_line="${df_line/ \[--aside PATH ...\]/}"
df_quoted="$(sed "s/'/'\\\\''/g" <<<"$df_flags")"
df_line="${df_line/\{\{REVIEW_LOOP\}\}\{\{POLICY\}\}/$df_quoted}"
bash -c "$df_line" >"$df/out" 2>"$df/err" || { echo "drafting.md's recap command failed: $df_line" >&2; cat "$df/err" >&2; exit 1; }
df_says out "--no-publish$df_flags\` unattended" "recap as drafting.md spells it"
df_run "a drafted lane with no save path" 3 recap --wave-dir "$df_wave" --default main "${df_lanes[@]}" "${df_save[@]:0:2}"
# One lane left: a yes that still granted a push would be a lie.
sed 's/^| 2 | issue-8 | issue-7/| held | issue-8 | issue-7/' "$df_wave/order.md" >"$df/order.md"
cp "$df_wave/order.md" "$df/order.full"
cp "$df/order.md" "$df_wave/order.md"
df_run "a recap with one lane left" 0 recap --wave-dir "$df_wave" --default main "${df_lanes[@]}" "${df_save[@]}"
df_says out "and start nothing" "a recap with one lane left"
if grep -Fq "pull request" "$df/out"; then echo "a one-lane recap still grants a pull request" >&2; exit 1; fi
cp "$df/order.full" "$df_wave/order.md"

# A yes saves every plan or none, and overwrites nothing.
df_saved() { command ls -A "$df_plans" | tr '\n' ' '; }
df_keep() {
  [[ "$(df_saved)" == "$2" ]] || { echo "drafts.py save $1: the plan directory holds: $(df_saved)" >&2; exit 1; }
}
df_do_save() { df_run "$1" "$2" save --wave-dir "$df_wave" --repo you/app "${df_save[@]}"; }
# It cites the issue, so the lookup alone would pass it off as the saved draft.
printf "# Somebody's plan\n\nIssue: you/app#9\n" | tee "$df/theirs.md" >"$df_plans/you-app-9-nine.md"
df_do_save "a path somebody took" 1
df_keep "a path somebody took" "you-app-9-nine.md "
cmp "$df/theirs.md" "$df_plans/you-app-9-nine.md" || { echo "drafts.py save overwrote a file" >&2; exit 1; }
rm "$df_plans/you-app-9-nine.md"
# The lookup has to find what was saved, or the next run plans the issue again.
cp "$df_wave/drafts/issue-9.md" "$df/nine"
sed '/^Issue:/d; s/#9/#90/' "$df/nine" >"$df_wave/drafts/issue-9.md"
df_do_save "a copy the lookup can't find" 1
df_keep "a copy the lookup can't find" ""
cp "$df/nine" "$df_wave/drafts/issue-9.md"
# Cut off after the first copy: the rerun finishes the job.
cp "$df_wave/drafts/issue-8.md" "$df_plans/you-app-8-eight.md"
df_do_save "a save cut off half way" 0
df_keep "a save cut off half way" "you-app-8-eight.md you-app-9-nine.md "
cmp "$df_wave/drafts/issue-9.md" "$df_plans/you-app-9-nine.md"
[[ "$(WORK_ISSUE_PLAN_DIRS="$df_plans" work-wave/scripts/find-plan.py --repo you/app --issue 9)" == "planned $df_plans/you-app-9-nine.md" ]]
rm "$df_plans/you-app-8-eight.md"
df_run "a 250-character title" 0 save --wave-dir "$df_wave" --repo you/app --save "issue-8=$df_long"
cmp "$df_wave/drafts/issue-8.md" "$df_long"
# A symlink at the temp name save once used sent the draft into the link's target.
rm -f "$df_plans"/*.md
echo precious >"$df/victim"
ln -s "$df/victim" "$df_plans/.you-app-8-eight.md.part"
df_do_save "a symlink in the plan directory" 0
[[ "$(cat "$df/victim")" == precious && -L "$df_plans/.you-app-8-eight.md.part" ]] || { echo "drafts.py save wrote through a symlink" >&2; exit 1; }
rm "$df_plans/.you-app-8-eight.md.part" "$df_plans"/*.md
# The second name is too long to create, so the first copy has to go too.
df_run "a name too long to create" 3 save --wave-dir "$df_wave" --repo you/app "${df_save[@]:0:2}" --save "issue-9=$df_plans/$(printf 'a%.0s' {1..300}).md"
df_says err "nothing was saved" "a name too long to create"
df_keep "a name too long to create" ""

# "hold 113" at the recap, where 114 and 115 both come after 113.
df_hold() {
  local name="$1" wave="$tmp/hold/$2" want="$3"
  mkdir -p "$wave"
  printf '| Pair | Answer | Evidence | Resolution |\n|---|---|---|---|\n' >"$wave/coupling.md"
  printf '| a pair | x | y | %s |\n' "${@:4}" >>"$wave/coupling.md"
  work-wave/scripts/order.py build --wave-dir "$wave"
  [[ "$(awk -F'|' 'NR > 2 { gsub(/ /, "", $2); gsub(/ /, "", $3); printf "%s:%s ", $2, $3 }' "$wave/order.md")" == "$want" ]] || {
    echo "order.py, $name:" >&2
    cat "$wave/order.md" >&2
    exit 1
  }
}
# 116 waits on nothing, so it's the lane to hold 113 on, and 113's dependents go with it.
df_hold "113 held on an independent lane" wave-113-114-115-116 "1:issue-116 held:issue-113 held:issue-114 held:issue-115 " \
  "order: issue-114 after issue-113" "order: issue-115 after issue-113" "hold: issue-113 until issue-116 merges — the user asked"
# Why drafting.md rules out a lane that comes after 113: the hold replaces 114's order: row, and 114 runs without 113.
df_hold "113 held on its own dependent" wave-113-114-115 "1:issue-114 held:issue-113 held:issue-115 " \
  "hold: issue-113 until issue-114 merges — the user asked" "order: issue-115 after issue-113"

# --- find-plan.py, vendored. work-issue's suite covers the lookup, so these are
# only the calls the wave makes. A set WORK_ISSUE_PLAN_DIRS keeps the runner's
# own plan directory out of the answers. ---
fp="$tmp/find-plan"
mkdir -p "$fp/plans"
printf '# Plan\n\nIssue: you/app#114\n\n## Task 1\n\nBuild it.\n' >"$fp/plans/for-114.md"
printf '# Plan\n\n## Task 1\n\nBuild it.\n' >"$fp/loose.md"
fp_expect() {
  local name="$1" want_status="$2" want="$3" status=0 out
  shift 3
  out="$(WORK_ISSUE_PLAN_DIRS="$fp/plans" work-wave/scripts/find-plan.py --repo you/app "$@" 2>"$fp/err")" || status=$?
  [[ "$status" == "$want_status" && "$out" == "$want" ]] || {
    echo "find-plan $name: exit $status, printed: $out" >&2
    echo "  wanted exit $want_status: $want" >&2
    cat "$fp/err" >&2
    exit 1
  }
}
fp_expect "a mixed list" 0 "$(printf 'issue 113\nissue 114 %s\nno-issue %s' "$fp/plans/for-114.md" "$fp/loose.md")" \
  --targets 113 "$fp/plans/for-114.md" "$fp/loose.md"
fp_expect "a plan only in the plan directory" 0 "planned $fp/plans/for-114.md" --issue 114
# The --plan N=PATH pair check: a plan for another issue has to be refused.
fp_expect "another issue's plan" 1 "" --single --targets 113 "$fp/plans/for-114.md"
# Route 3 relies on this: a number passed beside a plan that cites nothing still fails.
fp_expect "a plan that cites no issue" 1 "" --single --targets 5 "$fp/loose.md"

# --- gate-lane.py: Step 5's route and gate record (#410). Routed by hand, a
# build report with a pull request and a relative worktree matched two table
# rows, and a hand-typed record that opened on a note stopped the next resume
# (ledger row 43). ---

gscript=work-wave/scripts/gate-lane.py
require_file "$gscript"
[[ -x "$gscript" ]] || {
  echo "gate-lane.py is not executable: $gscript" >&2
  exit 1
}

python3 - "$gscript" <<'PY' || { echo "gate-lane.py imports outside the standard library" >&2; exit 1; }
import ast, sys
tree = ast.parse(open(sys.argv[1]).read())
for node in ast.walk(tree):
    names = []
    if isinstance(node, ast.Import):
        names = [a.name for a in node.names]
    elif isinstance(node, ast.ImportFrom):
        names = [node.module or ""]
    for name in names:
        if name.split(".")[0] not in sys.stdlib_module_names:
            sys.exit(1)
PY

gate_py() {
  set +e
  python3 "$gscript" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

grepo="$tmp/grepo"
git init -q -b main "$grepo"
git -C "$grepo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m init
gw="$grepo/.git/work-wave/wave-410-411"
mkdir -p "$gw/reports"
gsha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa

# One report shape, perturbed by key=json pairs. A key set to `-` is dropped.
# The base is a shape the saver accepts, checked once below.
gate_report() {
  local path="$1"
  shift
  python3 - "$path" "$gsha" "$@" <<'PY'
import json, sys
path, sha, *pairs = sys.argv[1:]
report = {"lane": "issue-410", "phase": "build", "status": "done", "worktree": "/tmp/wt", "run_dir": "/tmp/run",
          "head": sha, "files_changed": ["src/a.py"], "contract_changed": [], "facts": [], "pr": None,
          "detail": "d", "question": ""}
for pair in pairs:
    k, v = pair.split("=", 1)
    if v == "-":
        report.pop(k, None)
    else:
        report[k] = json.loads(v)
json.dump(report, open(path, "w"))
PY
}

gate_report "$tmp/gbase.json"
python3 work-wave/scripts/handback.py --wave-dir "$gw" --lane issue-410 --phase build --text "$tmp/gbase.json" --check >"$tmp/out"
[[ "$(cat "$tmp/out")" == "terminal done" ]] || {
  echo "the gate-lane base report is not a shape handback.py saves as terminal done" >&2
  exit 1
}

: >"$tmp/no-urls"
printf 'https://github.com/o/r/pull/9\n' >"$tmp/one-url"
printf 'FAKE re-check stderr\n' >"$tmp/recheck-out"

# classify args: report, pr-urls file, recheck exit, then any --contract flags.
gate_classify() {
  local report="$1" urls="$2" rc="$3"
  shift 3
  gate_py classify --report "$report" --pr-urls "$urls" --recheck-exit "$rc" "$@"
}

# expect_route REPORT URLS RC ROUTE EXIT WHAT
expect_route() {
  gate_classify "$1" "$2" "$3"
  expect_status "$5" "$6"
  expect_line "$out" "route: $4" "$6"
}

gate_report "$tmp/g-done.json"
expect_route "$tmp/g-done.json" "$tmp/no-urls" 0 done 0 "a clean done report"
for st in stopped failed refused; do
  gate_report "$tmp/g-$st.json" "status=\"$st\""
  expect_route "$tmp/g-$st.json" "$tmp/no-urls" 0 "$st" 0 "a $st report"
done
expect_line "$out" "contract-change: none" "a report with no contract paths"

# A Step 0 refusal makes no worktree (row 72), so null worktree and head are not a re-prompt.
gate_report "$tmp/g-refnull.json" 'status="refused"' 'worktree=null' 'head=null'
expect_route "$tmp/g-refnull.json" "$tmp/no-urls" 0 refused 0 "a refused report with null worktree and head"
# A done report has to carry both.
gate_report "$tmp/g-donenull.json" 'worktree=null'
expect_route "$tmp/g-donenull.json" "$tmp/no-urls" 0 reprompt 1 "a done report with a null worktree"

# The rule, and its falsifier. Perturb what it keys on: with pr cleared and no
# URL, a relative worktree is a re-prompt, not an early publish.
gate_report "$tmp/g-relwt.json" 'worktree="rel/wt"'
expect_route "$tmp/g-relwt.json" "$tmp/no-urls" 0 reprompt 1 "a relative worktree with no pull request"
# The overlap the issue names: a pull request and a relative worktree match
# both rows, and the early publish wins.
gate_report "$tmp/g-prrel.json" 'worktree="rel/wt"' 'pr="https://github.com/o/r/pull/9"'
expect_route "$tmp/g-prrel.json" "$tmp/no-urls" 0 early-publish 1 "a non-null pr with a relative worktree"
# The nearest wrong key is the report's own status: done still routes early-publish.
expect_route "$tmp/g-done.json" "$tmp/one-url" 0 early-publish 1 "a done report with a URL in --pr-urls"
# A blank line from gh is not a URL.
printf '\n  \n' >"$tmp/blank-urls"
expect_route "$tmp/g-done.json" "$tmp/blank-urls" 0 done 0 "a --pr-urls file of blank lines"
# early-publish also beats a failed re-check.
expect_route "$tmp/g-done.json" "$tmp/one-url" 1 early-publish 1 "a URL and a failed re-check"
# reprompt beats a failed re-check.
expect_route "$tmp/g-relwt.json" "$tmp/no-urls" 1 reprompt 1 "a relative worktree and a failed re-check"
expect_route "$tmp/g-done.json" "$tmp/no-urls" 1 recheck-failed 1 "a failed re-check"
# A failed re-check beats the report's status.
expect_route "$tmp/g-failed.json" "$tmp/no-urls" 2 recheck-failed 1 "a failed report with a failed re-check"
gate_report "$tmp/g-shorthead.json" 'head="abc123"'
expect_route "$tmp/g-shorthead.json" "$tmp/no-urls" 0 reprompt 1 "a short head"
gate_report "$tmp/g-relrun.json" 'run_dir="rel/run"'
expect_route "$tmp/g-relrun.json" "$tmp/no-urls" 0 reprompt 1 "a relative run_dir"
# The re-prompt row is whatever handback.py would not save, not a subset of it.
gate_report "$tmp/g-refkeys.json" 'status="refused"' 'worktree=-' 'head=-'
expect_route "$tmp/g-refkeys.json" "$tmp/no-urls" 0 reprompt 1 "a refused report with no worktree or head keys"
gate_report "$tmp/g-nopr.json" 'pr=-'
expect_route "$tmp/g-nopr.json" "$tmp/no-urls" 0 reprompt 1 "a done report with no pr key"
gate_report "$tmp/g-phase.json" 'phase="publish"'
expect_route "$tmp/g-phase.json" "$tmp/no-urls" 0 reprompt 1 "a done report whose phase is publish"
# An array that is missing or mistyped is a report handback.py would not save,
# so it routes reprompt rather than exit 3, and early-publish still wins.
gate_report "$tmp/g-fcstr.json" 'files_changed="src/a.py"'
expect_route "$tmp/g-fcstr.json" "$tmp/no-urls" 0 reprompt 1 "files_changed as a string"
gate_report "$tmp/g-nocc.json" 'contract_changed=-'
expect_route "$tmp/g-nocc.json" "$tmp/no-urls" 0 reprompt 1 "a report with no contract_changed"
expect_route "$tmp/g-fcstr.json" "$tmp/one-url" 0 early-publish 1 "files_changed as a string with a URL"

# Contract paths: a directory (trailing /) holds what is inside it, and only that.
gate_report "$tmp/g-sib.json" 'files_changed=["src/schema.py"]'
gate_classify "$tmp/g-sib.json" "$tmp/no-urls" 0 --contract src/schema/
expect_status 0 "a sibling of a contract directory"
expect_line "$out" "contract-change: none" "src/schema.py against --contract src/schema/"
gate_report "$tmp/g-in.json" 'files_changed=["src/schema/x.py","src/schema.py","docs/z.md"]'
gate_classify "$tmp/g-in.json" "$tmp/no-urls" 0 --contract src/schema/
expect_line "$out" "contract-change: src/schema/x.py" "a path inside a --contract directory"
gate_classify "$tmp/g-in.json" "$tmp/no-urls" 0 --contract src/schema/ --contract docs/z.md
expect_line "$out" "contract-change: docs/z.md, src/schema/x.py" "a directory and an exact --contract path"
# A file path with no trailing slash is exact, never a prefix.
gate_report "$tmp/g-pre.json" 'files_changed=["src/schema.py.bak"]'
gate_classify "$tmp/g-pre.json" "$tmp/no-urls" 0 --contract src/schema.py
expect_line "$out" "contract-change: none" "a longer name against an exact --contract path"
# Any contract_changed entry counts, whatever --contract says.
gate_report "$tmp/g-cc.json" 'contract_changed=["api/v2.json"]'
gate_classify "$tmp/g-cc.json" "$tmp/no-urls" 0
expect_line "$out" "contract-change: api/v2.json" "a contract_changed entry"

# classify writes nothing.
[[ -z "$(find "$gw" -mindepth 1 -not -path "$gw/reports*" | head -1)" ]] || {
  echo "classify wrote under $gw" >&2
  exit 1
}

# Exit 3: unreadable report, unknown status, bad lane, unknown flag.
gate_classify "$tmp/no-such.json" "$tmp/no-urls" 0
expect_status 3 "an unreadable report"
printf '{not json' >"$tmp/g-junk.json"
gate_classify "$tmp/g-junk.json" "$tmp/no-urls" 0
expect_status 3 "a report that is not JSON"
gate_report "$tmp/g-bogus.json" 'status="bogus"'
gate_classify "$tmp/g-bogus.json" "$tmp/no-urls" 0
expect_status 3 "status: bogus"
gate_report "$tmp/g-nostatus.json" 'status=-'
gate_classify "$tmp/g-nostatus.json" "$tmp/no-urls" 0
expect_status 3 "a report with no status"
gate_report "$tmp/g-lane.json" 'lane="410"'
gate_classify "$tmp/g-lane.json" "$tmp/no-urls" 0
expect_status 3 "a lane that is not issue-N"
gate_classify "$tmp/g-done.json" "$tmp/no-such-urls" 0
expect_status 3 "an unreadable --pr-urls file"
gate_py classify --report "$tmp/g-done.json" --pr-urls "$tmp/no-urls" --recheck-exit 0 --bogus-flag
expect_status 3 "a mistyped flag"

# record: the route on line 1, then the re-check and the merge test.
mkdir -p "$gw/merge-test"
printf 'base: main\nissue-410 %s\nresult: green\ntail\n' "$gsha" >"$gw/merge-test/0.md"
gate_record() {
  local report="$1" urls="$2" rc="$3" mt="$4"
  shift 4
  gate_py record --wave-dir "$gw" --report "$report" --pr-urls "$urls" --recheck-exit "$rc" \
    --recheck-output "$tmp/recheck-out" --merge-test "$mt" "$@"
}

# The consumer check: what record writes is right only if the probe reads the
# route from it. Asserts gate_stops non-null, and its count.
gate_probe() {
  local want="$1" what="$2"
  wave_state probe --wave-dir "$gw" --root "$grepo" --default main
  expect_status 0 "probe over $what"
  python3 - "$tmp/out" "$want" "$what" <<'PY' || exit 1
import json, sys
probe = json.load(open(sys.argv[1]))
if probe["gate_stops"] is None:
    sys.exit(f"probe over {sys.argv[3]} read gate_stops as null")
if probe["gate_stops"] != int(sys.argv[2]):
    sys.exit(f"probe over {sys.argv[3]} counted gate_stops {probe['gate_stops']}, want {sys.argv[2]}")
PY
}

for route in done stopped failed refused; do
  rm -f "$gw/gate/issue-410.md"
  gate_report "$tmp/g-r.json" "status=\"$route\""
  gate_record "$tmp/g-r.json" "$tmp/no-urls" 0 none
  expect_status 0 "record for a $route route"
  [[ "$(head -1 "$gw/gate/issue-410.md")" == "route: $route" ]] || {
    echo "record for $route should open on its route line, got: $(head -1 "$gw/gate/issue-410.md")" >&2
    exit 1
  }
  gate_probe 0 "a $route record"
done
cat "$gw/gate/issue-410.md" >"$tmp/gate-none.md"
require_text "$tmp/gate-none.md" "footprint re-check: exit 0"
require_text "$tmp/gate-none.md" "FAKE re-check stderr"
require_text "$tmp/gate-none.md" "merge test: none"

gate_record "$tmp/g-done.json" "$tmp/no-urls" 0 0 --contract src/schema/
expect_status 0 "record with --merge-test 0"
require_text "$gw/gate/issue-410.md" "merge test: merge-test/0.md"
require_text "$gw/gate/issue-410.md" "result: green"

# A record naming a stop route: exit 0 on a successful write, and the probe counts it.
gate_record "$tmp/g-done.json" "$tmp/one-url" 0 none
expect_status 0 "record for an early-publish route"
[[ "$(head -1 "$gw/gate/issue-410.md")" == "route: early-publish" ]] || {
  echo "an early-publish record should open on route: early-publish" >&2
  exit 1
}
gate_probe 1 "an early-publish record"
gate_record "$tmp/g-done.json" "$tmp/no-urls" 1 none
expect_status 0 "record for a recheck-failed route"
[[ "$(head -1 "$gw/gate/issue-410.md")" == "route: recheck-failed" ]] || {
  echo "a recheck-failed record should open on route: recheck-failed" >&2
  exit 1
}
gate_probe 1 "a recheck-failed record"

# A re-prompt writes no record: exit 3 and nothing on disk.
rm -f "$gw/gate/issue-410.md"
gate_record "$tmp/g-relwt.json" "$tmp/no-urls" 0 none
expect_status 3 "record for a reprompt route"
[[ -z "$(ls "$gw/gate")" ]] || {
  echo "record wrote a gate file for a reprompt route: $(ls "$gw/gate")" >&2
  exit 1
}

# A mistyped array is a reprompt route too: exit 3, nothing written.
gate_record "$tmp/g-fcstr.json" "$tmp/no-urls" 0 none
expect_status 3 "record for a report with files_changed as a string"
[[ -z "$(ls "$gw/gate")" ]] || {
  echo "record wrote a gate file for a mistyped files_changed: $(ls "$gw/gate")" >&2
  exit 1
}

# A merge test record that isn't there, or has no result: line, is exit 3 with nothing written.
gate_record "$tmp/g-done.json" "$tmp/no-urls" 0 7
expect_status 3 "record naming a missing merge-test record"
printf 'base: main\n' >"$gw/merge-test/1.md"
gate_record "$tmp/g-done.json" "$tmp/no-urls" 0 1
expect_status 3 "record naming a merge-test record with no result line"
gate_record "$tmp/g-done.json" "$tmp/no-urls" 0 ../x
expect_status 3 "record naming a merge-test path"
[[ -z "$(ls "$gw/gate")" ]] || {
  echo "record wrote a gate file after a refusal: $(ls "$gw/gate")" >&2
  exit 1
}
gate_py record --wave-dir "$gw" --report "$tmp/g-done.json" --pr-urls "$tmp/no-urls" --recheck-exit 0 --recheck-output "$tmp/no-such" --merge-test none
expect_status 3 "record with an unreadable --recheck-output"

# A gate/ that is a symlink would let the record replace a file outside the
# wave dir (PR #501 review), so record refuses it and the target stays as it was.
symwave="$tmp/symwave"
mkdir -p "$symwave" "$tmp/outside"
lane=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["lane"])' "$tmp/g-done.json")
printf 'unrelated user data\n' >"$tmp/outside/$lane.md"
ln -s "$tmp/outside" "$symwave/gate"
gate_py record --wave-dir "$symwave" --report "$tmp/g-done.json" --pr-urls "$tmp/no-urls" --recheck-exit 0 \
  --recheck-output "$tmp/recheck-out" --merge-test none
expect_status 3 "record into a symlinked gate/"
[[ "$(cat "$tmp/outside/$lane.md")" == "unrelated user data" ]] || {
  echo "record wrote through a symlinked gate/: $(cat "$tmp/outside/$lane.md")" >&2
  exit 1
}

# Prose pins. Without the precedence sentence a conductor reading the table
# can still route a report that matches two rows either way (ledger row 76).
require_text "$skill" "\`gate-lane.py classify\` takes the first route that matches, in this order: \`early-publish\`, \`reprompt\`, \`recheck-failed\`, then the report's \`status\`."
require_text "$skill" "Where \`classify\` prints \`route: reprompt\` anyway, stop the wave naming the report path and the field, and write no gate record"
require_text "$skill" "or a \`reprompt\` route stopped it naming the report path and the field, with no gate record written."
require_text "$skill" "Write it with \`work-wave/scripts/gate-lane.py record --wave-dir WAVE_DIR\`"
require_text work-wave/README.md "├── gate-lane.py            # Step 5's router"
require_text "$ledger" "| 75 | Step 5's contract-change test, its route, and its gate record come from \`gate-lane.py classify\` and \`gate-lane.py record\`"
require_text "$ledger" "A \`files_changed\` or \`contract_changed\` that is missing or mistyped is the same case: it routes \`reprompt\` (\`early-publish\` still wins) and contributes nothing to the \`contract-change:\` line, rather than exiting 3."
require_text "$ledger" "| 76 | \`gate-lane.py classify\` takes the first route that matches, in this order:"

# --- #460: lane hand-backs. A lane whose worker outlives its turn returns
# prose instead of its report, and handback.py is what tells the two apart. ---

handback=work-wave/scripts/handback.py
[[ -x "$handback" ]] || {
  echo "handback.py is not executable: $handback" >&2
  exit 1
}

# Runs the script at $1 over a fresh WAVE_DIR and fails unless a terminal
# report prints terminal, lands as issue-7-build.json, and leaves no interim
# file. The mutation below runs this on a copy with the check removed.
assert_terminal_report() {
  local script="$1" wd out
  wd="$(mktemp -d "$tmp/hb-terminal.XXXXXX")"
  out="$(python3 "$script" --wave-dir "$wd" --lane issue-7 --phase build --text "$fixtures/handback/terminal-build.txt")" || {
    echo "a terminal report should exit 0, got: $out" >&2
    return 1
  }
  [[ "$out" == "terminal $wd/reports/issue-7-build.json" ]] || {
    echo "a terminal report should print terminal, got: $out" >&2
    return 1
  }
  [[ -f "$wd/reports/issue-7-build.json" ]] || {
    echo "a terminal report should be saved as issue-7-build.json" >&2
    return 1
  }
  if compgen -G "$wd/reports/*interim*" >/dev/null; then
    echo "a terminal report should write no interim file" >&2
    return 1
  fi
}
assert_terminal_report "$handback"

hb="$tmp/hb-wave"
mkdir -p "$hb"
hb_run() {
  set +e
  python3 "$handback" --wave-dir "$1" --lane issue-7 --phase build --text "$fixtures/handback/midrun-build.txt" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

hb_run "$hb"
expect_status 0 "the first hand-back"
[[ "$out" == "redispatch 1 $hb/reports/issue-7-build-interim-1.json" ]] || {
  echo "the first hand-back should print redispatch 1, got: $out" >&2
  exit 1
}
[[ ! -e "$hb/reports/issue-7-build.json" ]] || {
  echo "a hand-back must not write the terminal report" >&2
  exit 1
}
python3 - "$hb/reports/issue-7-build-interim-1.json" "$fixtures/handback/midrun-build.txt" <<'PY' || exit 1
import json, sys
interim = json.load(open(sys.argv[1]))
if interim.get("text") != open(sys.argv[2]).read():
    sys.exit("the interim report should hold the returned text verbatim")
if "status" in interim:
    sys.exit("the interim report must carry no status key, or it reads as a report")
PY
hb_run "$hb"
expect_status 0 "the second hand-back"
[[ "$out" == "redispatch 2 $hb/reports/issue-7-build-interim-2.json" ]] || {
  echo "the second hand-back should print redispatch 2, got: $out" >&2
  exit 1
}
hb_run "$hb"
expect_status 1 "the third hand-back"
for k in 1 2 3; do
  for stream in "$out" "$err"; do
    grep -Fq "$hb/reports/issue-7-build-interim-$k.json" <<<"$stream" || {
      echo "the third hand-back should name interim-$k on stdout and stderr, got: $out / $err" >&2
      exit 1
    }
  done
done
[[ "$out" == "stop "* ]] || {
  echo "the third hand-back should print stop, got: $out" >&2
  exit 1
}

# A report for another phase or lane isn't this lane's report for this phase.
mismatch_run() {
  local wd
  wd="$(mktemp -d "$tmp/hb-mismatch.XXXXXX")"
  python3 "$handback" --wave-dir "$wd" --lane "$1" --phase "$2" --text "$fixtures/handback/terminal-build.txt" >"$tmp/out"
  [[ "$(cut -d' ' -f1,2 "$tmp/out")" == "redispatch 1" && ! -e "$wd/reports/issue-7-build.json" ]] || {
    echo "terminal-build.txt run as $1 $2 should be a hand-back, got: $(cat "$tmp/out")" >&2
    exit 1
  }
}
mismatch_run issue-7 publish
mismatch_run issue-8 build

# A saved report is never overwritten, even by a later hand-back.
saved="$(mktemp -d "$tmp/hb-saved.XXXXXX")"
python3 "$handback" --wave-dir "$saved" --lane issue-7 --phase build --text "$fixtures/handback/terminal-build.txt" >/dev/null
cp "$saved/reports/issue-7-build.json" "$tmp/saved-before.json"
hb_run "$saved"
expect_status 3 "a hand-back over a saved report"
cmp "$tmp/saved-before.json" "$saved/reports/issue-7-build.json" || {
  echo "handback.py overwrote a saved report" >&2
  exit 1
}
if compgen -G "$saved/reports/*interim*" >/dev/null; then
  echo "handback.py wrote an interim file beside a saved report" >&2
  exit 1
fi

# F-r1-authz-01: a report with a relative path or a short head saved as
# terminal can't be replaced, so the re-prompt's answer hit exit 3 and the
# wave stopped. It has to land as a hand-back instead.
rel_report() {
  printf '```json\n{"lane":"issue-7","phase":"build","status":"done","worktree":"%s","run_dir":"%s","head":"%s","files_changed":[],"contract_changed":[],"facts":[],"pr":null,"detail":"d","question":""}\n```\n' "$1" "$2" "$3" >"$tmp/rel.txt"
}
for bad in "rel/path /r/7 0123456789abcdef0123456789abcdef01234567" \
           "/w/7 rel 0123456789abcdef0123456789abcdef01234567" \
           "/w/7 /r/7 abc"; do
  rel_report $bad
  wd="$(mktemp -d "$tmp/hb-rel.XXXXXX")"
  python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/rel.txt" >"$tmp/out"
  [[ "$(cut -d' ' -f1 "$tmp/out")" == redispatch && ! -e "$wd/reports/issue-7-build.json" ]] || {
    echo "a report with worktree/run_dir/head $bad should be a hand-back, got: $(cat "$tmp/out")" >&2
    exit 1
  }
done
rel_report /w/7 /r/7 0123456789abcdef0123456789abcdef01234567
wd="$(mktemp -d "$tmp/hb-abs.XXXXXX")"
python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/rel.txt" >"$tmp/out"
[[ "$(cat "$tmp/out")" == "terminal $wd/reports/issue-7-build.json" ]] || {
  echo "the same report with absolute paths and a 40-hex head should be terminal, got: $(cat "$tmp/out")" >&2
  exit 1
}

# A non-string status (list or object) is unhashable; it used to raise and exit 1,
# which Step 4 reads as the third-hand-back stop.
for badstatus in '[]' '{}'; do
  printf '```json\n{"lane":"issue-7","phase":"build","status":%s,"worktree":"/w/7","run_dir":"/r/7","head":"0123456789abcdef0123456789abcdef01234567"}\n```\n' "$badstatus" >"$tmp/badstatus.txt"
  wd="$(mktemp -d "$tmp/hb-badstatus.XXXXXX")"
  python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/badstatus.txt" >"$tmp/out"
  [[ "$(cut -d' ' -f1 "$tmp/out")" == redispatch && ! -e "$wd/reports/issue-7-build.json" ]] || {
    echo "a report with status $badstatus should be a hand-back, got: $(cat "$tmp/out")" >&2
    exit 1
  }
  wd="$(mktemp -d "$tmp/hb-badstatus.XXXXXX")"
  [[ "$(python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/badstatus.txt" --check)" == handback ]] || {
    echo "--check on status $badstatus should print handback" >&2
    exit 1
  }
done

# Undecodable bytes in the lane's text used to raise UnicodeDecodeError and exit 1.
printf '\xff\xfe bad' >"$tmp/badbytes.txt"
wd="$(mktemp -d "$tmp/hb-badbytes.XXXXXX")"
python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/badbytes.txt" >"$tmp/out"
[[ "$(cut -d' ' -f1 "$tmp/out")" == redispatch && ! -e "$wd/reports/issue-7-build.json" ]] || {
  echo "undecodable text should be a hand-back, got: $(cat "$tmp/out")" >&2
  exit 1
}
wd="$(mktemp -d "$tmp/hb-badbytes.XXXXXX")"
[[ "$(python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/badbytes.txt" --check)" == handback ]] || {
  echo "--check on undecodable text should print handback" >&2
  exit 1
}

# A truncated or mistyped report saved as terminal is immutable, so the
# completed one the re-prompt returns would hit exit 3. Each contract field
# dropped in turn, and one wrong type each, must land as a hand-back.
contract_cases() {
  python3 - "$fixtures/handback/terminal-build.txt" "$tmp" <<'PY'
import json, re, sys
src = open(sys.argv[1]).read()
rep = json.loads(re.search(r"```json\n(.*?)\n```", src, re.S).group(1))
cases = {}
for k in ("files_changed", "contract_changed", "pr", "detail", "question"):
    cases["drop-" + k] = {a: b for a, b in rep.items() if a != k}
for k, v in (("files_changed", "a"), ("contract_changed", [1]), ("facts", None), ("pr", 3), ("detail", []), ("question", None)):
    cases["type-" + k] = dict(rep, **{k: v})
for name, r in cases.items():
    open(f"{sys.argv[2]}/contract-{name}.txt", "w").write("```json\n" + json.dumps(r) + "\n```\n")
    print(name)
PY
}
for name in $(contract_cases); do
  wd="$(mktemp -d "$tmp/hb-contract.XXXXXX")"
  python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/contract-$name.txt" >"$tmp/out"
  [[ "$(cut -d' ' -f1 "$tmp/out")" == redispatch && ! -e "$wd/reports/issue-7-build.json" ]] || {
    echo "a report failing the contract ($name) should be a hand-back, got: $(cat "$tmp/out")" >&2
    exit 1
  }
  wd="$(mktemp -d "$tmp/hb-contract.XXXXXX")"
  [[ "$(python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$tmp/contract-$name.txt" --check)" == handback ]] || {
    echo "--check on a report failing the contract ($name) should print handback" >&2
    exit 1
  }
done

# --check classifies and writes nothing, so Step 7 can take its hold before
# the write without holding for a message that saves as a hand-back.
check_run() {
  local wd
  wd="$(mktemp -d "$tmp/hb-check.XXXXXX")"
  set +e
  python3 "$handback" --wave-dir "$wd" --lane issue-7 --phase build --text "$1" --check >"$tmp/out"
  status=$?
  set -e
  [[ "$status" == 0 && "$(cat "$tmp/out")" == "$2" ]] || {
    echo "--check on $1 should print '$2' and exit 0, got $status: $(cat "$tmp/out")" >&2
    exit 1
  }
  [[ -z "$(ls -A "$wd")" ]] || {
    echo "--check wrote into WAVE_DIR: $(find "$wd" -mindepth 1)" >&2
    exit 1
  }
}
check_run "$fixtures/handback/terminal-build.txt" "terminal done"
check_run "$fixtures/handback/midrun-build.txt" "handback"
rel_report rel/path /r/7 0123456789abcdef0123456789abcdef01234567
check_run "$tmp/rel.txt" "handback"
sed 's/"status": "done"/"status": "failed"/' "$fixtures/handback/terminal-build.txt" >"$tmp/failed.txt"
check_run "$tmp/failed.txt" "terminal failed"

# An interim-only lane is still unreported to the probe (row 7), so a wave
# re-invoked after the third-hand-back stop re-dispatches it once.
iwd="$repo/.git/work-wave/wave-37-38"
mkdir -p "$iwd/reports"
printf '| Order | Lane | After | Why |\n|---|---|---|---|\n| 1 | issue-37 | — | no coupling; number order |\n| 2 | issue-38 | — | no coupling; number order |\n' >"$iwd/order.md"
printf '{"lane": "issue-38", "phase": "build", "status": "done"}\n' >"$iwd/reports/issue-38-build.json"
cp "$hb/reports/issue-7-build-interim-1.json" "$iwd/reports/issue-37-build-interim-1.json"
wave_state probe --wave-dir "$iwd" --root "$repo" --default main
expect_status 0 "probe over an interim-only WAVE_DIR"
python3 - "$tmp/out" <<'PY' || exit 1
import json, sys
probe = json.load(open(sys.argv[1]))
if probe["unheld_unreported"] != 1:
    sys.exit(f"an interim report should leave issue-37 unreported, got {probe['unheld_unreported']!r}")
PY

# The falsifier. With the terminal-report check gone, every message is a
# hand-back, so a finished lane would be re-dispatched, and the assertion has
# to notice. The copy loses the real check; the assertion stays whole.
mutant="$tmp/handback-mutant.py"
python3 - "$handback" "$mutant" <<'PY' || exit 1
import sys
src = open(sys.argv[1]).read()
head = "def terminal_report(text, lane, phase):"
start = src.index(head)
end = src.index("\ndef write_atomic", start)
open(sys.argv[2], "w").write(src[:start] + head + "\n    return None\n\n" + src[end:])
PY
if cmp -s "$handback" "$mutant"; then
  echo "the mutation left handback.py unchanged" >&2
  exit 1
fi
if (assert_terminal_report "$mutant") 2>"$tmp/mutant.err"; then
  echo "the terminal assertion passed with the terminal-report check removed" >&2
  exit 1
fi
grep -Fq "a terminal report should print terminal" "$tmp/mutant.err" || {
  echo "the mutant should fail on the terminal verdict, got: $(cat "$tmp/mutant.err")" >&2
  exit 1
}

# A gap in the interim numbers must not let a hand-back overwrite a saved one:
# counting files instead of reading the highest number reused interim-2 here.
hbgap="$tmp/hb-gap-wave"
mkdir -p "$hbgap/reports"
echo sentinel > "$hbgap/reports/issue-7-build-interim-2.json"
hb_run "$hbgap"
expect_status 0 "a hand-back after a numbering gap"
[[ "$out" == "redispatch 3 $hbgap/reports/issue-7-build-interim-3.json" ]] || {
  echo "a hand-back after a gap should take the number past the highest, got: $out" >&2
  exit 1
}
[[ "$(cat "$hbgap/reports/issue-7-build-interim-2.json")" == sentinel ]] || {
  echo "a hand-back overwrote interim-2" >&2
  exit 1
}

# The prose that sends every lane return through the script. Without these the
# script passes every case above while Step 4 still saves prose verbatim as a
# report and Step 5 gates it.
require_text "$skill" "work-wave/scripts/handback.py --wave-dir WAVE_DIR --lane issue-N --phase build --text FILE"
require_text "$skill" "Resume it without asking: continue that lane's own agent with the lane brief's resume line"
require_text "$skill" "Stop the wave on that lane and quote the stderr line, which names every interim report."
require_text "$skill" "Run every returned message through \`handback.py\` as Step 4 does, with \`--phase publish\`"
require_text "$skill" "Run every returned message through \`handback.py\` as Step 4 does, with \`--phase repoll\`"
require_text "$skill" "every report is on disk, written by \`handback.py\`, or the wave stopped on a lane's third hand-back with its interim reports named"
# Question 1 of #460's plan: a hand-back and a malformed report look alike, so
# the old re-prompt rule would have guessed which one a message is.
refute_text "$skill" "re-prompted once with the contract restated"
# The tracked herdr dispatch. issue-393's first hand-back sat on a herdr repair
# prompt sent with nothing to wait on.
require_text "$brief" "--wait --until done --until idle --until blocked --timeout <ms>\` in a background shell call, so its exit wakes you"
require_text "$brief" "A herdr prompt sent without \`--wait\`, or in a foreground call, leaves you nothing to wait on."
require_text "$brief" "## The resume line"
require_text "$brief" "Your last turn ended without the report your brief asks for"
require_text "$skill" "and ends on the line the state earns—or the wave stopped on a lane's third hand-back with its interim reports named."
# F-r1-authz-02: order.py has no release, so a hold taken on a message that
# then saves as a hand-back strands the successors.
require_text "$skill" "Classify each message first: run the same command with \`--check\` added, which writes nothing and prints \`terminal <status>\` or \`handback\`."
require_text "$skill" "so the hold lands before the report does and never lands for a message the script saves as a hand-back."
require_text work-wave/README.md "handback.py"
require_text "$ledger" "| 70 | \`handback.py\` checks \`worktree\`, \`run_dir\`, and \`head\` itself"
require_text "$ledger" "| 68 | Step 4 runs every message a lane returns through \`handback.py\`"
require_text "$ledger" "| 69 | The lane brief names one tracked shape for every herdr prompt a lane sends"

# --- #461: lane policy. Nobody watches a lane, so the wave hands each one a
# ruling policy for the budget and red-team stops, and the orchestrator copies
# every ruling a lane made into facts/wave.md, the file it alone writes. ---

lane_policy=work-wave/scripts/lane-policy.py
require_file "$lane_policy"
[[ -x "$lane_policy" ]] || {
  echo "lane-policy.py is not executable: $lane_policy" >&2
  exit 1
}

lp_run() {
  set +e
  python3 "$lane_policy" "$@" >"$tmp/out" 2>"$tmp/err"
  status=$?
  set -e
  out="$(cat "$tmp/out")"
  err="$(cat "$tmp/err")"
}

# The lane defaults, each applied only where the wave left the flag out.
lp_run flags
expect_status 0 "lane-policy.py flags with no flags"
[[ "$out" == " --auto-budget 4.0 --defer-after 3 --repair-class unowned-write" ]] || {
  echo "lane-policy.py flags with no flags should print the lane defaults, got: '$out'" >&2
  exit 1
}
lp_run flags --repair-class unowned-write --defer-after 5 --auto-budget 6
expect_status 0 "lane-policy.py flags with all three flags"
[[ "$out" == " --auto-budget 6.0 --defer-after 5 --repair-class unowned-write" ]] || {
  echo "lane-policy.py flags should print the wave's flags in fixed order, got: '$out'" >&2
  exit 1
}
lp_run flags --defer-after 7
expect_status 0 "lane-policy.py flags with one flag"
[[ "$out" == " --auto-budget 4.0 --defer-after 7 --repair-class unowned-write" ]] || {
  echo "lane-policy.py flags should default only the flags the wave left out, got: '$out'" >&2
  exit 1
}
for bad in "--auto-budget 0" "--auto-budget nan" "--repair-class lossy" "--defer-after 0"; do
  # shellcheck disable=SC2086
  lp_run flags $bad
  expect_status 3 "lane-policy.py flags $bad"
  expect_line "$err" "lane-policy: ${bad/ /: }" "lane-policy.py flags $bad"
done

# The one place this suite runs work-issue's policy.py: the two scripts re-state
# one set of flag rules, so they have to accept, refuse, and print each value
# alike. The other two flags stay valid so no lane default fills in.
wi_policy=work-issue/scripts/policy.py
require_file "$wi_policy"
lp_compare() {
  local flag="$1" value="$2" lp_status wi_status lp_out wi_out
  local -a args=(--auto-budget 5 --defer-after 2 --repair-class unowned-write)
  case "$flag" in
    --auto-budget) args[1]="$value" ;;
    --defer-after) args[3]="$value" ;;
    --repair-class) args[5]="$value" ;;
  esac
  set +e
  lp_out="$(python3 "$lane_policy" flags "${args[@]}" 2>/dev/null)"
  lp_status=$?
  wi_out="$(python3 "$wi_policy" flags "${args[@]}" 2>/dev/null)"
  wi_status=$?
  set -e
  [[ "$lp_status" == "$wi_status" ]] || {
    echo "$flag $value: lane-policy.py exits $lp_status, policy.py exits $wi_status" >&2
    exit 1
  }
  [[ "$lp_status" != 0 || "$lp_out" == " $wi_out" ]] || {
    echo "$flag $value: lane-policy.py prints '$lp_out', policy.py prints '$wi_out'" >&2
    exit 1
  }
}
for value in 4 4.0 0.5 1e3 0 -1 nan inf 1e400 abc ""; do lp_compare --auto-budget "$value"; done
for value in 1 3 03 0 -1 1.5 abc ""; do lp_compare --defer-after "$value"; done
for value in unowned-write lossy Unowned-Write ""; do lp_compare --repair-class "$value"; done

# facts: two policy.log lines land once each after the existing merge-test
# line, a re-run adds nothing, and nothing else under facts/ changes.
lp_wave="$tmp/lp-wave"
lp_run_dir="$tmp/lp-run/issue-7"
mkdir -p "$lp_wave/facts" "$lp_run_dir"
printf -- '- [wave] merge test 1: green\n' >"$lp_wave/facts/wave.md"
printf -- '- [issue-7] gh needs --repo here — gh pr list\n' >"$lp_wave/facts/issue-7.md"
cp "$lp_wave/facts/issue-7.md" "$tmp/lp-issue-7.before"
cat >"$lp_run_dir/policy.log" <<'LOG'
- [wave] policy: issue-7 budget at step 7: raise 4.0 (--auto-budget 4.0) — build: 30m review: 90m ratio: 3.00 over: yes
- [wave] policy: issue-7 red-team round 2: repair (--repair-class unowned-write) — 1 /tmp/peer/a1.txt
LOG
lp_run facts --run-dir "$lp_run_dir" --wave-dir "$lp_wave"
expect_status 0 "lane-policy.py facts"
[[ "$out" == "facts: 2 appended" ]] || {
  echo "lane-policy.py facts should report two lines appended, got: $out" >&2
  exit 1
}
{ printf -- '- [wave] merge test 1: green\n'; cat "$lp_run_dir/policy.log"; } >"$tmp/lp-wave.want"
cmp -s "$tmp/lp-wave.want" "$lp_wave/facts/wave.md" || {
  echo "facts/wave.md should hold the merge-test line, then both policy lines:" >&2
  cat "$lp_wave/facts/wave.md" >&2
  exit 1
}
lp_run facts --run-dir "$lp_run_dir" --wave-dir "$lp_wave"
expect_status 0 "lane-policy.py facts, run again"
[[ "$out" == "facts: 0 appended" ]] || {
  echo "a second lane-policy.py facts should append nothing, got: $out" >&2
  exit 1
}
cmp -s "$tmp/lp-wave.want" "$lp_wave/facts/wave.md" || {
  echo "a second lane-policy.py facts changed facts/wave.md" >&2
  exit 1
}
lp_run facts --run-dir "$tmp/lp-run/issue-8" --wave-dir "$lp_wave"
expect_status 0 "lane-policy.py facts with no policy.log"
cmp -s "$tmp/lp-wave.want" "$lp_wave/facts/wave.md" || {
  echo "lane-policy.py facts with no policy.log changed facts/wave.md" >&2
  exit 1
}
cmp -s "$tmp/lp-issue-7.before" "$lp_wave/facts/issue-7.md" || {
  echo "lane-policy.py facts changed a lane's own facts file" >&2
  exit 1
}
[[ "$(find "$lp_wave/facts" -type f | wc -l | tr -d ' ')" == "2" ]] || {
  echo "lane-policy.py facts wrote a new file under facts/" >&2
  exit 1
}

# The prose that carries the policy to every lane and its rulings back. Without
# these pins the script passes every case above while no lane is handed a flag.
require_text "$skill" "\`--auto-budget <ratio>\`, \`--defer-after <k>\`, and \`--repair-class <class>\` set the ruling policy every lane's \`work-issue\` invocation carries"
require_text "$skill" "Before the resume probe, run \`work-wave/scripts/lane-policy.py flags\` with whichever of the three the user gave"
require_text "$skill" "with \`--review-loop[=<comment>]\` and the policy \` --auto-budget 4.0 --defer-after 3 --repair-class unowned-write\` added"
require_text "$skill" "work-wave/scripts/lane-policy.py facts --run-dir <run_dir> --wave-dir WAVE_DIR"
require_text "$brief" "- \`{{POLICY}}\` —"
require_text "$brief" "Fifteen substitutions. Fourteen stand for a single value"
require_text work-wave/README.md "and \`lane-policy.py\` copies those lines into the wave's \`facts/wave.md\` as each lane reports"
require_text work-wave/README.md "--auto-budget 4.0 --defer-after 3 --repair-class unowned-write"
require_text "$ledger" "| 71 | Every lane's \`work-issue\` invocation carries \`--auto-budget 4.0 --defer-after 3 --repair-class unowned-write\`"

# --- #480: null head on a refused or failed lane. A Step 0 refusal makes no
# worktree, so its honest report carries a null head and worktree. Read as a
# hand-back, it was resumed twice and stopped the whole wave on the third. ---

# The issue's repro, byte for byte.
printf '%s' '{"lane":"issue-7","phase":"build","status":"refused","worktree":null,"run_dir":"/tmp/x/.git/work-issue/issue-7","head":null,"pr":null,"files_changed":[],"contract_changed":[],"facts":[],"detail":"refused at Step 0","question":"plan fails check-plan"}' >"$tmp/hb480-repro.txt"
# The Falsifier: `status` alone decides, so each variant changes one field.
sed 's/"status":"refused"/"status":"done"/' "$tmp/hb480-repro.txt" >"$tmp/hb480-done.txt"
sed 's/"status":"refused"/"status":"stopped"/' "$tmp/hb480-repro.txt" >"$tmp/hb480-stopped.txt"
sed 's/"status":"refused"/"status":"failed"/; s|"worktree":null|"worktree":"/w/7"|' "$tmp/hb480-repro.txt" >"$tmp/hb480-failed.txt"
sed 's/"detail":"refused at Step 0"/"detail":"done"/' "$tmp/hb480-repro.txt" >"$tmp/hb480-detail.txt"
sed 's/"question":"plan fails check-plan"/"question":""/' "$tmp/hb480-repro.txt" >"$tmp/hb480-question.txt"
# A lane that sends a head meant it to be read, so a short one stays a hand-back.
sed 's/"head":null/"head":"abc"/' "$tmp/hb480-repro.txt" >"$tmp/hb480-shorthead.txt"
python3 - "$fixtures/handback/terminal-build.txt" "$tmp" <<'PY' || exit 1
import json, re, sys
# Null is allowed on a refused head, absence isn't: a truncated report saved as terminal can never be replaced.
for key in ("worktree", "head"):
    cut = json.load(open(f"{sys.argv[2]}/hb480-repro.txt"))
    del cut[key]
    json.dump(cut, open(f"{sys.argv[2]}/hb480-no{key}.txt", "w"))
rep = json.loads(re.search(r"```json\n(.*?)\n```", open(sys.argv[1]).read(), re.S).group(1))
open(f"{sys.argv[2]}/hb480-nofacts.txt", "w").write("```json\n" + json.dumps({k: v for k, v in rep.items() if k != "facts"}) + "\n```\n")
open(f"{sys.argv[2]}/hb480-factsx.txt", "w").write("```json\n" + json.dumps(dict(rep, facts="x")) + "\n```\n")
open(f"{sys.argv[2]}/hb480-deep.txt", "w").write('{"a":' + "[" * 200000 + "]" * 200000 + "}")
PY
for f in done stopped failed detail question shorthead noworktree nohead; do
  cmp -s "$tmp/hb480-repro.txt" "$tmp/hb480-$f.txt" && {
    echo "the #480 $f variant is identical to the repro; its sed missed" >&2
    exit 1
  }
done

# Runs script $1 on text $2 over WAVE_DIR $3, with extra args after.
hb480() {
  local script="$1" text="$2" wd="$3"
  shift 3
  set +e
  python3 "$script" --wave-dir "$wd" --lane issue-7 --phase build --text "$text" "$@" >"$tmp/hb480.out" 2>"$tmp/hb480.err"
  status=$?
  set -e
  out="$(cat "$tmp/hb480.out")"
  err="$(cat "$tmp/hb480.err")"
}

# Returns non-zero on the wrong verdict, so the same case runs against the
# real script and against each mutant below.
hb480_case() {
  local script="$1" name="$2" wd text want check
  wd="$(mktemp -d "$tmp/hb480-$name.XXXXXX")"
  case "$name" in
    repro | failed | detail | question | nofacts)
      text="$tmp/hb480-$name.txt"; want=terminal ;;
    done | stopped | shorthead | factsx | deep | noworktree | nohead)
      text="$tmp/hb480-$name.txt"; want=redispatch ;;
    ro-terminal)
      text="$tmp/hb480-repro.txt"; want=readonly ;;
    ro-handback)
      text="$fixtures/handback/midrun-build.txt"; want=readonly ;;
  esac
  if [[ "$want" == readonly ]]; then
    mkdir -p "$wd/reports"
    chmod 555 "$wd/reports"
    hb480 "$script" "$text" "$wd"
    chmod 755 "$wd/reports"
    local saving="$wd/reports/issue-7-build.json"
    [[ "$name" == ro-handback ]] && saving="$wd/reports/issue-7-build-interim-1.json"
    [[ "$status" == 3 && "$err" == *"$saving"* && "$err" != *Traceback* ]] || {
      echo "#480 $name: a read-only reports/ should exit 3 naming $saving with no traceback, got $status: $err" >&2
      return 1
    }
    return 0
  fi
  hb480 "$script" "$text" "$wd"
  if [[ "$want" == terminal ]]; then
    [[ "$status" == 0 && "$out" == "terminal $wd/reports/issue-7-build.json" ]] || {
      echo "#480 $name should print terminal and exit 0, got $status: $out $err" >&2
      return 1
    }
    if compgen -G "$wd/reports/*interim*" >/dev/null; then
      echo "#480 $name should write no interim file" >&2
      return 1
    fi
    check="terminal $(python3 -c 'import json,re,sys; t=open(sys.argv[1]).read(); m=re.search(r"```json\n(.*?)\n```", t, re.S); print(json.loads(m.group(1) if m else t)["status"])' "$text")"
  else
    [[ "$status" == 0 && "$out" == "redispatch 1 $wd/reports/issue-7-build-interim-1.json" ]] || {
      echo "#480 $name should print redispatch 1 and exit 0, got $status: $out $err" >&2
      return 1
    }
    [[ ! -e "$wd/reports/issue-7-build.json" ]] || {
      echo "#480 $name must not write the terminal report" >&2
      return 1
    }
    check=handback
  fi
  wd="$(mktemp -d "$tmp/hb480-$name-check.XXXXXX")"
  hb480 "$script" "$text" "$wd" --check
  [[ "$status" == 0 && "$out" == "$check" ]] || {
    echo "#480 $name: --check should print '$check' and exit 0, got $status: $out $err" >&2
    return 1
  }
}

hb480_cases="repro failed detail question nofacts done stopped shorthead factsx deep noworktree nohead"
# Root ignores the mode bits, so the read-only cases can't fail as root.
if [[ "$(id -u)" == 0 ]]; then
  echo "work-wave smoke: running as root, skipping the #480 read-only reports/ cases"
else
  hb480_cases="$hb480_cases ro-terminal ro-handback"
fi
for name in $hb480_cases; do
  hb480_case "$handback" "$name" || exit 1
done

# Each mutant reverts one fix and has to fail that fix's case, or the case
# pins nothing.
hb480_mutant() {
  local name="$1" case="$2" from="$3" to="$4" copy="$tmp/hb480-$1.py"
  python3 - "$handback" "$copy" "$from" "$to" <<'PY' || exit 1
import re, sys
src = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(re.sub(sys.argv[3], sys.argv[4], src))
PY
  if cmp -s "$handback" "$copy"; then
    echo "the #480 $name mutant left handback.py unchanged" >&2
    exit 1
  fi
  if hb480_case "$copy" "$case" 2>/dev/null; then
    echo "the #480 $case case passed against the $name mutant" >&2
    exit 1
  fi
}
hb480_mutant null-head repro 'NULL_HEAD = \{"refused", "failed"\}' 'NULL_HEAD = set()'
hb480_mutant null-head-all done 'NULL_HEAD = \{"refused", "failed"\}' 'NULL_HEAD = STATUSES'
hb480_mutant facts nofacts 'report\.get\(k, \[\] if k == "facts" else None\)' 'report.get(k)'
hb480_mutant facts-any factsx 'for k in \("files_changed", "contract_changed", "facts"\):' 'for k in ("files_changed", "contract_changed"):'
hb480_mutant recursion deep 'except \(ValueError, RecursionError\):' 'except ValueError:'
hb480_mutant presence nohead '\n *if "worktree" not in report or "head" not in report:\n *return None' ''
if [[ "$(id -u)" != 0 ]]; then
  hb480_mutant oserror ro-terminal 'except OSError as e:(\n\s+print\(f"handback: cannot save)' 'except ZeroDivisionError as e:\1'
  hb480_mutant oserror ro-handback 'except OSError as e:(\n\s+print\(f"handback: cannot save)' 'except ZeroDivisionError as e:\1'
fi

# Prose pins for the same rule. The head and worktree lines sit in both report
# blocks of the brief, so each is counted twice.
require_text "$skill" "- Exit 3 — a usage error, an unreadable FILE, a terminal report already on disk that the script refused to overwrite, or a report or hand-back it could not save."
require_text "$brief" "null only when \`status\` is \`refused\` or \`failed\` and you have none"
require_text "$brief" "absolute path, or null when \`status\` is \`refused\` or \`failed\` and work-issue made none"
for want in 'null only when `status` is `refused` or `failed` and you have none' 'absolute path, or null when `status` is `refused` or `failed` and work-issue made none'; do
  if [[ "$(grep -cF "$want" "$brief")" != 2 ]]; then
    echo "$brief must carry '$want' in both report blocks" >&2
    exit 1
  fi
done
require_text "$ledger" "| 72 | A \`refused\` or \`failed\` report may carry a null \`head\`"
# Rows 16 and 70 both carry the clause; a bare grep -Fq passes on either alone.
if [[ "$(grep -cF "(except as row 72 allows)" "$ledger")" != 2 ]]; then
  echo "$ledger must carry '(except as row 72 allows)' in rows 16 and 70" >&2
  exit 1
fi

echo "work-wave smoke: OK"
