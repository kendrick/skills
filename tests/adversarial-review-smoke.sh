#!/usr/bin/env bash
# Pin the adversarial-review skill's load-bearing behavior. Many of these are
# refutes: the mechanisms this design explicitly cut are all reasonable-sounding
# ideas, and a well-meaning edit is exactly how they come back.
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

require_file adversarial-review/SKILL.md
require_file adversarial-review/README.md
require_file adversarial-review/references/trigger-table.md
require_file adversarial-review/references/finder-prompt.md
require_file adversarial-review/references/verifier-prompt.md
require_file adversarial-review/assets/scope.schema.json
require_file adversarial-review/assets/finding.schema.json
require_file adversarial-review/assets/event.schema.json
require_file adversarial-review/scripts/check-territories.py
require_file adversarial-review/scripts/ledger.py
require_file adversarial-review/scripts/match-triggers.py
require_file _maintenance/adversarial-review/RATIONALE.md
require_file _maintenance/adversarial-review/EVALS.md
require_file tests/fixtures/adversarial-review/scope-good.json
require_file tests/fixtures/adversarial-review/scope-overlap.json
require_file tests/fixtures/adversarial-review/scope-glob.json
require_file tests/fixtures/adversarial-review/scope-backtick.json

[[ "$(find adversarial-review -maxdepth 1 -type f | wc -l | tr -d ' ')" == "2" ]] || {
  echo "adversarial-review/ must ship only SKILL.md and README.md at top level" >&2
  exit 1
}

# Frontmatter. Model-invocation is load-bearing: `work-issue` invokes this
# skill at its Step 4, and a user-invoked skill has its description stripped
# from siblings as well as from the agent, so the Skill tool refuses that call
# (#124, RATIONALE row 34). The misfire guard the flag used to carry now sits
# at Step 2's question, pinned below.
require_text adversarial-review/SKILL.md "name: adversarial-review"
# The flag coming back would surface as a refused call in the middle of an
# unattended run, which nobody would read as a bug. Refuted on the bare key so
# `: false` fails here as loudly as `: true`.
refute_text adversarial-review/SKILL.md "disable-model-invocation"
# A description telling the agent to wait for the user is one a sibling's call
# can never satisfy, so the agent would refuse that call in prose.
refute_text adversarial-review/SKILL.md "Use ONLY when the user explicitly invokes adversarial-review."
require_text adversarial-review/SKILL.md "use code-review"
require_text adversarial-review/SKILL.md "use security-review"
require_text adversarial-review/SKILL.md "use grilling"

# A description that summarizes the workflow becomes a shortcut the model takes
# instead of reading the body, which is how a multi-stage skill collapses.
refute_text adversarial-review/SKILL.md "description: \"Step 1"

# Preflight. Each of these failed in front of the user by design; discovering
# any of them inside six parallel subagents costs six times as much.
require_text adversarial-review/SKILL.md "git rev-parse --verify"
require_text adversarial-review/SKILL.md "When it is absent, ask."
require_text adversarial-review/SKILL.md "git merge-base"
require_text adversarial-review/SKILL.md "commit or stash first"
require_text adversarial-review/SKILL.md "git rev-parse --git-path info/exclude"

# `.git` is a file, not a directory, inside a linked worktree, so a hardcoded
# `.git/info/exclude` path silently doesn't exist there and the append fails.
refute_text adversarial-review/SKILL.md ".git/info/exclude"

# Territories: literal paths, disjointness enforced by script, hard stop on
# overlap. The overlap check is what the verification gate stands on.
require_text adversarial-review/SKILL.md "check-territories.py validate"
require_text adversarial-review/SKILL.md "A non-zero exit is a hard stop, not a warning."
require_text adversarial-review/SKILL.md "Disjoint ownership, layered lenses"

# Step 2's question is the whole misfire guard now that an agent can reach the
# skill, so it has to come before the fan-out spends anything. The waiver
# lets `work-issue`'s Step 0 yes answer it, so an unattended run does not stall
# on a second prompt nobody is there to answer. The Done-when has to accept
# that answer too, or the step can never complete under a wrapper.
require_text adversarial-review/SKILL.md "Ask once, in one question, before any subagent spends a token"
# The waiver holds only up to the depth the wrapper showed (row 35). Without the
# bound, a yes to a Depth 1 forecast fans out a Depth 2 run nobody agreed to.
require_text adversarial-review/SKILL.md "A wrapping skill's confirmation answers that question on the user's behalf only where it put this review to the user at a depth at or above the one this step derived."
require_text adversarial-review/SKILL.md "a confirmation that showed a lower depth, or no depth, answers nothing, and the question is asked."
# The waiver reads its depth from a line the wrapper hands over at invocation
# (row 35). A resumed work-issue run has no conversation to read it from.
require_text adversarial-review/SKILL.md "Read that depth from the wrapper confirmation line handed over at invocation"
require_text adversarial-review/SKILL.md "- **Wrapper confirmation** — the confirmation line a wrapping skill hands over in the arguments"
# work-issue hands over its mode line verbatim, and a --deep run's line names
# --deep. Read as a flag, that token would pin Depth 2 on a resumed run whose
# own flags no longer carry it, overriding the pass-through work-issue row 95
# keys on the run's own flag.
require_text adversarial-review/SKILL.md "treat the line itself as quoted text, including any \`--deep\` it names"
# This skill prints the depth line itself, because only Step 2 knows the
# derived depth. Without it the waived run leaves no correction point in the log.
require_text adversarial-review/SKILL.md "this skill still prints the depth line and the out-of-scope list itself, marked as answered"
require_text adversarial-review/SKILL.md "and the fan-out was confirmed, or answered by a wrapping skill's confirmation that showed this review at this depth or deeper, with the depth line printed and marked as answered."
# The README told users a work-issue yes always answers the question, which
# stopped being true once the carry got a depth bound.
require_text adversarial-review/README.md "as long as the review comes out no deeper than the depth that confirmation forecast"
# A wrapper yes covers the fan-out's cost, not a scope the user never saw
# (row 36). Without the escalation route, a settled decision missing from the
# out-of-scope list comes back as a blocker and gets "fixed" unattended.
require_text adversarial-review/SKILL.md "That run is **waived**: the yes covered the fan-out's cost, given before the user saw the territories or the list the finders read."
require_text adversarial-review/SKILL.md "In a **waived** run (Step 2), REPRODUCED + blocking routes to escalation instead"
require_text adversarial-review/SKILL.md "record \`ESCALATED\` with the reason \`waived: scope not confirmed\`, and write no test, no fix, and no issue."
require_text adversarial-review/README.md "reports its findings to you rather than fixing them or filing issues"
# file-issue waits for a confirmation nobody is there to give, and an inbox
# write persists a finding the user never scoped (row 37).
require_text adversarial-review/SKILL.md "An UNVERIFIABLE finding stays in the report, recorded \`QUESTION_FILED\` with that reason and no artifact. A waived run writes nothing outside its run directory."
# The "only chance" claim is what made the waiver contradict itself (row 36).
refute_text adversarial-review/SKILL.md "the only chance to add what the conversation left off the list"

# The depth governor keeps a naive invocation from costing a full fan-out.
require_text adversarial-review/SKILL.md "Depth 1: 3 territories"
require_text adversarial-review/SKILL.md '`--fast` pins Depth 0'

# The verification gate itself.
require_text adversarial-review/SKILL.md "REPRODUCED"
require_text adversarial-review/SKILL.md "NOT_REPRODUCED"
require_text adversarial-review/SKILL.md "UNVERIFIABLE"
require_text adversarial-review/SKILL.md "Only REPRODUCED can block."
require_text adversarial-review/SKILL.md "zero UNVERIFIED"
require_text adversarial-review/SKILL.md "never the finder's reasoning"

# Disposition routing, including the rule that makes findings survive their own
# fixes.
require_text adversarial-review/SKILL.md "before** writing the fix"
require_text adversarial-review/SKILL.md "file-issue"
# The round loop ends on reproduced blockers, not on reproduced findings of
# any severity (row 40): advisories alone kept cambium #23/#26 looping.
require_text adversarial-review/SKILL.md "zero REPRODUCED findings whose \`claimed_severity\` is \`blocking\`"
require_text adversarial-review/SKILL.md "ledger.py state --ledger RUN_DIR/ledger.jsonl --round N"
require_text adversarial-review/SKILL.md "printed \`loop: stop\` for the newest round"
refute_text adversarial-review/SKILL.md "zero REPRODUCED findings in the territories it re-reviewed"
# A reproduced advisory is listed by default and filed only on request (row
# 39). The refute pins the old default row, which filed one issue per finding.
require_text adversarial-review/SKILL.md "| REPRODUCED + advisory | List it: record \`LISTED\`"
require_text adversarial-review/SKILL.md "Under \`--file-advisories\`, hand it to the \`file-issue\` skill instead"
require_text adversarial-review/SKILL.md "every \`LISTED\` finding appears in the listed section with its repro command"
require_text adversarial-review/assets/event.schema.json '"LISTED"'
refute_text adversarial-review/SKILL.md "| REPRODUCED + advisory | Hand to the \`file-issue\` skill"
# A reproduced blocker routes on reachability and failure mode as well as
# claimed_severity (#160, RATIONALE row 46): a reachable one takes a failing
# test, a loud one outside normal use is listed, a silent one escalates. The
# rows must say what ledger.py enforces, so each is pinned, and the old
# severity-only row is refuted so it can't come back beside them.
require_text adversarial-review/SKILL.md "| REPRODUCED + blocking + \`normal_use\` or \`unknown\` | Write a failing test from the repro command"
require_text adversarial-review/SKILL.md "| REPRODUCED + blocking + \`specific_environment\` or \`hand_edited_input\` + \`loud\` | List it: record \`LISTED\` with a \`--reason\` naming its reachability"
require_text adversarial-review/SKILL.md "| REPRODUCED + blocking + \`specific_environment\` or \`hand_edited_input\` + \`silent\` | Escalate it: name the finding in \`RUN_DIR/escalation.md\`"
refute_text adversarial-review/SKILL.md "| REPRODUCED + blocking | Write a failing test"
require_text adversarial-review/SKILL.md "REPRODUCED + blocking routes to escalation instead, whatever its reachability"
# Step 4 imports the finder's file whole, so all three routing fields reach the
# ledger as the finder bound them; the step has to keep saying so.
require_text adversarial-review/SKILL.md "\`claimed_severity\`, \`reachability\`, and \`failure_mode\` land exactly as the finder wrote them"
# Step 7 counts reachable blockers alone, matching ledger.py state; Step 8
# puts silent findings first, since a silent defect reads as a working run.
require_text adversarial-review/SKILL.md "and whose \`reachability\` is \`normal_use\` or \`unknown\`, in the territories it re-reviewed"
require_text adversarial-review/SKILL.md "grouped by \`failure_mode\` with \`silent\` first"
require_text adversarial-review/SKILL.md "within each territory every \`silent\` finding comes before every \`loud\` one"
require_text adversarial-review/SKILL.md "fixed behind a failing test, listed with its reachability, or named in the escalation"
require_text adversarial-review/references/finder-prompt.md "\`unknown\`: you cannot say. It routes exactly as \`normal_use\` does"
require_text adversarial-review/references/finder-prompt.md "\`specific_environment\` + \`silent\`, because only a machine with ugrep"
require_text adversarial-review/references/finder-prompt.md "\`hand_edited_input\` + \`loud\`, because no script writes an event above its finding"
require_text adversarial-review/references/finder-prompt.md '"failure_mode": "silent"'
require_text adversarial-review/README.md "until a round reproduces no blocker a normal run can reach"
require_text adversarial-review/README.md "If it fails silently, the review escalates it to you"
require_text _maintenance/adversarial-review/EVALS.md "| 16 | Reachability calibration |"
# The verifier never derives reachability or failure mode (Deliberately Not
# Built): the finder binds both before verification, and a verifier that
# re-derived them would reopen the routing at the point it has to stay fixed.
refute_text adversarial-review/references/verifier-prompt.md "reachability"
refute_text adversarial-review/assets/event.schema.json "reachability"
require_text adversarial-review/SKILL.md "inbox-to-memory"

# The round loop's rationale is load-bearing, not decoration: it is the whole
# reason the loop exists past round 1.
require_text adversarial-review/SKILL.md "introduced while fixing"
require_text adversarial-review/SKILL.md "check-territories.py intersect"
# Step 7 filters exclusions in the script. The grep stage it replaced printed
# nothing under ugrep for an empty excluded.txt (RATIONALE row 38).
require_text adversarial-review/SKILL.md "--exclude RUN_DIR/excluded.txt"
require_text adversarial-review/SKILL.md "write the \`excluded\` entries to \`RUN_DIR/excluded.txt\`"
refute_text adversarial-review/SKILL.md "grep -vFf"
require_text adversarial-review/SKILL.md "escalation.md"

# Per-territory verdicts and the calibration signal that deliberately does not
# re-trigger a round.
require_text adversarial-review/SKILL.md "no single cross-territory verdict"
require_text adversarial-review/SKILL.md "calibration:"

# The representation row and the renumber it forced. The depth condition is the
# renumber's one live consequence, and it names `general` rather than a row
# number because the number moves: left at 6 it would have fired Depth 0 on a
# diff whose only substantive hit is the new row, and any literal breaks again on
# the next insertion.
require_text adversarial-review/references/trigger-table.md "| 6 | representation |"
require_text adversarial-review/references/trigger-table.md "| 7 | general |"
require_text adversarial-review/references/trigger-table.md "| general alone | haiku |"
refute_text adversarial-review/references/trigger-table.md "tests alone"
require_text adversarial-review/references/trigger-table.md "An assertion that recomputes the implementation rather than observing the result."
require_text adversarial-review/references/trigger-table.md "A unit suffix matches against the number in front of it"
# The rule that keeps `round(` and `.query(` from reading as regex syntax
# (#114); the per-signal guard below holds the script to it.
require_text adversarial-review/references/trigger-table.md "A signal's punctuation is literal"
# Step 2 matches through the script, which reads the table's own signals
# (RATIONALE row 41). The recipe it replaced, rebuilt by hand each run, exits 2
# on the `round(` signal (#114), so the refutes pin that recipe's sentence and
# the outline that sent a reader to build it.
require_text adversarial-review/SKILL.md "adversarial-review/scripts/match-triggers.py derive <merge_base_sha> --exclude RUN_DIR/excluded.txt"
require_text adversarial-review/references/trigger-table.md "implements these rules"
# #406 (RATIONALE row 56): derive is a subcommand, not its own script. A
# sibling would reach the matcher through importlib and could drift from `rows`.
refute_text adversarial-review/README.md "derive-scope.py"
[ ! -e adversarial-review/scripts/derive-scope.py ] || {
  echo "derive-scope.py must not exist: derive lives in match-triggers.py" >&2
  exit 1
}
require_text adversarial-review/references/trigger-table.md "adversarial-review/scripts/match-triggers.py derive <merge_base_sha>"
# #406's four settled answers, stated where a reader derives from them. The
# script's smoke cases pin the behavior; these pin that the prose says so.
require_text adversarial-review/SKILL.md "more than 40 entries in \`changed_files\` after exclusions"
require_text adversarial-review/SKILL.md "rows 1 to 3 (\`money\`, \`authz\`, \`state\`)"
require_text adversarial-review/SKILL.md "reads the rows top-down"
require_text adversarial-review/references/trigger-table.md "merge the territory with the highest row number into the remaining territory with the next-lower row number"
require_text adversarial-review/references/trigger-table.md "\`classes\` holds trigger-table row names"
refute_text adversarial-review/references/trigger-table.md "In practice, \`grep -Ei"
refute_text adversarial-review/references/trigger-table.md "Grep the file's hunks"
refute_text adversarial-review/SKILL.md "grep each changed file's hunks"
# A prose or path skip inside the shared matcher would move every run's
# territories to fix one caller's false positives; the caller reads `lines`
# instead (Deliberately Not Built, row 48).
refute_text adversarial-review/scripts/match-triggers.py 'endswith(".md"'
require_text adversarial-review/SKILL.md 'no row above `general` matched'
refute_text adversarial-review/SKILL.md "no row above 6 matched"
refute_text adversarial-review/SKILL.md "no row above 7 matched"

# Method independence. Authorship independence alone cleared a real defect four
# rounds running, because the reproduction used the implementation's own method.
require_text adversarial-review/SKILL.md "recomputes the implementation proves the code equals itself"
require_text adversarial-review/SKILL.md "lands UNVERIFIABLE naming the method"

# The frontmatter description is the one line a person reads to learn what the
# gate is, and the one a sibling skill reads before invoking it. It shipped
# naming authorship independence alone, which row 27 quotes as the defect.
# "and by" keeps this pin off the body's own phrasing in its opening paragraph.
require_text adversarial-review/SKILL.md "and by a route the code does not take"
refute_text adversarial-review/SKILL.md "did not author it before it can block"

# The README states the same rule for a human reader. Pinned because this repo's
# documents describe each other, so the README can drift away from a SKILL.md
# that still carries the rule, and a reader trusting the README learns the old
# gate.
require_text adversarial-review/README.md "reach the value some other way than the code does"
require_text adversarial-review/references/verifier-prompt.md "measure where the value is consumed"
require_text adversarial-review/references/verifier-prompt.md "no route to the quantity except the one the code itself"
require_text adversarial-review/references/finder-prompt.md "agrees with it by construction"

# A finder with no independent route still fills `proposed_repro`: the schema
# makes it required, and a findings file that fails the contract marks the
# territory failed, so the finding would surface as UNREVIEWED rather than the
# UNVERIFIABLE the rule intends.
require_text adversarial-review/references/finder-prompt.md "finding carries a command, this one included."
refute_text adversarial-review/references/finder-prompt.md "instead of proposing a command"

# Scenario 15 grades the sixth plant, which has an independent route. Accepting
# UNVERIFIABLE there would pass the eval on the one verdict Step 5 forbids when
# a route exists.
require_text _maintenance/adversarial-review/EVALS.md "stopped short of the route that was there"

# Reference contracts.
require_text adversarial-review/references/finder-prompt.md "Verify against code."
require_text adversarial-review/references/finder-prompt.md "quoted_evidence"
require_text adversarial-review/references/finder-prompt.md "must not be run by this repo's own auditor or checker agents"
require_text adversarial-review/references/verifier-prompt.md "REPRODUCED is the verdict you failed to avoid"
require_text adversarial-review/references/verifier-prompt.md "read-only"
require_text adversarial-review/references/verifier-prompt.md "unsafe repro"
require_text adversarial-review/references/verifier-prompt.md "observed_output"
require_text adversarial-review/references/trigger-table.md "First-match by table order is the whole determinism mechanism"

# Provenance on the vendored predicate. Losing this line is how a local edit
# silently forks from the upstream that owns the semantics.
require_text adversarial-review/scripts/check-territories.py "Vendored verbatim from agent-guild"
require_text adversarial-review/scripts/check-territories.py "Upstream is authoritative"

# --- The cut features. Each sounds reasonable; each was refused for a reason
# recorded in the RATIONALE ledger. ---

# Finder quotas manufacture findings and never terminate in a multi-round loop.
refute_text adversarial-review/references/finder-prompt.md "must find at least"
refute_text adversarial-review/references/finder-prompt.md "at least one issue"

# Personas were replaced by suspicion classes. Their checklists were mined; the
# identities were not kept.
refute_text adversarial-review/references/finder-prompt.md "You are a"
refute_text adversarial-review/SKILL.md "persona"

# Severity promotion on agreement is meaningless once territories are disjoint.
refute_text adversarial-review/SKILL.md "severity is upgraded"
refute_text adversarial-review/SKILL.md "agree on a finding"

# Globs own nothing; the vendored predicate rejects them outright.
refute_text adversarial-review/SKILL.md "glob"

# A finder that writes a verdict paragraph reintroduces the parsing gap the
# JSON-only contract closes.
refute_text adversarial-review/references/finder-prompt.md "verdict"

# The rule gates which verdict a verifier may record. A field holding the
# verifier's own account of its independence has nothing checking that account.
refute_text adversarial-review/assets/event.schema.json "independent_route"

# A reserved token in `proposed_repro` would say what the claim already says,
# and split the field into two types for every later reader of the ledger.
refute_text adversarial-review/references/finder-prompt.md "NO_INDEPENDENT_ROUTE"
refute_text adversarial-review/assets/finding.schema.json "NO_INDEPENDENT_ROUTE"

require_text _maintenance/adversarial-review/RATIONALE.md "## Decision Ledger"
require_text _maintenance/adversarial-review/RATIONALE.md "## Deliberately Not Built"
require_text _maintenance/adversarial-review/RATIONALE.md "## Known Limitations"
# The root README carries this skill's own install flag, in the map
# table's third column. The command form around it is pinned once, in
# repo-docs-smoke.sh, so this does not re-pin it twelve times.
require_text README.md "--skill adversarial-review"

# --- Functional checks. Cheap, deterministic, no subagents. ---

fixtures=tests/fixtures/adversarial-review
territories=adversarial-review/scripts/check-territories.py
ledger_py=adversarial-review/scripts/ledger.py

python3 "$territories" validate "$fixtures/scope-good.json" >/dev/null || {
  echo "scope-good.json should validate" >&2
  exit 1
}

overlap_err="$(python3 "$territories" validate "$fixtures/scope-overlap.json" 2>&1 >/dev/null || true)"
grep -Fq "overlap:" <<<"$overlap_err" || {
  echo "overlapping territories must be reported as an overlap: $overlap_err" >&2
  exit 1
}

glob_err="$(python3 "$territories" validate "$fixtures/scope-glob.json" 2>&1 >/dev/null || true)"
grep -Fq "glob character" <<<"$glob_err" || {
  echo "a glob entry must be rejected: $glob_err" >&2
  exit 1
}

# A decorated entry (backtick or markdown link) is refused outright, never
# stripped: the bare spelling has to be what a peer task can also write, or
# R13's overlap check silently answers "no overlap" for the same file (#232).
backtick_err="$(python3 "$territories" validate "$fixtures/scope-backtick.json" 2>&1 >/dev/null || true)"
grep -Fq "backtick; write the path bare, without markdown decoration" <<<"$backtick_err" || {
  echo "a backticked entry must be rejected: $backtick_err" >&2
  exit 1
}

# An empty intersection is how the round loop terminates, so it must exit 0 with
# no output rather than being an error.
intersect_out="$(printf 'src/billing/tax.py\n' | python3 "$territories" intersect "$fixtures/scope-good.json")"
[[ "$intersect_out" == "money" ]] || {
  echo "fix diff in src/billing/ should intersect the money territory, got: $intersect_out" >&2
  exit 1
}

# A fix touching a path nobody owns is a blind spot, and must stop rather than
# be skipped.
printf 'README.md\n' | python3 "$territories" intersect "$fixtures/scope-good.json" >/dev/null 2>&1 && {
  echo "an unowned path in the fix diff must exit non-zero" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
L="$tmp/ledger.jsonl"

python3 "$ledger_py" append-finding --ledger "$L" \
  --id F-r1-money-01 --round 1 --territory money --file src/billing/invoice.py \
  --quoted-evidence 'total += round(x, 2)' --claim 'rounds per line' \
  --proposed-fix 'round once at the end' --proposed-repro 'pytest -k rounding' \
  --reachability normal_use --failure-mode loud --claimed-severity blocking >/dev/null

# A fresh finding is UNVERIFIED because no event has landed, not because a field
# says so. That is what keeps the ledger append-only.
python3 "$ledger_py" state --ledger "$L" | grep -Fq "UNVERIFIED" || {
  echo "a finding with no events must derive as UNVERIFIED" >&2
  exit 1
}

python3 "$ledger_py" append-event --ledger "$L" --finding-id F-nope \
  --disposition CLOSED --actor smoke >/dev/null 2>&1 && {
  echo "an event for an unknown finding must be refused" >&2
  exit 1
}

# The evidence rule: a REPRODUCED verdict with nothing behind it is the exact
# artifact this skill exists to refuse.
python3 "$ledger_py" append-event --ledger "$L" --finding-id F-r1-money-01 \
  --disposition REPRODUCED --actor verifier-r1-money \
  --repro-command 'pytest -k rounding' >/dev/null 2>&1 && {
  echo "REPRODUCED without observed output must be refused" >&2
  exit 1
}

python3 "$ledger_py" append-event --ledger "$L" --finding-id F-r1-money-01 \
  --disposition REPRODUCED --actor verifier-r1-money \
  --repro-command 'pytest -k rounding' --observed-output 'assert 10.01 == 10.00' >/dev/null

python3 "$ledger_py" state --ledger "$L" | grep -Fq "REPRODUCED" || {
  echo "state must derive REPRODUCED from the appended event" >&2
  exit 1
}

python3 "$ledger_py" validate --ledger "$L" >/dev/null || {
  echo "ledger round-trip must validate" >&2
  exit 1
}

# Step 6 lists a reproduced advisory as LISTED instead of filing an issue for
# it (#152, RATIONALE row 39). LISTED carries a reason and no artifact, and it
# is valid only on an advisory: a blocker recorded LISTED would skip the
# failing test and the fix without anything noticing.
listed_ledger() {
  local out="$1" blocker_outcome="$2"
  : >"$out"
  python3 "$ledger_py" append-finding --ledger "$out" \
    --id F-r1-money-01 --round 1 --territory money --file src/billing/invoice.py \
    --quoted-evidence 'total += round(x, 2)' --claim 'rounds per line' \
    --proposed-fix 'round once at the end' --proposed-repro 'pytest -k rounding' \
    --reachability normal_use --failure-mode loud --claimed-severity blocking >/dev/null
  python3 "$ledger_py" append-finding --ledger "$out" \
    --id F-r1-money-02 --round 1 --territory money --file src/billing/tax.py \
    --quoted-evidence 'rate = 0.2' --claim 'magic number' \
    --proposed-fix 'name the constant' --proposed-repro 'grep -n 0.2 src/billing/tax.py' \
    --reachability normal_use --failure-mode loud --claimed-severity advisory >/dev/null
  local id
  for id in F-r1-money-01 F-r1-money-02; do
    python3 "$ledger_py" append-event --ledger "$out" --finding-id "$id" \
      --disposition REPRODUCED --actor verifier-r1-money \
      --repro-command 'pytest -k rounding' --observed-output 'assert 10.01 == 10.00' >/dev/null
  done
  # Written as raw lines so the validate check below meets the ledger a
  # hand-edited or older-script ledger could hold, not only what append-event
  # lets through.
  printf '%s\n' \
    "{\"record\": \"event\", \"finding_id\": \"F-r1-money-01\", \"disposition\": \"$blocker_outcome\", \"actor\": \"orchestrator\", \"repro_command\": null, \"observed_output\": null, \"counter_evidence\": null, \"reason\": \"listed in PR Left Out\", \"artifact\": \"tests/test_rounding.py\", \"at\": \"2026-09-24T00:00:00Z\"}" \
    '{"record": "event", "finding_id": "F-r1-money-02", "disposition": "LISTED", "actor": "orchestrator", "repro_command": null, "observed_output": null, "counter_evidence": null, "reason": "listed in PR Left Out", "artifact": null, "at": "2026-09-24T00:00:00Z"}' \
    >>"$out"
}
listed_ledger "$tmp/listed-ok.jsonl" TEST_WRITTEN
listed_ok_out="$(python3 "$ledger_py" validate --ledger "$tmp/listed-ok.jsonl" 2>&1)" || {
  echo "an advisory LISTED beside a blocker TEST_WRITTEN must validate: $listed_ok_out" >&2
  exit 1
}
# validate holds a LISTED line to the same reason rule append-event does, so
# a hand-edited ledger can't carry a listing nobody explained.
cp "$tmp/listed-ok.jsonl" "$tmp/listed-noreason.jsonl"
printf '%s\n' '{"record": "event", "finding_id": "F-r1-money-02", "disposition": "LISTED", "actor": "orchestrator", "repro_command": null, "observed_output": null, "counter_evidence": null, "reason": null, "artifact": null, "at": "2026-09-24T00:00:01Z"}' >>"$tmp/listed-noreason.jsonl"
noreason_out="$(python3 "$ledger_py" validate --ledger "$tmp/listed-noreason.jsonl" 2>&1)" && {
  echo "validate must refuse a LISTED event with no reason" >&2
  exit 1
}
grep -Fq "LISTED requires reason" <<<"$noreason_out" || {
  echo "validate's refusal must name LISTED and its reason, got: $noreason_out" >&2
  exit 1
}
# An event placed ahead of its finding still meets the severity rule: a
# hand-edited ledger with the LISTED line first once validated clean.
{
  printf '%s\n' '{"record": "event", "finding_id": "F-r1-money-01", "disposition": "LISTED", "actor": "orchestrator", "repro_command": null, "observed_output": null, "counter_evidence": null, "reason": "listed in PR Left Out", "artifact": null, "at": "2026-09-24T00:00:00Z"}'
  head -1 "$tmp/listed-ok.jsonl"
} >"$tmp/listed-forward.jsonl"
forward_out="$(python3 "$ledger_py" validate --ledger "$tmp/listed-forward.jsonl" 2>&1)" && {
  echo "validate must refuse a LISTED event on a blocker even when the event precedes the finding" >&2
  exit 1
}
grep -Fq "LISTED is valid only on an advisory finding" <<<"$forward_out" || {
  echo "the forward-reference refusal must name LISTED's severity rule, got: $forward_out" >&2
  exit 1
}
# An event naming no finding anywhere in the ledger fails validate. derive()
# drops such an event, so a hand-edited LISTED line for a missing finding
# would vanish from the report while the ledger still read as valid.
printf '%s\n' '{"record": "event", "finding_id": "F-missing", "disposition": "LISTED", "actor": "orchestrator", "repro_command": null, "observed_output": null, "counter_evidence": null, "reason": "listed in PR Left Out", "artifact": null, "at": "2026-09-24T00:00:00Z"}' >"$tmp/listed-orphan.jsonl"
orphan_out="$(python3 "$ledger_py" validate --ledger "$tmp/listed-orphan.jsonl" 2>&1)" && {
  echo "validate must refuse an event whose finding is absent" >&2
  exit 1
}
grep -Fq "unknown finding_id F-missing" <<<"$orphan_out" || {
  echo "the orphan-event refusal must name the missing finding, got: $orphan_out" >&2
  exit 1
}
# An event above its finding fails validate even when every other rule
# holds: derive() folds in file order and drops it, so an advisory's LISTED
# line placed first would vanish from state while validate said OK.
{
  printf '%s\n' '{"record": "event", "finding_id": "F-r1-money-02", "disposition": "LISTED", "actor": "orchestrator", "repro_command": null, "observed_output": null, "counter_evidence": null, "reason": "listed in PR Left Out", "artifact": null, "at": "2026-09-24T00:00:00Z"}'
  sed -n 2p "$tmp/listed-ok.jsonl"
} >"$tmp/listed-forward-advisory.jsonl"
fwd_adv_out="$(python3 "$ledger_py" validate --ledger "$tmp/listed-forward-advisory.jsonl" 2>&1)" && {
  echo "validate must refuse an event that precedes its finding, got OK: $fwd_adv_out" >&2
  exit 1
}
grep -Fq "precedes its finding F-r1-money-02" <<<"$fwd_adv_out" || {
  echo "the forward-event refusal must name the finding, got: $fwd_adv_out" >&2
  exit 1
}
listed_ledger "$tmp/listed-blocker.jsonl" LISTED
listed_bad_out="$(python3 "$ledger_py" validate --ledger "$tmp/listed-blocker.jsonl" 2>&1)" && {
  echo "a blocking finding recorded LISTED must fail validate" >&2
  exit 1
}
grep -Fq "LISTED is valid only on an advisory finding" <<<"$listed_bad_out" || {
  echo "validate must name LISTED's severity rule for a blocker recorded LISTED, got: $listed_bad_out" >&2
  exit 1
}
listed_append_err="$(python3 "$ledger_py" append-event --ledger "$tmp/listed-ok.jsonl" \
  --finding-id F-r1-money-02 --disposition LISTED --actor orchestrator 2>&1)" && {
  echo "LISTED with no --reason must be refused" >&2
  exit 1
}
grep -Fq "LISTED requires --reason" <<<"$listed_append_err" || {
  echo "the refusal must name LISTED and --reason, got: $listed_append_err" >&2
  exit 1
}
python3 "$ledger_py" append-event --ledger "$tmp/listed-ok.jsonl" \
  --finding-id F-r1-money-02 --disposition LISTED --actor orchestrator \
  --reason "listed in PR Left Out" >/dev/null || {
  echo "LISTED with --reason on an advisory must append" >&2
  exit 1
}
listed_blocker_err="$(python3 "$ledger_py" append-event --ledger "$tmp/listed-ok.jsonl" \
  --finding-id F-r1-money-01 --disposition LISTED --actor orchestrator \
  --reason "listed in PR Left Out" 2>&1)" && {
  echo "append-event must refuse LISTED on a blocking finding" >&2
  exit 1
}
grep -Fq "LISTED is valid only on an advisory finding" <<<"$listed_blocker_err" || {
  echo "append-event's refusal must name LISTED's severity rule, got: $listed_blocker_err" >&2
  exit 1
}

# Step 7's termination rule, decided by ledger.py itself (#151, row 40): a
# round whose reproduced findings are all advisory ends the loop, and one
# reproduced blocker in that round continues it. Ending only on zero
# reproduced findings of any severity, the rule this replaced, continues on
# the first fixture, which is how the loops around cambium #23/#26 ran 7 repair cycles per lane.
round_ledger() {
  local out="$1" second_severity="$2"
  : >"$out"
  # A round-1 blocker that round 2 exists to follow up. It must not count
  # toward round 2's decision.
  python3 "$ledger_py" append-finding --ledger "$out" \
    --id F-r1-money-01 --round 1 --territory money --file src/billing/invoice.py \
    --quoted-evidence 'total += round(x, 2)' --claim 'rounds per line' \
    --proposed-fix 'round once at the end' --proposed-repro 'pytest -k rounding' \
    --reachability normal_use --failure-mode loud --claimed-severity blocking >/dev/null
  python3 "$ledger_py" append-finding --ledger "$out" \
    --id F-r2-money-01 --round 2 --territory money --file src/billing/invoice.py \
    --quoted-evidence 'ROUNDING = 2' --claim 'constant lacks a comment' \
    --proposed-fix 'say why 2' --proposed-repro 'grep -n ROUNDING src/billing/invoice.py' \
    --reachability normal_use --failure-mode loud --claimed-severity advisory >/dev/null
  python3 "$ledger_py" append-finding --ledger "$out" \
    --id F-r2-money-02 --round 2 --territory money --file tests/test_invoice.py \
    --quoted-evidence 'assert total' --claim 'test asserts truthiness only' \
    --proposed-fix 'assert the value' --proposed-repro 'pytest -k total' \
    --reachability normal_use --failure-mode loud --claimed-severity "$second_severity" >/dev/null
  local id
  for id in F-r1-money-01 F-r2-money-01 F-r2-money-02; do
    python3 "$ledger_py" append-event --ledger "$out" --finding-id "$id" \
      --disposition REPRODUCED --actor verifier-money \
      --repro-command 'pytest -k total' --observed-output 'assert 10.01 == 10.00' >/dev/null
  done
}
round_ledger "$tmp/round-advisory.jsonl" advisory
loop_out="$(python3 "$ledger_py" state --ledger "$tmp/round-advisory.jsonl" --round 2 2>&1)" || true
grep -Fq "loop: stop" <<<"$loop_out" || {
  echo "a round whose reproduced findings are all advisory must end the loop, got: $loop_out" >&2
  exit 1
}
round_ledger "$tmp/round-blocking.jsonl" blocking
loop_out="$(python3 "$ledger_py" state --ledger "$tmp/round-blocking.jsonl" --round 2 2>&1)" || true
grep -Fq "loop: continue" <<<"$loop_out" || {
  echo "a round with one reproduced blocker must continue the loop, got: $loop_out" >&2
  exit 1
}

# A reproduced blocker routes by reachability and failure mode, not by
# claimed_severity alone (#160). One reachable in normal use, or of unknown
# reach, takes a failing test and is never LISTED. One that needs a
# specific environment or a hand-edited input to reach may be LISTED when it fails
# loudly and must be ESCALATED when it fails silently. Every verdict below
# comes from ledger.py itself; the ledgers are built through append-finding
# and append-event, and only the outcome line is raw, so validate meets what a
# hand-edited ledger could hold rather than what append-event lets through.
reach_ledger() {
  local out="$1" reachability="$2" failure_mode="$3" outcome="$4"
  : >"$out"
  python3 "$ledger_py" append-finding --ledger "$out" \
    --id F-r1-input-01 --round 1 --territory input --file src/config/load.py \
    --quoted-evidence 'port = int(raw["port"])' --claim 'a non-numeric port raises' \
    --proposed-fix 'validate the port' --proposed-repro 'python3 -c "import load"' \
    --reachability "$reachability" --failure-mode "$failure_mode" \
    --claimed-severity blocking >/dev/null
  python3 "$ledger_py" append-event --ledger "$out" --finding-id F-r1-input-01 \
    --disposition REPRODUCED --actor verifier-r1-input \
    --repro-command 'python3 -c "import load"' --observed-output 'ValueError: invalid literal' >/dev/null
  printf '%s\n' \
    "{\"record\": \"event\", \"finding_id\": \"F-r1-input-01\", \"disposition\": \"$outcome\", \"actor\": \"orchestrator\", \"repro_command\": null, \"observed_output\": null, \"counter_evidence\": null, \"reason\": \"listed in PR Left Out\", \"artifact\": \"tests/test_load.py\", \"at\": \"2026-09-26T00:00:00Z\"}" \
    >>"$out"
}
expect_valid() {
  local ledger="$1" why="$2" out
  out="$(python3 "$ledger_py" validate --ledger "$ledger" 2>&1)" || {
    echo "$why must validate, got: $out" >&2
    exit 1
  }
}
expect_reach_refused() {
  local ledger="$1" why="$2" out
  out="$(python3 "$ledger_py" validate --ledger "$ledger" 2>&1)" && {
    echo "$why must fail validate, got: $out" >&2
    exit 1
  }
  grep -Fq "reachability rule:" <<<"$out" || {
    echo "$why must fail naming the reachability rule, got: $out" >&2
    exit 1
  }
}
reach_ledger "$tmp/reach-hand-loud-listed.jsonl" hand_edited_input loud LISTED
expect_valid "$tmp/reach-hand-loud-listed.jsonl" "a hand_edited_input + loud blocker recorded LISTED"
reach_ledger "$tmp/reach-hand-loud-test.jsonl" hand_edited_input loud TEST_WRITTEN
expect_reach_refused "$tmp/reach-hand-loud-test.jsonl" "a hand_edited_input + loud blocker recorded TEST_WRITTEN"
reach_ledger "$tmp/reach-normal-loud-listed.jsonl" normal_use loud LISTED
expect_reach_refused "$tmp/reach-normal-loud-listed.jsonl" "a normal_use blocker recorded LISTED"
reach_ledger "$tmp/reach-hand-silent-listed.jsonl" hand_edited_input silent LISTED
expect_reach_refused "$tmp/reach-hand-silent-listed.jsonl" "a hand_edited_input + silent blocker recorded LISTED"
reach_ledger "$tmp/reach-hand-silent-escalated.jsonl" hand_edited_input silent ESCALATED
expect_valid "$tmp/reach-hand-silent-escalated.jsonl" "a hand_edited_input + silent blocker recorded ESCALATED"
reach_ledger "$tmp/reach-unknown-listed.jsonl" unknown loud LISTED
expect_reach_refused "$tmp/reach-unknown-listed.jsonl" "an unknown-reachability blocker recorded LISTED"

# The nearest wrong rule, routing on claimed_severity alone, lets the
# TEST_WRITTEN ledger through. A scratch copy of ledger.py with that rule
# patched in must pass it, or the case above can't tell the two rules apart.
mkdir -p "$tmp/severity-only/scripts"
cp -R adversarial-review/assets "$tmp/severity-only/assets"
python3 - "$ledger_py" "$tmp/severity-only/scripts/ledger.py" <<'PY'
import sys
src = open(sys.argv[1], encoding="utf-8").read()
mutant = '''
def severity_problem(disposition, finding, verification=None):
    if disposition == "LISTED" and finding.get("claimed_severity") != "advisory":
        return "LISTED is valid only on an advisory finding"
    return None


if __name__ == "__main__":'''
assert src.count('\nif __name__ == "__main__":') == 1
open(sys.argv[2], "w", encoding="utf-8").write(src.replace('\nif __name__ == "__main__":', mutant, 1))
PY
python3 "$tmp/severity-only/scripts/ledger.py" validate --ledger "$tmp/reach-hand-loud-test.jsonl" >/dev/null 2>&1 || {
  echo "a severity-only copy of ledger.py must pass the hand_edited_input TEST_WRITTEN ledger, or that case pins nothing" >&2
  exit 1
}

# append-event applies the same rule at write time, so a disallowed outcome
# never reaches the ledger in the first place.
reach_ledger "$tmp/reach-append.jsonl" hand_edited_input loud ESCALATED
append_reach_err="$(python3 "$ledger_py" append-event --ledger "$tmp/reach-append.jsonl" \
  --finding-id F-r1-input-01 --disposition TEST_WRITTEN --actor orchestrator \
  --artifact tests/test_load.py 2>&1)" && {
  echo "append-event must refuse TEST_WRITTEN on a hand_edited_input + loud blocker" >&2
  exit 1
}
grep -Fq "reachability rule:" <<<"$append_reach_err" || {
  echo "append-event's refusal must name the reachability rule, got: $append_reach_err" >&2
  exit 1
}
python3 "$ledger_py" append-event --ledger "$tmp/reach-append.jsonl" \
  --finding-id F-r1-input-01 --disposition LISTED --actor orchestrator \
  --reason "listed in PR Left Out" >/dev/null || {
  echo "append-event must accept LISTED on a hand_edited_input + loud blocker" >&2
  exit 1
}

# The rule reads the verdict the outcome followed. A blocker outside normal
# use that didn't reproduce closes like any other: refusing CLOSED there would
# leave it no terminal outcome at all.
: >"$tmp/reach-closed.jsonl"
python3 "$ledger_py" append-finding --ledger "$tmp/reach-closed.jsonl" \
  --id F-r1-input-01 --round 1 --territory input --file src/config/load.py \
  --quoted-evidence 'port = int(raw["port"])' --claim 'a non-numeric port raises' \
  --proposed-fix 'validate the port' --proposed-repro 'python3 -c "import load"' \
  --reachability hand_edited_input --failure-mode silent --claimed-severity blocking >/dev/null
python3 "$ledger_py" append-event --ledger "$tmp/reach-closed.jsonl" --finding-id F-r1-input-01 \
  --disposition NOT_REPRODUCED --actor verifier-r1-input \
  --counter-evidence 'port is parsed by the schema first' >/dev/null
python3 "$ledger_py" append-event --ledger "$tmp/reach-closed.jsonl" --finding-id F-r1-input-01 \
  --disposition CLOSED --actor orchestrator >/dev/null || {
  echo "append-event must accept CLOSED on a NOT_REPRODUCED hand_edited_input blocker" >&2
  exit 1
}
expect_valid "$tmp/reach-closed.jsonl" "a NOT_REPRODUCED hand_edited_input + silent blocker recorded CLOSED"

# The round loop counts only reachable blockers. A listed blocker that still
# counted would spend the fix cycle listing it was meant to save. The line's
# exact shape is pinned too: work-issue copies it into ar-state.txt and greps it.
reach_ledger "$tmp/reach-state.jsonl" hand_edited_input loud LISTED
state_only_listed="$(python3 "$ledger_py" state --ledger "$tmp/reach-state.jsonl" --round 1 2>&1)" || true
grep -Fxq "blocking (REPRODUCED): 0   UNVERIFIED: 0" <<<"$state_only_listed" \
  && grep -Fq "loop: stop" <<<"$state_only_listed" || {
  echo "a round whose only blocker is listed hand_edited_input + loud must count 0 and stop, got: $state_only_listed" >&2
  exit 1
}
python3 "$ledger_py" append-finding --ledger "$tmp/reach-state.jsonl" \
  --id F-r1-input-02 --round 1 --territory input --file src/config/load.py \
  --quoted-evidence 'return cfg' --claim 'defaults are dropped' \
  --proposed-fix 'merge defaults' --proposed-repro 'pytest -k defaults' \
  --reachability normal_use --failure-mode silent --claimed-severity blocking >/dev/null
python3 "$ledger_py" append-event --ledger "$tmp/reach-state.jsonl" --finding-id F-r1-input-02 \
  --disposition REPRODUCED --actor verifier-r1-input \
  --repro-command 'pytest -k defaults' --observed-output 'KeyError: timeout' >/dev/null
state_mixed="$(python3 "$ledger_py" state --ledger "$tmp/reach-state.jsonl" --round 1 2>&1)" || true
grep -Fxq "blocking (REPRODUCED): 1   UNVERIFIED: 0" <<<"$state_mixed" \
  && grep -Fq "loop: continue" <<<"$state_mixed" || {
  echo "one reachable blocker beside one listed hand_edited_input + loud blocker must count 1 and continue, got: $state_mixed" >&2
  exit 1
}

# Both fields are required. A finder that skipped the call can't be recorded,
# and a ledger written before the fields existed fails validate loudly.
for missing in --reachability --failure-mode; do
  if [[ "$missing" == "--reachability" ]]; then
    kept_flag=(--failure-mode loud)
  else
    kept_flag=(--reachability unknown)
  fi
  python3 "$ledger_py" append-finding --ledger "$tmp/reach-missing.jsonl" \
    --id F-r1-input-09 --round 1 --territory input --file src/config/load.py \
    --quoted-evidence 'x' --claim 'y' --proposed-fix 'z' --proposed-repro 'true' \
    "${kept_flag[@]}" --claimed-severity blocking >/dev/null 2>&1 && {
    echo "append-finding with no $missing must exit non-zero" >&2
    exit 1
  }
done
[[ ! -s "$tmp/reach-missing.jsonl" ]] || {
  echo "a refused append-finding must leave the ledger untouched" >&2
  exit 1
}
printf '%s\n' '{"record": "finding", "id": "F-r1-old-01", "round": 1, "territory": "old", "file": "a.py", "quoted_evidence": "x", "claim": "y", "proposed_fix": "z", "proposed_repro": "true", "claimed_severity": "blocking"}' >"$tmp/reach-old.jsonl"
old_out="$(python3 "$ledger_py" validate --ledger "$tmp/reach-old.jsonl" 2>&1)" && {
  echo "a finding written before reachability existed must fail validate" >&2
  exit 1
}
grep -Fq "reachability: required field missing" <<<"$old_out" || {
  echo "the old-ledger refusal must name the missing field, got: $old_out" >&2
  exit 1
}

# Step 7's command, run as SKILL.md writes it rather than paraphrased. On
# cambium #23/#26 the old `grep -vFf RUN_DIR/excluded.txt` stage printed
# nothing under ugrep whenever excluded.txt was empty, so `intersect` saw no
# input, exited 0, and the loop ended with the fix unreviewed. The second run
# puts a grep on PATH that always fails, so the case fails on any machine if
# the command pipes through grep again, whichever grep is installed.
step7_cmd="$(awk '/Once fixes are committed:/{f=1;next} f&&/^```$/{if(in_block)exit; in_block=1;next} in_block{print}' adversarial-review/SKILL.md \
  | sed -e 's/\\$//' | tr '\n' ' ')"
[[ -n "$step7_cmd" ]] || {
  echo "could not extract Step 7's command from adversarial-review/SKILL.md" >&2
  exit 1
}
s7="$tmp/step7"
mkdir -p "$s7/repo/src/billing" "$s7/run" "$s7/shim"
cp "$fixtures/scope-good.json" "$s7/run/scope.json"
: >"$s7/run/excluded.txt"
printf '#!/bin/sh\necho "grep called from the Step 7 pipe" >&2\nexit 97\n' >"$s7/shim/grep"
chmod +x "$s7/shim/grep"
(
  cd "$s7/repo"
  git init -q
  git -c user.name=smoke -c user.email=smoke@example.invalid commit -q --allow-empty -m base
  git rev-parse HEAD >"$s7/prev_sha"
  echo 'rate = 0.2' >src/billing/tax.py
  git add src/billing/tax.py
  git -c user.name=smoke -c user.email=smoke@example.invalid commit -q -m fix
  # Untracked, so the script path resolves without entering the fix diff.
  ln -s "$repo_root/adversarial-review" adversarial-review
)
step7_run="${step7_cmd//<prev_round_head_sha>/$(cat "$s7/prev_sha")}"
step7_run="${step7_run//RUN_DIR/$s7/run}"
# Stdout only: the shim also catches grep calls a runtime makes on its own,
# such as pyenv's python3 shim resolving a version, and those leave stderr
# noise without touching the answer. A grep stage in the pipe itself empties
# stdout, which is what fails here.
for step7_shim in "" "$s7/shim:"; do
  step7_label="ambient PATH"
  [[ -z "$step7_shim" ]] || step7_label="grep shimmed to fail"
  step7_out="$(cd "$s7/repo" && PATH="$step7_shim$PATH" bash -o pipefail -c "$step7_run" 2>/dev/null)" || true
  [[ "$step7_out" == "money" ]] || {
    echo "Step 7's command with an empty excluded.txt must print the fix's territory ($step7_label), got: $step7_out" >&2
    exit 1
  }
done

# An excluded path drops out before ownership is checked: dist/app.js belongs
# to no territory, so without the filter this diff would exit 1 as unowned.
# A directory entry covers what sits under it; a missing file excludes nothing.
printf 'dist/app.js\n' >"$tmp/excluded-one.txt"
printf 'dist/\n' >"$tmp/excluded-dir.txt"
only_src="$(printf 'src/billing/tax.py\n' | python3 "$territories" intersect "$fixtures/scope-good.json")"
for ex in "$tmp/excluded-one.txt" "$tmp/excluded-dir.txt"; do
  with_dist="$(printf 'dist/app.js\nsrc/billing/tax.py\n' | python3 "$territories" intersect "$fixtures/scope-good.json" --exclude "$ex")" || {
    echo "an excluded path must not reach the unowned check ($ex)" >&2
    exit 1
  }
  [[ "$with_dist" == "$only_src" ]] || {
    echo "excluding dist/app.js must intersect like src/billing/tax.py alone ($ex): got '$with_dist', want '$only_src'" >&2
    exit 1
  }
done
# Exit 1 with the unowned line, not merely non-zero: a missing file rejected
# as unreadable (exit 3) would pass a bare status check while excluding
# nothing no longer held.
set +e
missing_err="$(printf 'dist/app.js\n' | python3 "$territories" intersect "$fixtures/scope-good.json" --exclude "$tmp/no-such-file.txt" 2>&1 >/dev/null)"
missing_status=$?
set -e
[[ "$missing_status" == "1" ]] && grep -Fq "unowned in fix diff: dist/app.js" <<<"$missing_err" || {
  echo "a missing --exclude file must exclude nothing, so dist/app.js stays unowned (exit 1), got $missing_status: $missing_err" >&2
  exit 1
}
# Unreadable input is a usage failure under the validator convention, never
# a traceback that exits 1 and reads as an unowned path.
printf '\377\n' >"$tmp/excluded-binary.txt"
set +e
printf 'src/billing/tax.py\n' | python3 "$territories" intersect "$fixtures/scope-good.json" --exclude "$tmp/excluded-binary.txt" >/dev/null 2>&1
binary_status=$?
set -e
[[ "$binary_status" == "3" ]] || {
  echo "an unreadable --exclude file must exit 3, got: $binary_status" >&2
  exit 1
}

# match-triggers.py: each falsifier from #157 runs through the real script on
# its committed fixture. Exact stdout and exit code, because an empty stdout is
# the passing answer for half of them, and a crash also prints nothing.
match_py=adversarial-review/scripts/match-triggers.py
diffs="$fixtures/diffs"
expect_match() {
  local want="$1"
  shift
  local got status
  set +e
  got="$(python3 "$match_py" rows "$@")"
  status=$?
  set -e
  [[ "$status" == "0" && "$got" == "$want" ]] || {
    echo "match-triggers.py rows $*: want exit 0 and '$want', got exit $status and '$got'" >&2
    exit 1
  }
}
expect_match "1 money" --only 1 <"$diffs/money-round-paren.diff"
expect_match "1 money" --only 1 < <(printf '+total = round(amount, 2)\n')
# Every signal rows 1-6 ship must match through the script, or a signal added
# to the table could pass the suite while matching nothing (#114). The suite
# reads the table with its own awk, never match-triggers.py's parser, so a
# parser that drops or mangles a signal can't hide it from this check. The awk
# walks the signals cell a character at a time and ends it at the first `|`
# outside backticks, because a `|` inside a signal is part of the signal.
# Units come from the table's own "The unit suffixes are" sentence, the list
# the script reads too (row 42): a list hardcoded here would go stale the day
# a unit is added, and the guard would then build a whole-word line for it.
table_units="$(grep -o 'The unit suffixes are `[^.]*\.' adversarial-review/references/trigger-table.md | grep -o '`[^`]*`' | tr -d '`')"
[[ -n "$table_units" ]] || {
  echo "trigger-table.md: no unit suffixes read from 'The unit suffixes are' for the per-signal guard" >&2
  exit 1
}
table_signals="$(awk '
  /^\| [1-6] \| / {
    n = $2; name = $4
    rest = $0
    sub(/^\| [0-9]+ \| [^|]* \| /, "", rest)
    cell = ""; tick = 0
    for (i = 1; i <= length(rest); i++) {
      c = substr(rest, i, 1)
      if (c == "`") tick = !tick
      if (c == "|" && !tick) break
      cell = cell c
    }
    while (match(cell, /`[^`]+`/)) {
      printf "%s\t%s\t%s\n", n, name, substr(cell, RSTART + 1, RLENGTH - 2)
      cell = substr(cell, RSTART + RLENGTH)
    }
  }' adversarial-review/references/trigger-table.md)"
# A row that yields nothing means the extraction broke, and an empty loop
# below would pass without checking a single signal.
for n in 1 2 3 4 5 6; do
  grep -q "^$n	" <<<"$table_signals" || {
    echo "per-signal guard read no signals from trigger-table.md row $n" >&2
    exit 1
  }
done
# Every printable ASCII char, `_`, letters, digits, and space included. A
# `.` that also matches `_` is no more literal than one that matches `,`, and
# leaving `_` out let `\.` widen to `[._]` with this suite green (PR #227).
near_subs="$(awk 'BEGIN { for (i = 32; i < 127; i++) printf "%c", i }')"
near_checked=0
adj_checked=0
while IFS=$'\t' read -r sig_n sig_name sig; do
  is_unit=0
  if grep -Fqxi -- "$sig" <<<"$table_units"; then
    is_unit=1
    sig_line="+x = 12$sig"
  elif [[ "$sig" == *_ ]]; then
    sig_line="+x ${sig}tail"
  else
    sig_line="+x $sig y"
  fi
  # A subshell, because expect_match exits on failure and its message names
  # only the line, not which table signal produced it.
  (expect_match "$sig_n $sig_name" --only "$sig_n" < <(printf '%s\n' "$sig_line")) || {
    echo "trigger-table.md row $sig_n signal \`$sig\` does not match its own line: $sig_line" >&2
    exit 1
  }
  # Every negative check below runs against a copy of the table whose row
  # holds only this signal. Against the real row, `/ 100` made from `* 100` is
  # an honest hit on `/ 100`, and skipping such lines let both signals compile
  # to `[*/]\ 100` with the suite green (PR #227). `lines` can't settle it
  # either, because it credits only the row's first matching signal, so a
  # mutated `/ 100` hides behind `* 100`. The rest of the table stays
  # byte-identical, so the unit sentence and header are the shipped ones.
  solo_table="$tmp/solo-trigger-table.md"
  sig="$sig" n="$sig_n" name="$sig_name" awk '
    $0 ~ "^\\| " ENVIRON["n"] " \\| " {
      print "| " ENVIRON["n"] " | " ENVIRON["name"] " | `" ENVIRON["sig"] "` | - | - |"
      next
    }
    { print }' adversarial-review/references/trigger-table.md >"$solo_table"
  grep -Fqx -- "| $sig_n | $sig_name | \`$sig\` | - | - |" "$solo_table" || {
    echo "per-signal guard could not isolate row $sig_n signal \`$sig\` in a table copy" >&2
    exit 1
  }
  (expect_match "$sig_n $sig_name" --only "$sig_n" --table "$solo_table" < <(printf '%s\n' "$sig_line")) || {
    echo "trigger-table.md row $sig_n signal \`$sig\` does not match its own line once alone in its row" >&2
    exit 1
  }
  # The positive line always puts a space before the signal, so it can't see
  # a lost word boundary. A review made `compile_signal` drop the left
  # lookaround on any signal ending in punctuation, `around(` reached row 1
  # for `round(`, and the suite stayed green (PR #227). So a letter, a digit,
  # and `_` each go flush against every word-char end, and none may reach the
  # row. Testing one class alone misses a lookbehind narrowed to that class. A
  # unit has its own digit rule, and a prefix's trailing `_` takes anything.
  # `é` and Arabic-Indic `٣` join them because the matcher's `\w` is Unicode:
  # with lookarounds narrowed to `[A-Za-z0-9_]`, every ASCII case still passed
  # and `érate` reached the `rate` row with the suite green (PR #227). bash 3.2
  # sees both as plain bytes, which is fine, because they're only spliced in.
  # Split around the signal rather than `${sig_line/.../...}`: bash 3.2 keeps
  # quotes in that replacement literally, and 5.2 expands an unquoted `&`.
  adj_pre="${sig_line%%"$sig"*}"
  adj_post="${sig_line#*"$sig"}"
  adj_lines=""
  if [[ "$is_unit" == 0 ]]; then
    for w in a 7 _ é ٣; do
      if [[ "$sig" == [A-Za-z0-9_]* ]]; then
        adj_lines+="$adj_pre$w$sig$adj_post"$'\n'
      fi
      if [[ "$sig" == *[A-Za-z0-9] ]]; then
        adj_lines+="$adj_pre$sig$w$adj_post"$'\n'
      fi
    done
  fi
  if [[ -n "$adj_lines" ]]; then
    (expect_match "" --only "$sig_n" --table "$solo_table" < <(printf '%s' "$adj_lines")) || {
      echo "trigger-table.md row $sig_n signal \`$sig\` matched an adjacent-word line, so its whole-word boundary is not enforced:" >&2
      python3 "$match_py" lines --only "$sig_n" --table "$solo_table" < <(printf '%s' "$adj_lines") >&2
      exit 1
    }
    adj_checked=$((adj_checked + 1))
  fi
  # The positive line can't tell a literal `(` from a class like `[()]`,
  # which a review proved by making `round)` match `round(` with this suite
  # still green (PR #227). So each punctuation char and each `_` is swapped for
  # every other printable char, and none of those near-misses may reach the
  # row. `_` is a word char, but leaving it unswapped let a `compile_signal`
  # that turned `_` into `.` match `org-id` for `org_id` and `max-tail` for
  # `max_` with the suite green (PR #227). Letters, digits, and spaces are
  # never swapped, so a signal made only of them has nothing to check here.
  [[ "$sig" == *[!A-Za-z0-9\ ]* ]] || continue
  near_lines="$(sig="$sig" subs="$near_subs" awk 'BEGIN {
    s = ENVIRON["sig"]; subs = ENVIRON["subs"]
    for (i = 1; i <= length(s); i++) {
      c = substr(s, i, 1)
      if (c ~ /[A-Za-z0-9 ]/) continue
      for (j = 1; j <= length(subs); j++) {
        d = substr(subs, j, 1)
        if (d != c) print "+x " substr(s, 1, i - 1) d substr(s, i + 1) " y"
      }
    }
  }')"
  [[ -n "$near_lines" ]] || {
    echo "trigger-table.md row $sig_n signal \`$sig\`: built no near-miss lines, so its punctuation goes unchecked" >&2
    exit 1
  }
  (expect_match "" --only "$sig_n" --table "$solo_table" < <(printf '%s\n' "$near_lines")) || {
    echo "trigger-table.md row $sig_n signal \`$sig\` matched a near-miss, so its punctuation is not literal:" >&2
    python3 "$match_py" lines --only "$sig_n" --table "$solo_table" < <(printf '%s\n' "$near_lines") >&2
    exit 1
  }
  near_checked=$((near_checked + 1))
done <<<"$table_signals"
# Zero would mean the punctuation filter or the awk broke, and the negative
# check above ran for nothing.
[[ "$near_checked" -gt 0 ]] || {
  echo "per-signal guard ran no near-miss check: no punctuation-bearing signal read from trigger-table.md" >&2
  exit 1
}
# Zero would mean the word-char tests above stopped matching any signal.
[[ "$adj_checked" -gt 0 ]] || {
  echo "per-signal guard ran no adjacent-word check: no signal with a word-char end read from trigger-table.md" >&2
  exit 1
}
# Whole-word at both ends: `index` inside `page_index` is no schema signal, and
# a bare `CREATE INDEX` is. A substring matcher prints `4 schema` for both. The
# left end is the fixture. The right end has no fixture, so a word char or `_`
# straight after a signal is checked inline, for a row 4 and a row 1 signal.
expect_match "" <"$diffs/schema-page-index.diff"
expect_match "" --only 4 < <(printf '+x indexed y\n')
expect_match "" --only 4 < <(printf '+x index_name y\n')
expect_match "" --only 1 < <(printf '+x rated y\n')
expect_match "" --only 1 < <(printf '+x rate_x y\n')
expect_match "4 schema" <"$diffs/schema-create-index.diff"
# Unit suffix: `px` matches after a digit, never as an identifier.
expect_match "6 representation" <"$diffs/unit-12px.diff"
expect_match "" <"$diffs/unit-const-px.diff"
# The only `round(` in this diff sits on an unchanged context line.
expect_match "" <"$diffs/context-only.diff"
# Every unit in the table's "The unit suffixes are" sentence gets the digit
# rule, row 1's `ms` and `kb` included (RATIONALE row 42). A hardcoded
# `px`/`rem`/`em` set matched `ms = 3` as a word and missed `500ms`.
expect_match "1 money" --only 1 < <(printf '+timeout = 500ms\n')
expect_match "1 money" --only 1 < <(printf '+size = 10kb\n')
expect_match "" --only 1 < <(printf '+ms = 3\n')
# Inside a hunk, `---`/`+++` lines are content (row 43). A removed SQL
# comment and an added `++total;` each carry their fixture's only signal.
expect_match "4 schema" <"$diffs/schema-removed-sql-comment.diff"
expect_match "1 money" --only 1 <"$diffs/money-plusplus-added.diff"
# Two files back to back: the second file's `---`/`+++` headers sit after
# the first hunk's counts run out, so they stay headers.
expect_match "1 money
4 schema" --only 1,4 < <(cat "$diffs/schema-removed-sql-comment.diff" "$diffs/money-plusplus-added.diff")
# The same two-file change, once plain and once as `git -c color.ui=always
# diff` wrote it, escape bytes and all (row 45). Without the strip, the
# colored copy prints nothing and exits 0, which reads as a diff with no
# triggers.
grep -q $'\x1b\\[' "$diffs/colored-money-schema.diff" || {
  echo "colored-money-schema.diff lost its ANSI escapes, so it no longer tests the strip" >&2
  exit 1
}
expect_match "1 money
4 schema
6 representation" <"$diffs/plain-money-schema.diff"
expect_match "1 money
4 schema
6 representation" <"$diffs/colored-money-schema.diff"

# `lines` prints the evidence behind `rows`: each matched changed line with its
# path and the signal that hit, so a caller that has to read the matches
# (work-issue #120) never rebuilds a grep from the table (row 48).
expect_lines() {
  local want="$1"
  shift
  local got status
  set +e
  got="$(python3 "$match_py" lines "$@")"
  status=$?
  set -e
  [[ "$status" == "0" && "$got" == "$want" ]] || {
    echo "match-triggers.py lines $*: want exit 0 and '$want', got exit $status and '$got'" >&2
    exit 1
  }
}
# A removed line keeps its `-`: deleting a tenant filter is the authz
# regression row 2 exists for.
expect_lines $'1 money\tapp/billing.py\tround(\t+    total = round(order.price * order.qty, 2)\n2 authz\tapp/views.py\tfilter(\t-    return Order.objects.filter(tenant_id=request.user.tenant_id)\n4 schema\tdb/0042_region.sql\tALTER TABLE\t+ALTER TABLE orders ADD COLUMN region text NOT NULL DEFAULT \'us\';' --only 1,2,4 <"$diffs/lines-hazard-code.diff"
# Four prose hits from PR #171. The deleted file's path comes from its `--- `
# header, because its `+++ ` header is /dev/null.
expect_lines $'2 authz\twork-issue/README.md\tWHERE\t+Type the same invocation again to resume. The run probes the world, works out where it stopped, and picks up there.\n4 schema\twork-issue/scripts/run-state.py\tDEFAULT\t+    # The Nth round is the capped one, not the one after it: with the default\n4 schema\ttests/fixtures/work-issue/triage/round-2.md\tmigration\t+| 1 | https://github.com/o/r/pull/9#discussion_r6 | "The migration drops the column, and this is not a P2." | P0 | in scope | |\n2 authz\told_notes.md\tWHERE\t-Check the permission guard where the list endpoint runs.' --only 1,2,4 <"$diffs/lines-prose-signal-words.diff"
# Input with no file header yet has no path to print.
expect_lines $'1 money\t-\tround(\t+total = round(amount, 2)' --only 1 < <(printf '+total = round(amount, 2)\n')
# `lines` must not move `rows`: adversarial-review derives territories from it.
expect_match "1 money
2 authz
4 schema" --only 1,2,4 <"$diffs/lines-hazard-code.diff"
expect_match "2 authz
4 schema" --only 1,2,4 <"$diffs/lines-prose-signal-words.diff"

# The recipe the script replaced, filled in for `round(`, is a regex error
# rather than a match: exit 2 on the very line the script matches (#114).
set +e
printf '+total = round(amount, 2)\n' | grep -Ei '\bround(\b' >/dev/null 2>&1
recipe_status=$?
set -e
[[ "$recipe_status" == "2" ]] || {
  echo "grep -Ei '\\bround(\\b' was expected to exit 2 on round(amount, 2), got: $recipe_status" >&2
  exit 1
}

# A table the script can't parse exits 1, so Step 2 stops rather than
# deriving every file into `general`. A missing table is unreadable input: 3.
printf '# not a trigger table\n\nno rows here\n' >"$tmp/bad-table.md"
set +e
python3 "$match_py" rows --table "$tmp/bad-table.md" </dev/null >/dev/null 2>&1
bad_table_status=$?
python3 "$match_py" rows --table "$tmp/no-such-table.md" </dev/null >/dev/null 2>&1
missing_table_status=$?
set -e
[[ "$bad_table_status" == "1" ]] || {
  echo "an unparseable --table must exit 1, got: $bad_table_status" >&2
  exit 1
}
[[ "$missing_table_status" == "3" ]] || {
  echo "a missing --table must exit 3, got: $missing_table_status" >&2
  exit 1
}

# The unit list is table data (row 42), so a table that drops the "The unit
# suffixes are" sentence can't be parsed and exits 1.
sed 's/The unit suffixes are `px`[^.]*\. //' adversarial-review/references/trigger-table.md >"$tmp/no-units-table.md"
refute_text "$tmp/no-units-table.md" 'The unit suffixes are `'
set +e
python3 "$match_py" rows --table "$tmp/no-units-table.md" </dev/null >/dev/null 2>&1
no_units_status=$?
set -e
[[ "$no_units_status" == "1" ]] || {
  echo "a --table with no unit-suffix sentence must exit 1, got: $no_units_status" >&2
  exit 1
}

# Usage errors exit 3 under the validator convention (row 44); argparse's
# own default is 2.
set +e
python3 "$match_py" rows --bogus </dev/null >/dev/null 2>&1
bogus_flag_status=$?
python3 "$match_py" </dev/null >/dev/null 2>&1
no_command_status=$?
set -e
[[ "$bogus_flag_status" == "3" && "$no_command_status" == "3" ]] || {
  echo "usage errors must exit 3: rows --bogus got $bogus_flag_status, no subcommand got $no_command_status" >&2
  exit 1
}
# `lines` shares `rows`' table and `--only` loading, so it shares the exit codes.
set +e
python3 "$match_py" lines --only 9 </dev/null >/dev/null 2>&1
lines_unknown_row_status=$?
python3 "$match_py" lines --table "$tmp/no-such-table.md" </dev/null >/dev/null 2>&1
lines_missing_table_status=$?
set -e
[[ "$lines_unknown_row_status" == "3" && "$lines_missing_table_status" == "3" ]] || {
  echo "lines usage errors must exit 3: --only 9 got $lines_unknown_row_status, a missing --table got $lines_missing_table_status" >&2
  exit 1
}

# --- #385: import-findings, verifier-input, report. Each case is a function
# so it can run alone against an older ledger.py and be seen to fail there. ---

# Three findings, A and B blocking and C advisory, so an importer that sorted
# by severity would move A once A turns advisory. $2 reorders them; $3 edits A.
ar_findings() {
  python3 - "$@" <<'PY'
import json, sys
out, order, a_sev = sys.argv[1], sys.argv[2], sys.argv[3]
def f(claim, sev, mode):
    return {"file": "src/billing/invoice.py", "quoted_evidence": "total += round(x, 2)",
            "claim": claim, "proposed_fix": "fix " + claim, "proposed_repro": "pytest -k " + claim,
            "claimed_severity": sev, "reachability": "normal_use", "failure_mode": mode}
by = {"A": f("A", a_sev, "loud"), "B": f("B", "blocking", "silent"), "C": f("C", "advisory", "loud")}
doc = {"territory": "money", "works": "tax lookup is sound", "findings": [by[k] for k in order]}
# Fenced, the way Step 3 saves the finder's message verbatim.
open(out, "w").write("```json\n" + json.dumps(doc, indent=2) + "\n```\n")
PY
}

# Prints each finding line's id and claim, in ledger order.
ar_ids() {
  python3 -c 'import json,sys; [print(o["id"], o["claim"]) for o in map(json.loads, open(sys.argv[1])) if o["record"] == "finding"]' "$1"
}

ar_case_import_order() {
  local d="$tmp/ar385-order" out
  mkdir -p "$d"
  ar_findings "$d/f.json" ABC blocking
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/f.json" >/dev/null
  out="$(ar_ids "$d/l.jsonl" | tr '\n' ';')"
  [[ "$out" == "F-r1-money-01 A;F-r1-money-02 B;F-r1-money-03 C;" ]] || {
    echo "import-findings must assign -01..-03 in file order, got: $out" >&2
    exit 1
  }
  python3 "$ledger_py" validate --ledger "$d/l.jsonl" >/dev/null || {
    echo "an imported ledger must validate" >&2
    exit 1
  }
  out="$(python3 "$ledger_py" state --ledger "$d/l.jsonl" | grep -c '^F-r1-money-0[123] .* UNVERIFIED ')"
  [[ "$out" == "3" ]] || {
    echo "state must show all three imported findings UNVERIFIED, got $out" >&2
    exit 1
  }
}

# Rank becomes id: swapping two findings swaps their ids, and changing A's
# severity leaves A at -01.
ar_case_rank_falsifiers() {
  local d="$tmp/ar385-rank" out
  mkdir -p "$d"
  ar_findings "$d/swap.json" BAC blocking
  python3 "$ledger_py" import-findings --ledger "$d/swap.jsonl" --round 1 "$d/swap.json" >/dev/null
  out="$(ar_ids "$d/swap.jsonl" | head -2 | tr '\n' ';')"
  [[ "$out" == "F-r1-money-01 B;F-r1-money-02 A;" ]] || {
    echo "swapping the first two findings must swap their ids, got: $out" >&2
    exit 1
  }
  ar_findings "$d/sev.json" ABC advisory
  python3 "$ledger_py" import-findings --ledger "$d/sev.jsonl" --round 1 "$d/sev.json" >/dev/null
  out="$(ar_ids "$d/sev.jsonl" | head -1)"
  [[ "$out" == "F-r1-money-01 A" ]] || {
    echo "a severity change must not move a finding's id, got: $out" >&2
    exit 1
  }
}

ar_case_import_twice() {
  local d="$tmp/ar385-twice" status
  mkdir -p "$d"
  ar_findings "$d/f.json" ABC blocking
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/f.json" >/dev/null
  cp "$d/l.jsonl" "$d/before.jsonl"
  set +e
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/f.json" >/dev/null 2>&1
  status=$?
  set -e
  [[ "$status" == "1" ]] && cmp -s "$d/l.jsonl" "$d/before.jsonl" || {
    echo "a second import of one file must exit 1 and leave the ledger unchanged, got exit $status" >&2
    exit 1
  }
}

ar_case_import_invalid() {
  local d="$tmp/ar385-invalid" status err
  mkdir -p "$d"
  ar_findings "$d/other.json" ABC blocking
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/other.json" >/dev/null
  cp "$d/l.jsonl" "$d/before.jsonl"
  ar_findings "$d/f.json" ABC blocking
  python3 - "$d/f.json" <<'PY'
import json, sys
text = open(sys.argv[1]).read().split("\n", 1)[1].rsplit("```", 1)[0]
doc = json.loads(text)
doc["territory"] = "tenancy"
del doc["findings"][1]["failure_mode"]
open(sys.argv[1], "w").write(json.dumps(doc))
PY
  set +e
  err="$(python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/f.json" 2>&1 >/dev/null)"
  status=$?
  set -e
  [[ "$status" == "1" ]] && grep -q '^ledger: .*failure_mode' <<<"$err" && cmp -s "$d/l.jsonl" "$d/before.jsonl" || {
    echo "a finding missing failure_mode must exit 1 with a ledger: line and append nothing, got exit $status: $err" >&2
    exit 1
  }
}

# Key-set equality, not the absence of one named key: a field added to the
# finding schema later has to fail this too.
ar_case_verifier_input() {
  local d="$tmp/ar385-verifier"
  mkdir -p "$d"
  ar_findings "$d/f.json" ABC blocking
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/f.json" >/dev/null
  python3 "$ledger_py" verifier-input --ledger "$d/l.jsonl" --round 1 >"$d/out.json"
  python3 - "$d/out.json" <<'PY' || exit 1
import json, sys
want = {"id", "file", "quoted_evidence", "claim", "proposed_repro"}
items = json.load(open(sys.argv[1]))
bad = [sorted(set(o)) for o in items if set(o) != want]
if len(items) != 3 or bad:
    sys.exit(f"verifier-input must print 3 objects keyed exactly {sorted(want)}, got {len(items)}, bad: {bad}")
PY
}

# One scope with money and tenancy in round 1. money has loud, silent, loud
# findings in that file order, and one advisory LISTED after REPRODUCED.
ar_report_run() {
  local d="$1"
  mkdir -p "$d/findings"
  python3 - "$fixtures/scope-good.json" "$d/scope.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
s["territories"] = [t for t in s["territories"] if t["name"] != "general"]
s["rounds"][0]["territories"] = ["money", "tenancy"]
json.dump(s, open(sys.argv[2], "w"))
PY
  ar_findings "$d/findings/round-1-money.json" ACB blocking
  printf '{"territory": "tenancy", "works": "tenant scoping holds", "findings": []}\n' \
    >"$d/findings/round-1-tenancy.json"
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 \
    "$d/findings/round-1-money.json" >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-02 \
    --disposition REPRODUCED --actor verifier-r1-money --repro-command 'pytest -k C' \
    --observed-output 'E   assert 1.01 == 1.00' >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-02 \
    --disposition LISTED --actor orchestrator --reason 'listed in PR Left Out' >/dev/null
}

ar_report() {
  python3 "$ledger_py" report --ledger "$1/l.jsonl" --scope "$1/scope.json" --findings-dir "$1/findings"
}

ar_case_report_silent_first() {
  local d="$tmp/ar385-silent"
  ar_report_run "$d"
  ar_report "$d" >"$d/report.md"
  python3 - "$d/report.md" <<'PY' || exit 1
import sys
section, modes = None, {}
for line in open(sys.argv[1]):
    if line.startswith("## "):
        section = line[3:].strip()
    elif line.startswith("- `F-") and section:
        modes.setdefault(section, []).append(line.split()[2].rstrip(","))
money = modes.get("money", [])
if sorted(money) != ["loud", "loud", "silent"] or any(
    m == "silent" and "loud" in modes[s][:i] for s in modes for i, m in enumerate(modes[s])
):
    sys.exit(f"report must put every silent finding before every loud one per territory, got {modes}")
PY
}

ar_case_report_unreviewed() {
  local d="$tmp/ar385-unreviewed" section
  ar_report_run "$d"
  section="$(ar_report "$d" | sed -n '/^## tenancy/,/^## /p')"
  grep -Fq "UNREVIEWED" <<<"$section" && {
    echo "an empty findings array is a real answer, not UNREVIEWED: $section" >&2
    exit 1
  }
  grep -Fq "No findings." <<<"$section" || {
    echo "a territory with an empty findings array must report zero findings: $section" >&2
    exit 1
  }
  rm "$d/findings/round-1-tenancy.json"
  section="$(ar_report "$d" | sed -n '/^## tenancy/,/^## /p')"
  grep -Fq "**Verdict:** UNREVIEWED" <<<"$section" || {
    echo "a territory with no findings file must report UNREVIEWED: $section" >&2
    exit 1
  }
  # A territory no round lists has no round number to name; "round None"
  # leaked through before.
  python3 - "$d/scope.json" <<'PY2'
import json, sys
p = sys.argv[1]
s = json.load(open(p))
for r in s["rounds"]:
    r["territories"] = [t for t in r["territories"] if t != "tenancy"]
json.dump(s, open(p, "w"))
PY2
  section="$(ar_report "$d" | sed -n '/^## tenancy/,/^## /p')"
  grep -Fq "**Verdict:** UNREVIEWED" <<<"$section" && grep -Fq "No round fanned out" <<<"$section" \
    && ! grep -Fq "round None" <<<"$section" || {
    echo "a territory no round lists must report UNREVIEWED without naming round None: $section" >&2
    exit 1
  }
}

ar_case_report_listed() {
  local d="$tmp/ar385-listed" section
  ar_report_run "$d"
  section="$(ar_report "$d" | sed -n '/^## Listed/,$p')"
  grep -Fq 'F-r1-money-02' <<<"$section" && grep -Fq '$ pytest -k C' <<<"$section" \
    && grep -Fq 'E   assert 1.01 == 1.00' <<<"$section" || {
    echo "a LISTED finding must appear in the listed section with its repro command and output: $section" >&2
    exit 1
  }
}

# 0 success, 1 semantic with one stderr line per problem, 3 usage or
# unreadable input.
ar_case_exit_codes() {
  local d="$tmp/ar385-exit" got err
  ar_report_run "$d"
  ar_findings "$d/two-bad.json" ABC blocking
  python3 - "$d/two-bad.json" <<'PY'
import json, sys
text = open(sys.argv[1]).read().split("\n", 1)[1].rsplit("```", 1)[0]
doc = json.loads(text)
del doc["findings"][0]["claim"]
doc["findings"][2]["reachability"] = "sometimes"
open(sys.argv[1], "w").write(json.dumps(doc))
PY
  printf '%s\n' '{"record": "finding", "id": "F-r1-money-09", "round": 1, "territory": "nowhere", "file": "x", "quoted_evidence": "y", "claim": "z", "proposed_fix": "f", "claimed_severity": "advisory", "reachability": "unknown", "failure_mode": "loud"}' \
    >"$d/hand.jsonl"
  set +e
  got=""
  err="$(python3 "$ledger_py" import-findings --ledger "$d/new.jsonl" --round 1 "$d/two-bad.json" 2>&1 >/dev/null)"
  got+="import-semantic=$?/$(grep -c '^ledger: ' <<<"$err") "
  python3 "$ledger_py" import-findings --ledger "$d/new.jsonl" --round 1 "$d/missing.json" >/dev/null 2>&1
  got+="import-unreadable=$? "
  python3 "$ledger_py" import-findings --ledger "$d/new.jsonl" "$d/two-bad.json" >/dev/null 2>&1
  got+="import-usage=$? "
  err="$(python3 "$ledger_py" verifier-input --ledger "$d/hand.jsonl" --round 1 2>&1 >/dev/null)"
  got+="verifier-semantic=$?/$(grep -c '^ledger: ' <<<"$err") "
  python3 "$ledger_py" verifier-input --ledger "$d/missing.jsonl" --round 1 >/dev/null 2>&1
  got+="verifier-unreadable=$? "
  python3 "$ledger_py" verifier-input --ledger "$d/l.jsonl" >/dev/null 2>&1
  got+="verifier-usage=$? "
  ar_report "$d" >/dev/null 2>&1
  got+="report-ok=$? "
  cat "$d/hand.jsonl" >>"$d/l.jsonl"
  err="$(ar_report "$d" 2>&1 >/dev/null)"
  got+="report-semantic=$?/$(grep -c '^ledger: ' <<<"$err") "
  python3 "$ledger_py" report --ledger "$d/l.jsonl" --scope "$d/missing.json" --findings-dir "$d/findings" >/dev/null 2>&1
  got+="report-unreadable=$? "
  python3 "$ledger_py" report --ledger "$d/l.jsonl" --scope "$d/scope.json" >/dev/null 2>&1
  got+="report-usage=$? "
  python3 "$ledger_py" state --ledger "$d/l.jsonl" --bogus >/dev/null 2>&1
  got+="state-usage=$?"
  set -e
  [[ "$got" == "import-semantic=1/2 import-unreadable=3 import-usage=3 verifier-semantic=1/1 verifier-unreadable=3 verifier-usage=3 report-ok=0 report-semantic=1/1 report-unreadable=3 report-usage=3 state-usage=3" ]] || {
    echo "new subcommands must exit 0/1/3 with one stderr line per problem, and state exits 3 on a usage error: $got" >&2
    exit 1
  }
}

ar_case_docs_name_subcommands() {
  local cmd
  for cmd in import-findings verifier-input report; do
    require_text adversarial-review/SKILL.md "ledger.py $cmd"
  done
  require_text adversarial-review/references/verifier-prompt.md "ledger.py verifier-input"
}

# One finding with two problems gets two stderr lines, not only its first.
ar_case_import_every_problem() {
  local d="$tmp/ar385-every" status err
  mkdir -p "$d"
  ar_findings "$d/f.json" ABC blocking
  python3 - "$d/f.json" <<'PY'
import json, sys
text = open(sys.argv[1]).read().split("\n", 1)[1].rsplit("```", 1)[0]
doc = json.loads(text)
del doc["findings"][0]["claim"]
doc["findings"][0]["reachability"] = "sometimes"
open(sys.argv[1], "w").write(json.dumps(doc))
PY
  set +e
  err="$(python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/f.json" 2>&1 >/dev/null)"
  status=$?
  set -e
  [[ "$status" == "1" && "$(grep -c '^ledger: findings\[0\]' <<<"$err")" == "2" ]] \
    && grep -q 'claim' <<<"$err" && grep -q 'reachability' <<<"$err" || {
    echo "a finding with two problems must print one ledger: line for each, got exit $status: $err" >&2
    exit 1
  }
}

# A scope.json that parses but has the wrong shape is unreadable input: exit 3
# with a ledger: line, never a traceback.
ar_case_report_bad_scope() {
  local d="$tmp/ar385-badscope" status err shape
  ar_report_run "$d"
  for shape in '[]' '{"territories": [{"name": "money"}], "rounds": [1]}' '{"territories": "money", "rounds": []}'; do
    printf '%s\n' "$shape" >"$d/scope.json"
    set +e
    err="$(ar_report "$d" 2>&1 >/dev/null)"
    status=$?
    set -e
    [[ "$status" == "3" ]] && grep -q '^ledger: ' <<<"$err" && ! grep -q 'Traceback' <<<"$err" || {
      echo "report on scope.json $shape must exit 3 with a ledger: line, got exit $status: $err" >&2
      exit 1
    }
  done
}

# Every finder answering findings: [] is a finished review, so the import
# still leaves a ledger the later steps can read, and never truncates one.
ar_case_import_empty() {
  local d="$tmp/ar385-empty" got
  mkdir -p "$d/findings"
  printf '{"territory": "money", "works": "sound", "findings": []}\n' >"$d/findings/round-1-money.json"
  python3 - "$fixtures/scope-good.json" "$d/scope.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
s["territories"] = [t for t in s["territories"] if t["name"] == "money"]
s["rounds"] = [{**s["rounds"][0], "territories": ["money"]}]
json.dump(s, open(sys.argv[2], "w"))
PY
  set +e
  python3 "$ledger_py" import-findings --ledger "$d/l.jsonl" --round 1 "$d/findings/round-1-money.json" >/dev/null 2>&1
  got="import=$? "
  got+="verifier=$(python3 "$ledger_py" verifier-input --ledger "$d/l.jsonl" --round 1 2>/dev/null | tr -d ' \n')/$? "
  python3 "$ledger_py" validate --ledger "$d/l.jsonl" >/dev/null 2>&1
  got+="validate=$? "
  ar_report "$d" >/dev/null 2>&1
  got+="report=$?"
  set -e
  [[ "$got" == "import=0 verifier=[]/0 validate=0 report=0" ]] || {
    echo "an empty import must leave a ledger verifier-input, validate, and report can read: $got" >&2
    exit 1
  }
  ar_findings "$d/f.json" ABC blocking
  python3 "$ledger_py" import-findings --ledger "$d/l2.jsonl" --round 1 "$d/f.json" >/dev/null
  cp "$d/l2.jsonl" "$d/before.jsonl"
  printf '{"territory": "tenancy", "works": "sound", "findings": []}\n' >"$d/t.json"
  python3 "$ledger_py" import-findings --ledger "$d/l2.jsonl" --round 1 "$d/t.json" >/dev/null
  cmp -s "$d/l2.jsonl" "$d/before.jsonl" || {
    echo "an empty import must not truncate or touch an existing ledger" >&2
    exit 1
  }
}

# A reproduction a later NOT_REPRODUCED refuted is not evidence, so report
# refuses to copy it into the listed section.
ar_case_report_listed_superseded() {
  local d="$tmp/ar385-superseded" status err out
  ar_report_run "$d"
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-02 \
    --disposition NOT_REPRODUCED --actor verifier-r2-money --counter-evidence 'passes on main' >/dev/null
  set +e
  out="$(ar_report "$d" 2>"$d/err")"
  status=$?
  set -e
  err="$(cat "$d/err")"
  [[ "$status" == "1" && "$(grep -c '^ledger: ' <<<"$err")" == "1" ]] && grep -Fq 'F-r1-money-02' <<<"$err" \
    && ! grep -Fq 'pytest -k C' <<<"$out" || {
    echo "report must refuse a LISTED finding whose latest verification is not REPRODUCED, got exit $status: $err" >&2
    exit 1
  }
  # Re-reproduced afterwards, the newer repro is the one listed.
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-02 \
    --disposition REPRODUCED --actor verifier-r3-money --repro-command 'pytest -k C2' \
    --observed-output 'E   new failure' >/dev/null
  out="$(ar_report "$d" | sed -n '/^## Listed/,$p')"
  grep -Fq '$ pytest -k C2' <<<"$out" && grep -Fq 'E   new failure' <<<"$out" \
    && ! grep -Fq 'E   assert 1.01 == 1.00' <<<"$out" || {
    echo "report must list the current REPRODUCED event's repro, got: $out" >&2
    exit 1
  }
}

# Tests written, issues filed, and questions filed count artifacts, so a
# later ESCALATED must not erase the TEST_WRITTEN or QUESTION_FILED before it.
ar_case_report_artifact_counts() {
  local d="$tmp/ar385-artifacts" run
  ar_report_run "$d"
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-01 \
    --disposition REPRODUCED --actor verifier-r1-money --repro-command 'pytest -k A' \
    --observed-output 'E   A' >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-01 \
    --disposition TEST_WRITTEN --actor orchestrator --artifact tests/test_a.py >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-01 \
    --disposition ESCALATED --actor orchestrator --reason 'max rounds' >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-03 \
    --disposition REPRODUCED --actor verifier-r1-money --repro-command 'pytest -k B' \
    --observed-output 'E   B' >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-03 \
    --disposition QUESTION_FILED --actor orchestrator --artifact 'https://example.test/q/1' >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-r1-money-03 \
    --disposition ESCALATED --actor orchestrator --reason 'max rounds' >/dev/null
  run="$(ar_report "$d" | sed -n '/^## Run/,/^## Listed/p' | grep -E '^- (Tests written|Questions filed|Escalated):' | tr '\n' ';')"
  [[ "$run" == "- Tests written: 1;- Questions filed: 1;- Escalated: 2;" ]] || {
    echo "artifact counts must survive a later ESCALATED while Escalated counts current outcomes, got: $run" >&2
    exit 1
  }
}

# #392: validate reads the derivation record. Each case is an inline copy of
# scope-good.json with one record perturbed, run through validate for its exit
# code and stderr line.
ar_derivation_run() {
  local name="$1" edit="$2" d="$tmp/ar392-$1"
  mkdir -p "$d"
  python3 - "$fixtures/scope-good.json" "$d/scope.json" "$edit" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
d = s["derivation"]
edit = sys.argv[3]
if edit == "drop":
    s["derivation"] = [r for r in d if r["file"] != "src/billing/tax.py"]
elif edit == "extra":
    d.append({"file": "src/never/changed.py", "matched_rows": ["money"], "territory": "money"})
elif edit == "dup":
    d.append(dict(d[0]))
elif edit == "wrong-owner":
    next(r for r in d if r["file"] == "src/api/tenancy.py")["territory"] = "money"
elif edit == "rename":
    for t in s["territories"]:
        if t["name"] == "tenancy":
            t["name"] = "audit"
    for r in d:
        if r["territory"] == "tenancy":
            r["territory"] = "audit"
        r["matched_rows"] = ["audit" if m == "tenancy" else m for m in r["matched_rows"]]
    s["rounds"][0]["territories"] = ["money", "audit", "general"]
json.dump(s, open(sys.argv[2], "w"))
PY
  AR_STATUS=0
  AR_ERR="$(python3 "$territories" validate "$d/scope.json" 2>&1 >/dev/null)" || AR_STATUS=$?
}

ar_expect_derivation_failure() {
  local name="$1" edit="$2" want="$3"
  ar_derivation_run "$name" "$edit"
  [[ "$AR_STATUS" == 1 ]] || {
    echo "validate on a $name derivation record must exit 1, got $AR_STATUS: $AR_ERR" >&2
    exit 1
  }
  grep -Fq -- "$want" <<<"$AR_ERR" || {
    echo "validate on a $name derivation record must print '$want': $AR_ERR" >&2
    exit 1
  }
}

ar_case_derivation_missing() {
  ar_expect_derivation_failure missing drop "no derivation record: src/billing/tax.py"
}

ar_case_derivation_extra() {
  ar_expect_derivation_failure extra extra "derivation record for a path not in changed_files: src/never/changed.py"
}

ar_case_derivation_duplicate() {
  ar_expect_derivation_failure duplicate dup "duplicate derivation records: src/billing/invoice.py"
}

# Perturbation one: money exists but does not own the file, so a territory-
# exists check would pass it. Perturbation two: a territory renamed to a name no
# trigger-table row carries is still a correct record.
ar_case_derivation_wrong_owner() {
  ar_expect_derivation_failure wrong-owner wrong-owner "src/api/tenancy.py is recorded under 'money'"
}

ar_case_derivation_renamed_territory() {
  ar_derivation_run renamed rename
  [[ "$AR_STATUS" == 0 ]] || {
    echo "a renamed territory with a consistent record must validate, got $AR_STATUS: $AR_ERR" >&2
    exit 1
  }
}

ar_case_derivation_docs() {
  require_text adversarial-review/scripts/check-territories.py "It checks the derivation record as well as the territories"
  require_text adversarial-review/SKILL.md "\`validate\` also checks the derivation record"
}

ar_case_import_order
ar_case_rank_falsifiers
ar_case_import_twice
ar_case_import_invalid
ar_case_verifier_input
ar_case_report_silent_first
ar_case_report_unreviewed
ar_case_report_listed
ar_case_exit_codes
ar_case_docs_name_subcommands
ar_case_import_every_problem
ar_case_report_bad_scope
ar_case_import_empty
ar_case_report_listed_superseded
ar_case_report_artifact_counts

ar_case_derivation_missing
ar_case_derivation_extra
ar_case_derivation_duplicate
ar_case_derivation_wrong_owner
ar_case_derivation_renamed_territory
ar_case_derivation_docs

# match-triggers.py derive (#406). Every case builds its own throwaway repo
# under $tmp and runs derive there, never against this checkout, whose diff
# moves under every commit. Expected values come from the requirement or from
# another consumer (`rows`, `validate`), never from derive's own logic.
ar_git() {
  git -c user.name=smoke -c user.email=smoke@example.invalid -c commit.gpgsign=false "$@"
}

# Fresh repo at $1 with an empty base commit; prints the base SHA.
ar_derive_repo() {
  rm -rf "$1"
  mkdir -p "$1"
  (cd "$1" && git init -q && ar_git commit -q --allow-empty -m base && git rev-parse HEAD)
}

# Writes `path<TAB>line` pairs from stdin as files in repo $1, then commits.
ar_derive_commit() {
  local repo="$1" path line
  while IFS=$'\t' read -r path line; do
    mkdir -p "$repo/$(dirname "$path")"
    printf '%s\n' "$line" >>"$repo/$path"
  done
  # -f: a global excludesfile that ignores dist/ would keep the excluded-file
  # fixture out of the diff, and the exclusion case would pass on nothing.
  (cd "$repo" && git add -A -f && ar_git commit -q -m change)
}

# Runs derive in repo $1 with the remaining args; sets AR_OUT and AR_STATUS.
ar_derive() {
  local repo="$1"
  shift
  AR_STATUS=0
  AR_OUT="$(cd "$repo" && python3 "$repo_root/$match_py" derive "$@" 2>"$tmp/derive-err")" || AR_STATUS=$?
}

# Runs a python check over AR_OUT (as `scope`); its argv follows the code.
ar_derive_assert() {
  local label="$1" code="$2"
  shift 2
  printf '%s' "$AR_OUT" | python3 -c "import json, sys
scope = json.load(sys.stdin)
args = sys.argv[1:]
$code" "$@" || {
    echo "derive: $label" >&2
    printf '%s\n' "$AR_OUT" >&2
    exit 1
  }
}

ar_derive_ok() {
  ar_derive "$@"
  [[ "$AR_STATUS" == 0 ]] || {
    echo "derive $* must exit 0, got $AR_STATUS: $(cat "$tmp/derive-err")" >&2
    exit 1
  }
}

# The main fixture: one file per kind, a test file, and an excluded dist/ file
# carrying a money signal so its exclusion is visible in every field.
ar_derive_main_repo() {
  ar_main="$tmp/derive-main"
  ar_main_base="$(ar_derive_repo "$ar_main")"
  printf '%s\n' \
    $'src/billing/invoice.py\ttotal = round(amount, 2)' \
    $'src/billing/invoice.py\tif user_id == owner: pass' \
    $'src/api/tenancy.py\tq = db.query(tenant)' \
    $'src/jobs/runner.py\tsentinel = None' \
    $'docs/notes.md\thello' \
    $'tests/test_invoice.py\tassert invoice' \
    $'dist/app.js\tvar cents = 1' | ar_derive_commit "$ar_main"
  (cd "$ar_main" && git diff --name-only "$ar_main_base..HEAD") | grep -qx 'dist/app.js' || {
    echo "the derive fixture must commit dist/app.js for its exclusion to mean anything" >&2
    exit 1
  }
  ar_main_ex="$tmp/derive-main-excluded.txt"
  printf 'dist/\n' >"$ar_main_ex"
}

ar_case_derive_matched_rows() {
  ar_derive_main_repo
  ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex"
  # Expected rows per file from the `rows` subcommand on that file's own diff.
  local f want="{}"
  want="$(cd "$ar_main" && for f in $(git diff --name-only "$ar_main_base..HEAD" | grep -v '^dist/'); do
    printf '%s\t%s\n' "$f" "$(git diff "$ar_main_base..HEAD" -- "$f" | python3 "$repo_root/$match_py" rows | cut -d' ' -f2 | tr '\n' ' ')general"
  done)"
  ar_derive_assert "each changed file must appear once in derivation with rows' rows plus general" '
want = dict(l.split("\t") for l in args[0].splitlines())
files = [r["file"] for r in scope["derivation"]]
assert sorted(files) == sorted(want) and len(files) == len(set(files)), files
assert scope["changed_files"] == files, scope["changed_files"]
for r in scope["derivation"]:
    assert r["matched_rows"] == want[r["file"]].split(), (r, want[r["file"]])
assert want["src/billing/invoice.py"].split() != ["general"], "fixture must match rows"
' "$want"
  ar_derive_assert "dist/ must be absent from every field" '
assert "dist/app.js" not in json.dumps(scope), "dist/app.js leaked"
'
}

ar_case_derive_classes_union() {
  ar_derive_main_repo
  local depth
  for depth in "" 0; do
    ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" ${depth:+--depth "$depth"}
    ar_derive_assert "classes must be the union of member matched_rows (depth '${depth:-auto}')" '
recs = {r["file"]: r for r in scope["derivation"]}
for t in scope["territories"]:
    union = {m for f in t["entries"] for m in recs[f]["matched_rows"]}
    assert set(t["classes"]) == union and len(t["classes"]) == len(union), t
    for f in t["entries"]:
        assert recs[f]["territory"] == t["name"], (f, t["name"])
owned = [f for t in scope["territories"] for f in t["entries"]]
assert sorted(owned) == sorted(scope["changed_files"]), owned
'
  done
}

ar_case_derive_deterministic() {
  ar_derive_main_repo
  ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex"
  local first="$AR_OUT"
  ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex"
  [[ "$AR_OUT" == "$first" ]] || {
    echo "two derive runs on one diff must print identical bytes" >&2
    exit 1
  }
}

# The consumer is validate: derive's four fields merged over a real contract.
ar_case_derive_validates() {
  ar_derive_main_repo
  local depth
  for depth in "" 0 1; do
    ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" ${depth:+--depth "$depth"}
    printf '%s' "$AR_OUT" | python3 -c '
import json, sys
s = json.load(open(sys.argv[1]))
s.update(json.load(sys.stdin))
s["rounds"][0]["territories"] = [t["name"] for t in s["territories"]]
json.dump(s, open(sys.argv[2], "w"))
' "$fixtures/scope-good.json" "$tmp/derive-merged.json"
    python3 "$territories" validate "$tmp/derive-merged.json" >/dev/null || {
      echo "derive's fields merged into scope-good.json must pass validate (depth '${depth:-auto}')" >&2
      exit 1
    }
  done
}

# The Rule and its two falsifiers from #406: ownership keys on table order,
# never on match count.
ar_case_derive_first_match() {
  local d="$tmp/derive-falsify" base ex="$tmp/derive-empty.txt" swapped="$tmp/derive-swapped-table.md"
  : >"$ex"
  base="$(ar_derive_repo "$d")"
  printf '%s\n' $'src/mixed.py\tcents = 1' $'src/mixed.py\ttenant = 1' | ar_derive_commit "$d"
  ar_derive_ok "$d" "$base" --exclude "$ex"
  ar_derive_assert "a money+authz file must land in money" '
assert scope["derivation"][0]["territory"] == "money", scope["derivation"]
'
  # Swap rows 1 and 2's names and signals, keeping the numbers in order.
  python3 - adversarial-review/references/trigger-table.md "$swapped" <<'PY'
import sys
lines = open(sys.argv[1]).read().split("\n")
i = next(n for n, l in enumerate(lines) if l.startswith("| 1 | money |"))
assert lines[i + 1].startswith("| 2 | authz |")
a, b = lines[i].split("|", 2), lines[i + 1].split("|", 2)
lines[i], lines[i + 1] = "|".join(a[:2] + [b[2]]), "|".join(b[:2] + [a[2]])
open(sys.argv[2], "w").write("\n".join(lines))
PY
  grep -Fq '| 1 | authz |' "$swapped" || {
    echo "the swapped table must put authz first" >&2
    exit 1
  }
  ar_derive_ok "$d" "$base" --exclude "$ex" --table "$swapped"
  ar_derive_assert "swapping money and authz must move the file to authz" '
assert scope["derivation"][0]["territory"] == "authz", scope["derivation"]
'
  printf '%s\n' $'src/mixed.py\tuser_id = org_id' $'src/mixed.py\tis_admin = role' | ar_derive_commit "$d"
  local authz_hits money_hits
  authz_hits="$(cd "$d" && git diff "$base..HEAD" -- src/mixed.py | python3 "$repo_root/$match_py" lines --only 2 | wc -l)"
  money_hits="$(cd "$d" && git diff "$base..HEAD" -- src/mixed.py | python3 "$repo_root/$match_py" lines --only 1 | wc -l)"
  (( authz_hits > money_hits )) || {
    echo "the count falsifier needs more authz hits than money hits, got $authz_hits vs $money_hits" >&2
    exit 1
  }
  ar_derive_ok "$d" "$base" --exclude "$ex"
  ar_derive_assert "more authz hits than money hits must leave the file in money" '
assert scope["derivation"][0]["territory"] == "money", scope["derivation"]
'
}

# Depth 0 caps at 2: general (row 7) merges into authz (row 2), the next-lower
# survivor, and the tiers stay at or below sonnet.
ar_case_derive_cap_depth0() {
  local d="$tmp/derive-cap0" base ex="$tmp/derive-empty.txt"
  : >"$ex"
  base="$(ar_derive_repo "$d")"
  printf '%s\n' $'a/money.py\tcents = 1' $'b/authz.py\ttenant = 1' $'c/plain.md\thello' | ar_derive_commit "$d"
  ar_derive_ok "$d" "$base" --exclude "$ex" --depth 0
  ar_derive_assert "Depth 0 must cap money/authz/general at money and authz, general's file in authz" '
t = {x["name"]: x for x in scope["territories"]}
assert [x["name"] for x in scope["territories"]] == ["money", "authz"], list(t)
assert t["money"]["entries"] == ["a/money.py"], t["money"]
assert t["authz"]["entries"] == ["b/authz.py", "c/plain.md"], t["authz"]
assert {r["file"]: r["territory"] for r in scope["derivation"]}["c/plain.md"] == "authz"
assert scope["depth"] == 0
assert all(x["model_tier"] in ("haiku", "sonnet") for x in t.values()), t
'
}

# Depth 1 (two high-stakes rows, six files) caps six territories at four:
# general merges into representation, then representation into budget.
ar_case_derive_cap_depth1() {
  local d="$tmp/derive-cap1" base ex="$tmp/derive-empty.txt"
  : >"$ex"
  base="$(ar_derive_repo "$d")"
  printf '%s\n' $'a.py\tcents = 1' $'b.py\ttenant = 1' $'c.py\tbackfill = 1' \
    $'d.py\tquota = 1' $'e.py\topacity = 1' $'f.md\thello' | ar_derive_commit "$d"
  ar_derive_ok "$d" "$base" --exclude "$ex"
  ar_derive_assert "six territories at Depth 1 must merge down to four by highest row number" '
assert scope["depth"] == 1, scope["depth"]
t = [(x["name"], x["entries"]) for x in scope["territories"]]
assert t == [("money", ["a.py"]), ("authz", ["b.py"]), ("schema", ["c.py"]),
             ("budget", ["d.py", "e.py", "f.md"])], t
budget = scope["territories"][3]
assert budget["classes"] == ["budget", "representation", "general"], budget
assert budget["model_tier"] == "sonnet", budget
'
}

ar_case_derive_tiers() {
  local d="$tmp/derive-tiers" base ex="$tmp/derive-empty.txt" depth
  : >"$ex"
  base="$(ar_derive_repo "$d")"
  printf '%s\n' $'docs/a.md\thello' $'docs/b.md\tworld' | ar_derive_commit "$d"
  for depth in 1 2; do
    ar_derive_ok "$d" "$base" --exclude "$ex" --depth "$depth"
    ar_derive_assert "a general-only territory must get haiku at Depth $depth" '
assert [(x["classes"], x["model_tier"]) for x in scope["territories"]] == [(["general"], "haiku")]
'
  done
  ar_derive_main_repo
  ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex"
  ar_derive_assert "money, authz, and state territories must be opus above Depth 0" '
t = {x["name"]: x["model_tier"] for x in scope["territories"]}
assert t["money"] == t["authz"] == t["state"] == "opus", t
'
  ar_derive_ok "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" --depth 0
  ar_derive_assert "no territory may exceed sonnet at Depth 0" '
assert {x["model_tier"] for x in scope["territories"]} <= {"haiku", "sonnet"}, scope["territories"]
'
}

# Builds a repo of $2 files, the first carrying line $3 and the rest plain.
ar_derive_count_repo() {
  local d="$1" n="$2" first="$3" i
  ar_count_base="$(ar_derive_repo "$d")"
  {
    printf 'f/0.py\t%s\n' "$first"
    for ((i = 1; i < n; i++)); do printf 'f/%d.md\thello\n' "$i"; done
  } | ar_derive_commit "$d"
}

ar_expect_depth() {
  local label="$1" want="$2" d="$3"
  shift 3
  ar_derive_ok "$d" "$@"
  ar_derive_assert "$label must derive Depth $want" 'assert scope["depth"] == int(args[0]), scope["depth"]' "$want"
}

ar_case_derive_depth_boundaries() {
  local ex="$tmp/derive-empty.txt"
  : >"$ex"
  ar_derive_count_repo "$tmp/derive-40" 40 "opacity = 1"
  ar_expect_depth "40 files" 1 "$tmp/derive-40" "$ar_count_base" --exclude "$ex"
  ar_derive_count_repo "$tmp/derive-41" 41 "opacity = 1"
  ar_expect_depth "41 files" 2 "$tmp/derive-41" "$ar_count_base" --exclude "$ex"
  # Read top-down, Depth 0's row fires before Depth 2's file count.
  ar_derive_count_repo "$tmp/derive-41-general" 41 "hello"
  ar_expect_depth "41 general-only files" 0 "$tmp/derive-41-general" "$ar_count_base" --exclude "$ex"
  local d="$tmp/derive-stakes" base
  base="$(ar_derive_repo "$d")"
  printf '%s\n' $'a.py\tcents = 1' $'b.py\ttenant = 1' | ar_derive_commit "$d"
  ar_expect_depth "two high-stakes rows" 1 "$d" "$base" --exclude "$ex"
  printf '%s\n' $'c.py\tsentinel = 1' | ar_derive_commit "$d"
  ar_expect_depth "three high-stakes rows" 2 "$d" "$base" --exclude "$ex"
}

ar_expect_derive_exit() {
  local label="$1" want="$2"
  shift 2
  ar_derive "$@"
  [[ "$AR_STATUS" == "$want" && -z "$AR_OUT" ]] || {
    echo "derive on $label must exit $want with no stdout, got $AR_STATUS: $AR_OUT $(cat "$tmp/derive-err")" >&2
    exit 1
  }
}

ar_case_derive_exit_codes() {
  ar_derive_main_repo
  local no_header="$tmp/derive-no-header.md" no_tiers="$tmp/derive-no-tiers.md"
  grep -v '^| # | Row |' adversarial-review/references/trigger-table.md >"$no_header"
  sed '/^## Model tier/,/^## Adding a row/d' adversarial-review/references/trigger-table.md >"$no_tiers"
  ! grep -q '^| # | Row |' "$no_header" || {
    echo "the no-header table must have lost its row header" >&2
    exit 1
  }
  refute_text "$no_tiers" "| general alone | haiku |"
  ar_expect_derive_exit "a table with no row header" 1 "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" --table "$no_header"
  ar_expect_derive_exit "a table with no tier table" 1 "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" --table "$no_tiers"
  ar_expect_derive_exit "a bad SHA" 3 "$ar_main" 0000000000000000000000000000000000000000 --exclude "$ar_main_ex"
  ar_expect_derive_exit "a missing --exclude file" 3 "$ar_main" "$ar_main_base" --exclude "$tmp/derive-no-such.txt"
  grep -Fq "derive-no-such.txt" "$tmp/derive-err" || {
    echo "a missing --exclude file must be named on stderr" >&2
    exit 1
  }
  ar_expect_derive_exit "--depth 3" 3 "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" --depth 3
  ar_expect_derive_exit "--only" 3 "$ar_main" "$ar_main_base" --exclude "$ar_main_ex" --only 1
}

# Step 2 lets derive run anywhere in the work tree. From a subdirectory the
# root-relative names, read as cwd-relative pathspecs, matched nothing and
# every file fell to general, which quietly dropped lenses and depth.
ar_case_derive_subdirectory() {
  local repo="$tmp/derive-subdir" base ex="$tmp/derive-subdir-excluded.txt" f want root_out
  base="$(ar_derive_repo "$repo")"
  printf '%s\n' $'src/bill.py\tcents = 1' $'root.py\ttenant = 1' | ar_derive_commit "$repo"
  : >"$ex"
  want="$(cd "$repo" && for f in src/bill.py root.py; do
    printf '%s\t%s\n' "$f" "$(git diff "$base..HEAD" -- "$f" | python3 "$repo_root/$match_py" rows | cut -d' ' -f2 | tr '\n' ' ')general"
  done)"
  ar_derive_ok "$repo" "$base" --exclude "$ex"
  root_out="$AR_OUT"
  ar_derive_ok "$repo/src" "$base" --exclude "$ex"
  ar_derive_assert "derive from a subdirectory must match the rows rows prints from the root" '
want = dict(l.split("\t") for l in args[0].splitlines())
got = {r["file"]: " ".join(r["matched_rows"]) for r in scope["derivation"]}
assert got == {k: v.strip() for k, v in want.items()}, (got, want)
assert all(v.split() != ["general"] for v in want.values()), "fixture must match rows"
assert scope == json.loads(args[1]), "subdirectory and root runs must agree"
' "$want" "$root_out"
}

# Without -z git C-quotes a name holding a tab, and derive owned the quoted
# spelling, a file that doesn't exist, with only general matched.
ar_case_derive_tab_name() {
  local repo="$tmp/derive-tab" base ex="$tmp/derive-tab-excluded.txt" name want
  name="$(printf 'tab\tfile.py')"
  base="$(ar_derive_repo "$repo")"
  printf 'sentinel = 1\n' >"$repo/$name"
  (cd "$repo" && git add -A -f && ar_git commit -q -m change)
  : >"$ex"
  want="$(cd "$repo" && git diff "$base..HEAD" -- "$name" | python3 "$repo_root/$match_py" rows | cut -d' ' -f2 | tr '\n' ' ')general"
  ar_derive_ok "$repo" "$base" --exclude "$ex"
  ar_derive_assert "a tab-named file must appear under its real name with its content's rows" '
assert [r["file"] for r in scope["derivation"]] == [args[0]], scope["derivation"]
assert scope["derivation"][0]["matched_rows"] == args[1].split(), (scope["derivation"], args[1])
assert args[1].split() != ["general"], "fixture must match rows"
' "$name" "$want"
}

ar_case_derive_matched_rows
ar_case_derive_classes_union
ar_case_derive_deterministic
ar_case_derive_validates
ar_case_derive_first_match
ar_case_derive_cap_depth0
ar_case_derive_cap_depth1
ar_case_derive_tiers
ar_case_derive_depth_boundaries
ar_case_derive_exit_codes
ar_case_derive_subdirectory
ar_case_derive_tab_name

# --- #409: state --json carries claim and repro_command ---
# work-issue's left-out reconciliation prints each LISTED finding's claim and
# repro command, and derive used to drop the command. F-1 is reproduced twice
# with different commands, so only the latest-event rule passes; F-2 has no
# events and must read null, not a missing key.
ar_case_state_json_claim_repro() {
  local d="$tmp/ar409" out id
  mkdir -p "$d"
  for id in F-1 F-2; do
    python3 "$ledger_py" append-finding --ledger "$d/l.jsonl" --id "$id" --round 1 \
      --territory money --file a.py --quoted-evidence 'x = 1' --claim "claim of $id" \
      --proposed-fix fix --proposed-repro 'pytest -k proposed' --claimed-severity advisory \
      --reachability normal_use --failure-mode loud >/dev/null
  done
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-1 \
    --disposition REPRODUCED --actor v1 --repro-command 'pytest -k first' \
    --observed-output boom >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-1 \
    --disposition REPRODUCED --actor v2 --repro-command 'pytest -k second' \
    --observed-output boom >/dev/null
  python3 "$ledger_py" append-event --ledger "$d/l.jsonl" --finding-id F-1 \
    --disposition LISTED --actor o --reason advisory >/dev/null
  out="$(python3 "$ledger_py" state --ledger "$d/l.jsonl" --json)"
  python3 -c '
import json, sys
rows = json.loads(sys.argv[1])
keys = ["id", "territory", "round", "claimed_severity", "verification", "outcome", "claim", "repro_command"]
assert all(list(r) == keys for r in rows), [list(r) for r in rows]
got = {r["id"]: (r["claim"], r["repro_command"], r["outcome"]) for r in rows}
assert got == {
    "F-1": ("claim of F-1", "pytest -k second", "LISTED"),
    "F-2": ("claim of F-2", None, None),
}, got
' "$out" || {
    echo "state --json must end with claim and repro_command: the latest REPRODUCED event's command, null with none: $out" >&2
    exit 1
  }
}

ar_case_state_json_claim_repro
require_text _maintenance/adversarial-review/RATIONALE.md "| 63 | "

echo "adversarial-review smoke: OK"
