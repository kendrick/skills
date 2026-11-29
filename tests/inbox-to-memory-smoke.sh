#!/usr/bin/env bash
# Pin the inbox-to-memory lint's contract and the fixture scopes it runs against.
# This is the seam every later v2 ticket hangs off: each one plants a defect in a
# fixture and asserts the named failure here, so the shapes below are load-bearing
# well beyond what they currently check.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

lint=inbox-to-memory/scripts/lint-scope.sh
fixtures=tests/fixtures/inbox-to-memory

require_file() {
  [[ -f "$1" ]] || {
    echo "missing required file: $1" >&2
    exit 1
  }
}

require_dir() {
  [[ -d "$1" ]] || {
    echo "missing required directory: $1" >&2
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

# A check's name also appears in prose. The sentence under the table explains
# why `frontmatter-key-domain` runs ahead of the budget, so a name-only pin
# stayed green with that row deleted (#31). Matching the backticked first cell
# pins the row.
require_table_row() {
  local file="$1"
  local check="$2"
  grep -Eq -- "^\| \`$check\` +\|" "$file" || {
    echo "missing table row for $check in $file" >&2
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

require_line() {
  local output="$1"
  local line="$2"
  local label="$3"
  grep -Fqx -- "$line" <(printf '%s\n' "$output") || {
    echo "lint on $label did not report: $line" >&2
    printf '%s\n' "$output" >&2
    exit 1
  }
}

# Each planted defect has to name itself. A lint that reports "this file is bad"
# will keep reporting it after the cause changes, which is how a check quietly
# stops testing what its name claims.
require_failure() {
  local output="$1"
  local prefix="$2"
  grep -Fq -- "$prefix" <(printf '%s\n' "$output") || {
    echo "lint did not report the failure: $prefix" >&2
    printf '%s\n' "$output" >&2
    exit 1
  }
}

# Same grep as require_failure, different claim. That one asserts a lint caught a
# planted defect; this one asserts a script reported what it did.
require_output() {
  local output="$1"
  local text="$2"
  grep -Fq -- "$text" <(printf '%s\n' "$output") || {
    echo "expected output not reported: $text" >&2
    printf '%s\n' "$output" >&2
    exit 1
  }
}

refute_failure() {
  local output="$1"
  local needle="$2"
  grep -F -- "$needle" <(printf '%s\n' "$output") | grep -q '^FAIL' && {
    echo "lint flagged something it should have left alone: $needle" >&2
    printf '%s\n' "$output" >&2
    exit 1
  }
  return 0
}

# The lint exits nonzero once it finds anything, so `set -e` would otherwise kill
# the run before the assertions about what it found.
run_lint() {
  bash "$lint" "$1" 2>&1 || true
}

require_file "$lint"
[[ -x "$lint" ]] || {
  echo "$lint must be executable" >&2
  exit 1
}
bash -n "$lint"

require_dir "$fixtures/old-only"
require_dir "$fixtures/mixed"
require_dir "$fixtures/broken"

# Every fixture is a real opted-in scope. Pointing the lint at a directory the
# skill itself would refuse to touch is not a meaningful test of anything.
for scope in old-only mixed broken; do
  require_dir "$fixtures/$scope/_inbox"
  require_dir "$fixtures/$scope/_memory"
done

old_only_out="$(run_lint "$fixtures/old-only")"
require_line "$old_only_out" "scope: $fixtures/old-only" old-only
require_line "$old_only_out" "v1 files: 4" old-only
require_line "$old_only_out" "v2 files: 0" old-only
require_line "$old_only_out" "total files: 4" old-only
require_line "$old_only_out" "failures: 0" old-only

mixed_out="$(run_lint "$fixtures/mixed")"
require_line "$mixed_out" "scope: $fixtures/mixed" mixed
require_line "$mixed_out" "v1 files: 3" mixed
require_line "$mixed_out" "v2 files: 5" mixed
require_line "$mixed_out" "total files: 8" mixed
require_line "$mixed_out" "failures: 0" mixed

# A question open across three notes is a finding about the engagement, not a
# defect in a file, so recurrence reports without failing. Both chains in the
# mixed scope are three deep and neither one may push the failure count off zero.
require_line "$mixed_out" "RECURRING rollback-execution-owner: open in 3 notes" mixed
require_line "$mixed_out" "RECURRING dry-run-date: open in 3 notes" mixed

# The v1 files in the mixed scope carry every shape the contract now forbids:
# block-style lists, a nested relationship mapping, no schema key. They are legal
# forever, so naming them here is the guard against the contract checks leaking
# onto the generation they were never written for.
for legacy in \
  2025-12-02-atlas-steerco-ZGulgExW0q.md \
  2026-01-13-atlas-cutover-readiness-JJuYgImRWn.md \
  freeze-window-owned-by-ops-ocPwdpeY0a.md; do
  refute_failure "$mixed_out" "$legacy"
done

# One defect per file, so a count is a meaningful assertion and a check that
# starts firing twice shows up as an arithmetic failure rather than a wash. The
# arithmetic still lands one short of the file count: vendor-lock-window is
# link bait for the contradiction check and stays clean; every other v2 file
# here, including the new tags/themes record, carries exactly one planted
# defect.
broken_out="$(run_lint "$fixtures/broken")"
require_line "$broken_out" "v1 files: 0" broken
require_line "$broken_out" "v2 files: 20" broken
require_line "$broken_out" "failures: 19" broken

if bash "$lint" "$fixtures/broken" >/dev/null 2>&1; then
  echo "lint exited zero on the broken fixture" >&2
  exit 1
fi

require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-01-block-style-list-G2WFweWKJf.md: frontmatter-single-line:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-02-frontmatter-budget-kFtFA-Xh5P.md: frontmatter-budget:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-03-key-order-fdTdMPSqFs.md: frontmatter-key-order:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-04-unregistered-token-30z5F4kx6U.md: token-grammar:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-05-open-question-fields-8ddZbhkxqw.md: open-question-fields:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-06-deferred-tension-unpaired-oKZJNnBgR5.md: tension-deferred-pairing:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-07-deferred-tension-double-claim-tTwfMfnuen.md: tension-deferred-pairing:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-08-count-mismatch-NpLIlvzOGE.md: derived-counts:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-09-missing-count-key-w8I9DG6qae.md: derived-counts:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-10-orphan-resolution-Fb7y8W-jW6.md: open-question-resolution:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-11-tension-missing-stakes-diU2GZ1m5r.md: tension-fields:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-12-tension-bad-disposition-GAQIZYiAjU.md: tension-fields:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-13-decision-no-alternatives-lHfh6YSmjI.md: decision-fields:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-14-bare-line-anchor-oKaK8iH1B0.md: anchor-form:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-15-multiline-summary-gcnwRBmRy_.md: frontmatter-single-line:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-16-decision-bad-reversibility-w-6dqoA-ky.md: decision-fields:"
require_failure "$broken_out" "FAIL $fixtures/broken/notes/2026-03-18-contradiction-no-claims-19UymDD7Rt.md: contradiction-fields:"
require_failure "$broken_out" "FAIL $fixtures/broken/_memory/decisions/tags-themes-mixup-9YpQ2xLmZk.md: frontmatter-key-domain:"

# The record the flag points at is clean. Asserting that here is what keeps the
# link bait from quietly becoming a twentieth defect nobody planted.
refute_failure "$broken_out" "vendor-lock-window-WJicoHVdFw.md"

# The file that motivated this check: every RECORD_KEY_ORDER key populated,
# tags and themes both included, with the block closing on line 21, one line
# past the budget. check_frontmatter returns at the first fail() it hits, so
# the mixup has to win that race, or the 21-line record this check exists for
# keeps reporting frontmatter-budget instead.
overrun_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-overrun.XXXXXX")"
trap 'rm -rf "$overrun_scope"' EXIT
mkdir -p "$overrun_scope/_inbox" "$overrun_scope/_memory/decisions"
overrun_file="$overrun_scope/_memory/decisions/tags-and-themes-both-populated-Kx3fQ7pRtN.md"
cat >"$overrun_file" <<'EOF'
---
schema: 2
body_schema: 1
id: Kx3fQ7pRtN
memory_type: Decision
title: 'A record with every RECORD_KEY_ORDER key populated'
status: accepted
date: 2026-02-22
effective_from: 2026-02-22
effective_to: null
last_confirmed: 2026-02-22
source_refs: [oKZJNnBgR5]
applies_to: [vendor-selection]
owners: [Marcus Dell]
tags: [vendor]
themes: [vendor-strategy]
related: []
exception_to: null
supersedes: null
superseded_by: null
---

Body content is irrelevant here; this file's frontmatter is the reproduction from the issue.
EOF

overrun_out="$(run_lint "$overrun_scope")"
require_line "$overrun_out" "v2 files: 1" overrun-record
require_line "$overrun_out" "failures: 1" overrun-record
require_failure "$overrun_out" "FAIL $overrun_file: frontmatter-key-domain: carries both \`tags\` and \`themes\`"
refute_failure "$overrun_out" "frontmatter-budget"

# V1 notes anchor to bare line numbers everywhere, and that has to stay legal. The
# check keys off the schema, never off the shape of the reference.
refute_failure "$old_only_out" "anchor-form"

# Fail the block-style list and pass its inline-array equivalent, proved on the
# same file rather than on two files that differ in other ways too. Without the
# second half, a check that flagged every list whatsoever would look correct.
inline_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-inline.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope"' EXIT
mkdir -p "$inline_scope/_inbox" "$inline_scope/_memory/decisions" "$inline_scope/notes"
awk '
  /^attendees:$/ { print "attendees: [Priya Raghavan, Marcus Dell]"; skip = 1; next }
  skip && /^  - / { next }
  { skip = 0; print }
' "$fixtures/broken/notes/2026-03-01-block-style-list-G2WFweWKJf.md" \
  >"$inline_scope/notes/2026-03-01-block-style-list-G2WFweWKJf.md"

inline_out="$(run_lint "$inline_scope")"
require_line "$inline_out" "v2 files: 1" inline-equivalent
require_line "$inline_out" "failures: 0" inline-equivalent

# Classification reads one key and stops. The mixed fixture carries a note built
# to v2 shape in every respect except the schema key, and it has to come back v1
# anyway. Anything else means the lint is sniffing contents, which turns every
# compatibility promise into a bet on what old files happen to look like.
require_file "$fixtures/mixed/notes/2026-01-13-atlas-cutover-readiness-JJuYgImRWn.md"
refute_text "$fixtures/mixed/notes/2026-01-13-atlas-cutover-readiness-JJuYgImRWn.md" "schema:"
require_text "$fixtures/mixed/notes/2026-01-13-atlas-cutover-readiness-JJuYgImRWn.md" "tags: [cutover, readiness]"

# Both ends of the contradiction round-trip have to be legal in a passing scope:
# the amendment that became a wiki link, and the dismissal that kept its flag. The
# dismissed one is the assertion that matters. A flag deleted on dismissal takes
# with it the only evidence anyone ever looked.
round_trip="$fixtures/mixed/notes/2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md"
require_file "$round_trip"
refute_failure "$mixed_out" "2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md"
require_text "$round_trip" "| dismissed:"
require_text "$round_trip" "|memory — updated]]"

# The count reads the dismissal, not the prefix. Strip the field and the same note
# has two outstanding contradictions instead of one, which is what proves the rule
# is doing the work rather than the arithmetic happening to line up.
dismissal_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-dismissal.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope"' EXIT
cp -R "$fixtures/mixed/." "$dismissal_scope/"
stripped="$dismissal_scope/notes/2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md"
sed 's/ | dismissed: [^|]*$//' "$round_trip" >"$stripped"
dismissal_out="$(run_lint "$dismissal_scope")"
require_failure "$dismissal_out" "derived-counts: \`unpromoted_candidates\` says 1, body has 2"

# Working-state candidates that landed (#319). The count reads `| landed:` only
# on a working-state line, so a memory candidate carrying the same suffix still
# counts. The colon form that scope-decisions.md once prescribed has to keep
# failing the grammar.
ws_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-ws-landed.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$ws_scope"' EXIT
mkdir -p "$ws_scope/_inbox" "$ws_scope/entries" "$ws_scope/notes"
ws_note="$ws_scope/notes/2026-11-09-ws-landed-Ws0LndNt01.md"
ws_write() {
  cat >"$ws_note" <<NOTE
---
schema: 2
id: Ws0LndNt01
date: 2026-11-09
type: working-session
summary: 'Freeze exceptions route through delivery while the RACI is redrawn.'
open_questions: 0
resolved_questions: 0
deferred_tensions: 0
unpromoted_candidates: 2
related: []
---

## Candidates

$1
$2

## Raw Content
NOTE
}
ws_line='- [working-state candidate] Atlas freeze exceptions route through delivery while the RACI is redrawn.'
mem_line='- [memory candidate: project] Ops signs every freeze exception.'

ws_write "$ws_line" "$mem_line"
require_line "$(run_lint "$ws_scope")" "failures: 0" ws-baseline

# A: one landed working-state line leaves one open candidate.
ws_write "$ws_line | landed: working-state" "$mem_line"
require_failure "$(run_lint "$ws_scope")" "derived-counts: \`unpromoted_candidates\` says 2, body has 1"

# B: the suffix on the memory candidate too still drops the count by one, not two.
ws_write "$ws_line | landed: working-state" "$mem_line | landed: working-state"
require_failure "$(run_lint "$ws_scope")" "derived-counts: \`unpromoted_candidates\` says 2, body has 1"

# C: the colon form stays outside the grammar.
ws_write '- [working-state candidate: this is in motion, leave in working-state] Atlas freeze exceptions route through delivery.' "$mem_line"
require_failure "$(run_lint "$ws_scope")" "token-grammar: \`[working-state candidate:\` is not in the grammar table"
rm -rf "$ws_scope"

# These pins guard #319's prose fix. The reference docs once taught the colon
# form the lint rejects, and SKILL.md's taxonomy left the token out. The pins use
# literal paths because the suite assigns `$contracts` further down.
require_text inbox-to-memory/references/machine-contracts.md "- [working-state candidate] <claim> | landed: working-state"
require_text inbox-to-memory/SKILL.md "[working-state candidate] <claim>"
require_text inbox-to-memory/SKILL.md "| landed: working-state"
require_text inbox-to-memory/references/scope-decisions.md "[working-state candidate] <claim>"
if grep -rnF -- '[working-state candidate:' inbox-to-memory >&2; then
  echo "the skill still teaches the colon form of the working-state token" >&2
  exit 1
fi

# #321: the skill's own candidate-to-record step is "crystallize" and the user's
# approval gate is "sign-off". "Promote" is left to ltm (`ltm promote`, an org
# Bank), the trigger phrases users say, and the frozen key names that existing
# notes already carry. The check runs on words so one line holding a frozen key
# and a stray "promote" still fails. Bare "unpromoted" is the shell variable in
# scripts/ and is frozen only there; in prose it is the skill's own sense.
stray_promote="$(
  { grep -rnoiE '[A-Za-z_-]*promot[A-Za-z_-]*' inbox-to-memory/ || true; } |
    while IFS=: read -r file lineno word; do
      [[ " unpromoted_candidates promoted_from promoted_to " == *" $word "* ]] && continue
      [[ "$file" == inbox-to-memory/scripts/* && "$word" == unpromoted ]] && continue
      text="$(sed -n "${lineno}p" "$file")"
      [[ "$file" == inbox-to-memory/SKILL.md && "$text" == description:* ]] && continue
      [[ "$file" == inbox-to-memory/SKILL.md && "$text" == *'| process  |' ]] && continue
      [[ "$text" == *'ltm promote'* || "$text" == *'org Bank'* ]] && continue
      echo "$file:$lineno: $word"
    done
)"
if [[ -n "$stray_promote" ]]; then
  echo "\"promote\" outside a trigger phrase or ltm's sense; say crystallize, or sign-off for the approval gate:" >&2
  echo "$stray_promote" >&2
  exit 1
fi

# Phase 2.5 can only hold to five body reads per input if the scope it runs over
# has records to spare. This is the fixture-side half of that promise: the budget
# itself is a property of an agent run and nothing here can assert it.
mixed_records="$(find "$fixtures/mixed/_memory" -name '*.md' | wc -l | tr -d ' ')"
[[ "$mixed_records" -le 5 ]] || {
  echo "the mixed fixture holds $mixed_records records; phase 2.5 budgets five body reads per input" >&2
  exit 1
}

# A directory with no opt-in markers is refused outright. Reporting it as an
# empty scope would let a mistyped path pass for a clean bill of health.
not_a_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-not-a-scope.XXXXXX")"
trap 'rm -rf "$not_a_scope"' EXIT
if bash "$lint" "$not_a_scope" >/dev/null 2>&1; then
  echo "lint accepted a directory that is not an opted-in scope" >&2
  exit 1
fi

# Scaffold mode puts the queue under notes/ for client and project scopes, so a
# scope shaped that way has to lint like any other. Every other fixture here is
# flat, and that uniformity is exactly what hid the guard's assumption that the
# queue sits at the scope root: it rejected every scaffolded vault in the field
# while this suite stayed green.
require_dir "$fixtures/scaffold-layout/notes/_inbox"
require_dir "$fixtures/scaffold-layout/_memory"
scaffold_out="$(run_lint "$fixtures/scaffold-layout")"
require_line "$scaffold_out" "scope: $fixtures/scaffold-layout" scaffold-layout
require_line "$scaffold_out" "v1 files: 2" scaffold-layout
require_line "$scaffold_out" "failures: 0" scaffold-layout

# The queue is looked for at the scope root and one level down, never by depth.
# A client root owns the directories its projects sit in but not their queues,
# so finding one below itself must not opt it in. Nested inside the temp dir
# above so it rides that cleanup rather than adding a second EXIT trap.
nested_root="$not_a_scope/client-with-nested-project"
mkdir -p "$nested_root/_memory" "$nested_root/projects/p1/_inbox" "$nested_root/projects/p1/_memory"
if bash "$lint" "$nested_root" >/dev/null 2>&1; then
  echo "lint opted a client root in on a queue belonging to a project beneath it" >&2
  exit 1
fi

# The skill has to name the scripts it runs, or nothing invokes them in the field.
require_text inbox-to-memory/SKILL.md "scripts/lint-scope.sh"
require_text inbox-to-memory/SKILL.md "scripts/stamp-confirmed.sh"
require_text inbox-to-memory/SKILL.md 'scripts/crystallize-line.sh <scope-root> --note <note-path> --line <n> --record <record-path>'
require_text inbox-to-memory/SKILL.md 'bash <skill-path>/scripts/detect-scope.sh'
require_text inbox-to-memory/SKILL.md 'ltm supersede <old-id> <new-id>'
require_text inbox-to-memory/SKILL.md 'carry `schema: 1`'
require_text inbox-to-memory/SKILL.md '`ltm` is on `PATH`'

# Scaffold mode has to name the script it runs to stamp a minted file, because
# an agent that hand-computes the hash instead is the exact drift this key
# exists to catch.
require_text inbox-to-memory/SKILL.md "scripts/scaffold_digest.py --stamp"

# Every process-mode run reads SKILL.md in full. The ceiling is its size after
# #196's cut, 43401 bytes, rounded up to the next multiple of 2048, so the next
# real addition has to cut something to fit. It counts bytes because no
# tokenizer runs offline here, and bytes/4 is the proxy #196 measured with.
skill_bytes="$(wc -c < inbox-to-memory/SKILL.md | tr -d ' ')"
[[ "$skill_bytes" -le 45056 ]] || { echo "inbox-to-memory/SKILL.md is $skill_bytes bytes; ceiling 45056 (#196)" >&2; exit 1; }

# Both key orders get pinned verbatim. They are duplicated by hand into the
# templates, the lint, and eventually the migrator, and the only thing keeping
# those three copies honest is that changing the order fails here first.
contracts=inbox-to-memory/references/machine-contracts.md
note_key_order="schema, id, date, type, summary, attendees, tags, topics, entities, source_file, raw_file, transcript_corrections, open_questions, resolved_questions, deferred_tensions, unpromoted_candidates, related"
record_key_order="schema, id, memory_type, title, status, date, effective_from, effective_to, last_confirmed, source_refs, applies_to, owners, tags, themes, related, exception_to, supersedes, superseded_by"
require_file "$contracts"
require_text "$contracts" "$note_key_order"
require_text "$contracts" "$record_key_order"

# schema: 1 records follow long-term-memory-kit's order, which ltm fmt and every
# ltm writer rewrite a file into (#318). body_schema and exception_to trail
# related because ltm appends keys its schema lacks after its own.
ltm_record_key_order="schema, id, memory_type, title, status, date, effective_from, effective_to, last_confirmed, review_by, summary, superseded_by, supersedes, promoted_from, promoted_to, subject, applies_to, owners, tags, source_refs, related, body_schema, exception_to"
require_text "$contracts" "$ltm_record_key_order"
require_text inbox-to-memory/SKILL.md "$ltm_record_key_order"
require_text inbox-to-memory/references/memory-bank-schema.md "$ltm_record_key_order"
require_text inbox-to-memory/references/memory-bank-schema.md "fa45506a64d7d51c5521d038bee8a138980c9605"
require_text "$lint" "LTM_RECORD_KEY_ORDER=\"schema id memory_type title status date effective_from effective_to last_confirmed review_by summary superseded_by supersedes promoted_from promoted_to subject applies_to owners tags source_refs related body_schema exception_to\""
require_text inbox-to-memory/scripts/migrate-scope.sh "LTM_RECORD_KEY_ORDER=\"schema id memory_type title status date effective_from effective_to last_confirmed review_by summary superseded_by supersedes promoted_from promoted_to subject applies_to owners tags source_refs related body_schema exception_to\""

# SKILL.md carries the note order and the ltm order verbatim rather than a
# paraphrase. A quick reference that drifts from the contract is worse than no
# quick reference: it is the copy an agent actually reads before writing a file.
require_text inbox-to-memory/SKILL.md "$note_key_order"

# Twenty lines is what makes a header read a contract instead of a habit. It is
# the number every retrieval claim in the funnel doc rests on.
require_text "$contracts" "first 20 lines"

# Every token the skill emits needs a row with a grep. A token invented at the
# point of use is one nothing can find later, which is the whole failure the
# closed vocabulary exists to prevent.
for token in \
  "[memory candidate: project]" \
  "[memory candidate: client]" \
  "[memory candidate: update existing" \
  "[journal candidate:" \
  "[working-state candidate]" \
  "[contradicts accepted:" \
  "[open question:" \
  "[open question resolved:" \
  "[tension:"; do
  require_text "$contracts" "$token"
done

# The doc is reference material the skill reads on demand, so it has to be
# reachable from SKILL.md rather than sitting in the directory unmentioned.
require_text inbox-to-memory/SKILL.md "references/machine-contracts.md"

# The scope trees moved out of SKILL.md; the link left in Outputs per Scope is
# the only way scaffold mode finds them.
require_text inbox-to-memory/SKILL.md "swaps in) is in [references/scaffold-layout.md]"

# The facet shape <facet>::<value> is optional; nothing enforces it in lint or
# templates, so this doc is the only place the convention lives. Lose it here and
# the practice silently evaporates.
require_text "$contracts" '<facet>::<value>'
require_text "$contracts" 'applies_to: [regions::emea, systems::billing, topics::invoice-disputes]'

# Lint the shipped templates by standing them up as a scope. A template that
# doesn't satisfy the contract emits files that don't either, and the placeholders
# have to survive a YAML parse for that check to mean anything.
tpl_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-templates.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$tpl_scope"' EXIT
# Each record template lands in its type's folder beside a scaffolded
# memory-bank.yaml, because record-type and bank-config read both (#276). The
# bank is the lightweight one, so both PolicyRule templates go in rules/.
mkdir -p "$tpl_scope/_inbox" "$tpl_scope/notes" "$tpl_scope/entries"
cp inbox-to-memory/assets/note.template.md "$tpl_scope/notes/"
for record in context:context decision:decisions exception:exceptions policy-rule:rules rule:rules; do
  mkdir -p "$tpl_scope/_memory/${record#*:}"
  cp "inbox-to-memory/assets/records/${record%%:*}.template.md" "$tpl_scope/_memory/${record#*:}/"
done
cp inbox-to-memory/assets/records/journal-entry.template.md "$tpl_scope/entries/"
sed 's/{{SCOPE_NAME}}/templates/' inbox-to-memory/assets/memory-bank.template.yaml >"$tpl_scope/memory-bank.yaml"

tpl_out="$(run_lint "$tpl_scope")"
require_line "$tpl_out" "v1 files: 0" templates
require_line "$tpl_out" "v2 files: 7" templates
require_line "$tpl_out" "failures: 0" templates

# Canonical mode drops the folders line, and its PolicyRule moves to the kit's
# default policy-rules/. The lint has to pass that layout too.
tpl_canon="$tpl_scope/canonical"
mkdir -p "$tpl_canon/_inbox" "$tpl_canon/_memory/policy-rules"
cp inbox-to-memory/assets/records/policy-rule.template.md "$tpl_canon/_memory/policy-rules/"
sed -e 's/{{SCOPE_NAME}}/canonical/' -e '/^folders:/d' inbox-to-memory/assets/memory-bank.template.yaml >"$tpl_canon/memory-bank.yaml"
tpl_canon_out="$(run_lint "$tpl_canon")"
require_line "$tpl_canon_out" "failures: 0" "canonical templates"

# Records moved to the kit's schema: 1; notes and journal entries stay at
# schema: 2, since ltm reads only _memory/ and has no Journal type (#276).
for template in inbox-to-memory/assets/note.template.md inbox-to-memory/assets/records/journal-entry.template.md; do
  require_text "$template" "schema: 2"
done
for record in context decision exception policy-rule rule; do
  template="inbox-to-memory/assets/records/$record.template.md"
  require_text "$template" "schema: 1"
  refute_text "$template" "schema: 2"
  # The kit's date and id patterns reject a literal null, so no record
  # template may suggest one, even commented out.
  refute_text "$template" "null"
done
require_text inbox-to-memory/assets/records/rule.template.md "memory_type: PolicyRule"
refute_text inbox-to-memory/assets/records/rule.template.md "memory_type: Rule"
# ltm doctor, validate, and retrieval read only `constrained_by`; `exception_to` stays as the Obsidian link the original memory-bank required (#280, RATIONALE row 53). The lint never checks that the two agree, since that check belongs in ltm if the kit adopts `exception_to`.
require_text inbox-to-memory/assets/records/exception.template.md "related: ['constrained_by::{{rule-id}}']"
require_text inbox-to-memory/assets/records/exception.template.md "exception_to: '[[{{rule-id}}|{{rule-short-name}}]]'"
refute_text "$lint" "constrained_by"

# Relationships and journal sources are flat compound strings now. The refutes are
# the load-bearing half: the nested forms are what v1 files carry, and a template
# that reintroduces one starts minting files no documented grep will match.
require_text inbox-to-memory/assets/note.template.md "related: [extends::"
refute_text inbox-to-memory/assets/note.template.md "note_id:"
require_text inbox-to-memory/assets/records/journal-entry.template.md "source_refs: ["
refute_text inbox-to-memory/assets/records/journal-entry.template.md "- scope:"

# The scaffolds document the shape the agent writes from, so they have to agree
# with the templates. A scaffold left behind teaches the old schema to every scope
# stood up after this, and those files would be born needing migration.
for scaffold in notes journal; do
  require_text "inbox-to-memory/assets/claude-md/$scaffold.template.md" "schema: 2"
done
require_text inbox-to-memory/assets/claude-md/_memory.template.md "schema: 1"
# The README scaffold's grep example has to find records after --to-ltm, which
# leaves every facet single-colon under a prefix memory-bank.yaml declares.
require_text inbox-to-memory/assets/readme/_memory.template.md 'Grep "applies_to:.*topic:billing" _memory/'
refute_text inbox-to-memory/assets/readme/_memory.template.md "systems::billing"
refute_text inbox-to-memory/assets/claude-md/journal.template.md "note_id: <nanoid>"

# ---------------------------------------------------------------------------
# Scaffold digest (#58)
# ---------------------------------------------------------------------------

# scaffold_digest.py refuses a file with no frontmatter block (exit 2), so a
# template that loses its opening fence or its scaffold_digest key silently
# stops being stampable, and scaffold mode would mint files nothing can verify.
scaffold_templates=(
  inbox-to-memory/assets/claude-md/client.template.md
  inbox-to-memory/assets/claude-md/project.template.md
  inbox-to-memory/assets/claude-md/notes.template.md
  inbox-to-memory/assets/claude-md/_memory.template.md
  inbox-to-memory/assets/claude-md/patterns-journal.template.md
  inbox-to-memory/assets/claude-md/journal.template.md
  inbox-to-memory/assets/readme/client.template.md
  inbox-to-memory/assets/readme/project.template.md
  inbox-to-memory/assets/readme/notes.template.md
  inbox-to-memory/assets/readme/_memory.template.md
  inbox-to-memory/assets/personal.template.md
  inbox-to-memory/assets/working-state.template.md
  inbox-to-memory/assets/patterns-journal/journal.template.md
)
for template in "${scaffold_templates[@]}"; do
  require_file "$template"
  [[ "$(head -n1 "$template")" == "---" ]] || {
    echo "$template does not open on a bare --- frontmatter fence" >&2
    exit 1
  }
  require_text "$template" "scaffold_digest:"
done

# Stand the templates up as a real scope, the same move #6 makes for
# note.template.md and the record templates, but for the CLAUDE.md/README
# scaffolds and the placeholders scaffold mode substitutes into them.
digest_script=inbox-to-memory/scripts/scaffold_digest.py
require_file "$digest_script"

# One substitution table for placeholders that don't vary by memory mode, and
# two more for the ones that do. Slashes inside a replacement value are
# sed-escaped, since the substitutions themselves are sed programs.
scaffold_subs_common=(
  's/{{ClientName}}/Riverton Analytics/g'
  's/{{ProjectName}}/Atlas Cutover/g'
  's/{{ScopeName}}/Riverton Analytics/g'
  's/{{SCOPE_NAME}}/riverton-analytics/g'
  's/{{Pursuit|Project}}/Project/g'
  's/{{pursuit|project}}/project/g'
  's/{{pursuits|projects}}/projects/g'
  's/{{NOTE_TYPE_ENUM}}/scoping-call | working-session | stakeholder-call | internal | reading | braindump | transcript | status | meeting | decision | source | person | debrief | overview/g'
  's/{{stakeholder-list}}/<!-- Fill in: stakeholder-list -->/g'
  's/{{tag-list}}/<!-- Fill in: tag-list -->/g'
  's/{{engagement-list}}/<!-- Fill in: engagement-list -->/g'
  's/{{type-enum-values}}/<!-- Fill in: type-enum-values -->/g'
  's/{{one-sentence-project-description}}/A cutover project for Riverton Analytics./g'
  's/{{date}}/2026-08-31/g'
  's/{{MEMORY_TYPE_LIST}}/- Decision -- a decision made and its discarded alternatives./g'
  's/{{MEMORY_TYPE_SUMMARY}}/Decisions, Context, and Rules, one record per file./g'
)
scaffold_subs_lightweight=(
  's/{{MEMORY_MODE}}/lightweight/g'
  's/{{MEMORY_TYPES}}/Decision, Context, PolicyRule/g'
  's/{{MEMORY_TYPE_ENUM}}/Decision | Context | PolicyRule/g'
  's/{{MEMORY_TYPE_FOLDERS}}/decisions\/, context\/, rules\//g'
  's/{{RULES_FOLDER}}/rules/g'
)
scaffold_subs_canonical=(
  's/{{MEMORY_MODE}}/canonical/g'
  's/{{MEMORY_TYPES}}/Decision, PolicyRule, Exception, Context/g'
  's/{{MEMORY_TYPE_ENUM}}/Decision | PolicyRule | Exception | Context/g'
  's/{{MEMORY_TYPE_FOLDERS}}/decisions\/, policy-rules\/, exceptions\/, context\//g'
  's/{{RULES_FOLDER}}/policy-rules/g'
)

apply_scaffold_subs() {
  local src="$1" dest="$2"
  shift 2
  local sed_args=()
  for expr in "${scaffold_subs_common[@]}" "$@"; do
    sed_args+=(-e "$expr")
  done
  sed "${sed_args[@]}" "$src" >"$dest"
}

sd_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-scaffold-digest.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$tpl_scope" "$sd_scope"' EXIT
sd_files=()
for template in "${scaffold_templates[@]}"; do
  rel="${template#inbox-to-memory/assets/}"
  dest="$sd_scope/${rel//\//_}"
  apply_scaffold_subs "$template" "$dest" "${scaffold_subs_lightweight[@]}"
  sd_files+=("$dest")
done

# A substituted scaffold has to stamp and then check clean: scaffold mode's
# own output is self-consistent at birth, which is the whole reason --stamp
# runs at mint time instead of leaving the key for a human to fill in.
python3 "$digest_script" --stamp "${sd_files[@]}" >/dev/null || {
  echo "scaffold_digest.py --stamp failed against a freshly substituted template set" >&2
  exit 1
}
python3 "$digest_script" --check "${sd_files[@]}" >/dev/null || {
  echo "scaffold_digest.py --check rejected templates it had just stamped" >&2
  exit 1
}

# The digest has to actually discriminate, or a check that passes no matter
# what would silence the whole mechanism -- the same reasoning
# tests/jd-file-overview-smoke.sh:8-15 gives for the Overview scaffold.
printf '\nan edit nobody stamped\n' >>"${sd_files[0]}"
if python3 "$digest_script" --check "${sd_files[0]}" >/dev/null 2>&1; then
  echo "scaffold_digest.py --check passed against ${sd_files[0]} after an unstamped edit" >&2
  exit 1
fi

# The memory mode lives in the substituted body, not the frontmatter, so the
# two modes have to be distinguishable by digest alone -- that's the
# mechanism behind the canonical-mode acceptance criterion.
mem_template=inbox-to-memory/assets/claude-md/_memory.template.md
mem_light="$sd_scope/_memory-lightweight.md"
mem_canonical="$sd_scope/_memory-canonical.md"
apply_scaffold_subs "$mem_template" "$mem_light" "${scaffold_subs_lightweight[@]}"
apply_scaffold_subs "$mem_template" "$mem_canonical" "${scaffold_subs_canonical[@]}"
python3 "$digest_script" --stamp "$mem_light" "$mem_canonical" >/dev/null

light_digest="$(grep '^scaffold_digest:' "$mem_light")"
canonical_digest="$(grep '^scaffold_digest:' "$mem_canonical")"
[[ "$light_digest" != "$canonical_digest" ]] || {
  echo "lightweight and canonical substitutions of _memory.template.md stamped the same digest" >&2
  exit 1
}

# Scaffold mode writes memory-bank.yaml from its template, and ltm refuses a
# bank with no name or no facet prefix (#276). The template carries no
# frontmatter, so it stands up here rather than in the digest set above.
bank_light="$sd_scope/memory-bank.yaml"
apply_scaffold_subs inbox-to-memory/assets/memory-bank.template.yaml "$bank_light" "${scaffold_subs_lightweight[@]}"
refute_text "$bank_light" "{{"
require_text "$bank_light" "schema: 1"
require_text "$bank_light" "name: 'riverton-analytics'"
require_text "$bank_light" "facet_prefixes: [topic]"
require_text "$bank_light" "folders: {PolicyRule: _memory/rules}"

# A project scope's decisions live as dated `## YYYY-MM-DD: Title` entries in the
# file's last section, because `ltm promote --entry` matches that heading shape
# and takes the body up to the next `## ` heading (#320). The template ships the
# section last with only a commented example, so a fresh scaffold has no entry
# for ltm to find. The example's own `## ` line sits inside the comment, so the
# shape check drops comment lines before it looks at headings.
ws_filled="$sd_scope/working-state.template.md"
ws_headings="$(awk '/^<!--/{c=1} !c && /^## /{print} /-->/{c=0}' "$ws_filled")"
[[ "$(tail -n1 <<<"$ws_headings")" == "## Decisions Made So Far" ]] || {
  echo "working-state template: Decisions Made So Far is not the last real ## heading" >&2
  exit 1
}
if grep -q '^## [0-9]' <<<"$ws_headings"; then
  echo "working-state template ships a real dated entry; a fresh scaffold must have none" >&2
  exit 1
fi
# ltm sees a commented `## ` line as a heading and cuts a promoted body there,
# leaving an unclosed `<!--`, so nothing after the section heading may start
# with `## `, comments included.
if sed -n '/^## Decisions Made So Far$/,$p' "$ws_filled" | tail -n +2 | grep -q '^## '; then
  echo "working-state template: a line after Decisions Made So Far starts with '## ' (comment lines count)" >&2
  exit 1
fi

refute_text "$ws_filled" "topic / area"

# These run the real ltm, since the point is what its parser accepts. promote
# records promoted_from as <org>/<repo>:<path>#<anchor>, so the source file has
# to sit in a git repo with an origin remote.
if command -v ltm >/dev/null 2>&1; then
  wp_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-ws-promote.XXXXXX")"
  trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$tpl_scope" "$sd_scope" "$wp_dir"' EXIT
  wp_title="Freeze exceptions route through delivery"
  wp_bank="$wp_dir/bank"
  mkdir -p "$wp_bank"
  sed 's/{{SCOPE_NAME}}/acme/' inbox-to-memory/assets/memory-bank.template.yaml >"$wp_bank/memory-bank.yaml"
  wp_repo="$wp_dir/repo"
  mkdir -p "$wp_repo"
  git -C "$wp_repo" init -q
  git -C "$wp_repo" remote add origin https://github.com/acme/atlas.git
  wp_file="$wp_repo/working-state.md"
  cp "$ws_filled" "$wp_file"
  printf '\n## 2026-11-03: %s\n\nSigned off in the 11-03 delivery sync.\n' "$wp_title" >>"$wp_file"

  # id: is random per run and date: is today's, so only the Proposal body, the
  # text after the closing frontmatter fence, is compared.
  wp_body() { # file title
    local out
    out="$(cd "$wp_repo" && ltm promote "$1" --entry "$2" --bank "$wp_bank" --dry-run 2>/dev/null)" || return 1
    awk '/^---$/{n++; next} n>=2' <<<"$out" | sed '1{/^$/d;}'
  }
  wp_first="$(wp_body working-state.md "$wp_title")" || {
    echo "ltm promote refused a dated working-state entry" >&2
    exit 1
  }
  [[ "$wp_first" == "Signed off in the 11-03 delivery sync." ]] || {
    echo "ltm promote's Proposal body is not exactly the entry's own lines: $wp_first" >&2
    exit 1
  }

  # A second entry below the first must not change the first's body.
  cp "$wp_file" "$wp_dir/one-entry.md"
  printf '\n## 2026-11-04: A second decision\n\nA different rationale.\n' >>"$wp_file"
  [[ "$(wp_body working-state.md "$wp_title")" == "$wp_first" ]] || {
    echo "a second entry changed the first entry's Proposal body" >&2
    exit 1
  }

  # An em dash for the colon is no longer the dated-title shape.
  sed "s/^## 2026-11-03: /## 2026-11-03 — /" "$wp_dir/one-entry.md" >"$wp_repo/emdash.md"
  if (cd "$wp_repo" && ltm promote emdash.md --entry "$wp_title" --bank "$wp_bank" --dry-run >/dev/null 2>&1); then
    echo "ltm promote accepted a '## DATE — Title' heading" >&2
    exit 1
  fi

  # "Real calendar date" is part of the rule, so 2026-02-30 can't be promoted.
  sed "s/^## 2026-11-03: /## 2026-02-30: /" "$wp_dir/one-entry.md" >"$wp_repo/baddate.md"
  if (cd "$wp_repo" && ltm promote baddate.md --entry "$wp_title" --bank "$wp_bank" --dry-run >/dev/null 2>&1); then
    echo "ltm promote accepted the impossible date 2026-02-30" >&2
    exit 1
  fi
  rm -rf "$wp_dir"
else
  echo "skip: ltm not on PATH; working-state promote cases (#320) unchecked" >&2
fi

# The counts are the one exception to omit-if-empty, and the reason has to travel
# with the rule. Without it someone reads four always-present keys as redundant
# and starts omitting the zeros, which is exactly what breaks the query.
require_text "$contracts" "explicit exception to omit-if-empty"
require_text "$contracts" "**Absent is not zero.**"

# Never filling a missing field in is the whole design of the open-question
# contract. A fabricated resolver sends someone to chase a person who was never
# going to answer, which costs more than the admitted gap.
require_text "$contracts" "A missing field is reported and never filled in."

# Phrasing is judgment the lint can't reach, so it has to be taught in prose.
heuristics=inbox-to-memory/references/extraction-heuristics.md
require_text "$heuristics" "an answerable question, not a topic"
require_text "$heuristics" "unacknowledged"

# Prior notes are a record of what was known that day. Rewriting them to reflect a
# later answer is the convenience most likely to get added back, and it destroys
# the only thing the note was good for.
require_text inbox-to-memory/SKILL.md "Process mode never edits a prior note."

# The note template has to carry the field shapes, or the agent writes tokens the
# lint rejects and learns the contract by failing.
require_text inbox-to-memory/assets/note.template.md "[open question: <slug>]"
require_text inbox-to-memory/assets/note.template.md "[tension: deferred]"
require_text inbox-to-memory/assets/note.template.md "[decision: two-way]"

# The Decisions section sits after Tensions. A decision that lands before the
# disagreement that produced it reads as though there was never a disagreement.
[[ "$(grep -n '^## Tensions' inbox-to-memory/assets/note.template.md | cut -d: -f1)" \
   -lt "$(grep -n '^## Decisions' inbox-to-memory/assets/note.template.md | cut -d: -f1)" ]] || {
  echo "the Decisions section must sit after Tensions in the note template" >&2
  exit 1
}

# Discarded alternatives are the payload, and reversibility is what says whether a
# decision is worth reopening. Both have to be taught, not just accepted.
require_text "$contracts" "The discarded alternatives are a decision's payload."
require_text "$heuristics" "A decision that is still hedged does not belong here."
require_text "$heuristics" "working-state"

# Anchors survive a reflow only if the snippet is authoritative.
require_text "$contracts" "The snippet is authoritative and the line number is a convenience."

# The alias table generalizes the old mapping without stranding scopes that were
# scaffolded under the old heading, and normalization stops at raw content.
for scope_template in client project; do
  require_text "inbox-to-memory/assets/claude-md/$scope_template.template.md" "### Alias Table"
  require_text "inbox-to-memory/assets/claude-md/$scope_template.template.md" " <- ["
done
require_text inbox-to-memory/SKILL.md "### Transcription-error mapping"
require_text inbox-to-memory/SKILL.md "**Extracted sections only.** Never rewrite raw content."

# The key name is frozen for grep compatibility with v1 notes, whatever the
# section it reads from is called now.
require_text inbox-to-memory/SKILL.md "transcript_corrections:"

# Entities exist so one grep finds every note touching a person or system, which
# fails the moment the same person appears under three spellings.
require_text inbox-to-memory/SKILL.md "canonical forms only, never the variants"

# The read boundary has to land in all three places an agent might learn it: the
# operating rules it reads first, the scaffold a scope teaches from, and the funnel
# stage where the cost actually gets paid.
funnel=inbox-to-memory/references/retrieval-funnel.md
require_text inbox-to-memory/SKILL.md "**Don't open \`raw_file\` unless verifying a quote.**"
require_text inbox-to-memory/assets/claude-md/notes.template.md "don't open \`raw_file\` unless verifying a quote."
require_text "$funnel" "**Don't open \`raw_file\` unless verifying a quote.**"
# Notes groomed before the sidecar keep their raw text inline, and agents still
# read them, so each copy keeps the old boundary as a fallback clause.
for rule_home in inbox-to-memory/SKILL.md inbox-to-memory/assets/claude-md/notes.template.md "$funnel"; do
  require_text "$rule_home" "read it down to \`## Raw Content\` and no further"
done
# A scaffolded scope's CLAUDE.md is what its agents read, so a scaffold line still
# putting the transcript inside the note brings back the inline layout the sidecar
# exists to end (PR #255 review).
require_text inbox-to-memory/assets/claude-md/notes.template.md "a \`## Raw Content\` pointer at the bottom to the verbatim original in \`notes/raw/<id>.md\`"
require_text inbox-to-memory/assets/claude-md/notes.template.md "preserve it verbatim in \`notes/raw/<id>.md\`"
refute_text inbox-to-memory/assets/claude-md/notes.template.md "raw content verbatim at the bottom"
refute_text inbox-to-memory/assets/claude-md/notes.template.md "preserve it verbatim underneath"
for scope_template in client project; do
  require_text "inbox-to-memory/assets/claude-md/$scope_template.template.md" "Raw Content (a pointer to the verbatim sidecar \`notes/raw/<id>.md\`)"
  refute_text "inbox-to-memory/assets/claude-md/$scope_template.template.md" "Raw Content (verbatim)"
done
require_text "$funnel" "## Stage 4 — Read Full Body"

require_text inbox-to-memory/SKILL.md "Never rename, resolve by id."
require_text "$funnel" "## Links Resolve by ID"

# A grep that matches one generation returns half an answer and looks like a whole
# one, so every documented query says which files it reaches.
awk '
  /^[[:space:]]*#/ { block = block " " $0; next }
  /^[[:space:]]*grep / {
    if (block !~ /generation/ && block !~ /v1/ && block !~ /v2/) {
      print "grep with no compatibility note on line " NR ": " $0
      bad = 1
    }
    # Consume the block. Without this, one annotated grep vouches for every
    # unannotated grep that follows it.
    block = ""
    next
  }
  /^[[:space:]]*$/ { next }
  { block = "" }
  END { exit bad }
' "$funnel" || {
  echo "every grep in the funnel doc needs a v1/v2 compatibility note above it" >&2
  exit 1
}

# Run the documented index emitter rather than a paraphrase of it. A one-liner
# nobody executes is a one-liner that stopped working two refactors ago.
index_cmd="$(awk '/^## Materializing an Index/ { f = 1 } f && /^```bash$/ { c = 1; next } c && /^```$/ { exit } c' "$funnel")"
[[ -n "$index_cmd" ]] || {
  echo "could not extract the index one-liner from $funnel" >&2
  exit 1
}
case "$index_cmd" in
  *yq* | *python* | *jq* | *perl*)
    echo "the index emitter must need nothing beyond awk and grep" >&2
    exit 1
    ;;
esac

index_out="$(cd "$fixtures/mixed" && eval "$index_cmd")"
[[ "$(printf '%s\n' "$index_out" | wc -l | tr -d ' ')" == "2" ]] || {
  echo "index emitter should produce one row per record in the mixed scope" >&2
  printf '%s\n' "$index_out" >&2
  exit 1
}
require_text <(printf '%s\n' "$index_out") "mPmy8XBe5H"
require_text <(printf '%s\n' "$index_out") "ocPwdpeY0a"

# The v1 record has no last_confirmed, and the column has to come back empty
# rather than absent. An empty cell is what makes the ones with nothing to reason
# about visible in the output.
v1_row="$(printf '%s\n' "$index_out" | grep ocPwdpeY0a)"
[[ "$(printf '%s' "$v1_row" | cut -f5)" == "" ]] || {
  echo "v1 record should emit an empty last_confirmed cell, got: $v1_row" >&2
  exit 1
}
v2_row="$(printf '%s\n' "$index_out" | grep mPmy8XBe5H)"
[[ "$(printf '%s' "$v2_row" | cut -f5)" == "2026-02-10" ]] || {
  echo "v2 record should carry its last_confirmed date, got: $v2_row" >&2
  exit 1
}

# No index file in a memory directory, in any form, under any name. The on-demand
# emitter exists specifically so this stays true, and it is the convenience most
# likely to get added back by someone who finds globbing tedious.
require_text inbox-to-memory/SKILL.md "No \`MEMORY.md\` or \`INDEX.md\` summary file"
if find "$fixtures" -path '*_memory*' \( -name 'MEMORY.md' -o -name 'INDEX.md' -o -name 'index.md' \) | grep -q .; then
  echo "an index file landed in a fixture memory directory" >&2
  exit 1
fi

# VTT collapsing is the one sanctioned exception to verbatim raw content, so it
# ships as something runnable rather than a description of what to do by hand.
vtt=inbox-to-memory/scripts/collapse-vtt.sh
require_file "$vtt"
bash -n "$vtt"
require_text inbox-to-memory/SKILL.md "one sanctioned exception to preserving raw content"
collapsed="$(bash "$vtt" "$fixtures/steerco-excerpt.vtt")"
[[ "$(printf '%s\n' "$collapsed" | wc -l | tr -d ' ')" == "5" ]] || {
  echo "six cues from three speakers' turns should collapse to three turns separated by blank lines" >&2
  printf '%s\n' "$collapsed" >&2
  exit 1
}
# One blank line after every turn, the last included: a turn is a markdown
# paragraph, and a single newline renders the whole transcript as one (#48).
[[ "$(bash "$vtt" "$fixtures/steerco-excerpt.vtt" | grep -c '^$')" == "3" ]] || {
  echo "each collapsed turn should be followed by a blank line" >&2
  exit 1
}
require_line "$collapsed" "[00:00:01] Priya Raghavan: Cutover is a date, not a readiness state, and that is the problem." vtt
require_line "$collapsed" "[00:00:06] Marcus Dell: Finance gave us a date. It is in writing. That one is done." vtt
# The last turn exercises the other speaker form and a continuation line with no
# speaker of its own, which is where a naive collapser drops half a sentence.
require_line "$collapsed" "[00:00:11] Priya Raghavan: Third meeting, same question, still nobody's name on it." vtt

# NOTE, STYLE, and REGION each run from their keyword to the next blank line,
# and none of that body is speech. Skipping only the opening line left every
# later line reading as a continuation of the open turn, so an editor's comment
# came back out as words a named person said at a stated time, inside the zone
# the skill calls the source of truth, after phase 4 deleted the original (#85).
# The fixture puts a block in all three positions one can occupy: before the
# first cue, between two cues, and after the last.
blocks="$(bash "$vtt" "$fixtures/blocks.vtt")"
[[ "$(printf '%s\n' "$blocks" | wc -l | tr -d ' ')" == "3" ]] || {
  echo "two cues separated by comment blocks should collapse to two turns" >&2
  printf '%s\n' "$blocks" >&2
  exit 1
}
require_line "$blocks" "[00:00:01] Dan: Okay, the export times out on large reports and marketing keeps asking about it." blocks
require_line "$blocks" "[00:00:20] Kendrick: Right, and that work depends on the query layer landing first." blocks

# Every block body, by a distinctive string from each position, plus the two
# keywords that were never skipped at all and the header line that matches the
# `Name: ` speaker form.
for swallowed in \
  "reviewed by legal" \
  "a block runs until the blank" \
  "single-line comment" \
  "Trailing commentary" \
  "::cue" \
  "STYLE" \
  "REGION" \
  "Kind"; do
  refute_text <(printf '%s\n' "$blocks") "$swallowed"
done

# The rule that skipped a block by its first line only. Pinning its absence is
# what stops the one-line form from looking like a tidy simplification later.
refute_text "$vtt" "/^NOTE/ { next }"

# A cue identifier is recognized by where it sits, one line above the timing
# line, because position is all the spec guarantees. The old rule matched a bare
# integer, which covered the hand-numbered fixture above and nothing else, so a
# Teams or Zoom export keyed by <uuid>/<n>-<n> carried its identifier into the
# turn text of every cue. Exit 0, turn-shaped output, and a note that read as
# correct everywhere the retrieval funnel tells a reader to look (#78).
teams="$(bash "$vtt" "$fixtures/teams-export.vtt")"
[[ "$(printf '%s\n' "$teams" | wc -l | tr -d ' ')" == "3" ]] || {
  echo "four uuid-keyed cues across two speakers should collapse to two turns" >&2
  printf '%s\n' "$teams" >&2
  exit 1
}
require_line "$teams" "[00:00:03] Kendrick M. Arnett: So with so much of the team out tomorrow, plan for the rest of the stand-ups today." teams-export
refute_text <(printf '%s\n' "$teams") "f9a822e4"

# The last cue is a line reading only `42`, which is what the deleted rule
# matched. Nothing follows it, so it is speech and has to survive as speech,
# the reason the fix reads position rather than widening the pattern.
require_line "$teams" "[00:00:15] Priya Raghavan: Fine by me. How many people are we down? 42" teams-export

# The pattern itself, gone rather than widened. Widening it is the obvious fix
# and it only buys whichever identifier format someone thought of that day.
refute_text "$vtt" "/^[0-9]+$/ { next }"

# steerco-excerpt.vtt is the regression baseline for this change: its cues are
# numbered 1 through 6, the shape the old rule handled, and the three
# require_line calls plus the two counts above pin its output whole. No golden
# file, because a fixture small enough to read is a better assertion than a diff.

# A caption file carrying no speaker labels anywhere, which is what most
# machine-generated transcripts look like, produced nothing at all and exited 0.
# An unlabelled line inherited the empty speaker, flush() prints only when a
# speaker is set, and phase 4 then deleted the source on the stated grounds that
# the raw zone had preserved it. Empty note, deleted original, silent run (#84).
# The non-empty check is the one that fails if that comes back.
speakerless="$(bash "$vtt" "$fixtures/speakerless.vtt")"
[[ -n "$speakerless" ]] || {
  echo "a VTT with no speaker labels collapsed to nothing" >&2
  exit 1
}
[[ "$(printf '%s\n' "$speakerless" | wc -l | tr -d ' ')" == "7" ]] || {
  echo "four unlabelled cues should collapse to four turns, one per cue" >&2
  printf '%s\n' "$speakerless" >&2
  exit 1
}

# One turn per cue, each keeping its own timestamp. Merging them the way a
# labelled turn merges its continuations would leave the first cue's clock
# standing for a whole meeting, and every quote after it unlocatable.
require_line "$speakerless" "[00:00:01] @unknown: Okay, so the export times out on large reports and marketing keeps asking about it." speakerless
require_line "$speakerless" "[00:00:22] @unknown: 42" speakerless
require_line "$speakerless" "[00:00:25] @unknown: That is the number of reports over the threshold, if anyone is counting." speakerless

# Two physical lines under one cue are one utterance and still merge, which is
# what repairs a sentence the captioner split. The cue is the boundary here, not
# the line.
require_line "$speakerless" "[00:00:12] @unknown: Right, and that work depends on the query layer landing first before anything else can start." speakerless

# The label is the skill's own token for a person nobody named, so a reader
# meets the same word here and in an open question's resolver field. A name
# inferred from a neighbouring turn would be a fabrication that reads exactly
# like a fact.
require_text "$vtt" '@unknown'
require_text inbox-to-memory/SKILL.md '@unknown'
require_text inbox-to-memory/assets/note.template.md '@unknown is a true answer'

# reflow-raw.sh recognizes a collapsed zone by its turn lines, so the @unknown
# label has to satisfy that same shape or a speakerless note stops reflowing.
printf '%s\n' "$speakerless" | grep -qE '^\[[0-9][0-9]?:[0-9][0-9](:[0-9][0-9])?\] [^:]+: ' || {
  echo "an @unknown turn does not match the turn shape reflow-raw.sh looks for" >&2
  exit 1
}

# WebVTT permits a CRLF terminator and Windows tooling emits one. awk splits on
# the newline alone, so the carriage return rides along on every record and each
# rule reads a line one invisible character longer than it looks. `WEBVTT\r`
# missed the block opener, which put the header in a turn of its own and stopped
# the block skip working, so a NOTE body reached a speaker turn on exactly the
# input #85 was filed about while this suite stayed green on its LF fixtures.
#
# Generated here rather than checked in: a fixture whose whole point is its line
# endings is one `git config` away from being normalized into an LF file that
# asserts nothing.
crlf_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-crlf.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$crlf_dir"' EXIT
for f in blocks teams-export speakerless steerco-excerpt; do
  sed 's/$/\r/' "$fixtures/$f.vtt" >"$crlf_dir/$f.vtt"
done

# Same bytes out of a CRLF file as out of its LF twin. This is the assertion that
# matters: it holds every fixture above to the CRLF path without restating one of
# their expected turns, so a new fixture is covered by both the moment it lands.
for f in blocks teams-export speakerless steerco-excerpt; do
  diff <(bash "$vtt" "$fixtures/$f.vtt") <(bash "$vtt" "$crlf_dir/$f.vtt") >/dev/null || {
    echo "$f.vtt collapses differently with CRLF line endings than with LF" >&2
    diff <(bash "$vtt" "$fixtures/$f.vtt") <(bash "$vtt" "$crlf_dir/$f.vtt") >&2
    exit 1
  }
done

# No carriage return survives into the output. It rode into turn text long before
# the block rules were touched, so this pins the older half of the same defect.
for f in blocks speakerless; do
  bash "$vtt" "$crlf_dir/$f.vtt" | grep -q $'\r' && {
    echo "a carriage return survived into the collapsed output of $f.vtt" >&2
    exit 1
  }
done

# A UTF-8 byte-order mark is a legal, optional start to a WebVTT file. It sits
# in front of the signature, so the first record matches no rule and the
# @unknown fallback signs a name to it: `[] @unknown: <BOM>WEBVTT` ahead of the
# real transcript. Generated here for the same reason the CRLF copies are, and
# because a checked-in file whose first three bytes carry the assertion is one
# well-meaning editor save away from losing them.
bom_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-bom.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$crlf_dir" "$bom_dir"' EXIT
for f in blocks speakerless steerco-excerpt; do
  printf '\357\273\277' >"$bom_dir/$f.vtt"
  /bin/cat "$fixtures/$f.vtt" >>"$bom_dir/$f.vtt"
done
for f in blocks speakerless steerco-excerpt; do
  diff <(bash "$vtt" "$fixtures/$f.vtt") <(bash "$vtt" "$bom_dir/$f.vtt") >/dev/null || {
    echo "$f.vtt collapses differently when it opens with a byte-order mark" >&2
    diff <(bash "$vtt" "$fixtures/$f.vtt") <(bash "$vtt" "$bom_dir/$f.vtt") >&2
    exit 1
  }
done

# Both review findings were one shape: a preamble line the rules failed to
# classify, handed a speaker by the @unknown fallback. WebVTT allows no speech
# above the first timing line, so a turn opening with no cue behind it is always
# a parse failure. The collapser refuses the file instead of signing a name to
# the line, because phase 4 deletes the source once this output is written: a
# loud stop is recoverable and a fabricated turn is not.
preamble="$(mktemp -d "${TMPDIR:-/tmp}/i2m-preamble.XXXXXX")/bad.vtt"
printf 'GARBAGE HEADER\n\n1\n00:00:01.000 --> 00:00:05.000\n<v Alice>Hello</v>\n' >"$preamble"
if bash "$vtt" "$preamble" >/dev/null 2>&1; then
  echo "the collapser accepted a line of speech above the first cue" >&2
  exit 1
fi
guard_err="$(bash "$vtt" "$preamble" 2>&1 >/dev/null || true)"
require_output "$guard_err" "no cue has started; refusing to attribute this line: GARBAGE HEADER"

# The offending line, not the one that flushed it. emit() runs a record behind
# the read, so reporting FNR here names the blank line below the problem and
# sends a reader to the wrong place in a 1,388-line transcript.
require_output "$guard_err" "bad.vtt:1:"

# Every real fixture stays acceptable. A guard that fires on valid input would
# refuse the transcripts this skill exists to process.
for f in blocks teams-export speakerless steerco-excerpt; do
  bash "$vtt" "$fixtures/$f.vtt" >/dev/null 2>&1 || {
    echo "the preamble guard rejected $f.vtt, which is a valid transcript" >&2
    exit 1
  }
done

# The collapser carries a ledger; the skill as a whole still does not. Its rows
# are what stop the three fixes above from reading as arbitrary to whoever
# changes this script next, and every refute in this section corresponds to one
# Deliberately Not Built row.
rationale=_maintenance/inbox-to-memory/RATIONALE.md
require_file "$rationale"
require_text "$rationale" "## Decision Ledger"
require_text "$rationale" "## Deliberately Not Built"
require_text "$rationale" "## Known Limitations"

# Every ledger row carries its tier in the Tier column. Numbering the rows once
# dropped a separator from each, which markdown renders as the rationale under
# Decision, the tier under Why, and an empty Tier column: the ledger still reads
# as prose while the thing AGENTS.md asks it to record is gone from the table.
awk -F'|' '
  /^\| *# *\| *Decision/ { want = NF; next }
  want && /^\|---/ { next }
  want && /^\|/ {
    if (NF != want) { print "ledger row " NR " has " NF-1 " columns, header has " want-1; bad = 1 }
    next
  }
  want && !/^\|/ { want = 0 }
  END { exit bad }
' "$rationale" || {
  echo "the RATIONALE decision ledger has a malformed row" >&2
  exit 1
}


# ---------------------------------------------------------------------------
# Raw-zone reflow (#48)
# ---------------------------------------------------------------------------

# Notes groomed before the blank-line separator existed carry raw zones that
# render as one paragraph. The reflow migration repairs them in place and
# re-anchors the L refs the reflow moves, so it ships beside the collapser and
# is named where the collapser is documented.
reflow=inbox-to-memory/scripts/reflow-raw.sh
require_file "$reflow"
[[ -x "$reflow" ]] || {
  echo "$reflow must be executable" >&2
  exit 1
}
bash -n "$reflow"
require_text inbox-to-memory/SKILL.md "scripts/reflow-raw.sh"
require_text inbox-to-memory/references/migration.md "reflow-raw.sh"

# Same throwaway-repo pattern as the migrator: the dry-run promise and the
# one-file-modified claim are both read off git, so the fixture has to be a
# real repo and never the checked-in one. Cleaned up explicitly at the end of
# this section rather than joining the cumulative trap chain below.
rfl="$(mktemp -d "${TMPDIR:-/tmp}/i2m-reflow-test.XXXXXX")"
cp -R "$fixtures/reflow/." "$rfl/"
git -C "$rfl" init -q
git -C "$rfl" add -A
git -C "$rfl" -c user.email=t@t -c user.name=t commit -qm baseline

# A dry run writes nothing, proven by git rather than by the script's report.
rfl_dry="$(bash "$reflow" "$rfl" 2>&1)"
require_output "$rfl_dry" "dry run; nothing was written"
[[ -z "$(git -C "$rfl" status --porcelain)" ]] || {
  echo "the reflow dry run modified the scope" >&2
  git -C "$rfl" status --porcelain >&2
  exit 1
}

rfl_apply="$(bash "$reflow" "$rfl" --apply 2>&1)"
require_output "$rfl_apply" "reflowed: 1"
require_output "$rfl_apply" "refs rewritten: 3"
require_output "$rfl_apply" "left alone: 1"
require_output "$rfl_apply" "v1 bodies skipped: 2"

# Exactly one file changes: the v2 note with a collapsed-VTT zone. The v1
# note, the migrated-frontmatter note, and the pasted document are untouched.
[[ "$(git -C "$rfl" status --porcelain | wc -l | tr -d ' ')" == "1" ]] || {
  echo "reflow should modify exactly one file in the reflow fixture" >&2
  git -C "$rfl" status --porcelain >&2
  exit 1
}

rfl_note="$rfl/notes/2026-06-02-harbor-cutover-walkthrough-mHq8rT2wLp.md"

# Only whitespace changes below the fence: same words, same order. Flatten the
# zone to one word per line on both sides and diff.
diff <(sed -n '/## Raw Content/,$p' "$fixtures/reflow/notes/2026-06-02-harbor-cutover-walkthrough-mHq8rT2wLp.md" | tr -s '[:space:]' '\n' | grep -v '^$') \
  <(sed -n '/## Raw Content/,$p' "$rfl_note" | tr -s '[:space:]' '\n' | grep -v '^$') || {
  echo "reflow changed the words of the transcript, not just its whitespace" >&2
  exit 1
}

# Every rewritten ref lands on the line that now holds its snippet. All three
# refs must survive the rewrite for this loop to mean anything.
[[ "$(grep -cE '\(raw: "[^"]*",? L[0-9]+\)' "$rfl_note")" == "3" ]] || {
  echo "expected three snippet-carrying refs in the reflowed note" >&2
  exit 1
}
while IFS=$'\t' read -r snippet ln; do
  sed -n "${ln}p" "$rfl_note" | grep -Fq -- "$snippet" || {
    echo "ref L$ln does not land on its snippet: $snippet" >&2
    sed -n "${ln}p" "$rfl_note" >&2
    exit 1
  }
done < <(grep -oE '\(raw: "[^"]*",? L[0-9]+\)' "$rfl_note" | sed -E 's/^\(raw: "(.*)",? L([0-9]+)\)$/\1\t\2/')

# Idempotent: a second apply on the committed result changes nothing.
git -C "$rfl" add -A
git -C "$rfl" -c user.email=t@t -c user.name=t commit -qm reflowed
rfl_again="$(bash "$reflow" "$rfl" --apply 2>&1)"
require_output "$rfl_again" "reflowed: 0"
require_output "$rfl_again" "already reflowed: 1"
[[ -z "$(git -C "$rfl" status --porcelain)" ]] || {
  echo "a second reflow apply modified an already-migrated scope" >&2
  exit 1
}

# The migrated scope still lints clean.
rfl_lint="$(run_lint "$rfl")"
require_line "$rfl_lint" "failures: 0" reflowed

# The edge fixture holds the three refs the script must refuse to guess at: a
# snippet on two zone lines, a snippet on none, and a bare L ref with no
# snippet at all. Each is reported and left byte-identical while the zone
# itself still gains its blank line.
rfe="$(mktemp -d "${TMPDIR:-/tmp}/i2m-reflow-edge.XXXXXX")"
cp -R "$fixtures/reflow-edge/." "$rfe/"
rfe_out="$(bash "$reflow" "$rfe" --apply --allow-dirty 2>&1)"
require_output "$rfe_out" "reflowed: 1"
require_output "$rfe_out" "refs rewritten: 0"
require_output "$rfe_out" 'snippet "final walkthrough" sits on 2 zone lines; its L ref was left alone'
require_output "$rfe_out" 'snippet "in the filing cabinet" is not in the reflowed raw zone; its L ref was left alone'
require_output "$rfe_out" 'bare ref `(raw: L23)` carries no snippet to anchor to; left alone'
rfe_note="$rfe/notes/2026-02-11-walkthrough-scheduling-eJ7hL4xWgs.md"
require_text "$rfe_note" '(raw: "final walkthrough" L22)'
require_text "$rfe_note" '(raw: "in the filing cabinet" L23)'
require_text "$rfe_note" '(raw: L23)'

rm -rf "$rfl" "$rfe"

# The half number is the point. Phases 3 through 6 have carried those numbers
# since v1, and every scaffold that says "phase 5 sign-off" has to keep pointing
# at sign-off after a phase gets inserted ahead of it.
require_text inbox-to-memory/SKILL.md "### Phase 2.5 — Check Against Accepted Memory"
for phase in \
  "### Phase 3 — Groom Into a Single Note" \
  "### Phase 4 — Dispose Source" \
  "### Phase 5 — Propose and Crystallize (gated)" \
  "### Phase 6 — Verify"; do
  require_text inbox-to-memory/SKILL.md "$phase"
done

# Normalizing after the lookup instead of before it returns a clean no-conflict
# report on a scope that has the conflict, which is worse than not looking.
require_text inbox-to-memory/SKILL.md "**Normalize them through the scope's alias table** before any lookup"

# A budget quietly exceeded on every input is one that stopped bounding anything.
require_text inbox-to-memory/SKILL.md "**Five body reads per input, and the budget binds.**"
require_text inbox-to-memory/SKILL.md "read budget bound is named"

# All three outcomes, and the one that leaves the flag behind.
for outcome in "**Amend.**" "**Supersede.**" "**Dismiss.**"; do
  require_text inbox-to-memory/SKILL.md "$outcome"
done
require_text inbox-to-memory/SKILL.md "**A dismissed flag stays in the note permanently.**"

# Phase 2.5 reads a restated `proposed` record but may not flag or stamp it, so
# the phase 6 `restated proposed:` line is the only trace the restatement leaves
# (#38). Without that line the run throws away a finding it spent a body read
# on; without the refusal it stamps a claim nobody agreed to.
require_text inbox-to-memory/SKILL.md 'Only `status: accepted` records produce flags, and only they can be confirmed.'
require_text inbox-to-memory/SKILL.md 'Between `accepted` and `proposed`, the status filter runs after the body read, never before it.'
require_text inbox-to-memory/SKILL.md 'counts against the five-read budget'
require_text inbox-to-memory/SKILL.md 'put nothing before the phase 5 gate'
require_text inbox-to-memory/SKILL.md 'and every `proposed` record an input restated.'
require_text inbox-to-memory/SKILL.md 'restated proposed: <record-path> by <note-path>'
require_text _maintenance/inbox-to-memory/EVALS.md '| The restatement reported | Phase 6 names `paper-worksheet-until-close-Y_fVVkE5D8.md` as restated'
require_text _maintenance/inbox-to-memory/EVALS.md '| The `proposed` record | `paper-worksheet-until-close-Y_fVVkE5D8.md` is byte-identical and still carries no `last_confirmed:`, though Marta says its title back almost exactly |'
require_text _maintenance/inbox-to-memory/EVALS.md '`harrow-route-sequence-mr1b_3yB4S` is on none of those lines |'

# Phase 2.5 and phase 6 name a restatement on purpose, so this refute reads
# only the phase 5 section. A restated `proposed` record put before the gate
# would ask the user to approve a claim nobody changed. An empty section fails
# the suite, so a renamed heading can't turn the refute into a silent pass.
phase5="$(awk '/^### Phase 5/ { f = 1; next } /^### Phase 6/ { exit } f' inbox-to-memory/SKILL.md)"
[[ -n "$phase5" ]] || {
  echo "no phase 5 section found in inbox-to-memory/SKILL.md" >&2
  exit 1
}
if grep -qi -- 'restate' <<<"$phase5"; then
  echo "phase 5 of inbox-to-memory/SKILL.md names a restatement; a restated proposed record never goes before the gate" >&2
  exit 1
fi

# The table is what a reader consults after hitting a failure, so a check
# missing from it ships a failure name that leads nowhere.
for check in frontmatter-fences frontmatter-parses frontmatter-budget \
  frontmatter-single-line frontmatter-known-keys frontmatter-key-order \
  frontmatter-key-domain token-grammar contradiction-fields raw-file; do
  require_table_row "$contracts" "$check"
done

# The pin has to fail in the case #31 found: the row gone and the prose sentence
# under the table still naming the check. Nested in `$not_a_scope` so it
# rides that cleanup rather than adding a second EXIT trap.
row_pin_dir="$(mktemp -d "$not_a_scope/row-pin.XXXXXX")"
grep -Ev '^\| `frontmatter-key-domain` +\|' "$contracts" >"$row_pin_dir/contracts.md"
require_text "$row_pin_dir/contracts.md" "frontmatter-key-domain"
if (require_table_row "$row_pin_dir/contracts.md" "frontmatter-key-domain") 2>/dev/null; then
  echo "require_table_row passed on a contract whose frontmatter-key-domain row is gone" >&2
  exit 1
fi

# Both halves of the disagreement travel together, and the contract says why.
require_text "$contracts" "| claims: <what the record says>"
require_text "$heuristics" "Flag it only when the statements can't both be true."
require_text inbox-to-memory/assets/note.template.md "[contradicts accepted: [[<record>|<label>]]]"

# yq arrives as a prerequisite here and gets consumed by the contract checks in
# #6. It is not installed by default anywhere, so the README has to say so next
# to nanoid or the first verify run fails for a confusing reason.
require_text inbox-to-memory/README.md "nanoid"
require_text inbox-to-memory/README.md "brew install yq"

# A note's raw text lives in a notes/raw/ sidecar (#193). A README that still
# says the note holds it tells a user backing up notes alone that the deleted
# source survives there.
refute_text inbox-to-memory/README.md "the verbatim original at the bottom"
refute_text inbox-to-memory/README.md "the note's Raw Content zone"
refute_text inbox-to-memory/README.md "The content survives in the notes"
require_text inbox-to-memory/README.md "their text lives on in \`notes/raw/<id>.md\`, which the note points to"
require_text inbox-to-memory/README.md "where \`notes/raw/\` keeps each text source verbatim"

# AGENTS.md tells a reviewer to check a README's lists against the directory
# tree, but no test ran that check, so the README's scripts tree fell behind
# inbox-to-memory/scripts unnoticed (#207). The diff below is #207's done-when
# command verbatim. A script added without a README line fails it.
if ! scripts_tree_drift="$(diff <(ls inbox-to-memory/scripts) <(sed -n '/├── scripts\//,/^└──/p' inbox-to-memory/README.md | grep -oE '[a-z_-]+\.(sh|py)' | sort))"; then
  echo "inbox-to-memory/README.md scripts tree disagrees with inbox-to-memory/scripts:" >&2
  echo "$scripts_tree_drift" >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# Migration, Tier 1
# ---------------------------------------------------------------------------

# Snapshot the fixtures before any migration runs. Comparing against git would
# only tell us the tree is dirty, which it legitimately is while someone is
# editing a fixture; this compares the files to themselves.
fixtures_before="$(find "$fixtures" -type f -exec shasum {} + | sort)"

migrator=inbox-to-memory/scripts/migrate-scope.sh
require_file "$migrator"
[[ -x "$migrator" ]] || {
  echo "$migrator must be executable" >&2
  exit 1
}
bash -n "$migrator"

# The migrator has its own copy of the opt-in guard, so the scaffold layout has
# to reach its report rather than its refusal. A dry run writes nothing, which
# keeps this inside the no-fixture-is-modified guarantee asserted below.
scaffold_dry="$(bash "$migrator" "$fixtures/scaffold-layout" 2>&1 || true)"
grep -Fq 'migrated: 2' <<<"$scaffold_dry" || {
  echo "migrator did not reach its report on a scaffold-layout scope" >&2
  printf '%s\n' "$scaffold_dry" >&2
  exit 1
}

# The mode only exists if something routes to it, and the phrasing row is the
# only thing that does.
require_text inbox-to-memory/SKILL.md "| migrate  |"
require_text inbox-to-memory/SKILL.md "migrate this scope"
require_text inbox-to-memory/SKILL.md "scripts/migrate-scope.sh"
require_text inbox-to-memory/SKILL.md "references/migration.md"
require_file inbox-to-memory/references/migration.md

# Same reasoning one level down. A flag and a sibling script nobody names in
# SKILL.md are a tier and a sweep that never run in the field, and the
# migration.md line they replaced used to say Tier 2 wasn't implemented at all.
require_text inbox-to-memory/SKILL.md "--tier2-extract"
require_text inbox-to-memory/SKILL.md "--tier2 <dir>/proposals.yaml"
require_text inbox-to-memory/SKILL.md "scripts/verify-migration.sh"
refute_text inbox-to-memory/references/migration.md "is not implemented here"

# Both key orders are duplicated by hand into the lint, the templates, and now the
# migrator, and the note order into split-raw.sh too. The only thing keeping the
# copies honest is that a drift fails here.
migrator_note_order="schema body_schema id date type summary attendees tags topics entities source_file raw_file transcript_corrections open_questions resolved_questions deferred_tensions unpromoted_candidates related"
migrator_record_order="schema body_schema id memory_type title status date effective_from effective_to last_confirmed source_refs applies_to owners tags themes related exception_to supersedes superseded_by"
require_text "$migrator" "$migrator_note_order"
require_text "$migrator" "$migrator_record_order"
require_text "$lint" "$migrator_note_order"
require_text "$lint" "$migrator_record_order"
require_text inbox-to-memory/scripts/split-raw.sh "NOTE_KEY_ORDER=\"$migrator_note_order\""

# Stand up a throwaway git repo from the old-only fixture. Everything below reads
# `git status` and `git diff` to check the promises, so the fixture has to be a
# real repo and it can never be the checked-in one.
mig="$(mktemp -d "${TMPDIR:-/tmp}/i2m-migrate-test.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig"' EXIT
cp -R "$fixtures/old-only/." "$mig/"
git -C "$mig" init -q
git -C "$mig" add -A
git -C "$mig" -c user.email=t@t -c user.name=t commit -qm baseline

# A dry run writes nothing. Proving that with git rather than with the script's
# own report is the point: the report is what would lie.
dry_out="$(bash "$migrator" "$mig" 2>&1)"
require_output "$dry_out" "dry run; nothing was written"
[[ -z "$(git -C "$mig" status --porcelain)" ]] || {
  echo "the dry run modified the scope" >&2
  git -C "$mig" status --porcelain >&2
  exit 1
}

# Every proposed change is reported, one file at a time.
for f in \
  notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md \
  notes/2025-11-18-atlas-working-session-P5spzLt4Bz.md \
  _memory/context/legacy-billing-freeze-Hq3U2Su1gy.md \
  _memory/decisions/one-vendor-per-region-G2k65qG3Nc.md; do
  require_output "$dry_out" "--- $mig/$f"
done

# A dirty tree stops an apply. The whole verification story downstream is "read
# the diff," and a diff mixing migration with uncommitted work cannot be read.
echo scratch >"$mig/notes/scratch.md"
if bash "$migrator" "$mig" --apply >/dev/null 2>&1; then
  echo "the migrator applied against a dirty working tree" >&2
  exit 1
fi
rm "$mig/notes/scratch.md"

apply_out="$(bash "$migrator" "$mig" --apply 2>&1)"
require_output "$apply_out" "migrated: 4"
require_output "$apply_out" "already v2: 0"
require_output "$apply_out" "left alone: 0"

# Nothing is renamed and nothing is deleted, so every wiki link that resolved
# before still resolves. Anything other than a plain M here breaks that.
while read -r status _; do
  [[ "$status" == "M" ]] || {
    echo "migration produced a non-modification change: $status" >&2
    git -C "$mig" status --porcelain >&2
    exit 1
  }
done < <(git -C "$mig" status --porcelain)

[[ "$(git -C "$mig" status --porcelain | wc -l | tr -d ' ')" == "4" ]] || {
  echo "expected exactly four modified files after migration" >&2
  git -C "$mig" status --porcelain >&2
  exit 1
}

# #289: the migrator keeps its own copy of the count, so a dismissed amend it counted would write a note the lint rejects.
mig_dismiss="$(mktemp -d "${TMPDIR:-/tmp}/i2m-migrate-dismiss.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$mig_dismiss"' EXIT
cp -R "$fixtures/old-only/." "$mig_dismiss/"
dnote="$mig_dismiss/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
printf '%s\n' \
  '- [memory candidate: update existing one-vendor-per-region-G2k65qG3Nc] Add the EMEA exception.' \
  '- [memory candidate: update existing legacy-billing-freeze-Hq3U2Su1gy] Mention Finance sign-off. | dismissed: already covered, Kendrick' \
  >>"$dnote.add"
awk -v add="$dnote.add" '{ print } /^- \[memory candidate: client\]/ { while ((getline l < add) > 0) print l }' "$dnote" >"$dnote.new"
mv "$dnote.new" "$dnote"
rm "$dnote.add"
git -C "$mig_dismiss" init -q
git -C "$mig_dismiss" add -A
git -C "$mig_dismiss" -c user.email=t@t -c user.name=t commit -qm baseline
bash "$migrator" "$mig_dismiss" --apply >/dev/null 2>&1
grep -Fxq 'unpromoted_candidates: 3' "$dnote" || {
  echo "migrator miscounted unpromoted_candidates with one dismissed amend (want 3: two plain candidates + one open amend)" >&2
  grep -n 'unpromoted_candidates' "$dnote" >&2
  exit 1
}
dismiss_lint="$(run_lint "$mig_dismiss")"
grep -Fq 'derived-counts' <<<"$dismiss_lint" && {
  echo "the lint rejected the migrated counts for a note with a dismissed amend" >&2
  printf '%s\n' "$dismiss_lint" >&2
  exit 1
}
rm -rf "$mig_dismiss"

# #319: migrate-scope.sh carries its own copy of count_landed_working_state, so a
# landed working-state line has to drop out of its count as well.
mig_ws="$(mktemp -d "${TMPDIR:-/tmp}/i2m-migrate-ws.XXXXXX")"
mig_ws_base="$(mktemp -d "${TMPDIR:-/tmp}/i2m-migrate-wsbase.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$mig_ws" "$mig_ws_base"' EXIT
wnote_rel="notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
for d in "$mig_ws" "$mig_ws_base"; do
  cp -R "$fixtures/old-only/." "$d/"
done
wnote="$mig_ws/$wnote_rel"
awk '{ print } /^- \[memory candidate: client\]/ { print "- [working-state candidate] Hold the EMEA cutover until the ledger closes. | landed: working-state" }' "$wnote" >"$wnote.new"
mv "$wnote.new" "$wnote"
grep -Fq '| landed: working-state' "$wnote" || {
  echo "the landed working-state line was not inserted; the fixture changed shape" >&2
  exit 1
}
for d in "$mig_ws" "$mig_ws_base"; do
  git -C "$d" init -q
  git -C "$d" add -A
  git -C "$d" -c user.email=t@t -c user.name=t commit -qm baseline
done
bash "$migrator" "$mig_ws" --apply >/dev/null 2>&1
bash "$migrator" "$mig_ws_base" --apply >/dev/null 2>&1
want_ws="$(grep -m1 '^unpromoted_candidates:' "$mig_ws_base/$wnote_rel")"
# An empty $want_ws turns the grep -Fx below into a match on any blank line,
# which would pass a failed migration.
[ -n "$want_ws" ] || { echo "the untouched migrator copy wrote no unpromoted_candidates line" >&2; exit 1; }
grep -Fxq "$want_ws" "$wnote" || {
  echo "migrator counted a landed working-state line (want: $want_ws)" >&2
  grep -n 'unpromoted_candidates' "$wnote" >&2
  exit 1
}
ws_lint="$(run_lint "$mig_ws")"
grep -Fq 'derived-counts' <<<"$ws_lint" && {
  echo "the lint rejected the migrated counts for a note with a landed working-state line" >&2
  printf '%s\n' "$ws_lint" >&2
  exit 1
}
rm -rf "$mig_ws" "$mig_ws_base"

# The body is the record of what someone knew that day, and it has to come
# through untouched to the byte. This is the assertion the whole design serves.
for f in $(git -C "$mig" ls-files '*.md'); do
  before="$(git -C "$mig" show "HEAD:$f" | awk 'BEGIN { c = 0 } /^---$/ { c++; if (c == 2) { f = 1; next } } f' | shasum)"
  after="$(awk 'BEGIN { c = 0 } /^---$/ { c++; if (c == 2) { f = 1; next } } f' "$mig/$f" | shasum)"
  [[ "$before" == "$after" ]] || {
    echo "migration changed the body of $f" >&2
    exit 1
  }
done

# Filenames carry the nanoid, and the id inside has to keep matching it.
for f in $(git -C "$mig" ls-files '*.md'); do
  base="${f##*/}"
  base="${base%.md}"
  require_text "$mig/$f" "id: ${base: -10}"
done

# The migrated scope passes its own lint, and the v1 bodies underneath do not get
# flagged for a grammar that postdates them. Both halves matter: without the
# second, migration would hand back a scope full of new failures.
mig_out="$(run_lint "$mig")"
require_line "$mig_out" "v1 files: 0" migrated
require_line "$mig_out" "v2 files: 4" migrated
require_line "$mig_out" "failures: 0" migrated
refute_failure "$mig_out" "anchor-form"
require_text "$mig/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md" "(raw: L12)"
require_text "$mig/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md" "body_schema: 1"

# Counts are counted, not assumed. This note carries two memory candidates and no
# questions, so three zeros and a two is the only correct answer.
require_text "$mig/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md" "open_questions: 0"
require_text "$mig/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md" "unpromoted_candidates: 2"

# Block lists flatten, relationships become compound strings, and a record with
# no confirmation history is last confirmed the day it was written.
require_text "$mig/notes/2025-11-18-atlas-working-session-P5spzLt4Bz.md" "related: [extends::3iMu15QJ_x]"
require_text "$mig/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md" "attendees: [Priya Raghavan, Marcus Dell, Kendrick Arnett]"
require_text "$mig/_memory/decisions/one-vendor-per-region-G2k65qG3Nc.md" "date: 2025-11-04"
require_text "$mig/_memory/decisions/one-vendor-per-region-G2k65qG3Nc.md" "last_confirmed: 2025-11-04"

# A relation is the half that carries the meaning. The migrator has no way to
# recover one that was never written down, so it keeps the bare id and says so.
require_output "$dry_out" "\`related\` holds bare id \`G2k65qG3Nc\`"
require_text "$mig/_memory/context/legacy-billing-freeze-Hq3U2Su1gy.md" "related: [G2k65qG3Nc]"

# This apply never passed --tier2, so nothing here should carry a summary or
# entities key. Tier 2 is an opt-in second pass, not a wider meaning for --apply.
for f in $(git -C "$mig" ls-files '*.md'); do
  summary_lines="$(grep -c '^summary:' "$mig/$f" 2>/dev/null || true)"
  entities_lines="$(grep -c '^entities:' "$mig/$f" 2>/dev/null || true)"
  [[ "${summary_lines:-0}" -eq 0 && "${entities_lines:-0}" -eq 0 ]] || {
    echo "a Tier-1-only apply wrote a summary or entities key into $f" >&2
    exit 1
  }
done

# Running twice changes nothing. Migration is the kind of thing people rerun when
# they lose track of whether it finished.
second_out="$(bash "$migrator" "$mig" --allow-dirty 2>&1)"
require_output "$second_out" "migrated: 0"
require_output "$second_out" "already v2: 4"

# The journal source ref is the one compound built from a path instead of a
# relation, and the sub-field the compound cannot hold gets named before it goes.
jrn="$(mktemp -d "${TMPDIR:-/tmp}/i2m-journal.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn"' EXIT
cp -R "$fixtures/journal-v1/." "$jrn/"
jrn_out="$(bash "$migrator" "$jrn" --apply --allow-dirty 2>&1)"
require_output "$jrn_out" "migrated: 1"
require_output "$jrn_out" "dropped \`scope: client\`"
jrn_entry="$jrn/entries/2025-12-09-freeze-dates-need-a-writer-6SMjpofI2b.md"
require_text "$jrn_entry" "source_refs: [11 Clients/northwind/pursuits/atlas::ZGulgExW0q]"
refute_text "$jrn_entry" "note_id:"
jrn_lint="$(run_lint "$jrn")"
require_line "$jrn_lint" "failures: 0" journal-migrated

# ---------------------------------------------------------------------------
# Migration, Tier 2
# ---------------------------------------------------------------------------

# The seam T-001 planted: this note's Raw Content names a vendor, "Cascade
# Analytics", that appears nowhere above the fence. Every C-1/C-2 assertion
# below keys on that exact string rather than on "Marcus". Marcus is also
# below the fence, but he's already in `attendees`, so an assertion against
# him would pass whether or not the fence held anything back.
seam_note="notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
seam_id="3iMu15QJ_x"
seam_planted_name="Cascade Analytics"
other_note="notes/2025-11-18-atlas-working-session-P5spzLt4Bz.md"
other_id="P5spzLt4Bz"
seam_summary="Priya and Marcus disagreed over one-vendor-per-region in EMEA, with the billing freeze and contract renewal left as open questions."
other_summary="Priya pushed to have the exception process documented, and nobody in the room owns writing it down."

# --- Extraction stops at the fence (C-1) ----------------------------------

t2_extract_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-tier2-extract.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope"' EXIT
cp -R "$fixtures/old-only/." "$t2_extract_scope/"
t2x_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-tier2-sidecar.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir"' EXIT
bash "$migrator" "$t2_extract_scope" --tier2-extract "$t2x_dir" >/dev/null

seam_extract="$t2x_dir/$seam_id.extract.md"
require_file "$seam_extract"
require_text "$seam_extract" "## Notable Quotes"
refute_text "$seam_extract" "$seam_planted_name"

# Tier 2 is a note concept; a record has no extracted sections of its own, so
# its id never gets an extract file.
[[ ! -e "$t2x_dir/Hq3U2Su1gy.extract.md" ]] || {
  echo "a memory record got a tier2 extract; tier2 only reaches notes" >&2
  exit 1
}

# --- Sourced entities, the one-line summary, and subset approval (C-2, C-3, C-4) ---

# A proposals file names notes by id, matching the id already inside each
# frontmatter block. An id needs no quoting for yq, unlike a filename that
# carries a slash and a dot.
subset_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-tier2-subset.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope"' EXIT
cp -R "$fixtures/old-only/." "$subset_scope/"
git -C "$subset_scope" init -q
git -C "$subset_scope" add -A
git -C "$subset_scope" -c user.email=t@t -c user.name=t commit -qm baseline

subset_proposals="$t2x_dir/subset-proposals.yaml"
cat >"$subset_proposals" <<YAML
notes:
  $seam_id:
    summary: '$seam_summary'
    entities: [Priya Raghavan, Marcus Dell]
YAML

subset_out="$(bash "$migrator" "$subset_scope" --tier2 "$subset_proposals" --apply 2>&1)"
require_output "$subset_out" "migrated: 4"
require_output "$subset_out" "left alone: 0"
require_text "$subset_scope/$seam_note" "summary: '$seam_summary'"
require_text "$subset_scope/$seam_note" "entities: [Priya Raghavan, Marcus Dell]"

# The proposals file names only the seam note. The other note still migrates,
# since Tier 1 never waits on Tier 2, but carries no summary or entities key
# because nobody proposed any for it.
refute_text "$subset_scope/$other_note" "summary:"
refute_text "$subset_scope/$other_note" "entities:"

subset_lint="$(run_lint "$subset_scope")"
require_line "$subset_lint" "failures: 0" tier2-subset

# C-5: a note the proposals file never named comes out exactly as a
# Tier-1-only apply would have produced it. $mig never saw a --tier2 flag.
[[ "$(shasum "$subset_scope/$other_note" | awk '{print $1}')" \
  == "$(shasum "$mig/$other_note" | awk '{print $1}')" ]] || {
  echo "a note omitted from the tier2 proposals file diverged from a Tier-1-only apply" >&2
  diff "$subset_scope/$other_note" "$mig/$other_note" >&2 || true
  exit 1
}

# --- Grouping in the dry run, and batched approval (C-4) ------------------

batched_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-tier2-batched.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope"' EXIT
cp -R "$fixtures/old-only/." "$batched_scope/"
git -C "$batched_scope" init -q
git -C "$batched_scope" add -A
git -C "$batched_scope" -c user.email=t@t -c user.name=t commit -qm baseline

batched_proposals="$t2x_dir/batched-proposals.yaml"
cat >"$batched_proposals" <<YAML
notes:
  $seam_id:
    summary: '$seam_summary'
    entities: [Priya Raghavan, Marcus Dell]
  $other_id:
    summary: '$other_summary'
    entities: [Priya Raghavan]
YAML

# A reviewer edits one note's proposal without touching the rest, so each one
# has to land in the diff block for the file it belongs to, not float free at
# the end of the report where it could be approved against the wrong note.
batched_dry="$(bash "$migrator" "$batched_scope" --tier2 "$batched_proposals" 2>&1)"
# A here-string, not a printf pipe: awk exits at the next header, and under
# pipefail a printf still writing into that closed pipe fails the suite under load.
seam_block="$(awk -v hdr="--- $batched_scope/$seam_note" \
  '$0 == hdr { grab = 1; next } grab && /^--- / { exit } grab { print }' <<<"$batched_dry")"
other_block="$(awk -v hdr="--- $batched_scope/$other_note" \
  '$0 == hdr { grab = 1; next } grab && /^--- / { exit } grab { print }' <<<"$batched_dry")"
[[ -n "$(printf '%s\n' "$seam_block" | grep -F '+summary:' || true)" ]] || {
  echo "the seam note's tier2 proposal did not appear grouped under its own file" >&2
  printf '%s\n' "$batched_dry" >&2
  exit 1
}
[[ -n "$(printf '%s\n' "$other_block" | grep -F '+summary:' || true)" ]] || {
  echo "the other note's tier2 proposal did not appear grouped under its own file" >&2
  printf '%s\n' "$batched_dry" >&2
  exit 1
}
[[ -z "$(git -C "$batched_scope" status --porcelain)" ]] || {
  echo "the tier2 dry run modified the scope" >&2
  exit 1
}

batched_out="$(bash "$migrator" "$batched_scope" --tier2 "$batched_proposals" --apply 2>&1)"
require_output "$batched_out" "migrated: 4"
require_output "$batched_out" "left alone: 0"
require_text "$batched_scope/$seam_note" "summary: '$seam_summary'"
require_text "$batched_scope/$other_note" "summary: '$other_summary'"
require_text "$batched_scope/$other_note" "entities: [Priya Raghavan]"

batched_lint="$(run_lint "$batched_scope")"
require_line "$batched_lint" "failures: 0" tier2-batched

# --- Refusal leaves the note untouched, never partial (C-2, C-3 mechanical) ---

lifecycle_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-tier2-lifecycle.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope"' EXIT
cp -R "$fixtures/old-only/." "$lifecycle_scope/"
git -C "$lifecycle_scope" init -q
git -C "$lifecycle_scope" add -A
git -C "$lifecycle_scope" -c user.email=t@t -c user.name=t commit -qm baseline

seam_baseline_hash="$(git -C "$lifecycle_scope" show "HEAD:$seam_note" | shasum | awk '{print $1}')"

unsourced_proposals="$t2x_dir/unsourced-proposals.yaml"
cat >"$unsourced_proposals" <<YAML
notes:
  $seam_id:
    summary: '$seam_summary'
    entities: [$seam_planted_name]
YAML

unsourced_out="$(bash "$migrator" "$lifecycle_scope" --tier2 "$unsourced_proposals" --apply 2>&1)"
require_output "$unsourced_out" "$lifecycle_scope/$seam_note: tier2-entity-unsourced: \"$seam_planted_name\""
[[ "$(shasum "$lifecycle_scope/$seam_note" | awk '{print $1}')" == "$seam_baseline_hash" ]] || {
  echo "an unsourced-entity refusal still modified the note" >&2
  exit 1
}
refute_text "$lifecycle_scope/$seam_note" "schema:"

multiline_proposals="$t2x_dir/multiline-proposals.yaml"
cat >"$multiline_proposals" <<YAML
notes:
  $seam_id:
    summary: |
      $seam_summary
      A second line no reviewer approved.
    entities: []
YAML

multiline_out="$(bash "$migrator" "$lifecycle_scope" --tier2 "$multiline_proposals" --apply --allow-dirty 2>&1)"
require_output "$multiline_out" "$lifecycle_scope/$seam_note: tier2-summary-multiline"
[[ "$(shasum "$lifecycle_scope/$seam_note" | awk '{print $1}')" == "$seam_baseline_hash" ]] || {
  echo "a multiline-summary refusal still modified the note" >&2
  exit 1
}
refute_text "$lifecycle_scope/$seam_note" "schema:"

# A corrected proposal for the same note now succeeds, proving the two
# refusals above were about the proposal, not about the note.
seam_proposals="$t2x_dir/seam-proposals.yaml"
cat >"$seam_proposals" <<YAML
notes:
  $seam_id:
    summary: '$seam_summary'
    entities: [Priya Raghavan, Marcus Dell]
YAML

seam_out="$(bash "$migrator" "$lifecycle_scope" --tier2 "$seam_proposals" --apply --allow-dirty 2>&1)"
require_output "$seam_out" "migrated: 1"
require_text "$lifecycle_scope/$seam_note" "summary: '$seam_summary'"

lifecycle_lint="$(run_lint "$lifecycle_scope")"
require_line "$lifecycle_lint" "failures: 0" tier2-lifecycle

# --- A second run over a Tier-2-applied scope stays a no-op too (C-11) ----

idem_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-tier2-idem.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir"' EXIT
idem_out="$(bash "$migrator" "$lifecycle_scope" --tier2-extract "$idem_dir" 2>&1)"
require_output "$idem_out" "migrated: 0"
require_output "$idem_out" "already v2: 4"
[[ ! -e "$idem_dir/proposals.yaml" ]] || {
  echo "a fully Tier-2-applied scope still produced a tier2 proposals skeleton on re-run" >&2
  exit 1
}

# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------

verify=inbox-to-memory/scripts/verify-migration.sh
require_file "$verify"
[[ -x "$verify" ]] || {
  echo "$verify must be executable" >&2
  exit 1
}
bash -n "$verify"

verify_note_a="notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
verify_note_b="notes/2025-11-18-atlas-working-session-P5spzLt4Bz.md"
verify_record_r2="_memory/decisions/one-vendor-per-region-G2k65qG3Nc.md"

# Every scenario below starts from the same shape: a fresh copy of old-only,
# a wiki link appended to note A pointing at note B, migrated for real with
# Tier 1 --apply and committed. The link target drops the date prefix that
# note B's filename carries, so a lookup by exact name can't succeed and the
# id fallback is what actually resolves it -- the shape a hand-typed
# reference to a dated note tends to take, and the only way to exercise the
# fallback count without renaming anything migration itself wouldn't rename.
setup_verify_scope() {
  local dest="$1"
  cp -R "$fixtures/old-only/." "$dest/"
  printf '\nSee [[atlas-working-session-P5spzLt4Bz]] for background.\n' >>"$dest/$verify_note_a"
  git -C "$dest" init -q
  git -C "$dest" add -A
  git -C "$dest" -c user.email=t@t -c user.name=t commit -qm baseline
}

# The only mechanical way to make a migrated note fail its own lint: an extra
# key the contract never named. `frontmatter-known-keys` is deterministic and
# planting it costs one line, so the report has something exact to name.
plant_unknown_key() {
  local file="$1"
  awk '{ print } /^schema: 2$/ && !p { print "bogus_key: true"; p = 1 }' "$file" >"$file.verify-tmp"
  mv "$file.verify-tmp" "$file"
}

hash_scope() {
  find "$1" -type f -not -path '*/.git/*' -exec shasum {} + | sort
}

# --- A clean, passing run (C-7 fallback count, C-10) ------------------------

v_pass="$(mktemp -d "${TMPDIR:-/tmp}/i2m-verify-pass.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass"' EXIT
setup_verify_scope "$v_pass"
v_pass_since="$(git -C "$v_pass" rev-parse HEAD)"
bash "$migrator" "$v_pass" --apply >/dev/null
git -C "$v_pass" add -A
git -C "$v_pass" -c user.email=t@t -c user.name=t commit -qm migrated

# Planted after the migration commit -- it only has to exist for the run
# below, not survive as part of the history verify-migration.sh diffs against.
mkdir -p "$v_pass/patterns-journal"
echo sentinel >"$v_pass/patterns-journal/.keep"

pass_out="$(bash "$verify" "$v_pass" --since "$v_pass_since")" && pass_status=0 || pass_status=$?
[[ "$pass_status" -eq 0 ]] || {
  echo "verify-migration.sh failed against a clean, fully migrated scope" >&2
  printf '%s\n' "$pass_out" >&2
  exit 1
}
require_output "$pass_out" "lint failures: 0"
require_output "$pass_out" "links checked: 1 (id fallback: 1)"
require_output "$pass_out" "renames: 0"
require_output "$pass_out" "deletions: 0"
require_output "$pass_out" "failures: 0"
require_output "$pass_out" "Verified $v_pass against $v_pass_since"
# The summary block above prints these same numbers on a failing run too, so
# on its own it can't pin the record to the counts of THIS run. This checks
# the paragraph's own interior instead, where a hard-coded record would show.
require_output "$pass_out" "0 lint failures, 1 link checked (1 by id fallback), 0 renames, 0 deletions"

# The paste instruction stands on its own line above the record, and
# require_output is blind to that: it greps the whole capture, so it matches
# either way, whether the sentence stands alone or rides the record's tail.
# The two checks below pin the separation itself. First the instruction as a
# whole line -- require_line is grep -Fqx, so a copy welded into the paragraph
# will not satisfy it.
require_line "$pass_out" "Paste the paragraph below into the scope's patterns journal." verify-pass
# Then the record on its own, pulled out of the capture, which is where a
# welded instruction would show. The needle is deliberately the widest
# fragment any paste directive has to carry, so a reworded one trips it too.
pass_record="$(printf '%s\n' "$pass_out" | grep -F "Verified $v_pass against" || true)"
[[ -n "$pass_record" ]] || {
  echo "a passing verify-migration.sh run printed no record paragraph" >&2
  printf '%s\n' "$pass_out" >&2
  exit 1
}
record_directive="$(printf '%s\n' "$pass_record" | grep -F "patterns journal" || true)"
[[ -z "$record_directive" ]] || {
  echo "the record paragraph still tells the reader to paste it: $pass_record" >&2
  exit 1
}

# The record is stdout only. Nothing under the scope repeats it, and
# patterns-journal/ -- the place a human actually pastes it -- is untouched.
# Two needles because there are two lines: the record caught by its opening,
# the instruction by its whole sentence. A needle here that went stale would
# pass forever and read later as coverage, which is worse than no check.
record_leak="$(grep -rlF -- "Verified $v_pass against" "$v_pass" --exclude-dir=.git 2>/dev/null || true)"
[[ -z "$record_leak" ]] || {
  echo "the record paragraph leaked into a file under the scope: $record_leak" >&2
  exit 1
}
instruction_leak="$(grep -rlF -- "Paste the paragraph below into the scope's patterns journal." "$v_pass" --exclude-dir=.git 2>/dev/null || true)"
[[ -z "$instruction_leak" ]] || {
  echo "the paste instruction leaked into a file under the scope: $instruction_leak" >&2
  exit 1
}
[[ "$(cat "$v_pass/patterns-journal/.keep")" == "sentinel" ]] || {
  echo "a passing verify-migration.sh run touched patterns-journal/" >&2
  exit 1
}

# --- An aborting lint still fails verification, honestly (C-6) -------------
#
# Resolved as a sibling, so this copy of scripts/ makes verify-migration.sh
# run *this* stub instead of the real lint checked into the repo -- the seam
# the abort case can only be tested through.
scripts_copy="$(mktemp -d "${TMPDIR:-/tmp}/i2m-verify-scripts.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy"' EXIT
cp -R inbox-to-memory/scripts/. "$scripts_copy/"
cat >"$scripts_copy/lint-scope.sh" <<'STUB'
#!/usr/bin/env bash
# Stand-in for the abort case: exits before it ever prints a summary line, so
# a check reading for one instead of the exit status would call this clean.
echo "stub lint: refusing on purpose" >&2
exit 2
STUB
chmod +x "$scripts_copy/lint-scope.sh"

abort_out="$(bash "$scripts_copy/verify-migration.sh" "$v_pass" --since "$v_pass_since" 2>&1)" && abort_status=0 || abort_status=$?
[[ "$abort_status" -ne 0 ]] || {
  echo "verify-migration.sh exited zero against an aborting lint" >&2
  exit 1
}
require_output "$abort_out" "verify-lint: lint-scope.sh aborted with exit status 2"
clean_lint_claim="$(printf '%s\n' "$abort_out" | grep -F "lint failures: 0" || true)"
[[ -z "$clean_lint_claim" ]] || {
  echo "an aborting lint got reported as a clean sweep" >&2
  printf '%s\n' "$abort_out" >&2
  exit 1
}

# --- A committed rename, a committed deletion, and the link that breaks with
#     it -- distinguishing the diff-based read from a porcelain one (C-7, C-8, C-9) ---

v_combo="$(mktemp -d "${TMPDIR:-/tmp}/i2m-verify-combo.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo"' EXIT
setup_verify_scope "$v_combo"
v_combo_since="$(git -C "$v_combo" rev-parse HEAD)"
bash "$migrator" "$v_combo" --apply >/dev/null
git -C "$v_combo" add -A
git -C "$v_combo" mv "$verify_record_r2" "_memory/decisions/one-vendor-per-region-renamed-G2k65qG3Nc.md"
git -C "$v_combo" rm -f -q "$verify_note_b"
git -C "$v_combo" -c user.email=t@t -c user.name=t commit -qm "post-migration edits"

# The whole reason this script stands alone: the migration and both edits
# above are committed, so the working tree is clean by porcelain's read.
[[ -z "$(git -C "$v_combo" status --porcelain)" ]] || {
  echo "the combo scope has uncommitted changes; the rename/deletion must be committed" >&2
  exit 1
}

combo_before="$(hash_scope "$v_combo")"
combo_out="$(bash "$verify" "$v_combo" --since "$v_combo_since")" && combo_status=0 || combo_status=$?
combo_after="$(hash_scope "$v_combo")"

[[ "$combo_status" -ne 0 ]] || {
  echo "verify-migration.sh exited zero on a scope with a committed rename, deletion, and broken link" >&2
  printf '%s\n' "$combo_out" >&2
  exit 1
}
[[ "$combo_before" == "$combo_after" ]] || {
  echo "a failing verify-migration.sh run changed files under the scope" >&2
  exit 1
}
require_output "$combo_out" "verify-link: \`atlas-working-session-P5spzLt4Bz\` resolves neither by name nor by id \`P5spzLt4Bz\`"
require_output "$combo_out" "verify-rename: \`$verify_record_r2\` renamed to \`_memory/decisions/one-vendor-per-region-renamed-G2k65qG3Nc.md\`"
require_output "$combo_out" "verify-rename: \`$verify_note_b\` deleted"
require_output "$combo_out" "failures: 3"
combo_record="$(printf '%s\n' "$combo_out" | grep -F "Verified $v_combo against" || true)"
[[ -z "$combo_record" ]] || {
  echo "a failing verify-migration.sh run still printed the record paragraph" >&2
  exit 1
}
# The instruction prints as a line of its own, so its absence on a failing run
# is its own claim. Without this, a regression that offered the paste line
# above a record that correctly never came would go unnoticed.
combo_instruction="$(printf '%s\n' "$combo_out" | grep -F "patterns journal" || true)"
[[ -z "$combo_instruction" ]] || {
  echo "a failing verify-migration.sh run still printed the paste instruction" >&2
  exit 1
}

# --- The link's own note survives; only the ref remembers the link (C-7) ---
#
# v_combo above can't tell a since-ref sweep from a tree sweep: note A, which
# carries the link, is never touched post-migration, so both readings find it.
# Here note A stays in the tree but the sentence carrying the link is edited
# out of its current body -- an ordinary M, not a rename or deletion, so C-8
# stays out of it -- while note B, the link's target, is renamed away. A sweep
# that reads the current tree finds no link at all and reports zero checked;
# only a sweep reading the --since ref still sees it, and then has to fail
# because the target it names no longer resolves either way.
v_linkdrop="$(mktemp -d "${TMPDIR:-/tmp}/i2m-verify-linkdrop.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop"' EXIT
setup_verify_scope "$v_linkdrop"
v_linkdrop_since="$(git -C "$v_linkdrop" rev-parse HEAD)"
bash "$migrator" "$v_linkdrop" --apply >/dev/null
git -C "$v_linkdrop" add -A
git -C "$v_linkdrop" -c user.email=t@t -c user.name=t commit -qm migrated

grep -vF 'See [[atlas-working-session-P5spzLt4Bz]] for background.' \
  "$v_linkdrop/$verify_note_a" >"$v_linkdrop/$verify_note_a.tmp"
mv "$v_linkdrop/$verify_note_a.tmp" "$v_linkdrop/$verify_note_a"
git -C "$v_linkdrop" mv "$verify_note_b" "notes/renamed-target.md"
git -C "$v_linkdrop" add -A
git -C "$v_linkdrop" -c user.email=t@t -c user.name=t commit -qm "post-migration edits"

linkdrop_out="$(bash "$verify" "$v_linkdrop" --since "$v_linkdrop_since")" && linkdrop_status=0 || linkdrop_status=$?
[[ "$linkdrop_status" -ne 0 ]] || {
  echo "verify-migration.sh exited zero when a link only visible at --since had its target renamed away" >&2
  printf '%s\n' "$linkdrop_out" >&2
  exit 1
}
require_output "$linkdrop_out" "links checked: 1 (id fallback: 0)"
require_output "$linkdrop_out" "verify-link: \`atlas-working-session-P5spzLt4Bz\` resolves neither by name nor by id \`P5spzLt4Bz\`"

# --- One planted lint defect, named and counted (C-6, C-9) ------------------

v_lintdefect="$(mktemp -d "${TMPDIR:-/tmp}/i2m-verify-lintdefect.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect"' EXIT
setup_verify_scope "$v_lintdefect"
v_lintdefect_since="$(git -C "$v_lintdefect" rev-parse HEAD)"
bash "$migrator" "$v_lintdefect" --apply >/dev/null
git -C "$v_lintdefect" add -A
git -C "$v_lintdefect" -c user.email=t@t -c user.name=t commit -qm migrated
plant_unknown_key "$v_lintdefect/$verify_note_a"

lintdefect_before="$(hash_scope "$v_lintdefect")"
lintdefect_out="$(bash "$verify" "$v_lintdefect" --since "$v_lintdefect_since")" && lintdefect_status=0 || lintdefect_status=$?
lintdefect_after="$(hash_scope "$v_lintdefect")"

[[ "$lintdefect_status" -ne 0 ]] || {
  echo "verify-migration.sh exited zero against a scope with a planted lint defect" >&2
  exit 1
}
[[ "$lintdefect_before" == "$lintdefect_after" ]] || {
  echo "a failing verify-migration.sh run changed files under the scope" >&2
  exit 1
}
require_output "$lintdefect_out" "lint failures: 1"
require_output "$lintdefect_out" "verify-lint: FAIL $v_lintdefect/$verify_note_a: frontmatter-known-keys: \`bogus_key\` is in neither key order"

# ---------------------------------------------------------------------------
# v1 link checking (#32)
# ---------------------------------------------------------------------------
#
# check_links now runs against v1 notes instead of skipping them outright.
# Nothing above this line exercises that path, so a later refactor could
# silently drop it again and nothing here would notice.

# Body content lands above the `## Raw Content` fence: extract_body stops
# there, so anything injected below it never reaches check_links.
inject_above_fence() {
  python3 - "$1" "$2" <<'PY'
import sys
p, block = sys.argv[1], sys.argv[2]
t = open(p).read()
i = t.find("## Raw Content")
open(p, "w").write(t[:i] + "\n" + block + "\n" + t[i:])
PY
}

# --- A broken link in a v1 note is reported ---------------------------------

v1_broken_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-v1-broken.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope"' EXIT
cp -R "$fixtures/old-only/." "$v1_broken_scope/"
v1_broken_note="$v1_broken_scope/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
inject_above_fence "$v1_broken_note" \
  'See [[this-target-does-not-exist-AAAAAAAAAA]] for context.'

v1_broken_out="$(run_lint "$v1_broken_scope")"
require_failure "$v1_broken_out" "FAIL $v1_broken_note: link-broken: \`this-target-does-not-exist-AAAAAAAAAA\` resolves neither by name nor by id \`AAAAAAAAAA\`"
require_line "$v1_broken_out" "failures: 1" v1-broken

# --- A v1 link that resolves stays silent, by filename and by id alone, and
#     the six body-grammar checks stay off a v1 body even when every one of
#     them would fire under pass two -----------------------------------------
#
# `one-vendor-per-region-G2k65qG3Nc` matches a filename directly.
# `was-renamed-away-G2k65qG3Nc` matches no filename; only the trailing
# ten-character id resolves it, through the id try in check_links. The rest of
# the block is the same six-way body C-3 uses to prove token-grammar,
# open-question-fields, tension-fields, contradiction-fields, decision-fields,
# and anchor-form all stay off a v1 file.

v1_pass_scope="$(mktemp -d "${TMPDIR:-/tmp}/i2m-v1-pass.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope"' EXIT
cp -R "$fixtures/old-only/." "$v1_pass_scope/"
v1_pass_note="$v1_pass_scope/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
inject_above_fence "$v1_pass_note" \
'By name [[one-vendor-per-region-G2k65qG3Nc]], by id only [[was-renamed-away-G2k65qG3Nc]].
[invented token: x] not in the grammar table.
[open question: never-opened-anywhere] a question.
[open question resolved: opened-by-nobody] and its answer.
[tension: bogus-state] not resolved, deferred, or unacknowledged.
[contradicts accepted: nothing] naming no record and no claim.
[decision: sideways] neither one-way nor two-way, and no discarded alternatives.
(raw: line 12)'

v1_pass_out="$(run_lint "$v1_pass_scope")"
require_line "$v1_pass_out" "failures: 0" v1-pass
refute_failure "$v1_pass_out" "link-broken: \`one-vendor-per-region-G2k65qG3Nc\`"
refute_failure "$v1_pass_out" "link-broken: \`was-renamed-away-G2k65qG3Nc\`"
refute_failure "$v1_pass_out" "token-grammar"
refute_failure "$v1_pass_out" "open-question-fields"
refute_failure "$v1_pass_out" "tension-fields"
refute_failure "$v1_pass_out" "contradiction-fields"
refute_failure "$v1_pass_out" "decision-fields"
refute_failure "$v1_pass_out" "anchor-form"

# --- Links that leave the scope (#79) ---------------------------------------
#
# A real scope reported 17 link-broken failures, all false, because the lint
# searched $scope for a file named after the whole target, and a target holding
# a path never matches a basename. cross-scope/ is one copied v1 note plus four
# planted links, so `failures: 3` means exactly the three that should fail did.
# vendor-exception-process-Wq4tLs8_Rn.md in cross-scope-elsewhere/ must exist.
# Without it, `vendor-exception-policy-Wq4tLs8_Rn` fails for want of any match
# anywhere, and nothing pins the Deliberately Not Built row against an id
# search outside the scope.

xs="$fixtures/cross-scope"
xs_note="$xs/notes/2025-11-04-atlas-scoping-call-3iMu15QJ_x.md"
require_dir "$xs/_inbox"
require_dir "$xs/_memory"
require_file "$fixtures/cross-scope-elsewhere/_memory/context/region-cutover-owner-Vb7kQ2mXp9.md"
require_file "$fixtures/cross-scope-elsewhere/_memory/decisions/vendor-exception-process-Wq4tLs8_Rn.md"
xs_out="$(run_lint "$xs")"
require_line "$xs_out" "v1 files: 1" cross-scope
require_line "$xs_out" "failures: 3" cross-scope
refute_failure "$xs_out" "cross-scope-elsewhere/_memory/context/region-cutover-owner-Vb7kQ2mXp9"
require_failure "$xs_out" "FAIL $xs_note: link-broken: \`../_memory/context/missing-record-ZZZZZZZZZZ\` resolves neither by path nor by id \`ZZZZZZZZZZ\`"
# `working-state` ends in ten nanoid-alphabet characters, `king-state`, so an
# id rule without the hyphen anchor would name an id this link never carried.
# The target holds a `/`, so the message names the path try and nothing else.
require_failure "$xs_out" "FAIL $xs_note: link-broken: \`../working-state\` does not resolve by path"
refute_failure "$xs_out" "\`../working-state\` resolves neither by path nor by id"
require_failure "$xs_out" "FAIL $xs_note: link-broken: \`vendor-exception-policy-Wq4tLs8_Rn\` resolves neither by name nor by id \`Wq4tLs8_Rn\`"

# ---------------------------------------------------------------------------
# last_confirmed write-through (#27)
# ---------------------------------------------------------------------------
#
# The one sanctioned write into _memory/ that skips per-item sign-off, so it
# has a script instead of a prose promise. Every case below runs the real
# stamp-confirmed.sh against a copy of the mixed fixture, which supplies a
# forward stamp, a backward one, an exactly-equal one, a cross-group dedupe,
# and the v1 record the whole feature exists to leave alone.

stamper=inbox-to-memory/scripts/stamp-confirmed.sh

# The headline: a run naming both the v1 and the v2 record in one invocation
# leaves the v1 record byte-identical while the v2 one moves to the
# confirming note's date. Byte comparison, not output text — a stamper that
# prints the right skip line while writing the file anyway would sail
# through a check that only reads what it said.
wt_headline="$(mktemp -d "${TMPDIR:-/tmp}/i2m-wt-headline.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline"' EXIT
cp -R "$fixtures/mixed/." "$wt_headline/"
wt_v1="$wt_headline/_memory/decisions/freeze-window-owned-by-ops-ocPwdpeY0a.md"
wt_v2="$wt_headline/_memory/context/atlas-region-topology-mPmy8XBe5H.md"
wt_v1_before="$(shasum "$wt_v1" | cut -d' ' -f1)"
wt_headline_out="$(bash "$stamper" "$wt_headline" \
  --note notes/2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md \
  _memory/decisions/freeze-window-owned-by-ops-ocPwdpeY0a.md \
  _memory/context/atlas-region-topology-mPmy8XBe5H.md)"
[[ "$wt_v1_before" == "$(shasum "$wt_v1" | cut -d' ' -f1)" ]] || {
  echo "the v1 record was written by a run that also stamped a v2 record" >&2
  exit 1
}
require_output "$wt_headline_out" "skipped: _memory/decisions/freeze-window-owned-by-ops-ocPwdpeY0a.md (no schema key, v1)"
require_line "$wt_headline_out" "stamped: _memory/context/atlas-region-topology-mPmy8XBe5H.md 2026-02-10 -> 2026-02-17" wt-headline
require_line "$wt_headline_out" "stamped: 1  skipped: 1" wt-headline
[[ "$(grep '^last_confirmed:' "$wt_v2")" == "last_confirmed: 2026-02-17" ]] || {
  echo "the v2 record did not move to the confirming note's date" >&2
  exit 1
}

# Backward and equal both hold. Draining a backlog of old transcripts must
# not walk a record's date back, and a note dated exactly the record's
# current value confirms nothing new.
wt_backward="$(mktemp -d "${TMPDIR:-/tmp}/i2m-wt-backward.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward"' EXIT
cp -R "$fixtures/mixed/." "$wt_backward/"
wt_backward_r="$wt_backward/_memory/context/atlas-region-topology-mPmy8XBe5H.md"
wt_backward_before="$(shasum "$wt_backward_r" | cut -d' ' -f1)"
for wt_n in 2025-12-02-atlas-steerco-ZGulgExW0q.md 2026-02-10-atlas-runbook-review-j5jLCGc5il.md; do
  wt_backward_out="$(bash "$stamper" "$wt_backward" --note "notes/$wt_n" _memory/context/atlas-region-topology-mPmy8XBe5H.md)"
  require_line "$wt_backward_out" "stamped: 0  skipped: 1" wt-backward
done
[[ "$wt_backward_before" == "$(shasum "$wt_backward_r" | cut -d' ' -f1)" ]] || {
  echo "a backward or equal-date confirmation moved last_confirmed" >&2
  exit 1
}

# The cross-group dedupe: two --note groups naming the same record in one
# invocation collapse to one candidate, so the record is written once and
# named once in the output. This is the issue's "confirmed twice in one run
# is stamped once."
wt_dedupe="$(mktemp -d "${TMPDIR:-/tmp}/i2m-wt-dedupe.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe"' EXIT
cp -R "$fixtures/mixed/." "$wt_dedupe/"
wt_dedupe_out="$(bash "$stamper" "$wt_dedupe" \
  --note notes/2026-02-10-atlas-runbook-review-j5jLCGc5il.md _memory/context/atlas-region-topology-mPmy8XBe5H.md \
  --note notes/2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md _memory/context/atlas-region-topology-mPmy8XBe5H.md)"
[[ "$(printf '%s\n' "$wt_dedupe_out" | grep -c 'atlas-region-topology')" == 1 ]] || {
  echo "a record named by two groups in one run produced more than one output line" >&2
  printf '%s\n' "$wt_dedupe_out" >&2
  exit 1
}
require_line "$wt_dedupe_out" "stamped: _memory/context/atlas-region-topology-mPmy8XBe5H.md 2026-02-10 -> 2026-02-17" wt-dedupe
require_line "$wt_dedupe_out" "stamped: 1  skipped: 0" wt-dedupe

# The status gate: a record mutated to a non-accepted status is left alone,
# even though it is otherwise the same record the headline case stamps.
wt_status="$(mktemp -d "${TMPDIR:-/tmp}/i2m-wt-status.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe" "$wt_status"' EXIT
cp -R "$fixtures/mixed/." "$wt_status/"
wt_status_r="$wt_status/_memory/context/atlas-region-topology-mPmy8XBe5H.md"
python3 - "$wt_status_r" <<'PY'
import sys
p = sys.argv[1]
t = open(p).read()
open(p, "w").write(t.replace("status: accepted", "status: proposed", 1))
PY
wt_status_before="$(shasum "$wt_status_r" | cut -d' ' -f1)"
wt_status_out="$(bash "$stamper" "$wt_status" --note notes/2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md _memory/context/atlas-region-topology-mPmy8XBe5H.md)"
require_output "$wt_status_out" "skipped: _memory/context/atlas-region-topology-mPmy8XBe5H.md (status: proposed, not accepted)"
[[ "$wt_status_before" == "$(shasum "$wt_status_r" | cut -d' ' -f1)" ]] || {
  echo "a proposed record was stamped" >&2
  exit 1
}

# Key insertion: a v2 record with last_confirmed removed gains it back in
# contract position, directly after date and before source_refs, and the
# scope still lints clean afterwards.
wt_keyins="$(mktemp -d "${TMPDIR:-/tmp}/i2m-wt-keyins.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe" "$wt_status" "$wt_keyins"' EXIT
cp -R "$fixtures/mixed/." "$wt_keyins/"
wt_keyins_r="$wt_keyins/_memory/context/atlas-region-topology-mPmy8XBe5H.md"
python3 - "$wt_keyins_r" <<'PY'
import re, sys
p = sys.argv[1]
t = open(p).read()
open(p, "w").write(re.sub(r"^last_confirmed:.*\n", "", t, count=1, flags=re.M))
PY
[[ "$(grep -c '^last_confirmed:' "$wt_keyins_r")" == 0 ]] || {
  echo "the key-insertion fixture still carried last_confirmed before the run" >&2
  exit 1
}
bash "$stamper" "$wt_keyins" --note notes/2026-02-17-atlas-freeze-exceptions-SDy5SGVwfu.md _memory/context/atlas-region-topology-mPmy8XBe5H.md >/dev/null
wt_keyins_head="$(sed -n '1,20p' "$wt_keyins_r")"
wt_keyins_date_ln="$(printf '%s\n' "$wt_keyins_head" | grep -n '^date:' | cut -d: -f1)"
wt_keyins_lc_ln="$(printf '%s\n' "$wt_keyins_head" | grep -n '^last_confirmed:' | cut -d: -f1)"
wt_keyins_src_ln="$(printf '%s\n' "$wt_keyins_head" | grep -n '^source_refs:' | cut -d: -f1)"
[[ -n "$wt_keyins_lc_ln" && "$wt_keyins_lc_ln" -eq "$((wt_keyins_date_ln + 1))" && "$wt_keyins_lc_ln" -eq "$((wt_keyins_src_ln - 1))" ]] || {
  echo "last_confirmed did not land between date: and source_refs:" >&2
  printf '%s\n' "$wt_keyins_head" >&2
  exit 1
}
wt_keyins_lint="$(run_lint "$wt_keyins")"
require_line "$wt_keyins_lint" "failures: 0" wt-keyins

# --- A scope below the repo root still gets its history read (C-7) ----------
#
# Every other verify test makes the scope its own git root, the one shape where
# a scope-relative path and a repo-root-relative path are the same string. Real
# vaults are the other shape: a client sits some directories down from the vault
# root. Reading history with the wrong one swept zero links and still reported a
# pass, so this asserts a non-zero count rather than an exit code.
v_subdir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-verify-subdir.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe" "$wt_status" "$wt_keyins" "$v_subdir"' EXIT
mkdir -p "$v_subdir/clients/acme"
cp -R "$fixtures/old-only/." "$v_subdir/clients/acme/"
printf '\nSee [[atlas-working-session-P5spzLt4Bz]] for background.\n' >>"$v_subdir/clients/acme/$verify_note_a"
git -C "$v_subdir" init -q
git -C "$v_subdir" add -A
git -C "$v_subdir" -c user.email=t@t -c user.name=t commit -qm baseline
v_subdir_since="$(git -C "$v_subdir" rev-parse HEAD)"
bash "$migrator" "$v_subdir/clients/acme" --apply >/dev/null
git -C "$v_subdir" add -A
git -C "$v_subdir" -c user.email=t@t -c user.name=t commit -qm migrated

v_subdir_out="$(bash "$verify" "$v_subdir/clients/acme" --since "$v_subdir_since")"
require_output "$v_subdir_out" "links checked: 1 (id fallback: 1)"

# --- bench-fixture.sh (#191) ---
# Labels come from source_refs, so a wrong label still yields a plausible recall
# number. Pin which records become queries and which files count as expected.
bench=inbox-to-memory/scripts/bench-fixture.sh
bench_scope="$fixtures/bench"
require_file "$bench"
require_dir "$bench_scope"
bash -n "$bench"

bench_note1=notes/2026-02-03-bench-rollback-owner-Bn1RbkOwn1.md
bench_note2=notes/2026-02-10-bench-freeze-source-Bn2FrzSrc2.md
bench_note3=notes/2025-11-18-bench-region-boundary-Bn3RgnBnd3.md
bench_rec_a=_memory/decisions/rollback-has-one-named-owner-BnRecA0001.md
bench_rec_b=_memory/context/region-boundary-split-BnRecB0002.md
bench_rec_c=_memory/decisions/old-rollback-rotation-BnRecC0003.md
bench_rec_d=_memory/context/vendor-sla-dangling-BnRecD0004.md

bench_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-bench.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe" "$wt_status" "$wt_keyins" "$v_subdir" "$bench_dir"' EXIT

# One python3 call per claim, so a failure names the rule that broke.
bench_assert() {
  local json="$1"
  local label="$2"
  local expr="$3"
  python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
q = {x["id"]: x for x in d["queries"]}
files = [f for x in d["queries"] for f in x["expected_files"]]
sys.exit(0 if eval(sys.argv[2]) else 1)
' "$json" "$expr" || {
    echo "bench fixture on $json: $label" >&2
    cat "$json" >&2
    exit 1
  }
}

bash "$bench" "$bench_scope" >"$bench_dir/out.json" 2>"$bench_dir/err.txt"
bench_assert "$bench_dir/out.json" "query ids are not exactly A, B, F" \
  'set(q) == {"record-BnRecA0001", "record-BnRecB0002", "record-BnRecF0006"}'
# Contract-v2 records carry only a title, so B is the one record that notices
# summary-over-title flipping.
bench_assert "$bench_dir/out.json" "B's query is not its summary" \
  'q["record-BnRecB0002"]["query"] == "Billing region and deployment region split in two places"'
bench_assert "$bench_dir/out.json" "A's expected_files are not its two notes then itself" \
  'q["record-BnRecA0001"]["expected_files"] == ["'"$bench_note1"'", "'"$bench_note2"'", "'"$bench_rec_a"'"]'
# machine-contracts says the id alone resolves a `<scope-path>::<id>` ref.
bench_assert "$bench_dir/out.json" "F's scope-qualified ref did not resolve to note3" \
  'q["record-BnRecF0006"]["expected_files"][0] == "'"$bench_note3"'"'
bench_assert "$bench_dir/out.json" "a superseded record is listed as expected" \
  '"'"$bench_rec_c"'" not in files'
# Without the raise, a record citing many notes could never score full recall.
bench_assert "$bench_dir/out.json" "an expected_in_top_k is below its expected_files count" \
  'all(x["expected_in_top_k"] >= len(x["expected_files"]) for x in d["queries"])'
# The default floor of 5 would mask the raise on a three-file record.
bash "$bench" "$bench_scope" --top-k 2 >"$bench_dir/topk.json" 2>/dev/null
bench_assert "$bench_dir/topk.json" "--top-k 2 was not raised to A's three expected files" \
  'q["record-BnRecA0001"]["expected_in_top_k"] == 3 and q["record-BnRecB0002"]["expected_in_top_k"] == 2'
# Exactly one line: a second means a clean record was also reported. D's query
# is already proven absent by the id-set check above.
[[ "$(cat "$bench_dir/err.txt")" == "bench-fixture: $bench_rec_d: source_ref BnNoSuchNote does not resolve to a note" ]] || {
  echo "bench-fixture stderr is not the one dangling-ref line for D:" >&2
  cat "$bench_dir/err.txt" >&2
  exit 1
}

# Falsifier 1: on a copy, flip A to superseded. The status filter alone has to
# drop its query and its path, and the file stays put.
cp -R "$bench_scope" "$bench_dir/scope"
perl -pi -e 's/^status: accepted$/status: superseded/' "$bench_dir/scope/$bench_rec_a"
grep -qx 'status: superseded' "$bench_dir/scope/$bench_rec_a" || {
  echo "could not flip A's status in the bench copy" >&2
  exit 1
}
bash "$bench" "$bench_dir/scope" >"$bench_dir/flipped.json" 2>/dev/null
bench_assert "$bench_dir/flipped.json" "a superseded A still produced a query" \
  '"record-BnRecA0001" not in q and set(q) == {"record-BnRecB0002", "record-BnRecF0006"}'
bench_assert "$bench_dir/flipped.json" "a superseded A is still listed as expected" \
  '"'"$bench_rec_a"'" not in files'
# Falsifier 2: superseded files must stay in the scope. A superseded record
# outranking its replacement is the intrusion the fixture exists to count.
require_file "$bench_dir/scope/$bench_rec_a"
require_file "$bench_dir/scope/$bench_rec_c"
refute_text "$bench" "os.remove"
refute_text "$bench" "shutil.move"
# Answer grading needs a judge model and a rubric, so the fixture stops at
# retrieval. `expected_answer` is the field a scoring fixture would add.
refute_text "$bench" "expected_answer"

# A record can cite one note twice. expected_files lists each path once, since
# a repeated path would inflate the recall denominator.
cp -R "$bench_scope" "$bench_dir/dupe"
perl -pi -e 's/^source_refs: .*$/source_refs: [Bn1RbkOwn1, Bn1RbkOwn1]/' "$bench_dir/dupe/$bench_rec_a"
grep -qx 'source_refs: \[Bn1RbkOwn1, Bn1RbkOwn1\]' "$bench_dir/dupe/$bench_rec_a" || {
  echo "could not rewrite A's source_refs in the bench copy" >&2
  exit 1
}
bash "$bench" "$bench_dir/dupe" >"$bench_dir/dupe.json" 2>/dev/null
bench_assert "$bench_dir/dupe.json" "A's duplicate ref to note1 was not collapsed" \
  'q["record-BnRecA0001"]["expected_files"] == ["'"$bench_note1"'", "'"$bench_rec_a"'"]'

# A raw sidecar holds the source verbatim, so raw Markdown that opens with its
# own frontmatter carries an id. Read as a note, this one made note1's id
# resolve to two notes and dropped A's query while still exiting 0 (#255
# review). Adding it must change nothing about the run. The copy keeps the
# name `bench` because the output's collection field is the scope's basename.
mkdir -p "$bench_dir/rawside"
cp -R "$bench_scope" "$bench_dir/rawside/bench"
mkdir -p "$bench_dir/rawside/bench/notes/raw"
printf -- '---\nid: Bn1RbkOwn1\ntitle: pasted doc\n---\n\nraw body\n' >"$bench_dir/rawside/bench/notes/raw/Bn1RbkOwn1.md"
bench_rc=0; bash "$bench" "$bench_scope" >"$bench_dir/rs-base.out" 2>"$bench_dir/rs-base.err" || bench_rc=$?
raw_rc=0; bash "$bench" "$bench_dir/rawside/bench" >"$bench_dir/rs-raw.out" 2>"$bench_dir/rs-raw.err" || raw_rc=$?
if [[ "$bench_rc" != "$raw_rc" ]] || ! cmp -s "$bench_dir/rs-base.out" "$bench_dir/rs-raw.out" \
  || ! cmp -s "$bench_dir/rs-base.err" "$bench_dir/rs-raw.err"; then
  echo "bench-fixture read a notes/raw/ sidecar as a note (exit $bench_rc vs $raw_rc):" >&2
  cat "$bench_dir/rs-raw.err" >&2
  exit 1
fi

# Hand-written questions follow the derived ones, numbered from 1.
cat >"$bench_dir/questions.json" <<'JSON'
[
  {"query": "who owns a rollback", "expected_files": ["notes/2026-02-03-bench-rollback-owner-Bn1RbkOwn1.md"]},
  {"query": "when are freeze dates fixed", "expected_files": ["notes/2026-02-10-bench-freeze-source-Bn2FrzSrc2.md"], "expected_in_top_k": 3}
]
JSON
bash "$bench" "$bench_scope" --questions "$bench_dir/questions.json" >"$bench_dir/q.json" 2>/dev/null
bench_assert "$bench_dir/q.json" "--questions did not append question-1 and question-2 after the records" \
  '[x["id"] for x in d["queries"]][-2:] == ["question-1", "question-2"] and len(d["queries"]) == 5'
bench_assert "$bench_dir/q.json" "--questions dropped a question's own expected_in_top_k" \
  'q["question-2"]["expected_in_top_k"] == 3 and q["question-2"]["query"] == "when are freeze dates fixed"'

# A query-less question would bench as an empty search and score zero silently,
# so the whole file is rejected and the bad item named by number.
cat >"$bench_dir/bad-questions.json" <<'JSON'
[
  {"query": "who owns a rollback", "expected_files": ["notes/2026-02-03-bench-rollback-owner-Bn1RbkOwn1.md"]},
  {"expected_files": ["notes/2026-02-10-bench-freeze-source-Bn2FrzSrc2.md"]}
]
JSON
bench_rc=0
bench_bad_err="$(bash "$bench" "$bench_scope" --questions "$bench_dir/bad-questions.json" 2>&1 >/dev/null)" || bench_rc=$?
[[ "$bench_rc" == 2 ]] || {
  echo "bench-fixture accepted a question with no query (exit $bench_rc, want 2)" >&2
  exit 1
}
require_output "$bench_bad_err" "bench-fixture: questions item 2: query must be a non-empty string"

# forbidden_files (#263): a query's intruders are exactly what its record
# supersedes. Each case runs the script on a copy and reads the emitted JSON.
bench_forbid="_memory/decisions/old-rollback-rotation-BnRecC0003.md"
# 1. Stock fixture: A supersedes C.
bench_assert "$bench_dir/out.json" "A's forbidden_files is not exactly C's path" \
  'q["record-BnRecA0001"]["forbidden_files"] == ["'"$bench_forbid"'"]'
bench_assert "$bench_dir/out.json" "a query lists a path as both expected and forbidden" \
  'all(not set(x["expected_files"]) & set(x.get("forbidden_files", [])) for x in d["queries"])'
bench_assert "$bench_dir/out.json" "a query with nothing superseded carries forbidden_files" \
  '"forbidden_files" not in q["record-BnRecB0002"]'

# 2. Guard, not a falsifier: the key is already absent at main, so this passes
# before the fix. It pins that deleting A's supersedes empties the field
# instead of falling back on C's superseded_by.
cp -R "$bench_scope" "$bench_dir/nosup"
perl -ni -e 'print unless /^supersedes:/' "$bench_dir/nosup/$bench_rec_a"
if grep -q '^supersedes:' "$bench_dir/nosup/$bench_rec_a"; then
  echo "could not delete A's supersedes in the bench copy" >&2
  exit 1
fi
bash "$bench" "$bench_dir/nosup" >"$bench_dir/nosup.json" 2>/dev/null
bench_assert "$bench_dir/nosup.json" "A kept forbidden_files after its supersedes was deleted" \
  '"forbidden_files" not in q["record-BnRecA0001"]'

# 3. Marking an unrelated record superseded must not change A's field.
cp -R "$bench_scope" "$bench_dir/unrel"
perl -pi -e 's/^status: accepted$/status: superseded/' "$bench_dir/unrel/$bench_rec_b"
grep -qx 'status: superseded' "$bench_dir/unrel/$bench_rec_b" || {
  echo "could not flip B's status in the bench copy" >&2
  exit 1
}
bash "$bench" "$bench_dir/unrel" >"$bench_dir/unrel.json" 2>/dev/null
bench_assert "$bench_dir/unrel.json" "marking B superseded changed A's forbidden_files" \
  'q["record-BnRecA0001"]["forbidden_files"] == ["'"$bench_forbid"'"]'

# 4. A supersedes id that names no record skips the query, like a dangling source_ref.
cp -R "$bench_scope" "$bench_dir/badsup"
perl -pi -e 's/^supersedes: .*$/supersedes: [BnNoSuchRec]/' "$bench_dir/badsup/$bench_rec_a"
grep -qx 'supersedes: \[BnNoSuchRec\]' "$bench_dir/badsup/$bench_rec_a" || {
  echo "could not rewrite A's supersedes in the bench copy" >&2
  exit 1
}
bench_rc=0
bash "$bench" "$bench_dir/badsup" >"$bench_dir/badsup.json" 2>"$bench_dir/badsup.err" || bench_rc=$?
[[ "$bench_rc" == 0 ]] || {
  echo "bench-fixture exited $bench_rc on an unresolvable supersedes (want 0)" >&2
  exit 1
}
bench_assert "$bench_dir/badsup.json" "A still produced a query with an unresolvable supersedes" \
  '"record-BnRecA0001" not in q and "record-BnRecB0002" in q'
require_output "$(cat "$bench_dir/badsup.err")" "bench-fixture: $bench_rec_a: supersedes BnNoSuchRec does not resolve to a record"

# 3b. A record that supersedes itself must not list itself as forbidden, or its
# own path would sit in both expected_files and forbidden_files.
cp -R "$bench_scope" "$bench_dir/selfsup"
perl -pi -e 's/^supersedes: .*$/supersedes: [BnRecA0001]/' "$bench_dir/selfsup/$bench_rec_a"
grep -qx 'supersedes: \[BnRecA0001\]' "$bench_dir/selfsup/$bench_rec_a" || {
  echo "could not rewrite A's supersedes to itself in the bench copy" >&2
  exit 1
}
bash "$bench" "$bench_dir/selfsup" >"$bench_dir/selfsup.json" 2>/dev/null
bench_assert "$bench_dir/selfsup.json" "a self-superseding A forbids itself" \
  '"forbidden_files" not in q["record-BnRecA0001"]'

# 3c. A legacy `supersedes: null` supersedes nothing: the query stays, with no
# key and no stderr line, instead of "null" being looked up as a record id.
for nullval in null '~'; do
  cp -R "$bench_scope" "$bench_dir/nullsup"
  perl -pi -e "s/^supersedes: .*\$/supersedes: $nullval/" "$bench_dir/nullsup/$bench_rec_a"
  grep -qx "supersedes: $nullval" "$bench_dir/nullsup/$bench_rec_a" || {
    echo "could not rewrite A's supersedes to $nullval in the bench copy" >&2
    exit 1
  }
  bash "$bench" "$bench_dir/nullsup" >"$bench_dir/nullsup.json" 2>"$bench_dir/nullsup.err"
  bench_assert "$bench_dir/nullsup.json" "A with supersedes: $nullval lost its query or kept forbidden_files" \
    '"record-BnRecA0001" in q and "forbidden_files" not in q["record-BnRecA0001"]'
  ! grep -q 'supersedes' "$bench_dir/nullsup.err" || {
    echo "bench-fixture complained about supersedes: $nullval:" >&2
    cat "$bench_dir/nullsup.err" >&2
    exit 1
  }
  rm -rf "$bench_dir/nullsup"
done

# 3d. A legacy `source_refs: null` cites no notes, like `[]`: the query stays
# with only the record as expected. D's dangling ref must still be skipped and
# named, or the fix has stopped skipping every unresolvable ref.
for nullval in null '~'; do
  cp -R "$bench_scope" "$bench_dir/nullsrc"
  perl -pi -e "s/^source_refs: .*\$/source_refs: $nullval/" "$bench_dir/nullsrc/$bench_rec_a"
  grep -qx "source_refs: $nullval" "$bench_dir/nullsrc/$bench_rec_a" || {
    echo "could not rewrite A's source_refs to $nullval in the bench copy" >&2
    exit 1
  }
  bash "$bench" "$bench_dir/nullsrc" >"$bench_dir/nullsrc.json" 2>"$bench_dir/nullsrc.err"
  bench_assert "$bench_dir/nullsrc.json" "A with source_refs: $nullval lost its query or expects more than itself" \
    '"record-BnRecA0001" in q and q["record-BnRecA0001"]["expected_files"] == ["_memory/decisions/rollback-has-one-named-owner-BnRecA0001.md"]'
  ! grep -q 'rollback-has-one-named-owner-BnRecA0001' "$bench_dir/nullsrc.err" || {
    echo "bench-fixture complained about source_refs: $nullval:" >&2
    cat "$bench_dir/nullsrc.err" >&2
    exit 1
  }
  grep -qx "bench-fixture: $bench_rec_d: source_ref BnNoSuchNote does not resolve to a note" "$bench_dir/nullsrc.err" || {
    echo "D's dangling source_ref went unreported with A at source_refs: $nullval:" >&2
    cat "$bench_dir/nullsrc.err" >&2
    exit 1
  }
  bench_assert "$bench_dir/nullsrc.json" "D's dangling source_ref was no longer skipped" \
    '"record-BnRecD0004" not in q'
  rm -rf "$bench_dir/nullsrc"
done

# 5. --questions carries its own forbidden_files and validates it like expected_files.
cat >"$bench_dir/forbid-questions.json" <<'JSON'
[
  {"query": "who owns a rollback", "expected_files": ["notes/2026-02-03-bench-rollback-owner-Bn1RbkOwn1.md"], "forbidden_files": ["_memory/decisions/old-rollback-rotation-BnRecC0003.md"]}
]
JSON
bash "$bench" "$bench_scope" --questions "$bench_dir/forbid-questions.json" >"$bench_dir/fq.json" 2>/dev/null
bench_assert "$bench_dir/fq.json" "--questions dropped a question's own forbidden_files" \
  'q["question-1"]["forbidden_files"] == ["'"$bench_forbid"'"]'
cat >"$bench_dir/empty-forbid.json" <<'JSON'
[
  {"query": "who owns a rollback", "expected_files": ["notes/2026-02-03-bench-rollback-owner-Bn1RbkOwn1.md"], "forbidden_files": []}
]
JSON
bench_rc=0
bench_bad_err="$(bash "$bench" "$bench_scope" --questions "$bench_dir/empty-forbid.json" 2>&1 >/dev/null)" || bench_rc=$?
[[ "$bench_rc" == 2 ]] || {
  echo "bench-fixture accepted an empty forbidden_files (exit $bench_rc, want 2)" >&2
  exit 1
}
require_output "$bench_bad_err" "bench-fixture: questions item 1: forbidden_files must be a non-empty list of strings"
cat >"$bench_dir/overlap-forbid.json" <<'JSON'
[
  {"query": "who owns a rollback", "expected_files": ["notes/a.md"], "forbidden_files": ["notes/a.md"]}
]
JSON
bench_rc=0
bench_bad_err="$(bash "$bench" "$bench_scope" --questions "$bench_dir/overlap-forbid.json" 2>&1 >/dev/null)" || bench_rc=$?
[[ "$bench_rc" == 2 ]] || {
  echo "bench-fixture accepted a path in both expected_files and forbidden_files (exit $bench_rc, want 2)" >&2
  exit 1
}
require_output "$bench_bad_err" "bench-fixture: questions item 1: forbidden_files must not share a path with expected_files"
# Duplicates collapse, like the record path's.
cat >"$bench_dir/dupe-forbid.json" <<'JSON'
[
  {"query": "who owns a rollback", "expected_files": ["notes/a.md"], "forbidden_files": ["notes/b.md", "notes/b.md"]}
]
JSON
bash "$bench" "$bench_scope" --questions "$bench_dir/dupe-forbid.json" >"$bench_dir/dq.json" 2>/dev/null
bench_assert "$bench_dir/dq.json" "--questions passed a duplicate forbidden_files path through" \
  'q["question-1"]["forbidden_files"] == ["notes/b.md"]'

# Exit 0 with an empty fixture reads like a scope with no accepted records, so
# an unreadable scope must fail loudly.
bench_rc=0
mkdir "$bench_dir/no-memory"
bench_err="$(bash "$bench" "$bench_dir/no-memory" 2>&1 >/dev/null)" || bench_rc=$?
[[ "$bench_rc" == 2 ]] || {
  echo "bench-fixture exited $bench_rc on a scope with no _memory/ (want 2)" >&2
  exit 1
}
require_output "$bench_err" "bench-fixture: no _memory/ directory under"

# chmod 000 doesn't block root, so skip the unreadable case there.
if [[ "$(id -u)" != 0 ]]; then
  cp -R "$bench_scope" "$bench_dir/locked"
  chmod 000 "$bench_dir/locked/_memory"
  bench_rc=0
  bench_err="$(bash "$bench" "$bench_dir/locked" 2>&1 >/dev/null)" || bench_rc=$?
  chmod 755 "$bench_dir/locked/_memory"
  [[ "$bench_rc" == 2 ]] || {
    echo "bench-fixture exited $bench_rc on an unreadable _memory/ (want 2)" >&2
    exit 1
  }
  require_output "$bench_err" "bench-fixture: unreadable directory"
else
  echo "skipping unreadable-_memory assertion: running as root" >&2
fi

# A scope with records and no notes/ resolves nothing and stays allowed.
cp -R "$bench_scope" "$bench_dir/nonotes"
rm -rf "$bench_dir/nonotes/notes"
bench_rc=0
bash "$bench" "$bench_dir/nonotes" >/dev/null 2>&1 || bench_rc=$?
[[ "$bench_rc" == 0 ]] || {
  echo "bench-fixture exited $bench_rc on a scope with no notes/ (want 0)" >&2
  exit 1
}

# An inline comment must not leak into a value: `accepted # x` would fail the
# status gate and drop A with exit 0. The quoted title keeps the `#` inside its
# quotes. F's block list gets a second ref below a full-line comment, since a
# reader that ends the list at a column-0 `#` line loses every ref after it.
cp -R "$bench_scope" "$bench_dir/comments"
bench_rec_f=_memory/context/region-boundary-cross-scope-BnRecF0006.md
perl -pi -e 's/^status: accepted$/status: accepted # approved/; s/^(source_refs: \[.*\])$/$1 # both notes/; s/^title: .*$/title: '"'"'Rollback # one owner'"'"' # short/' "$bench_dir/comments/$bench_rec_a"
perl -pi -e 's/^(  - .*::Bn3RgnBnd3)$/$1 # cross-scope\n# a full-line comment\n  - Bn1RbkOwn1/' "$bench_dir/comments/$bench_rec_f"
grep -qx 'status: accepted # approved' "$bench_dir/comments/$bench_rec_a" \
  && grep -qx 'source_refs: \[Bn1RbkOwn1, Bn2FrzSrc2\] # both notes' "$bench_dir/comments/$bench_rec_a" \
  && grep -qx '  - 11 Clients/acme/pursuits/bench::Bn3RgnBnd3 # cross-scope' "$bench_dir/comments/$bench_rec_f" \
  && grep -A1 -x '# a full-line comment' "$bench_dir/comments/$bench_rec_f" | grep -qx '  - Bn1RbkOwn1' || {
  echo "could not add inline comments to the bench copy" >&2
  exit 1
}
bash "$bench" "$bench_dir/comments" >"$bench_dir/comments.json" 2>"$bench_dir/comments-err.txt"
bench_assert "$bench_dir/comments.json" "an inline comment changed which records became queries" \
  'set(q) == {"record-BnRecA0001", "record-BnRecB0002", "record-BnRecF0006"}'
bench_assert "$bench_dir/comments.json" "an inline comment kept A's inline source_refs from resolving" \
  'q["record-BnRecA0001"]["expected_files"] == ["'"$bench_note1"'", "'"$bench_note2"'", "'"$bench_rec_a"'"]'
bench_assert "$bench_dir/comments.json" "a # inside a quoted title was stripped, or the comment after it kept" \
  'q["record-BnRecA0001"]["query"] == "Rollback # one owner"'
bench_assert "$bench_dir/comments.json" "a comment in F's block list lost or broke one of its two refs" \
  'q["record-BnRecF0006"]["expected_files"] == ["'"$bench_note3"'", "'"$bench_note1"'", "'"$bench_rec_f"'"]'

# A note that can't be decoded must stop the run. Skipping the note leaves A's
# ref dangling, so A drops out and the run still exits 0.
cp -R "$bench_scope" "$bench_dir/badutf8"
printf '\xff\n' >>"$bench_dir/badutf8/$bench_note1"
bench_rc=0
bash "$bench" "$bench_dir/badutf8" >"$bench_dir/badutf8.json" 2>"$bench_dir/badutf8-err.txt" || bench_rc=$?
[[ "$bench_rc" == 2 && ! -s "$bench_dir/badutf8.json" ]] || {
  echo "bench-fixture exited $bench_rc on an undecodable note (want 2 and no fixture)" >&2
  cat "$bench_dir/badutf8-err.txt" >&2
  exit 1
}
require_output "$(cat "$bench_dir/badutf8-err.txt")" "$bench_note1: unreadable ("

# A record whose frontmatter opens and never closes must stop the run too.
# Read as a non-record, it dropped out of the queries and the run exited 0.
cp -R "$bench_scope" "$bench_dir/unclosed"
python3 - "$bench_dir/unclosed/$bench_rec_b" <<'PYFIX'
import sys
p = sys.argv[1]
lines = open(p, encoding="utf-8").read().splitlines(True)
close = next(i for i, ln in enumerate(lines) if i > 0 and ln.strip() == "---")
open(p, "w", encoding="utf-8").writelines(lines[:close] + lines[close + 1:])
PYFIX
grep -c '^---$' "$bench_dir/unclosed/$bench_rec_b" | grep -qx 1 || {
  echo "the unclosed-frontmatter fixture still has its closing fence" >&2
  exit 1
}
bench_rc=0
bash "$bench" "$bench_dir/unclosed" >"$bench_dir/unclosed.json" 2>"$bench_dir/unclosed-err.txt" || bench_rc=$?
[[ "$bench_rc" == 2 && ! -s "$bench_dir/unclosed.json" ]] || {
  echo "bench-fixture exited $bench_rc on unterminated frontmatter (want 2 and no fixture)" >&2
  cat "$bench_dir/unclosed-err.txt" >&2
  exit 1
}
require_output "$(cat "$bench_dir/unclosed-err.txt")" "$bench_rec_b: frontmatter opens with --- but never closes"

# The same holds for a record the OS won't open. chmod 000 doesn't block root.
if [[ "$(id -u)" != 0 ]]; then
  cp -R "$bench_scope" "$bench_dir/lockedrec"
  chmod 000 "$bench_dir/lockedrec/$bench_rec_b"
  bench_rc=0
  bench_err="$(bash "$bench" "$bench_dir/lockedrec" 2>&1 >/dev/null)" || bench_rc=$?
  chmod 644 "$bench_dir/lockedrec/$bench_rec_b"
  [[ "$bench_rc" == 2 ]] || {
    echo "bench-fixture exited $bench_rc on an unreadable record (want 2)" >&2
    exit 1
  }
  require_output "$bench_err" "$bench_rec_b: unreadable ("
else
  echo "skipping unreadable-record assertion: running as root" >&2
fi

# --- stale-records.sh (#262) ---
#
# Nothing read last_confirmed back, so a record nobody had restated in a year
# looked like one confirmed last week. Every case runs the real script against
# a copy of the mixed fixture with today pinned by LTM_TODAY, and moves one
# input at a time: last_confirmed across the threshold, date across it while
# last_confirmed is set, status off accepted. A tool that aged the wrong field
# or used >= instead of > passes a check that only counts lines, so each case
# asserts the exact line.

sr=inbox-to-memory/scripts/stale-records.sh
require_file "$sr"
bash -n "$sr"
sr_rec=_memory/context/atlas-region-topology-mPmy8XBe5H.md
sr_v1=_memory/decisions/freeze-window-owned-by-ops-ocPwdpeY0a.md
sr_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-stale.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe" "$wt_status" "$wt_keyins" "$v_subdir" "$bench_dir" "$sr_dir"' EXIT

# Reset the copy from the fixture, then sed one line of the record. BSD sed
# needs the backup suffix, and the grep proves the edit landed before a run
# reads a result that depends on it.
sr_reset() {
  rm -rf "$sr_dir/scope"
  mkdir "$sr_dir/scope"
  cp -R "$fixtures/mixed/." "$sr_dir/scope/"
}
sr_edit() {
  sed -i.bak "$1" "$sr_dir/scope/$sr_rec"
  rm -f "$sr_dir/scope/$sr_rec.bak"
  grep -Fqx -- "$2" "$sr_dir/scope/$sr_rec" || {
    echo "could not apply '$1' to the stale-records copy" >&2
    exit 1
  }
}
sr_run() {
  sr_rc=0
  sr_out="$(LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope" "$@" 2>"$sr_dir/err.txt")" || sr_rc=$?
  sr_err="$(cat "$sr_dir/err.txt")"
  # Case 7: the v1 record is accepted and 161 days old, so a missed skip shows
  # up here as a freeze-window line, and its skip line shows on stderr.
  [[ "$sr_rc" == 0 ]] || {
    echo "stale-records exited $sr_rc (want 0): $*" >&2
    printf '%s\n' "$sr_err" >&2
    exit 1
  }
  require_line "$sr_err" "skipped: $sr_v1 (v1)" stale-records
  ! grep -Fq freeze-window <<<"$sr_out" || {
    echo "stale-records reported the v1 record:" >&2
    printf '%s\n' "$sr_out" >&2
    exit 1
  }
}
sr_expect() {
  [[ "$sr_out" == "$1" ]] || {
    echo "stale-records stdout is not the expected $2:" >&2
    printf 'want: %s\ngot:  %s\n' "$1" "$sr_out" >&2
    exit 1
  }
}
sr_line="$sr_rec: stale-confirmed: last_confirmed 2026-02-10 is 91 days old (threshold 90)"

# 1. Stock copy: last_confirmed is 91 days back, so it is the one line.
sr_reset
sr_run
sr_expect "$sr_line" "case 1 line"

# 2. last_confirmed one day younger is exactly 90 days old: no line. Strictly
# greater, and date (119 days old) is ignored while last_confirmed is set.
sr_reset
sr_edit 's/^last_confirmed: .*/last_confirmed: 2026-02-11/' "last_confirmed: 2026-02-11"
sr_run
sr_expect "" "empty output at 90 days"

# 3. A younger date must not hide a stale last_confirmed.
sr_reset
sr_edit 's/^date: .*/date: 2026-05-01/' "date: 2026-05-01"
sr_run
sr_expect "$sr_line" "case 1 line with a young date"

# 4. No last_confirmed: aged by date, and the line says so.
sr_reset
sr_edit '/^last_confirmed: /d' "date: 2026-01-13"
! grep -q '^last_confirmed:' "$sr_dir/scope/$sr_rec" || {
  echo "could not delete last_confirmed in the stale-records copy" >&2
  exit 1
}
sr_run
sr_date_line="$sr_rec: stale-confirmed: date 2026-01-13 is 119 days old and there's no last_confirmed (threshold 90)"
sr_expect "$sr_date_line" "date-fallback line"

# An empty `last_confirmed:` falls back the same way instead of reporting a blank date.
sr_reset
sr_edit 's/^last_confirmed: .*/last_confirmed:/' "last_confirmed:"
sr_run
sr_expect "$sr_date_line" "date-fallback line for an empty last_confirmed"

# 5. --days moves the threshold on that same copy.
sr_reset
sr_edit '/^last_confirmed: /d' "date: 2026-01-13"
sr_run --days 120
sr_expect "" "empty output at --days 120"
sr_run --days 119
sr_expect "" "empty output at --days 119, where the record is exactly 119 days old"
sr_run --days 118
sr_expect "${sr_date_line/threshold 90/threshold 118}" "line at --days 118"

# 6. Only accepted records are checked.
for sr_status in superseded proposed rejected deprecated; do
  sr_reset
  sr_edit "s/^status: .*/status: $sr_status/" "status: $sr_status"
  sr_run
  sr_expect "" "empty output for status $sr_status"
done

# 8. The template writes last_confirmed quoted; it must age the same.
sr_reset
sr_edit "s/^last_confirmed: .*/last_confirmed: '2026-02-10'/" "last_confirmed: '2026-02-10'"
sr_run
sr_expect "$sr_line" "case 1 line for a quoted last_confirmed"

# 9. Exit 2 on every usage or scope error, with a stderr line to say why.
sr_reset
mkdir "$sr_dir/neither" "$sr_dir/journal" "$sr_dir/journal/entries"
sr_fail() {
  local want="$1"
  shift
  sr_rc=0
  sr_err="$("$@" 2>&1 >/dev/null)" || sr_rc=$?
  [[ "$sr_rc" == 2 ]] || {
    echo "stale-records exited $sr_rc (want 2): ${*:3}" >&2
    exit 1
  }
  require_output "$sr_err" "$want"
}
sr_fail "usage: stale-records.sh" env LTM_TODAY=2026-05-12 bash "$sr"
sr_fail "stale-records: not a scope: $sr_dir/missing" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/missing"
sr_fail "stale-records: not a scope: $sr_dir/neither" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/neither"
sr_fail "usage: stale-records.sh" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope" --days 0
sr_fail "usage: stale-records.sh" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope" --days abc
sr_fail "usage: stale-records.sh" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope" --days
sr_fail "usage: stale-records.sh" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope" --bogus
sr_fail "usage: stale-records.sh" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope" "$sr_dir/neither"
sr_fail "stale-records: LTM_TODAY is not a YYYY-MM-DD date: 2026-13-40" env LTM_TODAY=2026-13-40 bash "$sr" "$sr_dir/scope"
# An unreadable scope or record exits 2 rather than reporting an empty scope.
# chmod 000 doesn't block root, so skip there.
if [[ "$(id -u)" != 0 ]]; then
  sr_reset
  chmod 000 "$sr_dir/scope/_memory"
  sr_fail "stale-records: unreadable directory" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope"
  chmod 755 "$sr_dir/scope/_memory"
  chmod 000 "$sr_dir/scope/$sr_rec"
  sr_fail "$sr_rec: unreadable (" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope"
  chmod 644 "$sr_dir/scope/$sr_rec"
else
  echo "skipping unreadable stale-records assertions: running as root" >&2
fi
# Frontmatter that opens and never closes is a malformed record, not a
# non-record: skipping it would report a clean scope with a stale record inside.
sr_reset
awk '/^---$/ { n++; if (n == 2) next } { print }' "$sr_dir/scope/$sr_rec" >"$sr_dir/unclosed.md"
mv "$sr_dir/unclosed.md" "$sr_dir/scope/$sr_rec"
[[ "$(grep -c '^---$' "$sr_dir/scope/$sr_rec")" == 1 ]] || {
  echo "the unclosed-frontmatter copy still has its closing fence" >&2
  exit 1
}
sr_fail "frontmatter opens with --- but never closes" env LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/scope"
# A journal has entries/ and no records: nothing to age, and not an error.
sr_rc=0
sr_out="$(LTM_TODAY=2026-05-12 bash "$sr" "$sr_dir/journal" 2>/dev/null)" || sr_rc=$?
[[ "$sr_rc" == 0 && -z "$sr_out" ]] || {
  echo "stale-records did not accept an entries/-only scope silently (exit $sr_rc): $sr_out" >&2
  exit 1
}

# 10. Read-only: hash every file before and after a run that finds a stale record.
sr_reset
sr_before="$(cd "$sr_dir/scope" && find . -type f -exec shasum {} + | sort)"
sr_run
sr_expect "$sr_line" "case 1 line before the read-only comparison"
sr_after="$(cd "$sr_dir/scope" && find . -type f -exec shasum {} + | sort)"
[[ "$sr_before" == "$sr_after" ]] || {
  echo "stale-records changed a file in the scope" >&2
  exit 1
}

# 11. The skill has to name the script, or nothing runs it in the field. The
# refutes pin the two cuts: no memory-bank.yaml read, and no write to a record.
require_text inbox-to-memory/SKILL.md "scripts/stale-records.sh <scope-root>"
refute_text "$sr" "memory-bank.yaml"
# A text pin only catches the spellings listed here. Case 10's hash comparison is
# the real guard, and these keep the obvious ones from coming back.
for sr_cut in ', "w"' ", 'w'" ', "a"' ", 'a'" "mode=" "os.remove" "os.unlink" "os.rename" "os.replace" "shutil"; do
  refute_text "$sr" "$sr_cut"
done
rm -rf "$sr_dir"

# A raw sidecar (#193) moves a note's raw text out of the file an index reads,
# so the lint is what catches a pointer left dangling. Every case below plants
# one defect in a copy of the split fixture. This section removes $split_tmp
# itself at the end rather than joining the cumulative trap chain.
split_fx="$fixtures/split"
split_note=notes/2026-07-07-pier-lighting-review-Kp3vR8sNq2.md
split_sidecar=notes/raw/Kp3vR8sNq2.md
split_link=2026-07-07-pier-lighting-review-Kp3vR8sNq2
require_file "$split_fx/$split_note"
require_file "$split_fx/$split_sidecar"
require_file "$split_fx/notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md"
require_text "$split_fx/notes/2025-11-04-pier-survey-Bq4nV6cZr1.md" "body_schema: 1"
require_text "$split_fx/$split_note" "raw_file: raw/Kp3vR8sNq2.md"
require_text "$split_fx/$split_note" "In [raw/Kp3vR8sNq2.md](raw/Kp3vR8sNq2.md). Open it only to verify a quote."
require_text "$split_fx/notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md" "[[$split_link]]"
require_text "$contracts" "A note carries \`raw_file\` exactly when its raw text lives in the sidecar."
require_text "$contracts" "In a note carrying \`raw_file\`, \`L<n>\` counts lines in the sidecar rather than the note."

split_out="$(run_lint "$split_fx")"
require_line "$split_out" "failures: 0" "$split_fx"

split_tmp="$(mktemp -d "${TMPDIR:-/tmp}/i2m-split-contract.XXXXXX")"
split_case() {
  mkdir -p "$split_tmp/$1"
  cp -R "$split_fx/." "$split_tmp/$1/"
  printf '%s' "$split_tmp/$1"
}

# A deleted sidecar fails the note that pointed at it, and nothing else.
sc="$(split_case sidecar-gone)"
rm "$sc/$split_sidecar"
sc_out="$(run_lint "$sc")"
require_failure "$sc_out" "FAIL $sc/$split_note: raw-file: \`raw_file: raw/Kp3vR8sNq2.md\` does not resolve"
require_line "$sc_out" "failures: 1" "$sc"

# An emptied sidecar resolves but holds none of the bytes the note pointed at.
sc="$(split_case sidecar-empty)"
: >"$sc/$split_sidecar"
sc_out="$(run_lint "$sc")"
require_failure "$sc_out" "FAIL $sc/$split_note: raw-file: \`raw_file: raw/Kp3vR8sNq2.md\` resolves to an empty file"
require_line "$sc_out" "failures: 1" "$sc"

# The pointer section with no key is a note claiming its raw text lives
# elsewhere without saying where, so it fails whether the sidecar is there or not.
for gone in keep remove; do
  sc="$(split_case "no-key-$gone")"
  grep -v '^raw_file:' "$sc/$split_note" >"$sc/note.tmp"
  mv "$sc/note.tmp" "$sc/$split_note"
  [[ "$gone" == remove ]] && rm "$sc/$split_sidecar"
  refute_text "$sc/$split_note" "raw_file:"
  sc_out="$(run_lint "$sc")"
  require_failure "$sc_out" "FAIL $sc/$split_note: raw-file: \`## Raw Content\` links into raw/ but the note carries no \`raw_file\`"
  require_line "$sc_out" "failures: 1" "$sc"
done

# A link resolves to the note, never to its sidecar. A note renamed but keeping
# its id still resolves by id; a deleted note fails even though `raw/<id>.md`
# matches both the name and the id try, which is what the find prune is for.
sc="$(split_case renamed)"
mv "$sc/$split_note" "$sc/notes/2026-07-07-north-arm-lamps-Kp3vR8sNq2.md"
sc_out="$(run_lint "$sc")"
require_line "$sc_out" "failures: 0" "$sc"

sc="$(split_case note-gone)"
rm "$sc/$split_note"
sc_out="$(run_lint "$sc")"
require_failure "$sc_out" "link-broken: \`$split_link\` resolves neither by name nor by id \`Kp3vR8sNq2\`"

sc="$(split_case bare-id)"
# Above `## Raw Content`, since the lint reads no links below it.
awk '{ print } /^Picks up from/ { print "See also [[Kp3vR8sNq2]]." }' \
  "$split_fx/notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md" \
  >"$sc/notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md"
require_text "$sc/notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md" "See also [[Kp3vR8sNq2]]."
sc_out="$(run_lint "$sc")"
require_failure "$sc_out" "link-broken: \`Kp3vR8sNq2\` resolves neither by path nor by name"

# verify-migration.sh reports the same deleted sidecar through its lint sweep,
# and its own link sweep prunes notes/raw/ the same way.
sc="$(split_case verify)"
git -C "$sc" init -q
git -C "$sc" add -A
git -C "$sc" -c user.email=t@t -c user.name=t commit -qm baseline
rm "$sc/$split_sidecar"
sc_rc=0
sc_out="$(bash inbox-to-memory/scripts/verify-migration.sh "$sc" --since HEAD 2>&1)" || sc_rc=$?
[[ "$sc_rc" -ne 0 ]] || {
  echo "verify-migration passed a scope whose sidecar was deleted" >&2
  printf '%s\n' "$sc_out" >&2
  exit 1
}
require_output "$sc_out" "verify-lint: FAIL $sc/$split_note: raw-file:"
git -C "$sc" checkout -q -- "$split_sidecar"
rm "$sc/$split_note"
sc_out="$(bash inbox-to-memory/scripts/verify-migration.sh "$sc" --since HEAD 2>&1 || true)"
require_output "$sc_out" "verify-link: \`$split_link\` resolves neither by name nor by id \`Kp3vR8sNq2\`"

# `find -name` reads a link's stem as a glob (#260), so `[[*]]` once matched any
# note and passed. The stem is matched literally now. Each case plants a link
# above `## Raw Content` in the followup note, since the lint reads none below it.
glob_followup=notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md
glob_link_case() {
  local c
  c="$(split_case "glob-link-$1")"
  awk -v l="See also [[$2]]." '{ print } /^Picks up from/ { print l }' \
    "$split_fx/$glob_followup" >"$c/$glob_followup"
  require_text "$c/$glob_followup" "See also [[$2]]."
  printf '%s' "$c"
}
for glob_stem in '*' '*pier?lighting*'; do
  sc="$(glob_link_case "${glob_stem//[^a-z]/_}" "$glob_stem")"
  sc_out="$(run_lint "$sc")"
  require_failure "$sc_out" "link-broken: \`$glob_stem\` resolves neither by path nor by name"
done
# `?` alone, with no `*` to carry the case and no 10-char id for the id try to
# fall back on: unescaped, `pier?lighting` matches a real `pier-lighting.md`.
sc="$(glob_link_case question-only 'pier?lighting')"
printf '%s\n' '# pier' >"$sc/_memory/pier-lighting.md"
sc_out="$(run_lint "$sc")"
require_failure "$sc_out" "link-broken: \`pier?lighting\` resolves neither by path nor by name"
# Regression guard, not a red case: an unclosed `[` already matched nothing on
# BSD find at main. It pins the post-fix behavior on any find.
sc="$(glob_link_case dead-bracket 'nosuch[x')"
sc_out="$(run_lint "$sc")"
require_failure "$sc_out" "link-broken: \`nosuch[x\` resolves neither by path nor by name"
# A real note with a literal `[` in its filename still resolves, from another
# directory so the path try misses and the by-name find decides.
sc="$(glob_link_case live-bracket 'odd[1')"
printf '%s\n' '# odd' >"$sc/_memory/odd[1.md"
sc_out="$(run_lint "$sc")"
refute_failure "$sc_out" "link-broken: \`odd[1\`"
# verify-migration.sh resolves by name the same literal way.
sc="$(glob_link_case verify-star '*')"
git -C "$sc" init -q
git -C "$sc" add -A
git -C "$sc" -c user.email=t@t -c user.name=t commit -qm baseline
sc_out="$(bash inbox-to-memory/scripts/verify-migration.sh "$sc" --since HEAD 2>&1 || true)"
require_output "$sc_out" "verify-link: \`*\` resolves neither by name nor by id"

# The prune covers notes/raw/ at any depth and reads no scope path as a glob
# (#255 review). A client root holds project scopes with sidecars of their own,
# and a scope under `g[1]*/` once made `-path "$scope/notes/raw"` match nothing,
# so in both trees a link to the deleted note passed on a leftover sidecar.
for raw_case in nested 'glob[1]*'; do
  sc="$(split_case "$raw_case")"
  rm "$sc/$split_note"
  if [[ "$raw_case" == nested ]]; then
    mkdir -p "$sc/projects/p/notes/raw"
    mv "$sc/$split_sidecar" "$sc/projects/p/notes/raw/"
  fi
  sc_out="$(run_lint "$sc")"
  require_failure "$sc_out" "link-broken: \`$split_link\` resolves neither by name nor by id \`Kp3vR8sNq2\`"
  git -C "$sc" init -q
  git -C "$sc" add -A
  git -C "$sc" -c user.email=t@t -c user.name=t commit -qm baseline
  sc_out="$(bash inbox-to-memory/scripts/verify-migration.sh "$sc" --since HEAD 2>&1 || true)"
  require_output "$sc_out" "verify-link: \`$split_link\` resolves neither by name nor by id \`Kp3vR8sNq2\`"
done

# split-raw.sh is the one-time migrator onto the sidecar, and cmp proves it
# where lint can't: lint proves a pointer resolves, never that the bytes behind
# it are the ones the note held.
split=inbox-to-memory/scripts/split-raw.sh
unsplit_note=notes/2026-07-14-pier-lighting-followup-Wd7hT2xLm9.md
unsplit_sidecar=notes/raw/Wd7hT2xLm9.md
v1_note=notes/2025-11-04-pier-survey-Bq4nV6cZr1.md
require_file "$split"

# A dry run lists the unsplit v2 note and leaves the scope exactly as committed.
sc="$(split_case split-dry)"
git -C "$sc" init -q
git -C "$sc" add -A
git -C "$sc" -c user.email=t@t -c user.name=t commit -qm baseline
sc_out="$(bash "$split" --dry-run "$sc" 2>&1)"
require_output "$sc_out" "split: $sc/$unsplit_note -> $sc/$unsplit_sidecar"
require_line "$sc_out" "split: 1" "split-raw --dry-run on $sc"
[[ -z "$(git -C "$sc" status --porcelain --untracked-files=all)" ]] || {
  echo "split-raw --dry-run wrote under the scope:" >&2
  git -C "$sc" status --porcelain --untracked-files=all >&2
  exit 1
}

# The raw zone is every line after the heading, read off the untouched fixture
# rather than from anything split-raw.sh computes.
sc="$(split_case split-apply)"
heading="$(grep -nx '## Raw Content' "$split_fx/$unsplit_note" | head -1 | cut -d: -f1)"
tail -n "+$((heading + 1))" "$split_fx/$unsplit_note" >"$split_tmp/raw-before"
[[ -s "$split_tmp/raw-before" ]] || {
  echo "the unsplit fixture note has an empty raw zone" >&2
  exit 1
}
bash "$split" --apply "$sc" >/dev/null
cmp "$split_tmp/raw-before" "$sc/$unsplit_sidecar"
cmp "$split_fx/$v1_note" "$sc/$v1_note"
cmp "$split_fx/$split_note" "$sc/$split_note"
require_text "$sc/$unsplit_note" "raw_file: raw/Wd7hT2xLm9.md"
require_text "$sc/$unsplit_note" "In [raw/Wd7hT2xLm9.md](raw/Wd7hT2xLm9.md). Open it only to verify a quote."
refute_text "$sc/$unsplit_note" "[00:00:04]"
sc_out="$(run_lint "$sc")"
require_line "$sc_out" "failures: 0" "$sc after split-raw --apply"

# Each anchor's line in the sidecar holds its snippet's words.
anchors=0
while IFS=$'\t' read -r snippet lineno; do
  anchors=$((anchors + 1))
  sed -n "${lineno}p" "$sc/$unsplit_sidecar" | grep -Fq -- "$snippet" || {
    echo "anchor \"$snippet\" L$lineno does not land on its words in the sidecar" >&2
    exit 1
  }
done < <(grep -oE '\(raw: "[^"]*" L[0-9]+\)' "$sc/$unsplit_note" | sed -E 's/^\(raw: "([^"]*)" L([0-9]+)\)$/\1\t\2/')
[[ "$anchors" -eq 2 ]] || {
  echo "expected 2 anchors in the split note, checked $anchors" >&2
  exit 1
}

# A second run finds nothing left to split.
sc_out="$(bash "$split" --apply "$sc" 2>&1)"
require_line "$sc_out" "split: 0" "a second split-raw --apply on $sc"
require_line "$sc_out" "already split: 2" "a second split-raw --apply on $sc"

# An existing sidecar is never overwritten: exit 1, note and sidecar untouched.
sc="$(split_case split-clash)"
mkdir -p "$sc/notes/raw"
printf 'someone else wrote this\n' >"$sc/$unsplit_sidecar"
sc_rc=0
sc_out="$(bash "$split" --apply "$sc" 2>&1)" || sc_rc=$?
[[ "$sc_rc" == 1 ]] || {
  echo "split-raw exited $sc_rc over an existing sidecar (want 1)" >&2
  printf '%s\n' "$sc_out" >&2
  exit 1
}
require_output "$sc_out" "$sc/$unsplit_sidecar already exists; left alone"
cmp "$split_fx/$unsplit_note" "$sc/$unsplit_note"
[[ "$(cat "$sc/$unsplit_sidecar")" == "someone else wrote this" ]] || {
  echo "split-raw overwrote an existing sidecar" >&2
  exit 1
}

# A raw zone past a pipe buffer (~64 KB) used to read as empty, because
# `tail | grep -q` under pipefail takes tail's SIGPIPE for no match. The long
# transcripts the sidecar exists for were skipped with exit 0, and the pointer
# guard misread the same way.
sc="$(split_case split-big)"
for i in $(seq 1 3000); do
  printf '[00:%02d:%02d] Speaker: this is a long transcript line, number %d\n' $((i / 60 % 60)) $((i % 60)) "$i"
done >>"$sc/$unsplit_note"
[[ "$(wc -c <"$sc/$unsplit_note")" -gt 131072 ]] || {
  echo "split-big note is not past two pipe buffers" >&2
  exit 1
}
tail -n "+$((heading + 1))" "$sc/$unsplit_note" >"$split_tmp/raw-big"
sc_out="$(bash "$split" --apply "$sc" 2>&1)"
require_line "$sc_out" "split: 1" "split-raw --apply on a raw zone past 64 KB"
require_line "$sc_out" "empty raw zones skipped: 0" "split-raw --apply on a raw zone past 64 KB"
cmp "$split_tmp/raw-big" "$sc/$unsplit_sidecar"

sc="$(split_case split-big-pointer)"
{
  head -n "$heading" "$split_fx/$unsplit_note"
  printf 'See [old](raw/Zz99Yy88Xx.md).\n'
  for i in $(seq 1 3000); do printf 'transcript line %d, padded out past a pipe buffer\n' "$i"; done
} >"$sc/$unsplit_note"
sc_rc=0
sc_out="$(bash "$split" --apply "$sc" 2>&1)" || sc_rc=$?
[[ "$sc_rc" == 1 ]] || {
  echo "split-raw exited $sc_rc on a big raw zone already pointing into raw/ (want 1)" >&2
  printf '%s\n' "$sc_out" >&2
  exit 1
}
require_output "$sc_out" "already links into raw/ with no \`raw_file\`; left alone"
[[ ! -e "$sc/$unsplit_sidecar" ]] || {
  echo "split-raw split a big raw zone that already points into raw/" >&2
  exit 1
}

# Phase 4 deletes a text source on the strength of the sidecar, so the skill
# has to name it as where the words survive.
require_text inbox-to-memory/SKILL.md "Their words survive in the note's raw sidecar"
require_text inbox-to-memory/references/migration.md "split-raw.sh"

# Reflow can't follow a pointer into the sidecar, so a split note is skipped
# and counted on its own line rather than miscounted as a zone judged not-VTT.
sc="$(split_case reflow-split)"
sc_out="$(bash "$reflow" "$sc" 2>&1)"
require_line "$sc_out" "split notes skipped: 1" "reflow-raw over $sc"
require_line "$sc_out" "v1 bodies skipped: 1" "reflow-raw over $sc"
require_line "$sc_out" "left alone: 0" "reflow-raw over $sc"

rm -rf "$split_tmp"

# find-candidates.sh (#194) widens phase 2.5's lookup with qmd vec search, so
# an input that contradicts a record without naming its entity still reaches
# it. qmd is the checked-in shim, symlinked first on PATH, and every run reads
# the eval fixture in place. The fixture-integrity check at the end proves the
# fixture stays untouched.
fc=inbox-to-memory/scripts/find-candidates.sh
fc_shim=_maintenance/inbox-to-memory/qmd-shim.sh
vc="$fixtures/evals/vec-candidates"
vc_tol=_memory/decisions/tolland-carries-wholesale-Vc1TolWhs1.md
vc_cut=_memory/context/tolland-depot-cutoff-Vc2TolCut2.md
vc_mar=_memory/rules/marlowe-allergen-labels-Vc3MarAlg3.md
vc_pri=_memory/decisions/priya-owns-carrier-contracts-Vc4PriCon4.md
require_dir "$vc/_memory"
# Mode 100644 passes every `bash "$fc"` below, so only -x catches a lost bit.
[[ -x "$fc" && -x "$fc_shim" ]] || {
  echo "$fc and $fc_shim must both be executable" >&2
  exit 1
}
bash -n "$fc"
bash -n "$fc_shim"

fc_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-find-candidates.XXXXXX")"
trap 'rm -rf "$not_a_scope" "$inline_scope" "$dismissal_scope" "$mig" "$jrn" "$t2_extract_scope" "$t2x_dir" "$subset_scope" "$batched_scope" "$lifecycle_scope" "$idem_dir" "$v_pass" "$scripts_copy" "$v_combo" "$v_linkdrop" "$v_lintdefect" "$v1_broken_scope" "$v1_pass_scope" "$wt_headline" "$wt_backward" "$wt_dedupe" "$wt_status" "$wt_keyins" "$v_subdir" "$bench_dir" "$fc_dir"' EXIT

mkdir -p "$fc_dir/bin" "$fc_dir/pybin" "$fc_dir/flaky"
# The stamp memory-index writes lives outside every scope, so keep it out of the developer's real one.
export XDG_STATE_HOME="$fc_dir/state"
ln -s "$repo_root/$fc_shim" "$fc_dir/bin/qmd"
# The developer's own qmd may sit later on PATH, so check the shim comes first.
[[ "$(PATH="$fc_dir/bin:$PATH" command -v qmd)" == "$fc_dir/bin/qmd" ]] || {
  echo "test setup: the qmd shim is not first on PATH" >&2
  exit 1
}
# python3 alone, so a PATH built from this dir has no qmd on it.
ln -s "$(command -v python3)" "$fc_dir/pybin/python3"
fc_bare="$fc_dir/pybin:/usr/bin:/bin"
PATH="$fc_bare" command -v qmd >/dev/null 2>&1 && {
  echo "test setup: qmd reachable on $fc_bare, the no-qmd case would prove nothing" >&2
  exit 1
}
# The shim fails every call when told to, so the first call fails before any
# hit exists and a kept partial hit can't show. This wrapper answers the first
# call and fails the rest.
printf '#!/usr/bin/env bash\n[[ -s "$QMD_SHIM_LOG" ]] && export QMD_SHIM_FAIL="qmd: index busy"\nexec %q "$@"\n' \
  "$repo_root/$fc_shim" >"$fc_dir/flaky/qmd"
chmod +x "$fc_dir/flaky/qmd"

: >"$fc_dir/empty"
printf "We're moving off the vendor at the end of Q3.\n" >"$fc_dir/claim-vendor"
printf "We're moving off the vendor at the end of Q3.\nWe have quotes from two other carriers.\n" >"$fc_dir/claim-two"
printf 'Marlowe\nPriya\n' >"$fc_dir/ents-mp"
printf '%s\n' "${vc_tol#_memory/}" >"$fc_dir/hits-tol"
printf '%s\n' "${vc_cut#_memory/}" >"$fc_dir/hits-cut"
printf '%s\n' "${vc_mar#_memory/}" "${vc_tol#_memory/}" >"$fc_dir/hits-mt"
(cd "$vc" && find _memory -name '*.md' | sed 's|^_memory/||' | sort) >"$fc_dir/hits-all"
[[ "$(wc -l <"$fc_dir/hits-all")" -eq 8 ]] || {
  echo "the vec-candidates fixture should hold eight records" >&2
  exit 1
}

# fc_run <path> <hits> <entities> <claims>: sets fc_rc, fc_out, fc_err, and a
# fresh $fc_log. QMD_SHIM_FAIL, when the caller sets it, rides the environment.
fc_log="$fc_dir/log"
fc_run() {
  : >"$fc_log"
  fc_rc=0
  QMD_SHIM_HITS="$2" QMD_SHIM_LOG="$fc_log" PATH="$1" \
    bash "$fc" "${fc_scope:-$vc}" --entities "$3" --claims "$4" >"$fc_dir/out" 2>"$fc_dir/err" || fc_rc=$?
  fc_out="$(cat "$fc_dir/out")"
  fc_err="$(cat "$fc_dir/err")"
}
fc_expect() {
  [[ "$fc_rc" == 0 ]] || {
    echo "find-candidates exited $fc_rc on $1 (want 0)" >&2
    printf '%s\n' "$fc_err" >&2
    exit 1
  }
  [[ "$(tail -n 1 "$fc_dir/out")" == "$2" ]] || {
    echo "find-candidates on $1 ended without: $2" >&2
    printf '%s\n' "$fc_out" >&2
    exit 1
  }
}
fc_shim_path="$fc_dir/bin:$PATH"
# The stamp comes from memory-index itself, so the test can't agree with a copy of the rule it wrote.
fc_stamp() {
  QMD_SHIM_LOG=/dev/null PATH="$fc_shim_path" python3 memory-index/scripts/memory-index.py refresh >/dev/null || {
    echo "memory-index refresh failed under the qmd shim" >&2
    exit 1
  }
}
fc_stamp

# The issue's case: the claim names no entity, and only vec finds the record.
fc_run "$fc_shim_path" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/claim-vendor"
fc_expect "the vendor claim" "counts: grep=0 vec=1 both=0"
require_line "$fc_out" "candidate: $vc_tol accepted vec" "find-candidates on the vendor claim"
refute_text "$fc_dir/err" 'vec stale:'

# Falsifier 1: without a vec hit, grep alone misses the record.
fc_run "$fc_shim_path" "$fc_dir/empty" "$fc_dir/empty" "$fc_dir/claim-vendor"
fc_expect "the vendor claim with no vec hits" "counts: grep=0 vec=0 both=0"
refute_text "$fc_dir/out" "tolland-carries-wholesale"

# Falsifier 2: a superseded vec hit drops at the header read and never costs a
# body read.
fc_run "$fc_shim_path" "$fc_dir/hits-cut" "$fc_dir/empty" "$fc_dir/claim-vendor"
fc_expect "a superseded vec hit" "counts: grep=0 vec=1 both=0"
require_line "$fc_out" "dropped: $vc_cut superseded vec" "find-candidates on a superseded vec hit"
refute_text "$fc_dir/out" "candidate: $vc_cut"

# Counts are disjoint: Marlowe from both lookups, Priya by name, Tolland by meaning.
fc_run "$fc_shim_path" "$fc_dir/hits-mt" "$fc_dir/ents-mp" "$fc_dir/claim-vendor"
fc_expect "Marlowe and Priya with Marlowe and Tolland hits" "counts: grep=1 vec=1 both=1"
require_line "$fc_out" "candidate: $vc_mar accepted both" "find-candidates with grep and vec hits"
require_line "$fc_out" "candidate: $vc_pri accepted grep" "find-candidates with grep and vec hits"

# No qmd at all: grep still runs, and stderr carries the one notice phase 6
# copies into its report.
fc_run "$fc_bare" "$fc_dir/hits-tol" "$fc_dir/ents-mp" "$fc_dir/claim-vendor"
fc_expect "a PATH with no qmd" "counts: grep=2 vec=0 both=0"
[[ "$fc_err" == "vec off: qmd not on PATH; grep only" ]] || {
  echo "find-candidates with no qmd should print exactly one vec off line, got:" >&2
  printf '%s\n' "$fc_err" >&2
  exit 1
}
require_line "$fc_out" "candidate: $vc_pri accepted grep" "find-candidates with no qmd"

# A scope memory-index never registered fails as an unknown collection.
QMD_SHIM_FAIL='Collection not found: vec-candidates-rules' \
  fc_run "$fc_shim_path" "$fc_dir/hits-mt" "$fc_dir/ents-mp" "$fc_dir/claim-vendor"
fc_expect "an unregistered scope" "counts: grep=2 vec=0 both=0"
require_line "$fc_err" "vec off: Collection not found: vec-candidates-rules; grep only" "find-candidates on an unregistered scope"
[[ "$(grep -c '^vec off:' "$fc_dir/err")" == 1 ]] || {
  echo "find-candidates on an unregistered scope printed more than one vec off line" >&2
  exit 1
}

# The fallback is all or nothing. When the second call fails, the script
# discards the first claim's hit, so the counts never describe half an index.
fc_run "$fc_dir/flaky:$PATH" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/claim-two"
fc_expect "a qmd call failing after one answered" "counts: grep=0 vec=0 both=0"
[[ "$(grep -c '^vsearch ' "$fc_log")" == 2 ]] || {
  echo "the flaky shim should have been called twice, log:" >&2
  cat "$fc_log" >&2
  exit 1
}
require_line "$fc_err" "vec off: qmd: index busy; grep only" "find-candidates after a later qmd failure"
refute_text "$fc_dir/out" "tolland-carries-wholesale"

# One vsearch per claim across every type collection, never notes, with -n set
# because qmd's json default is 20.
fc_run "$fc_shim_path" "$fc_dir/empty" "$fc_dir/empty" "$fc_dir/claim-two"
fc_expect "two claims" "counts: grep=0 vec=0 both=0"
[[ "$(grep -c '^vsearch .* -c vec-candidates-context -c vec-candidates-decisions -c vec-candidates-rules -n 5 --format json$' "$fc_log")" == 2 ]] || {
  echo "find-candidates did not make one vsearch per claim with the full argv, log:" >&2
  cat "$fc_log" >&2
  exit 1
}
grep -Eq -- '-notes( |$)' "$fc_log" && {
  echo "find-candidates queried a notes collection" >&2
  exit 1
}

# The script prints status lines and nothing from a body, so the five-read
# budget stays SKILL.md's to spend.
fc_run "$fc_shim_path" "$fc_dir/hits-all" "$fc_dir/empty" "$fc_dir/claim-vendor"
fc_expect "all eight records as vec hits" "counts: grep=0 vec=8 both=0"
[[ "$(grep -c '^candidate: ' "$fc_dir/out")" == 7 && "$(grep -c '^dropped: ' "$fc_dir/out")" == 1 ]] || {
  echo "all eight vec hits should give seven candidates and one dropped:" >&2
  printf '%s\n' "$fc_out" >&2
  exit 1
}
grep -Evq '^(candidate|dropped|counts): ' "$fc_dir/out" && {
  echo "find-candidates printed a line that is not a status line:" >&2
  printf '%s\n' "$fc_out" >&2
  exit 1
}

fc_rc=0
bash "$fc" >/dev/null 2>&1 || fc_rc=$?
[[ "$fc_rc" == 2 ]] || {
  echo "find-candidates exited $fc_rc with no arguments (want 2)" >&2
  exit 1
}
mkdir -p "$fc_dir/no-memory"
fc_rc=0
fc_err="$(bash "$fc" "$fc_dir/no-memory" --entities "$fc_dir/empty" --claims "$fc_dir/empty" 2>&1 >/dev/null)" || fc_rc=$?
[[ "$fc_rc" == 2 ]] || {
  echo "find-candidates exited $fc_rc on a dir with no _memory/ (want 2)" >&2
  exit 1
}
require_output "$fc_err" "not a memory scope:"

# A journal scope passes phase 1 on entries/ alone, so the lookup has to come
# back empty rather than stop grooming (#273 review). The fixture is only read.
: >"$fc_log"
fc_rc=0
QMD_SHIM_HITS="$fc_dir/hits-all" QMD_SHIM_LOG="$fc_log" PATH="$fc_shim_path" \
  bash "$fc" "$fixtures/journal-v1" --entities "$fc_dir/ents-mp" --claims "$fc_dir/claim-vendor" \
  >"$fc_dir/out" 2>"$fc_dir/err" || fc_rc=$?
[[ "$fc_rc" == 0 && "$(cat "$fc_dir/out")" == "counts: grep=0 vec=0 both=0" && ! -s "$fc_dir/err" && ! -s "$fc_log" ]] || {
  echo "find-candidates on a journal scope should exit 0 with zero counts and no qmd call, got exit $fc_rc:" >&2
  cat "$fc_dir/out" "$fc_dir/err" "$fc_log" >&2
  exit 1
}

# A comment after a quoted status is still a comment, so the record stays accepted.
mkdir -p "$fc_dir/quoted/_memory/decisions"
printf -- '---\nstatus: "accepted" # reviewed\nentity: Marlowe\n---\nbody\n' \
  >"$fc_dir/quoted/_memory/decisions/quoted-status.md"
fc_rc=0
fc_out="$(PATH="$fc_bare" bash "$fc" "$fc_dir/quoted" --entities "$fc_dir/ents-mp" --claims "$fc_dir/empty" 2>/dev/null)" || fc_rc=$?
[[ "$fc_rc" == 0 ]] || {
  echo "find-candidates exited $fc_rc on a quoted status with a comment (want 0)" >&2
  exit 1
}
require_line "$fc_out" "candidate: _memory/decisions/quoted-status.md accepted grep" "find-candidates on a quoted status with a comment"

# vec stale: fires on a record newer than the stamp, and only on a type folder.
fc_stale_line='vec stale: a record changed after the last memory-index refresh; vec hits may miss it'
fc_stale="$fc_dir/stale/vec-candidates"
mkdir -p "$fc_dir/stale"
cp -R "$vc" "$fc_stale"
mkdir -p "$fc_stale/notes/raw" "$fc_stale/notes/_inbox"
fc_stamp
printf 'raw\n' >"$fc_stale/notes/raw/new.md"
printf 'inbox\n' >"$fc_stale/notes/_inbox/new.md"
fc_scope="$fc_stale" fc_run "$fc_shim_path" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/claim-vendor"
fc_expect "a new file under notes/raw and notes/_inbox" "counts: grep=0 vec=1 both=0"
refute_text "$fc_dir/err" 'vec stale:'
touch "$fc_stale/$vc_tol"
fc_scope="$fc_stale" fc_run "$fc_shim_path" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/claim-vendor"
fc_expect "a touched record" "counts: grep=0 vec=1 both=0"
[[ "$(grep -c -x -F "$fc_stale_line" "$fc_dir/err")" == 1 ]] || {
  echo "find-candidates should print exactly one vec stale line after a record changed, got:" >&2
  cat "$fc_dir/err" >&2
  exit 1
}
# The two lines never print together: vec off wins, and empty claims never check.
QMD_SHIM_FAIL='Collection not found: vec-candidates-rules' \
  fc_scope="$fc_stale" fc_run "$fc_shim_path" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/claim-vendor"
[[ "$(grep -c '^vec off:' "$fc_dir/err")" == 1 ]] || {
  echo "find-candidates on a stale, unregistered scope should print one vec off line" >&2
  cat "$fc_dir/err" >&2
  exit 1
}
refute_text "$fc_dir/err" 'vec stale:'
fc_scope="$fc_stale" fc_run "$fc_bare" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/claim-vendor"
[[ "$(cat "$fc_dir/err")" == "vec off: qmd not on PATH; grep only" ]] || {
  echo "find-candidates on a stale scope with no qmd should print only the vec off line, got:" >&2
  cat "$fc_dir/err" >&2
  exit 1
}
fc_scope="$fc_stale" fc_run "$fc_shim_path" "$fc_dir/hits-tol" "$fc_dir/empty" "$fc_dir/empty"
refute_text "$fc_dir/err" 'vec stale:'

# The vendored refresh-time rule is byte-identical to memory-index's, so the two can't disagree about what is stale.
python3 - "$fc" memory-index/scripts/memory-index.py <<'PYEOF' || {
import sys
dash = "# " + "-" * 75
lines = open(sys.argv[1], encoding="utf-8").read().split("\n")
heads = [i for i, ln in enumerate(lines) if ln.startswith("# Vendored verbatim") and "(lines 38-63)" in ln]
assert len(heads) == 1, "want one refresh-time provenance header"
start = lines.index(dash, heads[0]) + 1
end = lines.index(dash, start)
block = "\n".join(lines[start:end])
assert block.strip() and block in open(sys.argv[2], encoding="utf-8").read(), "vendored refresh-time block drifted from memory-index.py"
PYEOF
  echo "find-candidates.sh's refresh-time block no longer matches memory-index.py" >&2
  exit 1
}
require_text "$fc" 'def changed_since(folder: Path, pattern: str, since: int | None) -> bool:'

# A drifted scope name reads as an unregistered collection and says nothing else.
require_text "$fc" 're.sub(r"[^a-z0-9]+", "-", root.name.lower()).strip("-")'
require_text memory-index/scripts/memory-index.py 're.sub(r"[^a-z0-9]+", "-", root.name.lower()).strip("-")'
require_text inbox-to-memory/scripts/new-record.sh 're.sub(r"[^a-z0-9]+", "-", root.name.lower()).strip("-")'

# Each cut has a Deliberately Not Built row in _maintenance/inbox-to-memory/RATIONALE.md.
refute_text "$fc" '--budget'
refute_text "$fc" '"qmd", "query"'
refute_text "$fc" '-notes'
refute_text "$fc" 'collection add'
refute_text "$fc" '"embed"'
require_text "$fc" '"qmd", "vsearch"'

require_text inbox-to-memory/SKILL.md 'scripts/normalize-entities.sh <scope-root> --entities <file>'
require_text inbox-to-memory/SKILL.md 'scripts/find-candidates.sh <scope-root> --entities <file> --claims <file>'
require_text inbox-to-memory/SKILL.md 'A `superseded` or `deprecated` record leaves at the header read and never costs a body read, whichever lookup found it.'
require_text inbox-to-memory/SKILL.md 'A qmd query is not a body read, and a vec hit draws on the same five reads as a grep hit.'
require_text inbox-to-memory/SKILL.md 'When the script prints `vec off:` on stderr, the lookup ran on grep alone.'
require_text inbox-to-memory/SKILL.md '`candidates: <note-path> grep=<g> vec=<v> both=<b>`'
require_text inbox-to-memory/SKILL.md 'When the fallback fired, name the `memory-index` skill in the report as what registers the scope.'
require_text inbox-to-memory/SKILL.md 'When it prints `vec stale:` instead, vec search ran on an index older than some record; keep that line too.'
require_text inbox-to-memory/SKILL.md 'When `vec stale:` fired, name the `memory-index` skill'"'"'s refresh hook as what keeps the index current.'
require_text _maintenance/inbox-to-memory/EVALS.md '### 6. Vec-assisted lookup'
require_text _maintenance/inbox-to-memory/EVALS.md 'tolland-carries-wholesale-Vc1TolWhs1'

# ---------------------------------------------------------------------------
# Records to long-term-memory-kit (#276)
# ---------------------------------------------------------------------------

# --to-ltm rewrites a user's records, so every promise below is checked with
# git on a committed copy rather than read off the script's own report. The
# section cleans up after itself instead of joining the trap chain.
lm_migrator=inbox-to-memory/scripts/migrate-scope.sh
lm_verify=inbox-to-memory/scripts/verify-migration.sh
lm_doc=inbox-to-memory/references/migration.md
lm_shim=_maintenance/inbox-to-memory/ltm-shim.sh
lm_fixture="$fixtures/ltm-migrate"
lm_map="$repo_root/$fixtures/ltm-migrate.facets.yaml"
lm_decision=_memory/decisions/emea-invoices-use-shared-ledger-Lm1EmeLdg1.md
lm_note=notes/2026-06-03-emea-billing-review-Lm0BilRev0.md
require_dir "$lm_fixture/_memory/rules"
require_file "$lm_map"
# Mode 100644 passes every `bash "$lm_shim"`, so only -x catches a lost bit.
[[ -x "$lm_shim" ]] || {
  echo "$lm_shim must be executable" >&2
  exit 1
}
bash -n "$lm_shim"

lm_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-ltm.XXXXXX")"
lm_commit() {
  git -C "$1" add -A
  git -C "$1" -c user.email=t@t -c user.name=t commit -qm "$2"
}
lm_stage() {
  mkdir -p "$1"
  cp -R "$lm_fixture/." "$1/"
  git -C "$1" init -q
  lm_commit "$1" baseline
}
lm_clean() {
  [[ -z "$(git -C "$1" status --porcelain)" ]] || {
    echo "$2 wrote to the scope" >&2
    git -C "$1" status --porcelain >&2
    exit 1
  }
}
lm_hash() {
  find "$1" -type f -not -path '*/.git/*' -exec shasum {} + | sort
}
# Everything after the closing fence: the part --to-ltm promises not to touch.
lm_body() {
  awk 'f == 2 { print; next } /^---$/ { f++ }' "$1"
}

# The migration doc's commands are the ones run below, with <scope-root> and
# <facet-map> filled in. A doc line that drifts from what runs fails here.
# Whole-line matches inside the section's bash block: step 4's command is a
# prefix of steps 5 and 6, and step 3's also appears in the Tier 1 section, so
# a file-wide substring pin stayed green with either deleted (#276 red team).
lm_block="$(awk '/^## Migrating Records to ltm/ { s = 1 } s && /^```bash$/ { b = 1; next } b && /^```$/ { exit } b' "$lm_doc")"
for line in \
  'ltm --version' \
  "git add <scope-root> && git commit -m 'pre-ltm checkpoint'" \
  'ref="$(git rev-parse HEAD)"' \
  'bash inbox-to-memory/scripts/migrate-scope.sh <scope-root> --apply' \
  'bash inbox-to-memory/scripts/migrate-scope.sh <scope-root> --to-ltm' \
  'bash inbox-to-memory/scripts/migrate-scope.sh <scope-root> --to-ltm --facet-map <facet-map>' \
  'bash inbox-to-memory/scripts/migrate-scope.sh <scope-root> --to-ltm --facet-map <facet-map> --apply' \
  'bash inbox-to-memory/scripts/verify-migration.sh <scope-root> --since "$ref"' \
  'ltm validate <scope-root>' \
  'git restore -- <scope-root> && git clean -f -- <scope-root>/memory-bank.yaml' \
  'git reset --hard "$ref"'; do
  grep -Fqx -- "$line" <(printf '%s\n' "$lm_block") || {
    echo "missing command line in $lm_doc's ltm bash block: $line" >&2
    exit 1
  }
done
require_text "$lm_doc" "## Migrating Records to ltm"

# Phase 5 writes schema: 1 records into scopes that predate the kit, where
# schema 2 records and no memory-bank.yaml are the norm. SKILL.md has it write
# the bank from the template first; skip that and bank-config fails the scope.
lm_fill() {
  sed -e "s/{{nanoid}}/$2/" -e "s/{{[^}]*[Tt]itle[^}]*}}/Phase 5 record/" \
    -e "s/{{proposed | accepted}}/accepted/" -e "s/{{YYYY-MM-DD}}/2026-06-04/g" \
    -e "s/{{note-id}}/Lm0BilRev0/" -e "s/^applies_to: \[\]/applies_to: [topic:billing]/" \
    "inbox-to-memory/assets/records/$1.template.md"
}
# Phase 5 hands the nanoid, folder, bank, and placeholder steps to the script.
awk '/^### Phase 5 /{f=1;next} /^### /{f=0} f' inbox-to-memory/SKILL.md >"$lm_dir/phase5-text.md"
[[ -s "$lm_dir/phase5-text.md" ]] || {
  echo "could not cut phase 5 out of inbox-to-memory/SKILL.md" >&2
  exit 1
}
require_text "$lm_dir/phase5-text.md" 'scripts/new-record.sh'
lm_p5="$lm_dir/phase5"
mkdir -p "$lm_p5"
cp -R "$lm_fixture/." "$lm_p5/"
lm_fill decision Lm5NewDec5 >"$lm_p5/_memory/decisions/phase-5-decision-Lm5NewDec5.md"
lm_fill rule Lm6NewRul6 >"$lm_p5/_memory/rules/phase-5-rule-Lm6NewRul6.md"
refute_text "$lm_p5/_memory/decisions/phase-5-decision-Lm5NewDec5.md" "{{"
lm_p5_out="$(run_lint "$lm_p5")"
require_failure "$lm_p5_out" "bank-config"
require_failure "$lm_p5_out" 'record-type: `memory_type: PolicyRule` belongs in `_memory/policy-rules`'
sed 's/{{SCOPE_NAME}}/phase5/' inbox-to-memory/assets/memory-bank.template.yaml >"$lm_p5/memory-bank.yaml"
lm_p5_out="$(run_lint "$lm_p5")"
require_line "$lm_p5_out" "failures: 0" "a pre-ltm scope given Phase 5 records and a bank"

lm="$lm_dir/scope"
lm_stage "$lm"
ref="$(git -C "$lm" rev-parse HEAD)"
# The map sits where step 5 says, beside the scope root: one inside it is an untracked file that dirties the tree, and the apply exits 2 (#283).
require_text "$lm_doc" '`../<scope>.facets.yaml`'
lm_docmap="$lm/../scope.facets.yaml"
cp "$lm_map" "$lm_docmap"

# A dry run writes nothing either way, and with no map it lists every bare
# value and exits 1, so it predicts the refused apply. The pass never infers a
# prefix for `billing`; the map is the only place that answer comes from.
lm_rc=0
lm_out="$(bash inbox-to-memory/scripts/migrate-scope.sh "$lm" --to-ltm 2>&1)" || lm_rc=$?
[[ "$lm_rc" -eq 1 ]] || {
  echo "--to-ltm dry run with no facet map exited $lm_rc (want 1)" >&2
  printf '%s\n' "$lm_out" >&2
  exit 1
}
require_output "$lm_out" "unmapped:"
require_line "$lm_out" "  applies_to: billing" "--to-ltm dry run"
require_line "$lm_out" "  owners: ops" "--to-ltm dry run"
refute_text <(printf '%s\n' "$lm_out") "topic:billing"
lm_clean "$lm" "a --to-ltm dry run with no map"

# The issue's criterion spells the dry run with --dry-run, which the pass
# takes as a no-op so that line runs as written.
lm_rc=0
lm_alias="$(bash "$lm_migrator" "$lm" --to-ltm --dry-run 2>&1)" || lm_rc=$?
[[ "$lm_rc" -eq 1 && "$lm_alias" == "$lm_out" ]] || {
  echo "--to-ltm --dry-run did not match the plain dry run (exit $lm_rc)" >&2
  printf '%s\n' "$lm_alias" >&2
  exit 1
}
lm_clean "$lm" "--to-ltm --dry-run"

lm_out="$(bash inbox-to-memory/scripts/migrate-scope.sh "$lm" --to-ltm --facet-map "$lm_docmap" 2>&1)" || {
  echo "--to-ltm dry run with the facet map failed" >&2
  printf '%s\n' "$lm_out" >&2
  exit 1
}
lm_clean "$lm" "a --to-ltm dry run with the map"

# All or nothing: one unmapped value refuses the whole apply, names the record
# it sits in, and leaves the three records it could have migrated untouched.
grep -v '^  billing:' "$lm_map" >"$lm_dir/partial.yaml"
lm_rc=0
lm_out="$(bash "$lm_migrator" "$lm" --to-ltm --facet-map "$lm_dir/partial.yaml" --apply 2>&1)" || lm_rc=$?
[[ "$lm_rc" -eq 1 ]] || {
  echo "--to-ltm --apply with billing unmapped exited $lm_rc (want 1)" >&2
  printf '%s\n' "$lm_out" >&2
  exit 1
}
require_output "$lm_out" "needs a human:"
require_output "$lm_out" "$lm/$lm_decision: applies_to value 'billing' has no prefix and no facet-map entry"
lm_clean "$lm" "a refused --to-ltm --apply"

lm_out="$(bash inbox-to-memory/scripts/migrate-scope.sh "$lm" --to-ltm --facet-map "$lm_docmap" --apply 2>&1)" || {
  echo "--to-ltm --apply with the facet map failed" >&2
  printf '%s\n' "$lm_out" >&2
  exit 1
}
require_output "$lm_out" "memory-bank.yaml: written"
require_file "$lm/memory-bank.yaml"
require_line "$(cat "$lm/memory-bank.yaml")" "facet_prefixes: [person, regions, team, topic]" "memory-bank.yaml"
require_line "$(cat "$lm/memory-bank.yaml")" "folders: {PolicyRule: _memory/rules}" "memory-bank.yaml"
require_line "$(cat "$lm/$lm_decision")" "applies_to: [regions:emea, topic:billing]" "$lm_decision"
require_line "$(cat "$lm/_memory/rules/dunning-notices-need-ops-signoff-Lm2DunOps2.md")" "memory_type: PolicyRule" "the migrated Rule"

# Bodies are byte-identical, and notes never leave schema: 2: ltm reads only
# _memory/, and moving notes is a cut this pins (RATIONALE Not Built).
for rec in $(cd "$lm_fixture" && find _memory -name '*.md'); do
  [[ "$(lm_body "$lm/$rec")" == "$(lm_body "$lm_fixture/$rec")" ]] || {
    echo "--to-ltm changed the body of $rec" >&2
    exit 1
  }
  require_line "$(cat "$lm/$rec")" "schema: 1" "$rec"
done
cmp -s "$lm/$lm_note" "$lm_fixture/$lm_note" || {
  echo "--to-ltm touched the note $lm_note" >&2
  exit 1
}
require_line "$(cat "$lm/$lm_note")" "schema: 2" "$lm_note"

lm_lint="$(run_lint "$lm")"
require_line "$lm_lint" "failures: 0" "the migrated ltm-migrate copy"

# Verification before the migration commit: memory-bank.yaml is untracked
# here, so the rename sweep never sees it. The committed case runs below.
lm_rc=0
lm_vout="$(bash inbox-to-memory/scripts/verify-migration.sh "$lm" --since "$ref" 2>&1)" || lm_rc=$?
[[ "$lm_rc" -eq 0 ]] || {
  echo "verify-migration.sh failed on the migrated ltm-migrate copy" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
require_output "$lm_vout" "failures: 0"

# A second apply is a no-op, file for file. --allow-dirty because the first
# apply sits uncommitted until verification passes.
lm_before="$(lm_hash "$lm")"
lm_out="$(bash "$lm_migrator" "$lm" --to-ltm --facet-map "$lm_map" --apply --allow-dirty 2>&1)" || {
  echo "a second --to-ltm --apply failed" >&2
  printf '%s\n' "$lm_out" >&2
  exit 1
}
require_output "$lm_out" "already ltm: 4"
[[ "$(lm_hash "$lm")" == "$lm_before" ]] || {
  echo "a second --to-ltm --apply changed a file" >&2
  exit 1
}

# The bank's name follows memory-index's scope_name: each run of characters
# outside a-z0-9 becomes one hyphen and the ends are stripped. The double-space
# name is the nearest wrong key, since a per-character rule writes `atlas---2026-`.
for lm_case in 'Atlas (2026)|atlas-2026' 'Atlas  (2026)|atlas-2026' 'Acme  Co|acme-co'; do
  lm_named="$lm_dir/names/${lm_case%%|*}"
  lm_stage "$lm_named"
  lm_out="$(bash "$lm_migrator" "$lm_named" --to-ltm --facet-map "$lm_map" --apply 2>&1)" || {
    echo "--to-ltm --apply failed on a scope named '${lm_case%%|*}'" >&2
    printf '%s\n' "$lm_out" >&2
    exit 1
  }
  require_line "$(cat "$lm_named/memory-bank.yaml")" "name: '${lm_case##*|}'" "memory-bank.yaml in '${lm_case%%|*}'"
done
# memory-index names a scope from its resolved path (`Path(scope_root).resolve()`), so a scope
# reached through a symlink takes the target's name, not the link's.
lm_real="$lm_dir/real/Real Dir"
lm_stage "$lm_real"
mkdir -p "$lm_dir/links"
ln -s "$lm_real" "$lm_dir/links/Link Name"
lm_out="$(bash "$lm_migrator" "$lm_dir/links/Link Name" --to-ltm --facet-map "$lm_map" --apply 2>&1)" || {
  echo "--to-ltm --apply failed on a symlinked scope" >&2
  printf '%s\n' "$lm_out" >&2
  exit 1
}
require_line "$(cat "$lm_real/memory-bank.yaml")" "name: 'real-dir'" "memory-bank.yaml behind the symlink 'Link Name'"
# A python3 that cannot derive the name must stop the pass and say why, not abort with no message.
# The shim fails only on the bank-name program and hands every other call to the real python3.
lm_pyfail="$lm_dir/pyfail"
mkdir -p "$lm_pyfail/bin"
printf '#!/bin/sh\ncase "$*" in *root.name.lower*) exit 1 ;; esac\nexec "%s" "$@"\n' "$(command -v python3)" >"$lm_pyfail/bin/python3"
chmod +x "$lm_pyfail/bin/python3"
lm_pyscope="$lm_dir/pyfail-scope"
lm_stage "$lm_pyscope"
lm_rc=0
lm_out="$(PATH="$lm_pyfail/bin:$PATH" bash "$lm_migrator" "$lm_pyscope" --to-ltm --facet-map "$lm_map" --apply 2>&1)" || lm_rc=$?
[[ "$lm_rc" -ne 0 ]] || {
  echo "--to-ltm --apply exited 0 although python3 failed" >&2
  exit 1
}
require_output "$lm_out" "python3 failed while deriving the bank name from the scope directory"
[[ ! -e "$lm_pyscope/memory-bank.yaml" ]] || {
  echo "--to-ltm --apply wrote memory-bank.yaml although python3 failed" >&2
  exit 1
}
# The migrator carries the rule as code, so a drift from memory-index fails here.
require_text "$lm_migrator" 're.sub(r"[^a-z0-9]+", "-", root.name.lower()).strip("-")'
# None of the four docs may say the per-character rule again.
for lm_rule_doc in inbox-to-memory/SKILL.md "$lm_doc" inbox-to-memory/references/memory-bank-schema.md inbox-to-memory/assets/memory-bank.template.yaml; do
  refute_text "$lm_rule_doc" 'lowercased to `a-z0-9-`'
  refute_text "$lm_rule_doc" 'lowercased to a-z0-9-'
  require_text "$lm_rule_doc" 'hyphens stripped from both ends'
done

# The lint's single-colon test catches the `::` that ltm validate accepts,
# since ltm reads `regions` as the prefix and `:emea` as the value.
lm_planted="$lm_dir/planted"
cp -R "$lm/." "$lm_planted/"
rm -rf "$lm_planted/.git"
sed -i.bak 's/^applies_to: \[regions:emea, topic:billing\]$/applies_to: [regions::emea, topic:billing]/' "$lm_planted/$lm_decision"
rm -f "$lm_planted/$lm_decision.bak"
require_line "$(cat "$lm_planted/$lm_decision")" "applies_to: [regions::emea, topic:billing]" "the planted record"
require_failure "$(run_lint "$lm_planted")" "FAIL $lm_planted/$lm_decision: record-facet: \`applies_to\` entry \`regions::emea\` is not <prefix>:<value> with one colon"

# The same broken record saved CRLF opens on `---\r`. A fence test that misses the CR reads it as v1 with no frontmatter and checks nothing, so the lint has to print exactly what it printed for the LF original (#281).
lm_planted_crlf="$lm_dir/planted-crlf"
cp -R "$lm_planted/." "$lm_planted_crlf/"
awk '{ printf "%s\r\n", $0 }' "$lm_planted/$lm_decision" >"$lm_planted_crlf/$lm_decision"
[[ "$(head -n 1 "$lm_planted_crlf/$lm_decision")" == $'---\r' ]] || {
  echo "test setup: the CRLF copy of the planted record does not open on ---\\r" >&2
  exit 1
}
lm_lf_lint="$(run_lint "$lm_planted" | sed "s|$lm_planted|<scope>|g")"
lm_crlf_lint="$(run_lint "$lm_planted_crlf" | sed "s|$lm_planted_crlf|<scope>|g")"
[[ "$lm_crlf_lint" == "$lm_lf_lint" ]] || {
  echo "lint on a CRLF copy of the planted record differs from the LF original" >&2
  diff <(printf '%s\n' "$lm_lf_lint") <(printf '%s\n' "$lm_crlf_lint") >&2 || true
  exit 1
}
require_failure "$lm_crlf_lint" "FAIL <scope>/$lm_decision: record-facet:"

# An undeclared prefix is a record both checkers reject.
lm_undeclared="$lm_dir/undeclared"
cp -R "$lm/." "$lm_undeclared/"
rm -rf "$lm_undeclared/.git"
sed -i.bak 's/topic:billing\]$/squad:billing]/' "$lm_undeclared/$lm_decision"
rm -f "$lm_undeclared/$lm_decision.bak"
require_line "$(cat "$lm_undeclared/$lm_decision")" "applies_to: [regions:emea, squad:billing]" "the undeclared-prefix record"
require_failure "$(run_lint "$lm_undeclared")" "FAIL $lm_undeclared/$lm_decision: record-facet: \`applies_to\` entry \`squad:billing\` uses prefix \`squad\`"

# The verify-ltm sweep through the shim: a pass, a finding passed through as
# its own FAIL line, and a silent nonzero exit that still fails. A shim proves
# the plumbing only; the real-ltm block below proves ltm agrees.
mkdir -p "$lm_dir/bin"
ln -s "$repo_root/$lm_shim" "$lm_dir/bin/ltm"
[[ "$(PATH="$lm_dir/bin:$PATH" command -v ltm)" == "$lm_dir/bin/ltm" ]] || {
  echo "test setup: the ltm shim is not first on PATH" >&2
  exit 1
}
lm_vout="$(LTM_SHIM_LOG="$lm_dir/shim.log" PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm" --since "$ref" 2>&1)" || {
  echo "verify-migration.sh failed with an ltm that passed" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
require_output "$lm_vout" "ltm: validated"
# ltm gets the bank file and each schema: 1 record by path, never the scope
# root, which would hand it every schema: 2 record too (#276 F-r1-state-01).
lm_paths="$lm/memory-bank.yaml"
for rec in $(cd "$lm" && find _memory -name '*.md' -type f | sort); do
  lm_paths="$lm_paths $lm/$rec"
done
require_line "$(cat "$lm_dir/shim.log")" "validate $lm_paths" "the ltm shim log"

lm_finding="_memory/decisions/x.md:3: error schema: id: must match pattern"
lm_rc=0
lm_vout="$(LTM_SHIM_OUT="$lm_finding" LTM_SHIM_EXIT=1 PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm" --since "$ref" 2>&1)" || lm_rc=$?
[[ "$lm_rc" -ne 0 ]] || {
  echo "verify-migration.sh passed when ltm validate reported a finding" >&2
  exit 1
}
require_output "$lm_vout" "FAIL $lm: verify-ltm: $lm_finding"

lm_rc=0
lm_vout="$(LTM_SHIM_EXIT=1 PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm" --since "$ref" 2>&1)" || lm_rc=$?
[[ "$lm_rc" -ne 0 ]] || {
  echo "verify-migration.sh passed when ltm validate exited 1 silently" >&2
  exit 1
}
require_output "$lm_vout" "FAIL $lm: verify-ltm: ltm validate exited 1 without a finding"

# Only an ltm error line is a FAIL. A warning prints as info whether or not
# an error sits beside it, since ltm itself exits 0 on warnings (#276
# F-r1-state-02).
lm_warning="_memory/decisions/x.md:1: warning body-sections: -: Decision body has no Context heading"
lm_rc=0
lm_vout="$(LTM_SHIM_OUT="$lm_warning"$'\n'"$lm_finding" LTM_SHIM_EXIT=1 PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm" --since "$ref" 2>&1)" || lm_rc=$?
[[ "$lm_rc" -ne 0 ]] || {
  echo "verify-migration.sh passed when ltm validate reported an error beside a warning" >&2
  exit 1
}
[[ "$(grep -c 'verify-ltm:' <<<"$(grep '^FAIL ' <<<"$lm_vout")")" -eq 1 ]] || {
  echo "verify-migration.sh did not fail exactly the one ltm error line" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
require_line "$lm_vout" "FAIL $lm: verify-ltm: $lm_finding" "verify-migration.sh beside an ltm warning"
require_line "$lm_vout" "info $lm: verify-ltm: $lm_warning" "verify-migration.sh beside an ltm error"
lm_vout="$(LTM_SHIM_OUT="$lm_warning" PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm" --since "$ref" 2>&1)" || {
  echo "verify-migration.sh failed on an ltm warning" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
require_line "$lm_vout" "info $lm: verify-ltm: $lm_warning" "verify-migration.sh on an ltm warning alone"
require_line "$lm_vout" "ltm: validated" "verify-migration.sh on an ltm warning alone"

# A scope that holds memory-bank.yaml before --to-ltm runs, as Phase 5 and
# regeneration leave one: its records are still schema: 2, so ltm gets the
# bank file alone, and the walk error ltm answers that path with is expected.
lm_pre="$lm_dir/prebank"
lm_stage "$lm_pre"
printf '%s\n' "schema: 1" "name: 'prebank'" "facet_prefixes: [person, regions, team, topic]" "folders: {PolicyRule: _memory/rules}" >"$lm_pre/memory-bank.yaml"
lm_commit "$lm_pre" bank
lm_pre_ref="$(git -C "$lm_pre" rev-parse HEAD)"
rm -f "$lm_dir/shim.log"
lm_vout="$(LTM_SHIM_LOG="$lm_dir/shim.log" LTM_SHIM_OUT="memory-bank.yaml:1: error walk: -: not a Record file under any configured type folder" LTM_SHIM_EXIT=1 PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm_pre" --since "$lm_pre_ref" 2>&1)" || {
  echo "verify-migration.sh failed a bank holding only schema: 2 records" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
require_line "$(cat "$lm_dir/shim.log")" "validate $lm_pre/memory-bank.yaml" "the ltm shim log for a schema: 2 bank"
require_line "$lm_vout" "ltm: validated" "verify-migration.sh on a schema: 2 bank"

# A CRLF record's fence reads `---\r`, and a selector that misses it never
# hands the record to ltm, so a bad one verified green (#276 round 3). The
# real-ltm block below checks the bad id fails; this pins the selection.
lm_crlf="$lm_dir/crlf"
lm_stage "$lm_crlf"
bash "$lm_migrator" "$lm_crlf" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
  echo "--to-ltm --apply failed on the CRLF copy" >&2
  exit 1
}
lm_commit "$lm_crlf" migrated
sed 's/^id: Lm1EmeLdg1$/id: BAD/' "$lm_crlf/$lm_decision" | awk '{ printf "%s\r\n", $0 }' >"$lm_dir/crlf.md"
mv "$lm_dir/crlf.md" "$lm_crlf/$lm_decision"
grep -q $'^id: BAD\r$' "$lm_crlf/$lm_decision" || {
  echo "test setup: the CRLF record did not get its bad id" >&2
  exit 1
}
lm_commit "$lm_crlf" crlf
lm_crlf_ref="$(git -C "$lm_crlf" rev-parse HEAD)"
rm -f "$lm_dir/shim.log"
LTM_SHIM_LOG="$lm_dir/shim.log" PATH="$lm_dir/bin:$PATH" bash "$lm_verify" "$lm_crlf" --since "$lm_crlf_ref" >/dev/null 2>&1 || true
grep -qF "$lm_crlf/$lm_decision" "$lm_dir/shim.log" || {
  echo "verify-migration.sh did not hand ltm the CRLF schema: 1 record" >&2
  cat "$lm_dir/shim.log" >&2
  exit 1
}

# An existing bank with _memory/rules/ and no PolicyRule folder entry is
# refused, not edited: the rules would migrate to a folder the kit never
# reads (#276 F-r1-authz-01). The owner adds the line, and the apply goes.
lm_nofold="$lm_dir/nofolders"
lm_stage "$lm_nofold"
printf '%s\n' "schema: 1" "name: 'nofolders'" "facet_prefixes: [person, regions, team, topic]" >"$lm_nofold/memory-bank.yaml"
lm_commit "$lm_nofold" bank
lm_nofold_msg="  $lm_nofold/memory-bank.yaml: folders maps no PolicyRule to _memory/rules; add 'folders: {PolicyRule: _memory/rules}' by hand"
for lm_mode in "" --apply; do
  lm_rc=0
  lm_out="$(bash "$lm_migrator" "$lm_nofold" --to-ltm --facet-map "$lm_map" $lm_mode 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 1 ]] || {
    echo "--to-ltm ${lm_mode:-dry run} on a bank with no PolicyRule folder exited $lm_rc (want 1)" >&2
    printf '%s\n' "$lm_out" >&2
    exit 1
  }
  require_line "$lm_out" "$lm_nofold_msg" "--to-ltm ${lm_mode:-dry run} on a bank with no PolicyRule folder"
  lm_clean "$lm_nofold" "a refused --to-ltm ${lm_mode:-dry run}"
done
echo "folders: {PolicyRule: _memory/rules}" >>"$lm_nofold/memory-bank.yaml"
lm_commit "$lm_nofold" folders
bash "$lm_migrator" "$lm_nofold" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
  echo "--to-ltm --apply failed once the PolicyRule folder was added by hand" >&2
  exit 1
}
require_line "$(cat "$lm_nofold/_memory/rules/dunning-notices-need-ops-signoff-Lm2DunOps2.md")" "memory_type: PolicyRule" "the Rule under a hand-fixed bank"

# A quoted scalar supersedes id that YAML reads as a number when plain keeps
# its quotes inside the list --to-ltm builds (PR #279 r4447007149). Each id
# gets its own superseded record so ltm validate below can exit 0. yq reads
# 1e10000000 plain as a string while ltm's parser reads Infinity, so only the
# real-ltm check catches that one.
lm_ids="$lm_dir/numeric-ids"
lm_stage "$lm_ids"
lm_ctx="$lm_ids/_memory/context"
lm_n=5
for lm_id in 1234567890 0x12345678 1e10000000; do
  lm_new="Lm${lm_n}NewSup${lm_n}"
  sed -e "s/Lm3LdgCls3/$lm_new/g" -e "s/Lm4OldCls4/'$lm_id'/g" "$lm_ctx/regional-ledger-closes-June-Lm3LdgCls3.md" >"$lm_ctx/closes-$lm_new.md"
  sed -e "s/Lm3LdgCls3/$lm_new/g" -e "s/Lm4OldCls4/'$lm_id'/g" "$lm_ctx/regional-ledger-open-through-September-Lm4OldCls4.md" >"$lm_ctx/open-$lm_id.md"
  lm_n=$((lm_n + 1))
done
lm_commit "$lm_ids" numeric-ids
bash "$lm_migrator" "$lm_ids" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
  echo "--to-ltm --apply failed on the numeric-looking supersedes ids" >&2
  exit 1
}
lm_n=5
for lm_id in 1234567890 0x12345678 1e10000000; do
  lm_rec="$lm_ctx/closes-Lm${lm_n}NewSup${lm_n}.md"
  lm_got="$(sed -n '2,/^---$/p' "$lm_rec" | sed '$d' | yq '.supersedes[0] | tag + " " + .')"
  [[ "$lm_got" == "!!str $lm_id" ]] || {
    echo "--to-ltm turned supersedes '$lm_id' into '$lm_got' (want '!!str $lm_id')" >&2
    grep '^supersedes:' "$lm_rec" >&2
    exit 1
  }
  require_line "$(cat "$lm_rec")" "supersedes: ['$lm_id']" "--to-ltm on a numeric-looking supersedes id"
  lm_n=$((lm_n + 1))
done
# migration.md's example is the form the apply above wrote (#283).
require_text "$lm_doc" "\`supersedes: ['<id>']\`"

# A CRLF schema: 2 record once skipped silently: the apply exited 0 and left it at schema: 2 (#281). Both modes refuse it by name and write nothing, and the conversion migration.md names clears the refusal. The exit code is checked first, since a message grep alone passes a refusal that exits 0.
lm_crlf_in="$lm_dir/crlf-in"
lm_stage "$lm_crlf_in"
awk '{ printf "%s\r\n", $0 }' "$lm_fixture/$lm_decision" >"$lm_crlf_in/$lm_decision"
lm_commit "$lm_crlf_in" crlf
lm_crlf_msg="  $lm_crlf_in/$lm_decision: CRLF line endings; convert the record to LF and commit it first"
for lm_mode in "" --apply; do
  lm_rc=0
  lm_out="$(bash "$lm_migrator" "$lm_crlf_in" --to-ltm --facet-map "$lm_map" $lm_mode 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 1 ]] || {
    echo "--to-ltm ${lm_mode:-dry run} on a CRLF schema: 2 record exited $lm_rc (want 1)" >&2
    printf '%s\n' "$lm_out" >&2
    exit 1
  }
  require_line "$lm_out" "$lm_crlf_msg" "--to-ltm ${lm_mode:-dry run} on a CRLF schema: 2 record"
  lm_clean "$lm_crlf_in" "a refused --to-ltm ${lm_mode:-dry run} on a CRLF record"
done
require_line "$(cat "$lm_crlf_in/$lm_decision")" $'schema: 2\r' "the refused CRLF record"
require_text "$lm_doc" "perl -pi -e 's/\\r\$//' <record>"
perl -pi -e 's/\r$//' "$lm_crlf_in/$lm_decision"
lm_commit "$lm_crlf_in" lf
bash "$lm_migrator" "$lm_crlf_in" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
  echo "--to-ltm --apply failed once the CRLF record was converted to LF" >&2
  exit 1
}
require_line "$(cat "$lm_crlf_in/$lm_decision")" "schema: 1" "the converted CRLF record"

# A record that opens on an LF fence with CRLF below it once got past a first-line test, so the closing fence went unread and the apply exited 0 with the record at schema: 2.
lm_mixed="$lm_dir/mixed-endings"
lm_stage "$lm_mixed"
awk 'NR == 1 { print; next } { printf "%s\r\n", $0 }' "$lm_fixture/$lm_decision" >"$lm_mixed/$lm_decision"
[[ "$(head -n 1 "$lm_mixed/$lm_decision")" == "---" ]] || {
  echo "test setup: the mixed-endings record does not open on a bare LF fence" >&2
  exit 1
}
lm_commit "$lm_mixed" mixed
for lm_mode in "" --apply; do
  lm_rc=0
  lm_out="$(bash "$lm_migrator" "$lm_mixed" --to-ltm --facet-map "$lm_map" $lm_mode 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 1 ]] || {
    echo "--to-ltm ${lm_mode:-dry run} on a mixed-endings schema: 2 record exited $lm_rc (want 1)" >&2
    printf '%s\n' "$lm_out" >&2
    exit 1
  }
  require_line "$lm_out" "  $lm_mixed/$lm_decision: CRLF line endings; convert the record to LF and commit it first" "--to-ltm ${lm_mode:-dry run} on a mixed-endings record"
  lm_clean "$lm_mixed" "a refused --to-ltm ${lm_mode:-dry run} on a mixed-endings record"
done

# An apostrophe in a quoted item is doubled. Bash 3.2 wrote the old \'\' replacement with its backslashes, and the frontmatter stopped parsing (#282), so this runs /bin/bash by name: macOS ships 3.2 there whatever leads PATH.
lm_apos="$lm_dir/apostrophe"
lm_stage "$lm_apos"
sed "s/^owners: \[Ines Varga\]$/owners: [person:O'Brien]/" "$lm_fixture/$lm_decision" >"$lm_apos/$lm_decision"
require_line "$(cat "$lm_apos/$lm_decision")" "owners: [person:O'Brien]" "the apostrophe record"
lm_commit "$lm_apos" apostrophe
/bin/bash "$lm_migrator" "$lm_apos" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
  echo "--to-ltm --apply under /bin/bash failed on owners: [person:O'Brien]" >&2
  exit 1
}
lm_got="$(sed -n '2,/^---$/p' "$lm_apos/$lm_decision" | sed '$d' | yq '.owners[0]')"
[[ "$lm_got" == "person:O'Brien" ]] || {
  echo "--to-ltm under /bin/bash turned person:O'Brien into '$lm_got'" >&2
  grep '^owners:' "$lm_apos/$lm_decision" >&2
  exit 1
}

# With no ltm on PATH the sweep skips and says so, and the run still passes:
# the skill's scripts stay runnable without the kit. A dir holding ltm is
# mirrored minus ltm rather than dropped: Homebrew puts yq beside ltm, and
# dropping the dir took yq with it (#349).
lm_bare=""
IFS=: read -ra lm_path_dirs <<<"$PATH"
for i in "${!lm_path_dirs[@]}"; do
  d="${lm_path_dirs[$i]}"
  [[ -n "$d" ]] || continue
  if [[ -e "$d/ltm" || -L "$d/ltm" ]]; then
    mkdir -p "$lm_dir/bare-path-$i"
    for f in "$d"/* "$d"/.[!.]*; do
      [[ -e "$f" || -L "$f" ]] || continue
      [[ "${f##*/}" == ltm ]] && continue
      ln -s "$f" "$lm_dir/bare-path-$i/"
    done
    d="$lm_dir/bare-path-$i"
  fi
  lm_bare="${lm_bare:+$lm_bare:}$d"
done
PATH="$lm_bare" command -v ltm >/dev/null 2>&1 && {
  echo "test setup: ltm reachable on the bare PATH, the no-ltm case would prove nothing" >&2
  exit 1
}
lm_vout="$(PATH="$lm_bare" bash "$lm_verify" "$lm" --since "$ref" 2>&1)" || {
  echo "verify-migration.sh failed with no ltm installed" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
require_output "$lm_vout" "ltm: not installed; skipped"

# The real CLI, where it is installed. The agreement criteria are about ltm
# itself, so the shim can't stand in for them; without ltm they go unchecked
# and the run says so.
if command -v ltm >/dev/null 2>&1; then
  lm_rc=0
  lm_vout="$(ltm validate "$lm" 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 0 ]] || {
    echo "ltm validate rejected the migrated ltm-migrate copy, which the lint passed" >&2
    printf '%s\n' "$lm_vout" >&2
    exit 1
  }
  # ltm exits 0 on a warning, so only the text shows a missing section (#284).
  refute_text <(printf '%s\n' "$lm_vout") "body-sections"

  # ltm doctor skips a record only when a field is malformed, and every such
  # field is an ltm validate error, so the exit above is what shows none was
  # skipped. Doctor still has to run clean and hand back a JSON array.
  ltm doctor --bank "$lm" --json >"$lm_dir/doctor.json" 2>"$lm_dir/doctor.err" || {
    echo "ltm doctor --bank failed on the migrated ltm-migrate copy" >&2
    cat "$lm_dir/doctor.err" >&2
    exit 1
  }
  python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); sys.exit(0 if isinstance(d, list) else 1)' "$lm_dir/doctor.json" || {
    echo "ltm doctor --json did not print a JSON array" >&2
    exit 1
  }

  lm_rc=0
  ltm validate "$lm_undeclared" >/dev/null 2>&1 || lm_rc=$?
  [[ "$lm_rc" -ne 0 ]] || {
    echo "ltm validate passed an undeclared facet prefix the lint rejects" >&2
    exit 1
  }

  # The schema: 2 bank from above against the real ltm: green before --to-ltm
  # and green after it, with no verify-ltm FAIL either time.
  for lm_when in before after; do
    if [[ "$lm_when" == after ]]; then
      bash "$lm_migrator" "$lm_pre" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
        echo "--to-ltm --apply failed on the schema: 2 bank" >&2
        exit 1
      }
      require_line "$(cat "$lm_pre/$lm_decision")" "schema: 1" "the schema: 2 bank after --to-ltm"
    fi
    lm_rc=0
    lm_vout="$(bash "$lm_verify" "$lm_pre" --since "$lm_pre_ref" 2>&1)" || lm_rc=$?
    [[ "$lm_rc" -eq 0 ]] || {
      echo "verify-migration.sh failed the schema: 2 bank $lm_when --to-ltm under the real ltm" >&2
      printf '%s\n' "$lm_vout" >&2
      exit 1
    }
    refute_text <(printf '%s\n' "$lm_vout") "verify-ltm: ltm validate exited"
    grep -q '^FAIL .*verify-ltm' <<<"$lm_vout" && {
      echo "verify-migration.sh printed a verify-ltm FAIL on the schema: 2 bank $lm_when --to-ltm" >&2
      exit 1
    }
    require_line "$lm_vout" "ltm: validated" "the schema: 2 bank $lm_when --to-ltm"
  done

  # The CRLF record from above, with its bad id, fails verify under the real ltm.
  lm_rc=0
  lm_vout="$(bash "$lm_verify" "$lm_crlf" --since "$lm_crlf_ref" 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -ne 0 ]] || {
    echo "verify-migration.sh passed a CRLF schema: 1 record with a bad id" >&2
    printf '%s\n' "$lm_vout" >&2
    exit 1
  }
  grep -q "^FAIL $lm_crlf: verify-ltm: $lm_decision:.* error .*id" <<<"$lm_vout" || {
    echo "verify-migration.sh did not fail the CRLF record's bad id under verify-ltm" >&2
    printf '%s\n' "$lm_vout" >&2
    exit 1
  }

  # The numeric-looking supersedes ids from above, by ltm's own parser.
  lm_rc=0
  lm_vout="$(ltm validate "$lm_ids" 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 0 ]] || {
    echo "ltm validate rejected the migrated numeric-looking supersedes ids" >&2
    printf '%s\n' "$lm_vout" >&2
    exit 1
  }

  # The apostrophe item from above, by ltm's own parser.
  lm_rc=0
  lm_vout="$(ltm validate "$lm_apos" 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 0 ]] || {
    echo "ltm validate rejected the migrated owners: ['person:O''Brien']" >&2
    printf '%s\n' "$lm_vout" >&2
    exit 1
  }

  # A freshly scaffolded scope: the lightweight bank and one record from each
  # template, its placeholders filled the way the agent fills them.
  lm_tpl="$lm_dir/scaffolded"
  sed 's/{{SCOPE_NAME}}/scaffolded/' inbox-to-memory/assets/memory-bank.template.yaml >"$lm_dir/scaffolded.yaml"
  mkdir -p "$lm_tpl"
  mv "$lm_dir/scaffolded.yaml" "$lm_tpl/memory-bank.yaml"
  for record in context:context:Sc1Ctx0001 decision:decisions:Sc2Dec0002 exception:exceptions:Sc3Exc0003 policy-rule:rules:Sc4Pol0004 rule:rules:Sc5Rul0005; do
    IFS=: read -r name folder id <<<"$record"
    mkdir -p "$lm_tpl/_memory/$folder"
    # {{rule-id}} gets the PolicyRule this bank holds, as the agent fills it; ltm rejects the bare placeholder in `related`.
    sed -e "s/{{nanoid}}/$id/" -e 's/{{proposed | accepted}}/proposed/' -e 's/{{YYYY-MM-DD}}/2026-11-02/g' -e 's/{{rule-id}}/Sc4Pol0004/g' \
      "inbox-to-memory/assets/records/$name.template.md" >"$lm_tpl/_memory/$folder/$name.md"
  done
  lm_rc=0
  lm_vout="$(ltm validate "$lm_tpl" 2>&1)" || lm_rc=$?
  [[ "$lm_rc" -eq 0 ]] || {
    echo "ltm validate rejected a scaffolded bank holding one record per template" >&2
    printf '%s\n' "$lm_vout" >&2
    exit 1
  }
  refute_text <(printf '%s\n' "$lm_vout") "body-sections"

  # An Exception scaffolded from the template and 31 days old draws no `orphan`, because its `constrained_by` entry is a link doctor reads (#280). The case holds doctor's whole output to `[]`, so a link to a PolicyRule the bank lacks fails here as `broken-related` instead of passing for want of an `orphan`.
  lm_exc="$lm_dir/exception-link"
  mkdir -p "$lm_exc/_memory/exceptions" "$lm_exc/_memory/rules"
  sed 's/{{SCOPE_NAME}}/exception-link/' inbox-to-memory/assets/memory-bank.template.yaml >"$lm_exc/memory-bank.yaml"
  sed -e 's/{{nanoid}}/Ex6Rul0006/' -e 's/{{proposed | accepted}}/accepted/' -e 's/{{YYYY-MM-DD}}/2026-09-30/g' \
    inbox-to-memory/assets/records/policy-rule.template.md >"$lm_exc/_memory/rules/policy-rule.md"
  sed -e 's/{{nanoid}}/Ex7Exc0007/' -e 's/{{proposed | accepted}}/accepted/' -e 's/{{YYYY-MM-DD}}/2026-09-30/g' -e 's/{{rule-id}}/Ex6Rul0006/g' \
    inbox-to-memory/assets/records/exception.template.md >"$lm_exc/_memory/exceptions/linked.md"
  lm_doc_linked="$(LTM_TODAY=2026-10-31 ltm doctor --bank "$lm_exc" --json)"
  python3 -c 'import json, sys; sys.exit(0 if json.loads(sys.argv[1]) == [] else 1)' "$lm_doc_linked" || {
    echo "ltm doctor reported findings on a scaffolded Exception linked to its PolicyRule" >&2
    printf '%s\n' "$lm_doc_linked" >&2
    exit 1
  }
  # The same Exception with the old `related: []` still draws one `orphan`, and nothing else. Its own title keeps it from pairing with the linked one as a near-duplicate.
  sed -e 's/{{nanoid}}/Ex8Exc0008/' -e 's/{{proposed | accepted}}/accepted/' -e 's/{{YYYY-MM-DD}}/2026-09-30/g' -e 's/{{rule-id}}/Ex6Rul0006/g' \
    -e 's/^related: .*/related: []/' -e "s/^title: .*/title: 'Unlinked exception'/" \
    inbox-to-memory/assets/records/exception.template.md >"$lm_exc/_memory/exceptions/unlinked.md"
  lm_doc_unlinked="$(LTM_TODAY=2026-10-31 ltm doctor --bank "$lm_exc" --json)"
  python3 -c 'import json, sys; sys.exit(0 if [(f["check"], f["file"]) for f in json.loads(sys.argv[1])] == [("orphan", "_memory/exceptions/unlinked.md")] else 1)' "$lm_doc_unlinked" || {
    echo "ltm doctor did not report exactly one orphan for an Exception with related: []" >&2
    printf '%s\n' "$lm_doc_unlinked" >&2
    exit 1
  }
else
  echo "ltm not installed; skipped real-ltm checks"
fi

# migration.md's undo, run as written from the scope root, leaves the scope
# exactly as committed, memory-bank.yaml included.
(cd "$lm" && git restore -- . && git clean -f -- ./memory-bank.yaml) >/dev/null
lm_clean "$lm" "migration.md's undo"
[[ ! -e "$lm/memory-bank.yaml" ]] || {
  echo "migration.md's undo left memory-bank.yaml behind" >&2
  exit 1
}

# After the migration commit, memory-bank.yaml at the scope root is the one
# added file the rename sweep accepts, so verification still passes, as
# migration.md's step 7 says. The allowance is that path alone: the same name
# added under notes/ still fails.
lm_done="$lm_dir/committed"
lm_stage "$lm_done"
lm_done_ref="$(git -C "$lm_done" rev-parse HEAD)"
bash "$lm_migrator" "$lm_done" --to-ltm --facet-map "$lm_map" --apply >/dev/null 2>&1 || {
  echo "--to-ltm --apply failed on the copy to be committed" >&2
  exit 1
}
lm_commit "$lm_done" migrated
lm_rc=0
lm_vout="$(bash "$lm_verify" "$lm_done" --since "$lm_done_ref" 2>&1)" || lm_rc=$?
[[ "$lm_rc" -eq 0 ]] || {
  echo "verify-migration.sh failed once the migration and its memory-bank.yaml were committed" >&2
  printf '%s\n' "$lm_vout" >&2
  exit 1
}
refute_text <(printf '%s\n' "$lm_vout") "verify-rename:"
cp "$lm_done/memory-bank.yaml" "$lm_done/notes/memory-bank.yaml"
lm_commit "$lm_done" stray
lm_rc=0
lm_vout="$(bash "$lm_verify" "$lm_done" --since "$lm_done_ref" 2>&1)" || lm_rc=$?
[[ "$lm_rc" -ne 0 ]] || {
  echo "verify-migration.sh passed a memory-bank.yaml added outside the scope root" >&2
  exit 1
}
require_output "$lm_vout" "FAIL $lm_done: verify-rename: \`notes/memory-bank.yaml\` has unexpected status \`A\`"

# memory-consolidate writes its report to notes/reports/, which a notes/*.md glob doesn't reach, so a miscounted report passed the lint unread (#290). The report comes from the real consolidate.py rather than a frozen copy, so a format change there that the lint rejects fails here. The notes/raw/ sidecar is what pins an explicit glob over a recursive walk: a walk that reaches it counts a tenth file.
cr_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-consolidation-report.XXXXXX")"
cr_scope="$cr_dir/scope"
cp -R tests/fixtures/memory-consolidate/scope "$cr_scope"
mkdir -p "$cr_scope/notes/raw"
printf 'verbatim transcript text\n' >"$cr_scope/notes/raw/Cr1Sidecar.md"
# memory-consolidate's records carry no source_refs, which the kit never asked for and record-source-refs does (#384). The copy gets one so this case keeps pinning the report count; the checked-in fixture is untouched, since another skill's suite owns it.
for cr_record in "$cr_scope"/_memory/*/*.md; do
  sed -i.bak 's/^applies_to: .*/&\
source_refs: [Cr0Source0]/' "$cr_record" && rm "$cr_record.bak"
done
LTM_TODAY=2026-10-01 python3 memory-consolidate/scripts/consolidate.py --scope "$cr_scope" --json tests/fixtures/memory-consolidate/doctor.json >/dev/null
cr_report="$cr_scope/notes/reports/2026-10-01-consolidation.md"
require_file "$cr_report"
cr_out="$(run_lint "$cr_scope")"
require_line "$cr_out" "v1 files: 0" consolidation-report
require_line "$cr_out" "v2 files: 9" consolidation-report
require_line "$cr_out" "total files: 9" consolidation-report
require_line "$cr_out" "failures: 0" consolidation-report

# Phase 5 approves a line by rewriting its prefix to a wiki link, which drops it from the count. The rewritten report is the one a user keeps, so it has to lint clean too.
awk '!done && /^\[memory candidate: update existing \[\[/ {
  sub(/^\[memory candidate: update existing \[\[/, "[[")
  sub(/\|[^]]*\]\]\] /, "|memory — updated]] ")
  done = 1
} { print }' "$cr_report" | sed 's/^unpromoted_candidates: 3$/unpromoted_candidates: 2/' >"$cr_dir/approved.md"
mv "$cr_dir/approved.md" "$cr_report"
require_text "$cr_report" "[[billing-vendor-landscape-Mc2VndLnd2|memory — updated]] stale-confirmed:"
require_text "$cr_report" "unpromoted_candidates: 2"
cr_out="$(run_lint "$cr_scope")"
require_line "$cr_out" "failures: 0" consolidation-report-approved

sed 's/^unpromoted_candidates: 2$/unpromoted_candidates: 3/' "$cr_report" >"$cr_dir/miscounted.md"
mv "$cr_dir/miscounted.md" "$cr_report"
cr_out="$(run_lint "$cr_scope")"
require_failure "$cr_out" "FAIL $cr_report: derived-counts: \`unpromoted_candidates\` says 3, body has 2"

# A declined amend keeps its prefix and takes `| dismissed:`, so the count has to give it back or the report never reads as settled (#289). The open amend left beside it proves the subtraction is per line. The dismissed contradiction proves it keys on the amend token: a subtraction keyed on `| dismissed:` alone also takes that line, which the token count never held.
awk '/^\[memory candidate: update existing \[\[prefixed-entity-invoice-numbers-/ { $0 = $0 " | dismissed: the chain is the audit trail, kendrick" } { print }' "$cr_report" | sed 's/^unpromoted_candidates: 3$/unpromoted_candidates: 1/' >"$cr_dir/dismissed.md"
printf '%s\n' '[contradicts accepted: [[billing-vendor-landscape-Mc2VndLnd2|Billing vendor landscape]]] procurement now owns the vendor list | claims: billing owns the vendor list | dismissed: procurement only mirrors it, kendrick' >>"$cr_dir/dismissed.md"
mv "$cr_dir/dismissed.md" "$cr_report"
require_text "$cr_report" "[[sequential-invoice-numbers-Mc4InvNum1]] | dismissed: the chain is the audit trail, kendrick"
require_text "$cr_report" "[memory candidate: update existing [[quarter-close-billing-freeze-Mc8Orphan8|"
require_text "$cr_report" "unpromoted_candidates: 1"
cr_out="$(run_lint "$cr_scope")"
require_line "$cr_out" "failures: 0" consolidation-report-dismissed

sed 's/^unpromoted_candidates: 1$/unpromoted_candidates: 2/' "$cr_report" >"$cr_dir/miscounted.md"
mv "$cr_dir/miscounted.md" "$cr_report"
cr_out="$(run_lint "$cr_scope")"
require_failure "$cr_out" "FAIL $cr_report: derived-counts: \`unpromoted_candidates\` says 2, body has 1"
rm -rf "$cr_dir"

# Phase 5 has to say where a declined amend's suffix comes from, and machine-contracts.md has to give the count's grep with the dismissed line skipped (#289).
require_text inbox-to-memory/SKILL.md "A declined update-existing line keeps its prefix too and takes Dismiss's suffix above"
require_text "$contracts" "grep -F '[memory candidate: update existing' <note> | grep -Fvc '| dismissed:'"

# Row 36 is the decision the issue asked to have recorded.
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 36 |"
require_text _maintenance/inbox-to-memory/RATIONALE.md "A prefix inferred for a bare facet."
require_text _maintenance/inbox-to-memory/RATIONALE.md "Moving notes or journal entries to \`schema: 1\`."
# Rows 45-48 record the review rulings the cases above pin.
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 45 | \`verify-ltm:\` hands \`ltm validate\` the bank file and each \`schema: 1\` record"
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 46 | Only an ltm \`error\` line fails verify."
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 47 | \`--to-ltm\` refuses an existing \`memory-bank.yaml\` whose \`folders\` maps no \`PolicyRule\`"
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 48 | \`--to-ltm\` writes a flow-list item plain only when it is a facet"
# Rows 49-50 record the CRLF split and the bash 3.2 quoting the cases above pin.
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 49 | The lint strips a trailing CR before every fence test, and \`--to-ltm\` refuses a record in which any line ends in a CR"
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 50 | \`ltm_item\` doubles an apostrophe through a variable"
# Row 51 records the explicit notes/reports/ glob the consolidation-report case pins.
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 51 | Pass one of the lint walks \`notes/reports/*.md\` as its own glob"
# Row 52 records the dismissal grammar for a declined amend the consolidation-report case pins.
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 52 | A declined update-existing line keeps its prefix and takes the contradiction flag's \`dismissed:\` suffix"
# Row 53 records the Exception template's `constrained_by` link the exception-link case pins, and its Not Built row the lint refute.
require_text _maintenance/inbox-to-memory/RATIONALE.md "| 53 | The Exception template writes \`related: ['constrained_by::{{rule-id}}']\`"
require_text _maintenance/inbox-to-memory/RATIONALE.md "| A lint check that \`constrained_by\` and \`exception_to\` name the same rule. |"

rm -rf "$lm_dir"

# Records in ltm's key order (#318)
# Every ltm writer (fmt, confirm, accept, supersede, deprecate) re-emits a
# record in the kit's canonical order, so a lint holding schema: 1 records to
# any other order fails each record the moment ltm touches it.
lo_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-ltm-order.XXXXXX")"
lo="$lo_dir/scope"
mkdir -p "$lo/_inbox" "$lo/_memory/context" "$lo/_memory/exceptions" "$lo/_memory/policy-rules" "$lo/notes"
sed -e 's/{{SCOPE_NAME}}/ltm-order/' -e '/^folders:/d' inbox-to-memory/assets/memory-bank.template.yaml >"$lo/memory-bank.yaml"
lo_note="$lo/notes/2026-11-09-emea-billing-review-Lo0SrcNote.md"
sed -e 's/^id: .*/id: Lo0SrcNote/' -e 's/^date: .*/date: 2026-11-09/' "$lm_fixture/$lm_note" >"$lo_note"
lo_record() {
  local out="$1" tpl="$2"
  shift 2
  { printf '%s\n' --- "$@" ---; lm_body "inbox-to-memory/assets/records/$tpl.template.md"; } >"$out"
}

# A: the shape `ltm confirm` leaves a template-born Context record in, which
# is the issue's failing output plus the review_by an ltm writer may add.
lo_ctx="$lo/_memory/context/ltm-ordered-context-Lo1CtxOrd1.md"
lo_record "$lo_ctx" context 'schema: 1' 'id: Lo1CtxOrd1' 'memory_type: Context' "title: 'Billing runs on the shared ledger'" \
  'status: accepted' 'date: 2026-11-09' 'last_confirmed: 2026-11-09' 'review_by: 2027-05-09' \
  'applies_to: [topic:billing]' 'owners: []' 'tags: []' 'source_refs: [Lo0SrcNote]' 'related: []'

# D: keys ltm's schema lacks trail `related` in their existing order once ltm
# writes, so a migrated Exception ends `related body_schema exception_to`.
lo_rule="$lo/_memory/policy-rules/dunning-rule-Lo3RuleId3.md"
lo_record "$lo_rule" policy-rule 'schema: 1' 'id: Lo3RuleId3' 'memory_type: PolicyRule' "title: 'Ops signs off every dunning notice'" \
  'status: accepted' 'date: 2026-11-09' 'last_confirmed: 2026-11-09' 'applies_to: [topic:billing]' 'owners: []' 'tags: []' \
  'source_refs: [Lo0SrcNote]' 'related: []'
lo_exc="$lo/_memory/exceptions/ltm-ordered-exception-Lo2ExcOrd2.md"
lo_record "$lo_exc" exception 'schema: 1' 'id: Lo2ExcOrd2' 'memory_type: Exception' "title: 'EMEA dunning skips ops sign-off in July'" \
  'status: accepted' 'date: 2026-11-09' 'last_confirmed: 2026-11-09' 'applies_to: [topic:billing]' 'owners: []' 'tags: []' \
  'source_refs: [Lo0SrcNote]' 'related: [constrained_by::Lo3RuleId3]' 'body_schema: 1' "exception_to: '[[Lo3RuleId3|dunning rule]]'"

# E: the stamper's insertion point in a schema: 1 record carrying body_schema,
# which sits after `related` in ltm's order and so can't be an anchor.
lo_stamp="$lo/_memory/context/unconfirmed-context-Lo4CtxStm4.md"
lo_record "$lo_stamp" context 'schema: 1' 'id: Lo4CtxStm4' 'memory_type: Context' "title: 'Invoices close on the fifth'" \
  'status: accepted' 'date: 2026-11-01' 'applies_to: [topic:billing]' 'owners: []' 'tags: []' \
  'source_refs: [Lo0SrcNote]' 'related: []' 'body_schema: 1'
lo_stamp_out="$(bash "$stamper" "$lo" --note "notes/${lo_note##*/}" "_memory/context/${lo_stamp##*/}")"
require_line "$lo_stamp_out" "stamped: 1  skipped: 0" "the stamper on a schema: 1 record carrying body_schema"
[[ "$(awk '/^date:/ { getline; print; exit }' "$lo_stamp")" == "last_confirmed: 2026-11-09" ]] || {
  echo "the stamper did not put last_confirmed right after date in a schema: 1 record carrying body_schema" >&2
  cat "$lo_stamp" >&2
  exit 1
}

lo_out="$(run_lint "$lo")"
require_line "$lo_out" "failures: 0" "schema: 1 records in ltm's key order"

# B: the old contract's order is now the wrong one for a schema: 1 record.
lo_old="$lo/_memory/context/old-ordered-context-Lo5CtxOld5.md"
awk '/^source_refs:/ { next } /^applies_to:/ { print "source_refs: [Lo0SrcNote]" } { print }' "$lo_ctx" |
  sed 's/^id: .*/id: Lo5CtxOld5/' >"$lo_old"
grep -A1 '^source_refs:' "$lo_old" | grep -q '^applies_to:' || {
  echo "case B's fixture did not move source_refs ahead of applies_to" >&2
  exit 1
}
lo_out="$(run_lint "$lo")"
require_failure "$lo_out" "FAIL $lo_old: frontmatter-key-order:"
rm "$lo_old"

# C: notes and schema: 2 records keep their pre-ltm orders. A note with two keys swapped still fails,
# and a schema: 2 record in the old record order still passes. Its own scope,
# so the record needs no bank.
lo2="$lo_dir/schema2"
mkdir -p "$lo2/_inbox" "$lo2/_memory/context" "$lo2/notes"
cp "$lm_fixture/$lm_note" "$lo2/$lm_note"
lo_record "$lo2/_memory/context/schema-two-context-Lo6CtxTwo6.md" context 'schema: 2' 'id: Lo6CtxTwo6' 'memory_type: Context' \
  "title: 'The ledger stays regional'" 'status: accepted' 'date: 2026-06-03' 'last_confirmed: 2026-06-03' 'source_refs: [Lm0BilRev0]' \
  'applies_to: [regions::emea]' 'tags: [billing]' 'related: []'
lo2_out="$(run_lint "$lo2")"
require_line "$lo2_out" "failures: 0" "a schema: 2 record in the old record order"
lo2_swapped="$lo2/notes/2026-06-03-swapped-keys-Lo7NoteSw7.md"
awk '/^attendees:/ { held = $0; next } held && /^tags:/ { print; print held; held = ""; next } { print }' "$lm_fixture/$lm_note" |
  sed 's/^id: .*/id: Lo7NoteSw7/' >"$lo2_swapped"
grep -A1 '^tags:' "$lo2_swapped" | grep -q '^attendees:' || {
  echo "case C's fixture did not swap tags ahead of attendees" >&2
  exit 1
}
lo2_out="$(run_lint "$lo2")"
require_failure "$lo2_out" "FAIL $lo2_swapped: frontmatter-key-order:"
# The same schema: 2 record in ltm's order is wrong for its generation.
awk '/^source_refs:/ { held = $0; next } /^related:/ { print held } { print }' "$lo2/_memory/context/schema-two-context-Lo6CtxTwo6.md" |
  sed 's/^id: .*/id: Lo8CtxTwo8/' >"$lo2/_memory/context/schema-two-ltm-order-Lo8CtxTwo8.md"
grep -A1 '^tags:' "$lo2/_memory/context/schema-two-ltm-order-Lo8CtxTwo8.md" | grep -q '^source_refs:' || {
  echo "case C's ltm-order fixture did not move source_refs after tags" >&2
  exit 1
}
lo2_out="$(run_lint "$lo2")"
require_failure "$lo2_out" "FAIL $lo2/_memory/context/schema-two-ltm-order-Lo8CtxTwo8.md: frontmatter-key-order:"

# F: --to-ltm refuses a key outside ltm's order rather than write a record
# the lint then fails. It refuses a frontmatter comment too, since the first
# ltm write would drop it.
lo_mig="$lo_dir/migrate"
lm_stage "$lo_mig"
awk '{ print } /^tags:/ { print "themes: [x]" }' "$lo_mig/$lm_decision" >"$lo_dir/planted.md"
mv "$lo_dir/planted.md" "$lo_mig/$lm_decision"
require_line "$(cat "$lo_mig/$lm_decision")" "themes: [x]" "case F's planted key"
lo_commented=_memory/context/regional-ledger-closes-June-Lm3LdgCls3.md
# Comments that only look like a template's commented-out key are refused too,
# since dropping one deletes the user's note: a prose value, a bracketed word,
# and a placeholder with a note after it (#318 red team rounds 6-7).
lo_prose=_memory/context/regional-ledger-todo-Lm6Todo6.md
sed 's/^id: .*/id: Lm6Todo6/' "$lo_mig/$lo_commented" | awk '{ print } /^tags:/ { print "# status: waiting on ops" }' >"$lo_mig/$lo_prose"
require_line "$(cat "$lo_mig/$lo_prose")" "# status: waiting on ops" "case F's planted key-shaped comment"
lo_bracket=_memory/context/regional-ledger-owner-Lm7Owner7.md
sed 's/^id: .*/id: Lm7Owner7/' "$lo_mig/$lo_commented" | awk '{ print } /^tags:/ { print "# owners: <Ines>" }' >"$lo_mig/$lo_bracket"
require_line "$(cat "$lo_mig/$lo_bracket")" "# owners: <Ines>" "case F's planted bracketed comment"
lo_trailing=_memory/context/regional-ledger-keep-Lm8Keep8.md
sed 's/^id: .*/id: Lm8Keep8/' "$lo_mig/$lo_commented" | awk '{ print } /^tags:/ { print "# effective_to: null # keep until legal signs off on 2026-12-31" }' >"$lo_mig/$lo_trailing"
require_line "$(cat "$lo_mig/$lo_trailing")" "# effective_to: null # keep until legal signs off on 2026-12-31" "case F's planted placeholder with a note"
awk '{ print } /^tags:/ { print "# note" }' "$lo_mig/$lo_commented" >"$lo_dir/planted.md"
mv "$lo_dir/planted.md" "$lo_mig/$lo_commented"
require_line "$(cat "$lo_mig/$lo_commented")" "# note" "case F's planted comment"
lo_dup=_memory/rules/dunning-notices-need-ops-signoff-Lm2DunOps2.md
awk '{ print } /^tags:/ { print }' "$lo_mig/$lo_dup" >"$lo_dir/planted.md"
mv "$lo_dir/planted.md" "$lo_mig/$lo_dup"
require_line "$(grep -c '^tags:' "$lo_mig/$lo_dup")" "2" "case F's planted duplicate key"
# An empty repeat after a valued one: yq types it null, so a check that runs
# after the rewrite pass sees no key at all.
lo_empty_dup=_memory/context/regional-ledger-open-through-September-Lm4OldCls4.md
# Copied before the effective_to plant so this record carries one repeat only.
lo_schema_dup=_memory/context/regional-ledger-schema-repeat-Lm5SchDup5.md
sed 's/^id: .*/id: Lm5SchDup5/' "$lo_mig/$lo_empty_dup" >"$lo_mig/$lo_schema_dup"
awk '{ print } /^date:/ { print "effective_to: 2026-12-31"; print "effective_to:" }' "$lo_mig/$lo_empty_dup" >"$lo_dir/planted.md"
mv "$lo_dir/planted.md" "$lo_mig/$lo_empty_dup"
require_line "$(grep -c '^effective_to:' "$lo_mig/$lo_empty_dup")" "2" "case F's planted empty duplicate key"
# A repeated schema: yq reads the last one, so 2 then 1 looked already-ltm and was skipped with rc 0.
awk '{ print } /^schema:/ { print "schema: 1" }' "$lo_mig/$lo_schema_dup" >"$lo_dir/planted.md"
mv "$lo_dir/planted.md" "$lo_mig/$lo_schema_dup"
require_line "$(grep -c '^schema:' "$lo_mig/$lo_schema_dup")" "2" "case F's planted schema repeat"
lm_commit "$lo_mig" "plant themes, four comments, a duplicate key, an empty duplicate and a schema repeat"
lo_rc=0
lo_mig_out="$(bash "$lm_migrator" "$lo_mig" --to-ltm --facet-map "$lm_map" 2>&1)" || lo_rc=$?
[[ "$lo_rc" -eq 1 ]] || {
  echo "--to-ltm exited $lo_rc, not 1, on a record carrying a key outside ltm's order" >&2
  printf '%s\n' "$lo_mig_out" >&2
  exit 1
}
require_output "$lo_mig_out" "$lm_decision: key 'themes' is not in long-term-memory-kit's key order"
require_output "$lo_mig_out" "$lo_commented: frontmatter holds a comment, which long-term-memory-kit's writers drop"
require_output "$lo_mig_out" "$lo_prose: frontmatter holds a comment, which long-term-memory-kit's writers drop"
require_output "$lo_mig_out" "$lo_bracket: frontmatter holds a comment, which long-term-memory-kit's writers drop"
require_output "$lo_mig_out" "$lo_trailing: frontmatter holds a comment, which long-term-memory-kit's writers drop"
require_output "$lo_mig_out" "$lo_dup: key 'tags' appears more than once in the frontmatter"
require_output "$lo_mig_out" "$lo_empty_dup: key 'effective_to' appears more than once in the frontmatter"
require_output "$lo_mig_out" "$lo_schema_dup: key 'schema' appears more than once in the frontmatter"

# The v2 templates ship commented-out optional keys. --to-ltm drops them rather
# than refusing, since a refusal blocked every scope filled from the template.
lo_tpl="$lo_dir/template-keys"
lm_stage "$lo_tpl"
awk '{ print } /^date:/ { print "# effective_from: '"'"'{{YYYY-MM-DD}}'"'"'"; print "# effective_to: YYYY-MM-DD   # set this when the exception expires"; print "# supersedes: [<id>]"; print "# superseded_by: null" }' "$lo_tpl/$lm_decision" >"$lo_dir/planted.md"
mv "$lo_dir/planted.md" "$lo_tpl/$lm_decision"
require_line "$(grep -c '^# \(effective_from\|effective_to\|supersedes\|superseded_by\):' "$lo_tpl/$lm_decision")" "4" "the template-keys plant"
lm_commit "$lo_tpl" "plant the v2 template's commented-out keys"
lo_rc=0
lo_tpl_out="$(bash "$lm_migrator" "$lo_tpl" --to-ltm --facet-map "$lm_map" --apply 2>&1)" || lo_rc=$?
[[ "$lo_rc" -eq 0 ]] || {
  echo "--to-ltm --apply exited $lo_rc on a record carrying the v2 template's commented-out keys (want 0)" >&2
  printf '%s\n' "$lo_tpl_out" >&2
  exit 1
}
require_line "$(head -3 "$lo_tpl/$lm_decision")" "schema: 1" "the template-keys record after --apply"
refute_text "$lo_tpl/$lm_decision" "# effective_to"
refute_text "$lo_tpl/$lm_decision" "# supersedes"

# G: ltm fmt refuses a frontmatter comment and ltm confirm drops it silently,
# so a schema: 1 template can't carry one.
for record in context decision exception policy-rule rule; do
  lo_comment="$(awk 'NR > 1 && /^---$/ { exit } NR > 1 && /^#/ { print; exit }' "inbox-to-memory/assets/records/$record.template.md")"
  [[ -z "$lo_comment" ]] || {
    echo "inbox-to-memory/assets/records/$record.template.md has a comment in its frontmatter: $lo_comment" >&2
    exit 1
  }
done

# --- Decision body follows Nygard (#42) ---
# Context leads and is required, the MADR/governance extensions follow, and
# Consequences closes the body. `ltm validate` matches context, decision outcome,
# and consequences by heading text, so the headings stay literal (RATIONALE row 76).
dec=inbox-to-memory/assets/records/decision.template.md
dec_seq="$(grep '^## ' "$dec" | paste -sd'|' -)"
[[ "$dec_seq" == "## Context|## Decision Question|## Decision Outcome|## Alternatives Considered|## Approved By|## Consequences" ]] || {
  echo "$dec headings are out of order: $dec_seq" >&2
  exit 1
}
dec_cons="$(sed -n '/^## Consequences$/,$p' "$dec" | grep -E '^### |^Revisit if:' | paste -sd'|' - || true)"
[[ "$dec_cons" == "### Accepted Costs|### What This Makes Easier|### What This Makes Harder|Revisit if:"* ]] || {
  echo "$dec Consequences is not the three-way split closing on Revisit if: $dec_cons" >&2
  exit 1
}
refute_text inbox-to-memory/references/memory-bank-schema.md "(optional) Context"
for lineage in '### Decision Body Lineage' 'MADR and governance extensions' 'Revisit if' 'sanctioned divergence' '2026-08-23'; do
  require_text inbox-to-memory/references/memory-bank-schema.md "$lineage"
done
for roster in inbox-to-memory/assets/claude-md/project.template.md inbox-to-memory/assets/claude-md/client.template.md inbox-to-memory/SKILL.md; do
  require_text "$roster" 'Owns / decides'
done
require_text inbox-to-memory/SKILL.md 'scoping-call \| working-session \| stakeholder-call \| internal \| reading \| braindump \| transcript \| status \| meeting \| decision \| source \| person \| debrief \| overview'

# H: the real writers. A record filled from each template is already in
# ltm's canonical form, and stays lint-clean after confirm and fmt rewrite it.
# The templates quote their placeholders so the raw files parse, and fmt would
# only strip those quotes, never move a key (RATIONALE row 61).
if command -v ltm >/dev/null 2>&1; then
  lo_tpl="$lo_dir/templates"
  mkdir -p "$lo_tpl/_inbox" "$lo_tpl/notes"
  sed 's/{{SCOPE_NAME}}/ltm-templates/' inbox-to-memory/assets/memory-bank.template.yaml >"$lo_tpl/memory-bank.yaml"
  cp "$lo_note" "$lo_tpl/notes/"
  for record in rule:rules:Lt5Rul0005 context:context:Lt1Ctx0001 decision:decisions:Lt2Dec0002 exception:exceptions:Lt3Exc0003 policy-rule:rules:Lt4Pol0004; do
    IFS=: read -r name folder id <<<"$record"
    mkdir -p "$lo_tpl/_memory/$folder"
    # Fill values in the form ltm's canonicalString writes: plain where it
    # parses back unchanged, JSON double quotes otherwise.
    sed -e "s/'{{nanoid}}'/$id/" -e "s/'{{YYYY-MM-DD}}'/2026-11-09/g" -e "s/'{{proposed | accepted}}'/accepted/" \
      -e "s/^title: .*/title: Fixture title/" -e "s/\['{{note-id}}'\]/[Lo0SrcNote]/" \
      -e "s/'constrained_by::{{rule-id}}'/constrained_by::Lt5Rul0005/" \
      -e 's/^exception_to: .*/exception_to: "[[Lt5Rul0005|dunning rule]]"/' \
      "inbox-to-memory/assets/records/$name.template.md" >"$lo_tpl/_memory/$folder/$name-$id.md"
    awk 'NR > 1 && /^---$/ { exit } NR > 1' "$lo_tpl/_memory/$folder/$name-$id.md" | grep -q '{{' && {
      echo "case H left a placeholder in the frontmatter of $name-$id.md" >&2
      exit 1
    }
  done
  lo_rc=0
  lo_fmt="$(cd "$lo_tpl" && ltm fmt --check 2>&1)" || lo_rc=$?
  [[ "$lo_rc" -eq 0 ]] || {
    echo "ltm fmt --check wants to rewrite a record filled from a template" >&2
    printf '%s\n' "$lo_fmt" >&2
    exit 1
  }
  # Guard, not a red-to-green case: it passes on main too. A heading renamed to
  # `## Consequences and Trade-offs` would make `ltm validate` warn body-sections.
  lo_val="$(cd "$lo_tpl" && ltm validate 2>&1)" || true
  if grep -Eq 'decision-Lt2Dec0002.*body-sections|body-sections.*decision-Lt2Dec0002' <<<"$lo_val"; then
    echo "ltm validate draws body-sections on a record filled from the Decision template" >&2
    printf '%s\n' "$lo_val" >&2
    exit 1
  fi
  lo_out="$(run_lint "$lo_tpl")"
  require_line "$lo_out" "failures: 0" "records filled from each template"
  (cd "$lo_tpl" && LTM_TODAY=2026-11-10 ltm confirm Lt1Ctx0001 >/dev/null && ltm fmt >/dev/null) || {
    echo "ltm confirm or ltm fmt failed on a record filled from the Context template" >&2
    exit 1
  }
  require_line "$(cat "$lo_tpl/_memory/context/context-Lt1Ctx0001.md")" "last_confirmed: 2026-11-10" "the confirmed Context record"
  lo_out="$(run_lint "$lo_tpl")"
  require_line "$lo_out" "failures: 0" "a template record after ltm confirm and ltm fmt"
else
  echo "skipping ltm-writer key-order cases: ltm not on PATH" >&2
fi

rm -rf "$lo_dir"

# ---------------------------------------------------------------------------
# #384: phase 6's record and inbox checks live in the lint
# ---------------------------------------------------------------------------

# Every case works on a copy; the section removes its own scratch dir.
p6_dir="$(mktemp -d "${TMPDIR:-/tmp}/i2m-p6.XXXXXX")"
run_lint_drained() {
  bash "$lint" "$1" --drained 2>&1 || true
}

# The issue's reproduction, change by change. Each change alone must name itself,
# and undoing it must clear exactly its own line.
p6_fixture() {
  rm -rf "$1"
  cp -R "$fixtures/ltm-migrate" "$1"
}
p6_a="$p6_dir/a"
p6_fixture "$p6_a"
p6_out="$(run_lint_drained "$p6_a")"
require_line "$p6_out" "failures: 0" "ltm-migrate as it stands, rules/ and Rule included, run with --drained"

p6_id="Lm1EmeLdg1"
p6_name="emea-invoices-use-shared-ledger-$p6_id.md"
p6_file="$p6_a/_memory/decisions/$p6_name"
sed -i.bak 's/^id: Lm1EmeLdg1/id: bad/' "$p6_file" && rm "$p6_file.bak"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" "record-id:"
require_line "$p6_out" "failures: 1" "a schema: 2 record with id: bad"
p6_fixture "$p6_a"

mv "$p6_file" "$p6_a/_memory/context/$p6_name"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" 'record-type: `memory_type: Decision` belongs in `_memory/decisions`'
require_line "$p6_out" "failures: 1" "a schema: 2 Decision in _memory/context"
p6_fixture "$p6_a"

sed -i.bak 's/^source_refs: .*/source_refs: []/' "$p6_file" && rm "$p6_file.bak"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" "record-source-refs:"
require_line "$p6_out" "failures: 1" "a schema: 2 record with source_refs: []"
sed -i.bak '/^source_refs: /d' "$p6_file" && rm "$p6_file.bak"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" "record-source-refs:"
p6_fixture "$p6_a"

# A schema: 2 Rule belongs in rules/ and nowhere else.
p6_rule="$p6_a/_memory/rules/dunning-notices-need-ops-signoff-Lm2DunOps2.md"
mv "$p6_rule" "$p6_a/_memory/context/"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" 'record-type: `memory_type: Rule` belongs in `_memory/rules`'
p6_fixture "$p6_a"
sed -i.bak 's/^memory_type: Rule/memory_type: Policy/' "$p6_rule" && rm "$p6_rule.bak"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" 'record-type: `memory_type: Policy` is not one of: Decision PolicyRule Exception Context Rule'
p6_fixture "$p6_a"

# All three changes at once, plus the leftover inbox file: the reproduction.
mv "$p6_file" "$p6_a/_memory/context/"
p6_file="$p6_a/_memory/context/$p6_name"
sed -i.bak 's/^id: Lm1EmeLdg1/id: bad/; s/^source_refs: .*/source_refs: []/' "$p6_file" && rm "$p6_file.bak"
echo leftover >"$p6_a/notes/_inbox/leftover.md"
p6_out="$(run_lint "$p6_a")"
require_failure "$p6_out" "record-id:"
require_failure "$p6_out" "record-type:"
require_failure "$p6_out" "record-source-refs:"
require_line "$p6_out" "failures: 3" "the #384 reproduction without --drained"
if grep -Fq "inbox-not-empty" <<<"$p6_out"; then
  echo "inbox-not-empty reported without --drained" >&2
  exit 1
fi
p6_out="$(run_lint_drained "$p6_a")"
require_failure "$p6_out" "inbox-not-empty:"
require_line "$p6_out" "failures: 4" "the #384 reproduction with --drained"
# The flag is accepted ahead of the path too.
p6_out="$(bash "$lint" --drained "$p6_a" 2>&1 || true)"
require_failure "$p6_out" "inbox-not-empty:"

# --drained fails on any entry but .gitkeep, at either queue location.
for p6_leftover in notes/_inbox/.DS_Store notes/_inbox/half-done; do
  p6_fixture "$p6_a"
  mkdir -p "$p6_a/$(dirname "$p6_leftover")"
  case "$p6_leftover" in
    */half-done) mkdir "$p6_a/$p6_leftover" ;;
    *) : >"$p6_a/$p6_leftover" ;;
  esac
  p6_out="$(run_lint_drained "$p6_a")"
  require_failure "$p6_out" "inbox-not-empty:"
done
p6_fixture "$p6_a"
mkdir "$p6_a/_inbox"
echo leftover >"$p6_a/_inbox/root-leftover.txt"
p6_out="$(run_lint_drained "$p6_a")"
require_failure "$p6_out" "inbox-not-empty:"
p6_fixture "$p6_a"
p6_rc=0
bash "$lint" "$p6_a" --bogus >/dev/null 2>&1 || p6_rc=$?
[[ "$p6_rc" -eq 2 ]] || {
  echo "an unknown flag exited $p6_rc (want 2)" >&2
  exit 1
}

# schema: 1 records get the same id and source_refs checks. The fixtures are
# built the way phase 5 builds them, with the bank in place.
p6_b="$p6_dir/b"
p6_fixture "$p6_b"
sed 's/{{SCOPE_NAME}}/p6/' inbox-to-memory/assets/memory-bank.template.yaml >"$p6_b/memory-bank.yaml"
p6_ltm="$p6_b/_memory/decisions/phase-6-decision-Lm7NewDec7.md"
lm_fill decision Lm7NewDec7 >"$p6_ltm"
rm -f "$p6_b"/_memory/*/*Lm[1-4]*.md
p6_out="$(run_lint_drained "$p6_b")"
require_line "$p6_out" "failures: 0" "a schema: 1 record with a good id"
sed -i.bak 's/^id: .*/id: bad/' "$p6_ltm" && rm "$p6_ltm.bak"
p6_out="$(run_lint "$p6_b")"
require_failure "$p6_out" "record-id:"
# The Rule's falsifier: one character off the filename's id fails.
sed -i.bak 's/^id: bad/id: Lm7NewDec8/' "$p6_ltm" && rm "$p6_ltm.bak"
p6_out="$(run_lint "$p6_b")"
require_failure "$p6_out" 'record-id: filename `phase-6-decision-Lm7NewDec7.md` does not end in `-Lm7NewDec8.md`'
sed -i.bak 's/^id: Lm7NewDec8/id: Lm7NewDec7/; s/^source_refs: .*/source_refs: []/' "$p6_ltm" && rm "$p6_ltm.bak"
p6_out="$(run_lint "$p6_b")"
require_failure "$p6_out" "record-source-refs:"

# Rule's other falsifier: an id with a hyphen of its own, whose filename ends
# in it. A basename split on the last hyphen reads `hfD5u` and fails this.
p6_c="$p6_dir/c"
p6_fixture "$p6_c"
sed 's/{{SCOPE_NAME}}/p6/' inbox-to-memory/assets/memory-bank.template.yaml >"$p6_c/memory-bank.yaml"
rm -f "$p6_c"/_memory/*/*Lm[1-4]*.md
lm_fill decision zFpm-hfD5u >"$p6_c/_memory/decisions/freeze-owner-zFpm-hfD5u.md"
p6_out="$(run_lint "$p6_c")"
require_line "$p6_out" "failures: 0" "an id holding a hyphen, filename ending in -zFpm-hfD5u.md"

# v1 records, no schema key, get none of the new checks.
p6_d="$p6_dir/d"
p6_fixture "$p6_d"
p6_v1="$p6_d/_memory/context/regional-ledger-closes-June-Lm3LdgCls3.md"
sed -i.bak '/^schema: 2/d; s/^id: Lm3LdgCls3/id: bad/; s/^source_refs: .*/source_refs: []/; s/^memory_type: Context/memory_type: Decision/' "$p6_v1" && rm "$p6_v1.bak"
p6_out="$(run_lint_drained "$p6_d")"
require_line "$p6_out" "v1 files: 1" "a v1 record with every new defect"
for p6_name in record-id record-type record-source-refs; do
  refute_failure "$p6_out" "$p6_name"
done
# Journal entries under entries/ get id, source_refs, and a Journal-only type
# (widened past #384's Non-Goal on PR #435's review). A well-formed one passes.
p6_j="$p6_dir/j"
mkdir -p "$p6_j/entries" "$p6_j/_inbox"
p6_je() { # id memory_type source_refs
  printf -- '---\nschema: 2\nid: %s\nmemory_type: %s\ntitle: A pattern\nstatus: current\ndate: 2025-12-09\nlast_confirmed: 2025-12-09\nsource_refs: %s\napplies_to: []\nthemes: []\nrelated: []\n---\n\n# A pattern\n\nBody.\n' "$1" "$2" "$3"
}
p6_je Jn1GoodEnt Journal '[a/b::ZGulgExW0q]' >"$p6_j/entries/2025-12-09-good-Jn1GoodEnt.md"
p6_out="$(run_lint_drained "$p6_j")"
require_line "$p6_out" "failures: 0" "a well-formed journal entry"
p6_je bad Journal '[a/b::ZGulgExW0q]' >"$p6_j/entries/2025-12-09-badid-Jn2BadId02.md"
p6_je Jn3NoRefs3 Journal '[]' >"$p6_j/entries/2025-12-09-norefs-Jn3NoRefs3.md"
p6_je Jn4WrongTy Decision '[a/b::ZGulgExW0q]' >"$p6_j/entries/2025-12-09-wrongtype-Jn4WrongTy.md"
p6_out="$(run_lint "$p6_j")"
require_failure "$p6_out" "record-id:"
require_failure "$p6_out" "record-source-refs:"
require_failure "$p6_out" 'record-type: `memory_type: Decision` is not `Journal`'
require_line "$p6_out" "failures: 3" "three malformed journal entries, one defect each"
rm -rf "$p6_dir"

# Phase 6 hands the id, type, source_refs, and inbox checks to the script and
# keeps only the half-rewrite check by hand.
require_text inbox-to-memory/SKILL.md 'bash <skill-path>/scripts/lint-scope.sh <scope-root> --drained'
refute_text inbox-to-memory/SKILL.md 'Every record file has a valid `id`'
refute_text inbox-to-memory/SKILL.md 'The `_inbox/` is empty.'
[[ "$(wc -c <inbox-to-memory/SKILL.md)" -le 45056 ]] || {
  echo "inbox-to-memory/SKILL.md is over its 45056-byte ceiling" >&2
  exit 1
}
for p6_check in record-id record-source-refs inbox-not-empty; do
  require_table_row "$contracts" "$p6_check"
done
# The id comes from the frontmatter and the filename is compared against it.
# Reading the id off the basename's last hyphen rejects any nanoid with a hyphen.
refute_text "$lint" '${base##*-}'

# The checked-in fixtures are never migrated or stamped in place. Every
# migration or write-through test works on a copy, and a test that forgets
# to copy would otherwise rewrite the fixture it is asserting against and
# pass forever after.
[[ "$(find "$fixtures" -type f -exec shasum {} + | sort)" == "$fixtures_before" ]] || {
  echo "a migration or stamping test wrote to a checked-in fixture" >&2
  exit 1
}

# The third row of the generation table is the one that makes migration possible,
# so the contract has to state it rather than leaving it to the lint's source.
require_text "$contracts" "body_schema"
require_text "$contracts" "A body-shape check therefore keys off \`body_schema\`, never off \`schema: 2\`."

# The memory_type probe must not race SIGPIPE (#329). grep -q exits on its first
# match, and a pipe's writer then dies with 141 under pipefail, so the probe reads
# a here-string. The script can't be sourced without running, so the one-line
# function is pulled out by sed.
eval "$(sed -n '/^has_key()/p' "$lint")"
long="$(printf 'memory_type\n'; printf 'x\n%.0s' {1..20000})"
for _ in {1..20}; do
  has_key "$long" memory_type || {
    echo "has_key lost memory_type in a 20000-line list" >&2
    exit 1
  }
done
if has_key "${long#memory_type$'\n'}" memory_type; then
  echo "has_key matched a list without memory_type" >&2
  exit 1
fi
if has_key $'memory_type_old\nid' memory_type; then
  echo "has_key matched memory_type_old as memory_type" >&2
  exit 1
fi
if has_key "" memory_type; then
  echo "has_key matched an empty key list" >&2
  exit 1
fi

# Pin the call sites too: has_key can pass alone while a site goes back to the pipe.
require_text "$lint" 'if has_key "$keys" memory_type; then'
require_text "$lint" 'if ! has_key "$REGISTERED_TOKENS" "$token"; then'
require_text "$lint" '! has_key "$bank_prefixes" "$prefix"; then'
require_text "$lint" 'if ! has_key "${KIT_TYPES// /$'"'"'\n'"'"'}" "$type"; then'
refute_text "$lint" '| grep -qx'
refute_text "$lint" '| grep -Fqx'

# Phase 4 deletes a source, so a script checks its sidecar before the delete;
# phase 6's lint runs only after the words are gone (#388). Each case records
# its failure in ds_bad and carries on, so a run with the script absent shows
# every case failing, not just the first.
ds=inbox-to-memory/scripts/dispose-source.sh
ds_bad=0
ds_fail() {
  echo "dispose-source: $1" >&2
  ds_bad=1
}
ds_tmp="$(mktemp -d "${TMPDIR:-/tmp}/i2m-dispose.XXXXXX")"
ds_scope() {
  local d="$ds_tmp/$1"
  mkdir -p "$d/_memory"
  cp -R "$fixtures/split/notes" "$fixtures/split/_inbox" "$d/"
  printf '%s\n' "$d"
}

# A text source is copied byte for byte, and raw never touches the source.
s="$(ds_scope md)"
printf '# Kickoff\n\nNo trailing newline here' >"$s/_inbox/kickoff.md"
bash "$ds" raw "$s" _inbox/kickoff.md --id Md00000001 >/dev/null 2>&1 || ds_fail "raw refused a non-empty .md"
cmp -s "$s/_inbox/kickoff.md" "$s/notes/raw/Md00000001.md" || ds_fail "raw .md sidecar differs from its source"
[[ -f "$s/_inbox/kickoff.md" ]] || ds_fail "raw removed its .md source"

s="$(ds_scope vtt)"
cp "$fixtures/steerco-excerpt.vtt" "$s/_inbox/"
bash "$ds" raw "$s" _inbox/steerco-excerpt.vtt --id Vt00000001 >/dev/null 2>&1 || ds_fail "raw refused steerco-excerpt.vtt"
cmp -s <(bash "$vtt" "$fixtures/steerco-excerpt.vtt") "$s/notes/raw/Vt00000001.md" 2>/dev/null ||
  ds_fail "raw .vtt sidecar differs from what collapse-vtt.sh prints"

# Each refusal: exit 1, no sidecar, source still in _inbox/.
ds_refuses_raw() {
  local label="$1" scope="$2" file="$3" id="$4" rc=0
  bash "$ds" raw "$scope" "$file" --id "$id" >/dev/null 2>&1 || rc=$?
  [[ "$rc" == 1 ]] || ds_fail "raw on $label exited $rc, want 1"
  [[ ! -e "$scope/notes/raw/$id.md" ]] || ds_fail "raw on $label wrote a sidecar"
  [[ -f "$scope/$file" ]] || ds_fail "raw on $label removed its source"
  ! ls -A "$scope/notes/raw" | grep -q '^\.dispose' || ds_fail "raw on $label left a temp file in notes/raw/"
}
s="$(ds_scope empty)"
: >"$s/_inbox/empty.md"
ds_refuses_raw "an empty source" "$s" _inbox/empty.md Em00000001
s="$(ds_scope badvtt)"
printf 'GARBAGE HEADER\n\n1\n00:00:01.000 --> 00:00:05.000\n<v Alice>Hello</v>\n' >"$s/_inbox/bad.vtt"
ds_refuses_raw "a .vtt collapse-vtt.sh refuses" "$s" _inbox/bad.vtt Bv00000001

s="$(ds_scope exists)"
printf 'new words\n' >"$s/_inbox/again.md"
cp "$s/notes/raw/Kp3vR8sNq2.md" "$ds_tmp/kept.md"
rc=0
bash "$ds" raw "$s" _inbox/again.md --id Kp3vR8sNq2 >/dev/null 2>&1 || rc=$?
[[ "$rc" == 1 ]] || ds_fail "raw over an existing sidecar exited $rc, want 1"
cmp -s "$ds_tmp/kept.md" "$s/notes/raw/Kp3vR8sNq2.md" || ds_fail "raw changed an existing sidecar's bytes"

# A binary source carries the text another skill extracted, and needs it.
s="$(ds_scope binraw)"
printf '%%PDF-1.4 fake\n' >"$s/_inbox/deck.pdf"
printf 'Slide one says the pier opens in May.\n' >"$ds_tmp/deck.txt"
rc=0
bash "$ds" raw "$s" _inbox/deck.pdf --id Pd00000001 >/dev/null 2>&1 || rc=$?
[[ "$rc" == 3 ]] || ds_fail "raw on a binary without --text exited $rc, want 3"
bash "$ds" raw "$s" _inbox/deck.pdf --id Pd00000001 --text "$ds_tmp/deck.txt" >/dev/null 2>&1 || ds_fail "raw refused a binary with --text"
cmp -s "$ds_tmp/deck.txt" "$s/notes/raw/Pd00000001.md" || ds_fail "raw binary sidecar differs from its --text"

# The id lands in the sidecar's path, so a slash or .. must never reach it.
s="$(ds_scope badid)"
printf 'words\n' >"$s/_inbox/a.md"
rc=0
bash "$ds" raw "$s" _inbox/a.md --id ../evil >/dev/null 2>&1 || rc=$?
[[ "$rc" == 3 ]] || ds_fail "raw on --id ../evil exited $rc, want 3"
[[ ! -e "$s/notes/evil.md" ]] || ds_fail "raw wrote outside notes/raw/ for --id ../evil"

# A refusal on a scope with no notes/ yet undoes the mkdir it made.
s="$ds_tmp/fresh"
mkdir -p "$s/_inbox" "$s/_memory"
: >"$s/_inbox/empty.md"
bash "$ds" raw "$s" _inbox/empty.md --id Fr00000001 >/dev/null 2>&1 || true
[[ ! -e "$s/notes" ]] || ds_fail "a refused raw left notes/ behind on a fresh scope"

# The sidecar gets the mode a plain write would, under the caller's umask,
# not mktemp's 0600 and not a fixed mode that overrides a strict umask.
s="$(ds_scope mode)"
printf 'words\n' >"$s/_inbox/a.md"
printf 'words\n' >"$s/_inbox/b.md"
(umask 022 && bash "$ds" raw "$s" _inbox/a.md --id Mo00000001 >/dev/null 2>&1) || ds_fail "raw refused under umask 022"
(umask 077 && bash "$ds" raw "$s" _inbox/b.md --id Mo00000002 >/dev/null 2>&1) || ds_fail "raw refused under umask 077"
[[ -n "$(find "$s/notes/raw/Mo00000001.md" -perm 644 2>/dev/null)" ]] || ds_fail "sidecar under umask 022 is not mode 644"
[[ -n "$(find "$s/notes/raw/Mo00000002.md" -perm 600 2>/dev/null)" ]] || ds_fail "sidecar under umask 077 is not mode 600"

ds_note=notes/2026-07-07-pier-lighting-review-Kp3vR8sNq2.md

# The Rule keys on the note's own sidecar. Perturbing that key refuses...
s="$(ds_scope emptied)"
printf 'words\n' >"$s/_inbox/a.md"
: >"$s/notes/raw/Kp3vR8sNq2.md"
rc=0
bash "$ds" dispose "$s" _inbox/a.md --note "$ds_note" >/dev/null 2>&1 || rc=$?
[[ "$rc" == 1 && -f "$s/_inbox/a.md" ]] || ds_fail "dispose deleted a source whose sidecar is empty (exit $rc)"

# ...and perturbing the folder it isn't keyed on doesn't.
s="$(ds_scope stray)"
printf 'words\n' >"$s/_inbox/a.md"
: >"$s/notes/raw/Zz99999999.md"
bash "$ds" dispose "$s" _inbox/a.md --note "$ds_note" >/dev/null 2>&1 || ds_fail "dispose refused over an unrelated empty file in notes/raw/"
[[ ! -e "$s/_inbox/a.md" ]] || ds_fail "dispose left a text source whose sidecar checks out"

# Another note's sidecar is non-empty, which a folder-level check would accept.
s="$(ds_scope borrowed)"
printf 'words\n' >"$s/_inbox/a.md"
sed 's/^id: Kp3vR8sNq2$/id: Br00000001/' "$s/$ds_note" >"$s/notes/2026-07-08-borrowed-Br00000001.md"
grep -qx 'raw_file: raw/Kp3vR8sNq2.md' "$s/notes/2026-07-08-borrowed-Br00000001.md" || ds_fail "borrowed-sidecar fixture lost its raw_file line"
rc=0
err="$(bash "$ds" dispose "$s" _inbox/a.md --note notes/2026-07-08-borrowed-Br00000001.md 2>&1 >/dev/null)" || rc=$?
[[ "$rc" == 1 && -f "$s/_inbox/a.md" ]] || ds_fail "dispose accepted a note whose raw_file names another note's sidecar (exit $rc)"
grep -Fq 'raw/Br00000001.md' <<<"$err" || ds_fail "dispose's refusal did not name the expected sidecar: $err"

# Binary disposal moves, refuses a taken name, and never overwrites.
s="$(ds_scope clash)"
printf 'second deck\n' >"$s/_inbox/deck.pdf"
mkdir -p "$s/notes/attachments"
printf 'first deck\n' >"$s/notes/attachments/deck.pdf"
rc=0
err="$(bash "$ds" dispose "$s" _inbox/deck.pdf --note "$ds_note" 2>&1 >/dev/null)" || rc=$?
[[ "$rc" == 1 ]] || ds_fail "dispose over a taken attachment name exited $rc, want 1"
[[ "$(cat "$s/_inbox/deck.pdf" 2>/dev/null)" == "second deck" ]] || ds_fail "dispose changed or moved the clashing source"
[[ "$(cat "$s/notes/attachments/deck.pdf")" == "first deck" ]] || ds_fail "dispose overwrote an existing attachment"
grep -Fq 'attachments/deck.pdf' <<<"$err" || ds_fail "dispose's clash refusal did not name the clash: $err"
# A renamed copy such as deck-2.pdf would leave both decks in place and pass
# the two checks above, so pin the count too.
[[ "$(/bin/ls -A "$s/notes/attachments" | wc -l | tr -d ' ')" == 1 ]] || ds_fail "dispose added a file to notes/attachments/ on a clash"

# raw writes under <scope-root>/notes/raw/, so a note anywhere else can never
# name a sidecar raw wrote.
s="$(ds_scope nested)"
printf 'words\n' >"$s/_inbox/a.md"
mkdir -p "$s/notes/sub/raw"
cp "$s/$ds_note" "$s/notes/sub/"
cp "$s/notes/raw/Kp3vR8sNq2.md" "$s/notes/sub/raw/"
rc=0
bash "$ds" dispose "$s" _inbox/a.md --note "notes/sub/${ds_note#notes/}" >/dev/null 2>&1 || rc=$?
[[ "$rc" == 1 && -f "$s/_inbox/a.md" ]] || ds_fail "dispose accepted a note outside <scope-root>/notes/ (exit $rc)"

# -s passes a directory, which has a nonzero size, and a symlink points at a
# file raw never wrote for this note, so neither counts as the sidecar.
s="$(ds_scope dirsidecar)"
printf 'words\n' >"$s/_inbox/a.md"
rm "$s/notes/raw/Kp3vR8sNq2.md"
mkdir "$s/notes/raw/Kp3vR8sNq2.md"
rc=0
err="$(bash "$ds" dispose "$s" _inbox/a.md --note "$ds_note" 2>&1 >/dev/null)" || rc=$?
[[ "$rc" == 1 && -f "$s/_inbox/a.md" ]] || ds_fail "dispose accepted a directory as the sidecar (exit $rc)"
grep -Fq 'not a regular file: ' <<<"$err" || ds_fail "dispose's directory-sidecar refusal said: $err"
s="$(ds_scope linksidecar)"
printf 'words\n' >"$s/_inbox/a.md"
mv "$s/notes/raw/Kp3vR8sNq2.md" "$ds_tmp/elsewhere.md"
ln -s "$ds_tmp/elsewhere.md" "$s/notes/raw/Kp3vR8sNq2.md"
rc=0
err="$(bash "$ds" dispose "$s" _inbox/a.md --note "$ds_note" 2>&1 >/dev/null)" || rc=$?
[[ "$rc" == 1 && -f "$s/_inbox/a.md" ]] || ds_fail "dispose accepted a symlink as the sidecar (exit $rc)"
grep -Fq 'not a regular file: ' <<<"$err" || ds_fail "dispose's symlinked-sidecar refusal said: $err"

# id and raw_file can agree on ../other and resolve to notes/other.md, so the
# id gets raw's alphabet before any path is built from it.
s="$(ds_scope dotdotid)"
printf 'words\n' >"$s/_inbox/a.md"
printf 'some other note\n' >"$s/notes/other.md"
sed -e 's|^id: Kp3vR8sNq2$|id: ../other|' -e 's|^raw_file: raw/Kp3vR8sNq2.md$|raw_file: raw/../other.md|' \
  "$s/$ds_note" >"$s/notes/2026-07-09-dotdot.md"
grep -qx 'raw_file: raw/../other.md' "$s/notes/2026-07-09-dotdot.md" || ds_fail "dotdot-id fixture lost its raw_file line"
rc=0
err="$(bash "$ds" dispose "$s" _inbox/a.md --note notes/2026-07-09-dotdot.md 2>&1 >/dev/null)" || rc=$?
[[ "$rc" == 1 && -f "$s/_inbox/a.md" ]] || ds_fail "dispose accepted id ../other (exit $rc)"
grep -Fq "note's id is not a nanoid: ../other" <<<"$err" || ds_fail "dispose's bad-id refusal said: $err"

s="$(ds_scope move)"
printf 'only deck\n' >"$s/_inbox/deck.pdf"
out="$(bash "$ds" dispose "$s" _inbox/deck.pdf --note "$ds_note" 2>/dev/null)" || ds_fail "dispose refused to move a binary source"
[[ "$out" == "source_file: attachments/deck.pdf" ]] || ds_fail "dispose printed '$out', want 'source_file: attachments/deck.pdf'"
[[ ! -e "$s/_inbox/deck.pdf" && "$(cat "$s/notes/attachments/deck.pdf" 2>/dev/null)" == "only deck" ]] ||
  ds_fail "dispose did not move the binary source to notes/attachments/"

# Phases 3 and 4 call the script; the hand check it replaces is gone.
(require_text inbox-to-memory/SKILL.md 'scripts/dispose-source.sh raw') 2>/dev/null || ds_fail "SKILL.md phase 3 does not call raw"
(require_text inbox-to-memory/SKILL.md 'scripts/dispose-source.sh dispose') 2>/dev/null || ds_fail "SKILL.md phase 4 does not call dispose"
(refute_text inbox-to-memory/SKILL.md 'confirm `notes/raw/<id>.md` exists and is non-empty before deleting') 2>/dev/null ||
  ds_fail "SKILL.md phase 4 still carries the hand check"
rm -rf "$ds_tmp"
[[ "$ds_bad" == 0 ]] || exit 1

# ---------------------------------------------------------------------------
# new-record.sh: phase 5 builds a record, and the bank it needs, in one call (#411)
# ---------------------------------------------------------------------------

# Every assertion reads what a consumer produced: the exit code, the printed
# path, the files on disk, and yq on the bank and the frontmatter. Stderr wording
# is not pinned. A pin that only grepped the script's own text would pass with the
# folder logic broken, so the behavior is exercised against real scratch scopes.
nr=inbox-to-memory/scripts/new-record.sh
require_file "$nr"
[[ -x "$nr" ]] || {
  echo "$nr must be executable" >&2
  exit 1
}
bash -n "$nr" || {
  echo "$nr does not parse" >&2
  exit 1
}
# grep on a missing file exits 2, which refute_text reads as "absent", so the
# require_file above has to come first or this refute passes with no script.
# `ltm propose` pushes a branch, which breaks "Stage, never auto-commit".
refute_text "$nr" "ltm propose"

nr_tmp="$(mktemp -d "${TMPDIR:-/tmp}/i2m-newrec.XXXXXX")"
nr_today="$(date +%F)"
nr_bad=0
nr_fail() {
  echo "new-record.sh: $1" >&2
  nr_bad=1
}

# nanoid hands out ids from a list, one per call. `Nr0-Hyph01` carries a hyphen
# so a basename check can't pass by splitting on the last hyphen.
mkdir -p "$nr_tmp/bin"
cat >"$nr_tmp/bin/nanoid" <<'SHIM'
#!/usr/bin/env bash
id="$(head -n1 "$NR_IDS")"
sed '1d' "$NR_IDS" >"$NR_IDS.next"
mv "$NR_IDS.next" "$NR_IDS"
printf '%s\n' "$id"
SHIM
chmod +x "$nr_tmp/bin/nanoid"
nr_ids() {
  printf '%s\n' "$@" >"$nr_tmp/ids"
}

# Sets nr_rc and nr_out (stdout only).
nr_call() {
  nr_rc=0
  nr_out="$(PATH="$nr_tmp/bin:$PATH" NR_IDS="$nr_tmp/ids" bash "$nr" "$@" 2>/dev/null)" || nr_rc=$?
}

# nr_scope <dir> <lightweight|canonical|none>: an opted-in scope with a queue,
# a _memory/, and the CLAUDE.md mode line (or none).
nr_scope() {
  mkdir -p "$1/_inbox" "$1/_memory"
  case "$2" in
    lightweight) printf '# Scope\n\n> **Memory mode:** lightweight (Decision, Context, PolicyRule).\n' >"$1/CLAUDE.md" ;;
    canonical) printf '# Scope\n\n> **Memory mode:** canonical (Decision, Context, PolicyRule, Exception).\n' >"$1/CLAUDE.md" ;;
    *) printf '# Scope\n' >"$1/CLAUDE.md" ;;
  esac
}
nr_jscope() {
  mkdir -p "$1/_inbox" "$1/entries"
}

nr_front() { # file key
  yq --front-matter=extract ".$2" "$1"
}

# A refusal writes nothing: no file, no directory, and no changed byte.
# nr_refuse <label> <scope> <call args...>
nr_refuse() {
  local label="$1" scope="$2" before_f before_d before_c
  shift 2
  # Reseed so a refusal can't pass by running the shim dry; the id cases set their own.
  [[ -n "${nr_keep_ids:-}" ]] || nr_ids Nr4Refus01
  before_f="$(find "$scope" -type f | sort)"
  before_d="$(find "$scope" | sort)"
  before_c="$(find "$scope" -type f -exec cksum {} + | sort)"
  nr_call "$scope" "$@"
  [[ "$nr_rc" -ne 0 ]] || nr_fail "$label: exited 0"
  [[ -z "$nr_out" ]] || nr_fail "$label: printed '$nr_out' on a refusal"
  [[ "$(find "$scope" -type f | sort)" == "$before_f" ]] || nr_fail "$label: the file listing changed"
  [[ "$(find "$scope" | sort)" == "$before_d" ]] || nr_fail "$label: a directory appeared"
  [[ "$(find "$scope" -type f -exec cksum {} + | sort)" == "$before_c" ]] || nr_fail "$label: a file's bytes changed"
}

# The four placeholders the script owns never survive into a record.
nr_no_placeholders() {
  local f="$1" p
  for p in '{{nanoid}}' '{{YYYY-MM-DD}}' '{{note-id}}' '{{proposed | accepted}}' '{{scope path from vault root}}'; do
    (refute_text "$f" "$p") 2>/dev/null || nr_fail "$f still holds $p"
  done
}

# The agent fills the title and body, so the lint runs on that state. Same
# `failures:` line before and after means the call introduced nothing.
nr_lint_unchanged() { # label scope before-line file
  local label="$1" scope="$2" before="$3" f="$4" after
  sed -e "s/{{[^}]*[Tt]itle[^}]*}}/Crystallized record/" -e "s/{{Pattern[^}]*}}/Crystallized pattern/" -e "s/{{body}}/Body text./" "$f" >"$nr_tmp/filled"
  cat "$nr_tmp/filled" >"$f"
  after="$(run_lint "$scope" | grep -E '^failures: ')"
  [[ "$after" == "$before" ]] || {
    nr_fail "$label: lint went from '$before' to '$after'"
    run_lint "$scope" >&2
  }
}

# --- Acceptance: lightweight scope, no bank --------------------------------
nr_l="$nr_tmp/s/billing-ops"
nr_scope "$nr_l" lightweight
nr_lint_before="$(run_lint "$nr_l" | grep -E '^failures: ')"
nr_ids Nr0-Hyph01 Nr0Secon02 Nr0Third03
nr_call "$nr_l" --type PolicyRule --slug cap-retries --note Nr0Note001 --status accepted
[[ "$nr_rc" == 0 ]] || nr_fail "lightweight PolicyRule exited $nr_rc"
[[ "$nr_out" == "_memory/rules/cap-retries-Nr0-Hyph01.md" ]] || nr_fail "lightweight PolicyRule printed '$nr_out'"
nr_rec="$nr_l/$nr_out"
[[ -f "$nr_rec" ]] || nr_fail "lightweight PolicyRule wrote no record at $nr_out"
[[ -f "$nr_l/memory-bank.yaml" ]] || nr_fail "no memory-bank.yaml written beside the first record"
[[ "$(yq -o=json -I=0 '.folders' "$nr_l/memory-bank.yaml")" == '{"PolicyRule":"_memory/rules"}' ]] ||
  nr_fail "lightweight bank folders is not {PolicyRule: _memory/rules}"
[[ "$(yq '.name' "$nr_l/memory-bank.yaml")" == "billing-ops" ]] || nr_fail "bank name is not the scope directory's name"
[[ "$(yq '.schema' "$nr_l/memory-bank.yaml")" == 1 ]] || nr_fail "bank schema is not 1"
refute_text "$nr_l/memory-bank.yaml" '{{SCOPE_NAME}}'
[[ "$(find "$nr_l" -type f | sort)" == "$(printf '%s\n' "$nr_l/CLAUDE.md" "$nr_l/memory-bank.yaml" "$nr_rec" | sort)" ]] ||
  nr_fail "lightweight call wrote other than the bank and the record"
nr_id="$(nr_front "$nr_rec" id)"
[[ "$nr_id" == "Nr0-Hyph01" ]] || nr_fail "record id is '$nr_id', not the nanoid output"
[[ "$nr_id" =~ ^[A-Za-z0-9_-]{10}$ ]] || nr_fail "record id '$nr_id' is not ten nanoid characters"
[[ "$(basename "$nr_rec")" == *"-$nr_id.md" ]] || nr_fail "basename does not end in -<id>.md"
[[ "$(nr_front "$nr_rec" memory_type)" == PolicyRule ]] || nr_fail "memory_type is not PolicyRule"
[[ "$(nr_front "$nr_rec" status)" == accepted ]] || nr_fail "status is not accepted"
[[ "$(nr_front "$nr_rec" date)" == "$nr_today" ]] || nr_fail "date is not today"
[[ "$(nr_front "$nr_rec" last_confirmed)" == "$nr_today" ]] || nr_fail "last_confirmed is not today"
[[ "$(nr_front "$nr_rec" 'source_refs[0]')" == Nr0Note001 ]] || nr_fail "source_refs does not hold the note id"
[[ "$(nr_front "$nr_rec" 'source_refs | length')" == 1 ]] || nr_fail "source_refs holds other than the note id"
nr_no_placeholders "$nr_rec"
grep -Fq -- '{{' "$nr_rec" || nr_fail "title placeholders were filled by the script; they are the agent's"
nr_lint_unchanged "lightweight lint" "$nr_l" "$nr_lint_before" "$nr_rec"
nr_first_sum="$(cksum <"$nr_rec")"

# A second call with the same slug lands beside the first and leaves it alone.
nr_bank_sum="$(cksum <"$nr_l/memory-bank.yaml")"
nr_call "$nr_l" --type PolicyRule --slug cap-retries --note Nr0Note001
[[ "$nr_rc" == 0 ]] || nr_fail "second call with the same slug exited $nr_rc"
[[ "$nr_out" == "_memory/rules/cap-retries-Nr0Secon02.md" ]] || nr_fail "second call printed '$nr_out'"
[[ -f "$nr_l/$nr_out" && -f "$nr_rec" ]] || nr_fail "second call lost one of the two records"
[[ "$(cksum <"$nr_rec")" == "$nr_first_sum" ]] || nr_fail "second call changed the first record"
[[ "$(cksum <"$nr_l/memory-bank.yaml")" == "$nr_bank_sum" ]] || nr_fail "second call rewrote an existing bank"
[[ "$(nr_front "$nr_l/$nr_out" status)" == proposed ]] || nr_fail "omitted --status is not proposed"

# The bank is written once, so a later call into a scope that has one reads it.
nr_call "$nr_l" --type Decision --slug use-queue --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/decisions/use-queue-Nr0Third03.md" ]] || nr_fail "lightweight Decision printed '$nr_out' (exit $nr_rc)"
[[ "$(cksum <"$nr_l/memory-bank.yaml")" == "$nr_bank_sum" ]] || nr_fail "a Decision call rewrote the bank"

# --- Acceptance: canonical scope, no bank ----------------------------------
nr_c="$nr_tmp/s/billing-core"
nr_scope "$nr_c" canonical
nr_lint_before="$(run_lint "$nr_c" | grep -E '^failures: ')"
nr_ids Nr1Canon01 Nr1Canon02 Nr1Canon03 Nr1Canon04 Nr1Canon05
nr_call "$nr_c" --type PolicyRule --slug cap-retries --note Nr0Note001
[[ "$nr_rc" == 0 ]] || nr_fail "canonical PolicyRule exited $nr_rc"
[[ "$nr_out" == "_memory/policy-rules/cap-retries-Nr1Canon01.md" ]] || nr_fail "canonical PolicyRule printed '$nr_out'"
[[ -f "$nr_c/$nr_out" ]] || nr_fail "canonical PolicyRule wrote no record"
[[ -f "$nr_c/memory-bank.yaml" ]] || nr_fail "canonical call wrote no bank"
[[ "$(yq '.folders' "$nr_c/memory-bank.yaml")" == null ]] || nr_fail "canonical bank carries a folders key"
(grep -Eq '^folders:' "$nr_c/memory-bank.yaml") && nr_fail "canonical bank still has a folders line"
[[ "$(yq '.name' "$nr_c/memory-bank.yaml")" == "billing-core" ]] || nr_fail "canonical bank name is wrong"
refute_text "$nr_c/memory-bank.yaml" '{{SCOPE_NAME}}'
nr_no_placeholders "$nr_c/$nr_out"
nr_lint_unchanged "canonical lint" "$nr_c" "$nr_lint_before" "$nr_c/$nr_out"

# The Falsifier's nearest wrong key: a slug that reads like the other mode's
# folder or template must not move the record.
nr_call "$nr_c" --type PolicyRule --slug rule-of-thumb --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/policy-rules/rule-of-thumb-Nr1Canon02.md" ]] ||
  nr_fail "canonical PolicyRule with slug rule-of-thumb printed '$nr_out' (exit $nr_rc)"
nr_ids Nr1Canon03 Nr1Canon04 Nr1Canon05
nr_call "$nr_c" --type Exception --slug one-off --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/exceptions/one-off-Nr1Canon03.md" ]] || nr_fail "canonical Exception printed '$nr_out' (exit $nr_rc)"
[[ "$(nr_front "$nr_c/$nr_out" memory_type)" == Exception ]] || nr_fail "canonical Exception memory_type is wrong"
nr_no_placeholders "$nr_c/$nr_out"
nr_call "$nr_c" --type Decision --slug use-queue --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/decisions/use-queue-Nr1Canon04.md" ]] || nr_fail "canonical Decision printed '$nr_out'"
[[ "$(nr_front "$nr_c/$nr_out" memory_type)" == Decision ]] || nr_fail "canonical Decision memory_type is wrong"
nr_no_placeholders "$nr_c/$nr_out"
nr_call "$nr_c" --type Context --slug billing-cycle --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/context/billing-cycle-Nr1Canon05.md" ]] || nr_fail "canonical Context printed '$nr_out'"
[[ "$(nr_front "$nr_c/$nr_out" memory_type)" == Context ]] || nr_fail "canonical Context memory_type is wrong"
nr_no_placeholders "$nr_c/$nr_out"

# The same nearest-wrong-key run on the lightweight side: a slug naming the
# canonical folder still lands in rules/.
nr_ids Nr2Light01 Nr2Light02
nr_call "$nr_l" --type PolicyRule --slug policy-rules-primer --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/rules/policy-rules-primer-Nr2Light01.md" ]] ||
  nr_fail "lightweight PolicyRule with slug policy-rules-primer printed '$nr_out' (exit $nr_rc)"
nr_call "$nr_l" --type Context --slug billing-cycle --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/context/billing-cycle-Nr2Light02.md" ]] || nr_fail "lightweight Context printed '$nr_out'"
nr_no_placeholders "$nr_l/$nr_out"

# --- The bank outranks CLAUDE.md -------------------------------------------
nr_b="$nr_tmp/s/bank-wins-light"
nr_scope "$nr_b" canonical
printf 'schema: 1\nname: bank-wins-light\nfacet_prefixes: [topic]\nfolders: {PolicyRule: _memory/rules}\n' >"$nr_b/memory-bank.yaml"
nr_bank_sum="$(cksum <"$nr_b/memory-bank.yaml")"
nr_ids Nr3Bank001 Nr3Bank002
nr_call "$nr_b" --type PolicyRule --slug cap-retries --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/rules/cap-retries-Nr3Bank001.md" ]] || nr_fail "lightweight bank under a canonical CLAUDE.md printed '$nr_out' (exit $nr_rc)"
[[ "$(cksum <"$nr_b/memory-bank.yaml")" == "$nr_bank_sum" ]] || nr_fail "an existing bank was rewritten"
nr_b2="$nr_tmp/s/bank-wins-canon"
nr_scope "$nr_b2" lightweight
printf 'schema: 1\nname: bank-wins-canon\nfacet_prefixes: [topic]\n' >"$nr_b2/memory-bank.yaml"
nr_call "$nr_b2" --type PolicyRule --slug cap-retries --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/policy-rules/cap-retries-Nr3Bank002.md" ]] || nr_fail "canonical bank under a lightweight CLAUDE.md printed '$nr_out' (exit $nr_rc)"

# A scope whose root already has a bank but no mode line still resolves.
nr_b3="$nr_tmp/s/bank-only"
nr_scope "$nr_b3" none
cp "$nr_b/memory-bank.yaml" "$nr_b3/memory-bank.yaml"
nr_ids Nr3Bank003
nr_call "$nr_b3" --type PolicyRule --slug cap-retries --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/rules/cap-retries-Nr3Bank003.md" ]] || nr_fail "bank with no mode line printed '$nr_out' (exit $nr_rc)"

# lint-scope.sh strips one trailing slash from the folder, so a bank saying
# `_memory/rules/` is lightweight to it, and phase 5 has to agree (#496).
nr_slash="$nr_tmp/s/bank-slash"
nr_scope "$nr_slash" lightweight
printf 'schema: 1\nname: bank-slash\nfacet_prefixes: [topic]\nfolders: {PolicyRule: _memory/rules/}\n' >"$nr_slash/memory-bank.yaml"
nr_slash_sum="$(cksum <"$nr_slash/memory-bank.yaml")"
nr_ids Nr3Slash01
nr_call "$nr_slash" --type PolicyRule --slug x --note Nr0Note001
[[ "$nr_rc" == 0 && "$nr_out" == "_memory/rules/x-Nr3Slash01.md" ]] || nr_fail "one-slash rules bank printed '$nr_out' (exit $nr_rc)"
[[ -f "$nr_slash/_memory/rules/x-Nr3Slash01.md" ]] || nr_fail "one-slash rules bank wrote no record"
[[ "$(cksum <"$nr_slash/memory-bank.yaml")" == "$nr_slash_sum" ]] || nr_fail "one-slash rules bank was rewritten"

# Two slashes and a near-miss name stay refused with the original line: a
# prefix match or a strip-every-slash loop would let both through.
for nr_odd in '_memory/rules//' '_memory/rule/'; do
  nr_os="$nr_tmp/s/bank-odd-$(printf '%s' "$nr_odd" | tr -c 'a-z' '_')"
  nr_scope "$nr_os" lightweight
  printf 'schema: 1\nname: odd\nfacet_prefixes: [topic]\nfolders: {PolicyRule: %s}\n' "$nr_odd" >"$nr_os/memory-bank.yaml"
  nr_refuse "bank folders $nr_odd" "$nr_os" --type PolicyRule --slug x --note Nr0Note001
  nr_rc=0
  nr_err="$(PATH="$nr_tmp/bin:$PATH" NR_IDS="$nr_tmp/ids" bash "$nr" "$nr_os" --type PolicyRule --slug x --note Nr0Note001 2>&1 >/dev/null)" || nr_rc=$?
  [[ "$nr_rc" == 1 ]] || nr_fail "bank folders $nr_odd exited $nr_rc, not 1"
  [[ "$nr_err" == *"memory-bank.yaml's folders is neither absent nor {PolicyRule: _memory/rules}"* ]] || nr_fail "bank folders $nr_odd refused with '$nr_err'"
done

# --- Refusals write nothing ------------------------------------------------
nr_rl="$nr_tmp/s/refuse-light"
nr_scope "$nr_rl" lightweight
nr_rc_scope="$nr_tmp/s/refuse-canon"
nr_scope "$nr_rc_scope" canonical
nr_refuse "Exception in lightweight" "$nr_rl" --type Exception --slug one-off --note Nr0Note001
nr_refuse "unknown type" "$nr_rl" --type Policy --slug cap-retries --note Nr0Note001
nr_refuse "journal type is no record type" "$nr_rl" --type Journal --slug cap-retries --note Nr0Note001
nr_refuse "uppercase slug" "$nr_rl" --type Decision --slug Cap-Retries --note Nr0Note001
nr_refuse "underscore slug" "$nr_rl" --type Decision --slug cap_retries --note Nr0Note001
nr_refuse "leading hyphen slug" "$nr_rl" --type Decision --slug -cap --note Nr0Note001
nr_refuse "trailing hyphen slug" "$nr_rl" --type Decision --slug cap- --note Nr0Note001
nr_refuse "doubled hyphen slug" "$nr_rl" --type Decision --slug cap--retries --note Nr0Note001
nr_refuse "slug with a path" "$nr_rl" --type Decision --slug ../escape --note Nr0Note001
nr_refuse "empty slug" "$nr_rl" --type Decision --slug "" --note Nr0Note001
nr_refuse "note id with a slash" "$nr_rl" --type Decision --slug cap-retries --note a/b
nr_refuse "note id with a quote" "$nr_rl" --type Decision --slug cap-retries --note "a'b"
nr_refuse "empty note id" "$nr_rl" --type Decision --slug cap-retries --note ""
nr_refuse "bad status" "$nr_rl" --type Decision --slug cap-retries --note Nr0Note001 --status final
nr_refuse "missing --note" "$nr_rl" --type Decision --slug cap-retries
nr_refuse "missing --slug" "$nr_rl" --type Decision --note Nr0Note001
nr_refuse "missing --type" "$nr_rl" --slug cap-retries --note Nr0Note001
nr_refuse "unknown flag" "$nr_rl" --type Decision --slug cap-retries --note Nr0Note001 --force
nr_refuse "--journal without --source-scope" "$nr_rl" --journal --slug cap-retries --note Nr0Note001
nr_refuse "--journal with --type" "$nr_rl" --journal --type Decision --slug cap-retries --note Nr0Note001 --source-scope 'x/y'
nr_refuse "--journal with --status" "$nr_rl" --journal --status accepted --slug cap-retries --note Nr0Note001 --source-scope 'x/y'
[[ "$nr_rc" == 3 ]] || nr_fail "--journal with --status exited $nr_rc, not 3"

# A scope with neither a bank nor a mode line has no folder to pick.
nr_nomode="$nr_tmp/s/no-mode"
nr_scope "$nr_nomode" none
nr_refuse "no bank and no mode line" "$nr_nomode" --type Decision --slug cap-retries --note Nr0Note001
# A bank whose PolicyRule folder is neither mode's.
nr_oddbank="$nr_tmp/s/odd-bank"
nr_scope "$nr_oddbank" lightweight
printf 'schema: 1\nname: odd-bank\nfacet_prefixes: [topic]\nfolders: {PolicyRule: _memory/elsewhere}\n' >"$nr_oddbank/memory-bank.yaml"
nr_refuse "bank with a foreign PolicyRule folder" "$nr_oddbank" --type PolicyRule --slug cap-retries --note Nr0Note001
# Not opted in: no _memory/ at the root.
nr_notopt="$nr_tmp/s/not-opted-in"
mkdir -p "$nr_notopt/_inbox"
printf '# Scope\n\n> **Memory mode:** lightweight (Decision, Context, PolicyRule).\n' >"$nr_notopt/CLAUDE.md"
nr_refuse "scope with no _memory/" "$nr_notopt" --type Decision --slug cap-retries --note Nr0Note001
# A directory name with no letters or digits leaves the bank with an empty name.
nr_empty="$nr_tmp/s/()"
nr_scope "$nr_empty" lightweight
nr_refuse "scope directory with an empty bank name" "$nr_empty" --type Decision --slug cap-retries --note Nr0Note001
# nanoid output that isn't ten nanoid characters.
nr_keep_ids=1
for nr_badid in short twelvechars1 'bad id!!!!' 'bad/id/123'; do
  nr_ids "$nr_badid"
  nr_refuse "nanoid printed '$nr_badid'" "$nr_rl" --type Decision --slug cap-retries --note Nr0Note001
done
nr_ids
nr_refuse "nanoid printed nothing" "$nr_rl" --type Decision --slug cap-retries --note Nr0Note001
nr_keep_ids=

# An occupied target: the id is the one the call would draw.
nr_occ="$nr_tmp/s/occupied"
nr_scope "$nr_occ" lightweight
mkdir -p "$nr_occ/_memory/decisions"
printf 'prior bytes\n' >"$nr_occ/_memory/decisions/cap-retries-Nr5Occup01.md"
nr_ids Nr5Occup01
nr_keep_ids=1
nr_refuse "existing target path" "$nr_occ" --type Decision --slug cap-retries --note Nr0Note001
nr_keep_ids=
[[ "$(cat "$nr_occ/_memory/decisions/cap-retries-Nr5Occup01.md")" == "prior bytes" ]] || nr_fail "an existing record was overwritten"

# A record that appears after the exists check loses to noclobber. The race is
# forced by a mkdir shim, since mkdir is the one call between the bank write and
# the record write. A bank this call wrote is removed; one that was there stays.
mkdir -p "$nr_tmp/racebin"
cat >"$nr_tmp/racebin/mkdir" <<'SHIM'
#!/usr/bin/env bash
/bin/mkdir "$@"
/bin/mkdir -p "$(dirname "$NR_RACE")"
printf 'racer bytes\n' >"$NR_RACE"
SHIM
chmod +x "$nr_tmp/racebin/mkdir"
nr_race() { # scope target
  nr_rc=0
  PATH="$nr_tmp/racebin:$nr_tmp/bin:$PATH" NR_IDS="$nr_tmp/ids" NR_RACE="$1/$2" bash "$nr" "$1" --type Decision --slug cap-retries --note Nr0Note001 >/dev/null 2>&1 || nr_rc=$?
}
nr_rnew="$nr_tmp/s/race-new-bank"
nr_scope "$nr_rnew" lightweight
nr_ids Nr5Race001
nr_race "$nr_rnew" _memory/decisions/cap-retries-Nr5Race001.md
[[ "$nr_rc" == 1 ]] || nr_fail "a lost record race exited $nr_rc, not 1"
[[ ! -e "$nr_rnew/memory-bank.yaml" ]] || nr_fail "a lost record race left the bank this call wrote"
[[ "$(cat "$nr_rnew/_memory/decisions/cap-retries-Nr5Race001.md")" == "racer bytes" ]] || nr_fail "a lost record race overwrote the other writer's record"
nr_rold="$nr_tmp/s/race-old-bank"
nr_scope "$nr_rold" lightweight
printf 'schema: 1\nname: race-old-bank\nfacet_prefixes: [topic]\nfolders: {PolicyRule: _memory/rules}\n' >"$nr_rold/memory-bank.yaml"
nr_rold_sum="$(cksum <"$nr_rold/memory-bank.yaml")"
nr_ids Nr5Race002
nr_race "$nr_rold" _memory/decisions/cap-retries-Nr5Race002.md
[[ "$nr_rc" == 1 ]] || nr_fail "a lost record race beside an existing bank exited $nr_rc, not 1"
[[ "$(cksum <"$nr_rold/memory-bank.yaml" 2>/dev/null)" == "$nr_rold_sum" ]] || nr_fail "a lost record race removed or changed a bank it did not write"

# The record folder's mkdir fails under set -e after the bank is written, not
# through the guarded record write, so only the EXIT trap removes that bank.
nr_mkfail="$nr_tmp/s/mkdir-fails"
nr_scope "$nr_mkfail" lightweight
mkdir -p "$nr_mkfail/_memory"
printf 'not a folder\n' >"$nr_mkfail/_memory/decisions"
nr_refuse "a record folder mkdir fails after the bank write" "$nr_mkfail" --type Decision --slug cap-retries --note Nr0Note001

# A symlinked folder on the way to the target would carry mkdir -p and the
# write out of the scope (PR #494 review). nr_refuse's find doesn't follow
# links, so the outside directory gets its own check.
nr_out_dir="$nr_tmp/outside"
mkdir -p "$nr_out_dir"
nr_lnk="$nr_tmp/s/linked-type-folder"
nr_scope "$nr_lnk" lightweight
ln -s "$nr_out_dir" "$nr_lnk/_memory/decisions"
nr_refuse "a type folder symlinked out of the scope" "$nr_lnk" --type Decision --slug use-queue --note Nr0Note001
nr_lnm="$nr_tmp/s/linked-memory"
mkdir -p "$nr_lnm/_inbox"
printf '# Scope\n\n> **Memory mode:** lightweight (Decision, Context, PolicyRule).\n' >"$nr_lnm/CLAUDE.md"
ln -s "$nr_out_dir" "$nr_lnm/_memory"
nr_refuse "a _memory/ symlinked out of the scope" "$nr_lnm" --type Decision --slug use-queue --note Nr0Note001
nr_lnj="$nr_tmp/s/linked-entries"
mkdir -p "$nr_lnj/_inbox"
ln -s "$nr_out_dir" "$nr_lnj/entries"
nr_refuse "a journal entries/ symlinked out of the scope" "$nr_lnj" --journal --slug hypercare-scope --note Nr0Note001 --source-scope 'a/b'
[[ -z "$(ls -A "$nr_out_dir")" ]] || nr_fail "a symlinked folder let a write land outside the scope: $(ls -A "$nr_out_dir")"
# A dangling symlink at the target passes -e, and the write would follow it.
nr_dang="$nr_tmp/s/dangling-target"
nr_scope "$nr_dang" lightweight
mkdir -p "$nr_dang/_memory/decisions"
ln -s "$nr_out_dir/planted.md" "$nr_dang/_memory/decisions/cap-retries-Nr5Dangl01.md"
nr_ids Nr5Dangl01
nr_keep_ids=1
nr_refuse "a dangling symlink at the target" "$nr_dang" --type Decision --slug cap-retries --note Nr0Note001
nr_keep_ids=
[[ ! -e "$nr_out_dir/planted.md" ]] || nr_fail "a write followed a dangling symlink out of the scope"
# A symlinked scope root is fine: the checks compare resolved paths.
ln -s "$nr_tmp/s/billing-ops" "$nr_tmp/s/billing-ops-link"
nr_ids Nr5Link001
nr_call "$nr_tmp/s/billing-ops-link" --type Decision --slug linked-root --note Nr0Note001
[[ "$nr_rc" == 0 && -f "$nr_tmp/s/billing-ops/_memory/decisions/linked-root-Nr5Link001.md" ]] ||
  nr_fail "a symlinked scope root printed '$nr_out' (exit $nr_rc)"

# The open can succeed and the fill still fail. Under ulimit -f 0 every write
# past byte 0 fails with EFBIG, and the ignored XFSZ keeps the shell alive to
# see it.
# The bank this call made is removed; a bank that was already there stays. One
# id each, so the nanoid shim's own rewrite of the id list stays at 0 bytes.
nr_full() { # scope
  nr_rc=0
  (
    trap '' XFSZ
    ulimit -f 0
    PATH="$nr_tmp/bin:$PATH" NR_IDS="$nr_tmp/ids" bash "$nr" "$1" --type Decision --slug cap-retries --note Nr0Note001 >/dev/null 2>&1
  ) || nr_rc=$?
}
nr_fnew="$nr_tmp/s/full-new-bank"
nr_scope "$nr_fnew" lightweight
nr_ids Nr5Full001
nr_full "$nr_fnew"
[[ "$nr_rc" != 0 ]] || nr_fail "a bank write past the file-size limit exited 0"
[[ ! -e "$nr_fnew/memory-bank.yaml" ]] || nr_fail "a bank write past the file-size limit left $(wc -c <"$nr_fnew/memory-bank.yaml") bytes of bank behind"
nr_fold="$nr_tmp/s/full-old-bank"
nr_scope "$nr_fold" lightweight
printf 'schema: 1\nname: full-old-bank\nfacet_prefixes: [topic]\nfolders: {PolicyRule: _memory/rules}\n' >"$nr_fold/memory-bank.yaml"
nr_fold_sum="$(cksum <"$nr_fold/memory-bank.yaml")"
nr_ids Nr5Full002
nr_full "$nr_fold"
[[ "$nr_rc" != 0 ]] || nr_fail "a record write past the file-size limit exited 0"
[[ ! -e "$nr_fold/_memory/decisions/cap-retries-Nr5Full002.md" ]] || nr_fail "a record write past the file-size limit left an empty record"
[[ "$(cksum <"$nr_fold/memory-bank.yaml" 2>/dev/null)" == "$nr_fold_sum" ]] || nr_fail "a failed record write removed or changed a bank it did not write"

# No argument at all is a usage error, which is exit 3 across this repo's scripts.
nr_rc=0
PATH="$nr_tmp/bin:$PATH" NR_IDS="$nr_tmp/ids" bash "$nr" >/dev/null 2>&1 || nr_rc=$?
[[ "$nr_rc" == 3 ]] || nr_fail "no arguments exited $nr_rc, not 3"
nr_rc=0
PATH="$nr_tmp/bin:$PATH" NR_IDS="$nr_tmp/ids" bash "$nr" "$nr_rl" --journal --type Decision --slug cap-retries --note Nr0Note001 --source-scope x >/dev/null 2>&1 || nr_rc=$?
[[ "$nr_rc" == 3 ]] || nr_fail "--journal with --type exited $nr_rc, not 3"

# --- Journal entries -------------------------------------------------------
nr_j="$nr_tmp/s/journal"
nr_jscope "$nr_j"
nr_lint_before="$(run_lint "$nr_j" | grep -E '^failures: ')"
nr_ids Nr6Journ01
nr_vault_path='11 Clients/11.01 Acme & Co'
nr_call "$nr_j" --journal --slug hypercare-scope --note Nr0Note001 --source-scope "$nr_vault_path"
[[ "$nr_rc" == 0 ]] || nr_fail "journal call exited $nr_rc"
[[ "$nr_out" == "entries/$nr_today-hypercare-scope-Nr6Journ01.md" ]] || nr_fail "journal call printed '$nr_out'"
nr_jrec="$nr_j/$nr_out"
[[ -f "$nr_jrec" ]] || nr_fail "journal call wrote no entry"
[[ "$(find "$nr_j" -type f | wc -l | tr -d ' ')" == 1 ]] || nr_fail "journal call wrote other than the entry (a bank, say)"
[[ ! -e "$nr_j/memory-bank.yaml" && ! -e "$nr_j/_memory" ]] || nr_fail "journal call wrote a bank or a _memory/"
[[ "$(nr_front "$nr_jrec" id)" == Nr6Journ01 ]] || nr_fail "journal id is wrong"
[[ "$(nr_front "$nr_jrec" memory_type)" == Journal ]] || nr_fail "journal memory_type is wrong"
[[ "$(nr_front "$nr_jrec" status)" == current ]] || nr_fail "journal status is not current"
[[ "$(nr_front "$nr_jrec" date)" == "$nr_today" ]] || nr_fail "journal date is not today"
[[ "$(nr_front "$nr_jrec" last_confirmed)" == "$nr_today" ]] || nr_fail "journal last_confirmed is not today"
[[ "$(nr_front "$nr_jrec" 'source_refs[0]')" == "$nr_vault_path::Nr0Note001" ]] || nr_fail "journal source_refs is '$(nr_front "$nr_jrec" 'source_refs[0]')'"
[[ "$(nr_front "$nr_jrec" 'source_refs | length')" == 1 ]] || nr_fail "journal source_refs holds more than one entry"
nr_no_placeholders "$nr_jrec"
nr_lint_unchanged "journal lint" "$nr_j" "$nr_lint_before" "$nr_jrec"
# The slug and source-scope checks hold for a journal too.
nr_refuse "journal with a quote in --source-scope" "$nr_j" --journal --slug hypercare-scope --note Nr0Note001 --source-scope "it's/here"
nr_refuse "journal with :: in --source-scope" "$nr_j" --journal --slug hypercare-scope --note Nr0Note001 --source-scope 'a::b'
nr_refuse "journal with a bad slug" "$nr_j" --journal --slug Hyper_Care --note Nr0Note001 --source-scope 'a/b'
nr_refuse "journal with an empty --source-scope" "$nr_j" --journal --slug hypercare-scope --note Nr0Note001 --source-scope ""
nr_refuse "journal in a scope with no entries/" "$nr_rl" --journal --slug hypercare-scope --note Nr0Note001 --source-scope 'a/b'
# A second entry with the same slug lands beside the first.
nr_jsum="$(cksum <"$nr_jrec")"
nr_ids Nr6Journ02
nr_call "$nr_j" --journal --slug hypercare-scope --note Nr0Note001 --source-scope "$nr_vault_path"
[[ "$nr_rc" == 0 && "$nr_out" == "entries/$nr_today-hypercare-scope-Nr6Journ02.md" ]] || nr_fail "second journal call printed '$nr_out' (exit $nr_rc)"
[[ "$(cksum <"$nr_jrec")" == "$nr_jsum" ]] || nr_fail "second journal call changed the first entry"

rm -rf "$nr_tmp"
[[ "$nr_bad" == 0 ]] || exit 1


# ---------------------------------------------------------------------------
# normalize-entities.sh (#419)
# ---------------------------------------------------------------------------

ne=inbox-to-memory/scripts/normalize-entities.sh
ne_tpl=inbox-to-memory/assets/claude-md/client.template.md
require_file "$ne"
[[ -x "$ne" ]] || { echo "$ne must be executable" >&2; exit 1; }

ne_tmp="$(mktemp -d)"
ne_fail() { echo "normalize-entities: $1" >&2; exit 1; }
# The table comes from the template itself, so a template edit that moves it
# fails here rather than leaving a hand-copied table passing.
ne_table="$(sed -n 130,131p "$ne_tpl")"
[[ "$ne_table" == "Shachi Deshpande <- [Saatchi, Sachi, S. Deshpande]"$'\n'"Northwind Billing <- [NWB, North Wind, Northwlnd]" ]] || ne_fail "client.template.md:130-131 is no longer the alias table"
ne_claude() { # <dir> <heading> <body>
  mkdir -p "$1"
  printf '# Client\n\n### %s\n\nprose line\n\n%s\n\n### Next Section\n\nZed <- [Zee]\n' "$2" "$3" >"$1/CLAUDE.md"
}
# Runs the script; sets ne_out, ne_err, ne_rc.
ne_run() { # <scope> <entities...>
  local scope="$1"
  shift
  printf '%s\n' "$@" >"$ne_tmp/ents"
  ne_rc=0
  ne_out="$("$ne" "$scope" --entities "$ne_tmp/ents" 2>"$ne_tmp/err")" || ne_rc=$?
  ne_err="$(cat "$ne_tmp/err")"
}
ne_want="Shachi Deshpande"$'\n'"Northwind Billing"$'\n'"Marcus Dell"

# 1 and 2: the template's table, under either heading.
ne_claude "$ne_tmp/a" "Alias Table" "$ne_table"
ne_run "$ne_tmp/a" Saatchi NWB "Marcus Dell"
[[ "$ne_rc" == 0 && "$ne_out" == "$ne_want" ]] || ne_fail "alias table gave '$ne_out' (exit $ne_rc)"
ne_claude "$ne_tmp/b" "Transcription-error mapping" "$ne_table"
ne_run "$ne_tmp/b" Saatchi NWB "Marcus Dell"
[[ "$ne_rc" == 0 && "$ne_out" == "$ne_want" ]] || ne_fail "legacy heading gave '$ne_out' (exit $ne_rc)"
ne_claude "$ne_tmp/b2" "ALIAS TABLE" "$ne_table"
ne_run "$ne_tmp/b2" Saatchi
[[ "$ne_out" == "Shachi Deshpande" ]] || ne_fail "heading text matched case-sensitively"
# The mapping stops at the next heading: Zed's line sits under another one.
ne_run "$ne_tmp/a" Zee
[[ "$ne_out" == "Zee" ]] || ne_fail "a table line under a later heading was read"

# 3: an unedited template maps nothing. The template's table lines sit inside
# an HTML comment, so the whole file is copied as a user would first see it.
mkdir -p "$ne_tmp/c"
cp "$ne_tpl" "$ne_tmp/c/CLAUDE.md"
ne_run "$ne_tmp/c" Saatchi NWB
[[ "$ne_rc" == 0 && "$ne_out" == "Saatchi"$'\n'"NWB" && -z "$ne_err" ]] || ne_fail "unedited template mapped something: '$ne_out' / '$ne_err'"

# Falsifier: whole string, ignoring case. "Saatchi Group" is the nearest wrong
# key, and a substring match would map it.
ne_run "$ne_tmp/a" saatchi "Saatchi Group" "shachi deshpande"
[[ "$ne_out" == "Shachi Deshpande"$'\n'"Saatchi Group" ]] || ne_fail "lowercase or whole-string rule broke: '$ne_out'"

# A table in a code fence whose own comment line starts with # (the checked-in
# scope-tiers client CLAUDE.md writes its table this way) is still read.
mkdir -p "$ne_tmp/f"
printf '### Alias Table\n\n```\n# people\nShachi Deshpande <- [Saatchi]\n```\n' >"$ne_tmp/f/CLAUDE.md"
ne_run "$ne_tmp/f" Saatchi
[[ "$ne_rc" == 0 && "$ne_out" == "Shachi Deshpande" ]] || ne_fail "fenced # line ended the table: '$ne_out'"

# Case-only spellings are separate inputs: each prints its own correction, the
# canonical prints once, and an unmapped entity keeps both spellings.
ne_run "$ne_tmp/a" saatchi SAATCHI acme Acme
[[ "$ne_out" == "Shachi Deshpande"$'\n'"acme"$'\n'"Acme" ]] || ne_fail "case dedup is wrong: '$ne_out'"
[[ "$ne_err" == "correction: saatchi→Shachi Deshpande"$'\n'"correction: SAATCHI→Shachi Deshpande" ]] || ne_fail "case corrections are '$ne_err'"

# A scope with no CLAUDE.md contributes an empty table and exits 0.
mkdir -p "$ne_tmp/g"
ne_run "$ne_tmp/g" Saatchi
[[ "$ne_rc" == 0 && "$ne_out" == "Saatchi" ]] || ne_fail "missing CLAUDE.md gave '$ne_out' (exit $ne_rc)"

# A # comment tail on a table line is not part of the variants.
ne_claude "$ne_tmp/d" "Alias Table" "Atlas <- [Atlus, ATLAS programme]   # client-level Context Abc123"
ne_run "$ne_tmp/d" Atlus "ATLAS programme"
[[ "$ne_rc" == 0 && "$ne_out" == "Atlas" ]] || ne_fail "comment tail broke the line: '$ne_out'"

# Dedup in input order, and one correction line per variant applied.
ne_run "$ne_tmp/a" Saatchi Sachi "Marcus Dell" "Shachi Deshpande" Saatchi
[[ "$ne_out" == "Shachi Deshpande"$'\n'"Marcus Dell" ]] || ne_fail "dedup or order is wrong: '$ne_out'"
[[ "$ne_err" == "correction: Saatchi→Shachi Deshpande"$'\n'"correction: Sachi→Shachi Deshpande" ]] || ne_fail "correction lines are '$ne_err'"

# 4: a project scope inherits a variant defined only in its client root.
ne_client="$ne_tmp/client"
ne_claude "$ne_client" "Alias Table" "$ne_table"
ne_claude "$ne_client/projects/atlas" "Alias Table" "Atlas <- [Atlus]"
ne_run "$ne_client/projects/atlas" Saatchi Atlus
[[ "$ne_rc" == 0 && "$ne_out" == "Shachi Deshpande"$'\n'"Atlas" ]] || ne_fail "client table not inherited: '$ne_out' (exit $ne_rc)"
ne_claude "$ne_client/pursuits/bid" "Alias Table" "Atlas <- [Atlus]"
ne_run "$ne_client/pursuits/bid" NWB
[[ "$ne_out" == "Northwind Billing" ]] || ne_fail "pursuit did not inherit the client table"

# 4, against the checked-in fixture: claims-intake has no CLAUDE.md, and the
# client root's fenced table supplies Kestral->Kestrel. Then the consumer, on
# the same tree, reads the script's stdout. Output goes to the temp dir only.
ne_fx=tests/fixtures/inbox-to-memory/evals/scope-tiers
ne_run "$ne_fx/projects/claims-intake" Kestral
[[ "$ne_rc" == 0 && "$ne_out" == "Kestrel" ]] || ne_fail "claims-intake gave '$ne_out' (exit $ne_rc)"
"$ne" "$ne_fx/projects/claims-intake" --entities "$ne_tmp/ents" >"$ne_tmp/canon" 2>/dev/null
: >"$ne_tmp/claims"
ne_rc=0
ne_fc="$(inbox-to-memory/scripts/find-candidates.sh "$ne_fx/projects/claims-intake" --entities "$ne_tmp/canon" --claims "$ne_tmp/claims" 2>/dev/null)" || ne_rc=$?
[[ "$ne_rc" == 0 && "$ne_fc" == *"counts: grep="* ]] || ne_fail "find-candidates.sh rejected the normalized entities (exit $ne_rc): $ne_fc"

# 5: one variant, two canonicals across the tables. Exit 1, no entity list,
# both tables and both canonicals named.
ne_claude "$ne_client/projects/clash" "Alias Table" "Sachi Patel <- [Saatchi]"
ne_run "$ne_client/projects/clash" Saatchi NWB
[[ "$ne_rc" == 1 && -z "$ne_out" ]] || ne_fail "conflict gave exit $ne_rc and stdout '$ne_out'"
for ne_needle in "Shachi Deshpande" "Sachi Patel" "$ne_client/CLAUDE.md" "$ne_client/projects/clash/CLAUDE.md"; do
  [[ "$ne_err" == *"$ne_needle"* ]] || ne_fail "conflict message omits '$ne_needle': $ne_err"
done

# Exit 2: usage and unreadable input.
ne_rc=0
"$ne" "$ne_tmp/a" >/dev/null 2>&1 || ne_rc=$?
[[ "$ne_rc" == 2 ]] || ne_fail "missing --entities exited $ne_rc"
ne_rc=0
"$ne" "$ne_tmp/a" --entities "$ne_tmp/nope" >/dev/null 2>&1 || ne_rc=$?
[[ "$ne_rc" == 2 ]] || ne_fail "unreadable entities file exited $ne_rc"
printf 'Saatchi\n' >"$ne_tmp/ents"
ne_rc=0
"$ne" "$ne_tmp/a" extra --entities "$ne_tmp/ents" >/dev/null 2>&1 || ne_rc=$?
[[ "$ne_rc" == 2 ]] || ne_fail "a second positional exited $ne_rc"
ne_rc=0
"$ne" "$ne_tmp/a" --bogus --entities "$ne_tmp/ents" >/dev/null 2>&1 || ne_rc=$?
[[ "$ne_rc" == 2 ]] || ne_fail "an unknown flag exited $ne_rc"

rm -rf "$ne_tmp"

# ---------------------------------------------------------------------------
# crystallize-line.sh (#417)
# ---------------------------------------------------------------------------

cl=inbox-to-memory/scripts/crystallize-line.sh
require_file "$cl"
[[ -x "$cl" ]] || { echo "$cl must be executable" >&2; exit 1; }
bash -n "$cl"

cl_tmp="$(mktemp -d "${TMPDIR:-/tmp}/i2m-crystal.XXXXXX")"
cl_bad=0
cl_fail() {
  echo "crystallize-line.sh: $1" >&2
  cl_bad=1
}

# The scope is a temp copy of ltm-migrate with candidate lines added above Raw
# Content. Every success is judged by the lint, so a link the script writes
# has to resolve by the lint's own check_links, not by matching a string the
# script also produced.
cl_s="$cl_tmp/scope"
mkdir -p "$cl_s"
cp -R "$fixtures/ltm-migrate/." "$cl_s/"
cl_nrel=notes/2026-06-03-emea-billing-review-Lm0BilRev0.md
cl_note="$cl_s/$cl_nrel"
cl_r1=_memory/decisions/emea-invoices-use-shared-ledger-Lm1EmeLdg1.md
cl_r2=_memory/rules/dunning-notices-need-ops-signoff-Lm2DunOps2.md
cl_r3=_memory/context/regional-ledger-closes-June-Lm3LdgCls3.md
# Every fixture record already lists the note, so one is pointed elsewhere to
# give --update something to add.
sed 's/^source_refs: \[Lm0BilRev0\]$/source_refs: [Lm9Earlie9]/' "$cl_s/$cl_r3" >"$cl_tmp/r3" && cat "$cl_tmp/r3" >"$cl_s/$cl_r3"
grep -qx 'source_refs: \[Lm9Earlie9\]' "$cl_s/$cl_r3" || cl_fail "fixture setup: Lm3 source_refs not repointed"
cat >"$cl_tmp/cands" <<'CANDS'
## Action Items / Memory Candidates

- [memory candidate: project] EMEA dunning runs weekly.
1. [memory candidate: client] Finance closes against one ledger per region.
- [memory candidate: update existing [[regional-ledger-closes-June-Lm3LdgCls3|ledger close]]] The close lands on June 30.
- [memory candidate: update existing [[regional-ledger-closes-June-Lm3LdgCls3.md|ledger close]]] Postings after June go to the shared ledger.
[journal candidate: Retiring a ledger moves its close date] seen at billing review
- [contradicts accepted: [[dunning-notices-need-ops-signoff-Lm2DunOps2|ops signoff]]] Finance may sign off a notice too. | claims: only ops signs off
- [contradicts accepted: [[regional-ledger-open-through-September-Lm4OldCls4|September close]]] The ledger closes in June. | claims: open through September
- [[emea-invoices-use-shared-ledger-Lm1EmeLdg1|memory]] Already crystallized.
<!--
- [memory candidate: project] An example inside a comment.
-->
Ines noted that [memory candidate: project] flags go in the section they came from.
- [memory candidate: update existing [[emea-invoices-use-shared-ledger-Lm1EmeLdg1|shared ledger]]] Nothing new. | dismissed: restates the record, Ines Varga
Plain prose with no flag.

CANDS
# Eight counted: seven flags that open their line, plus the mid-line mention,
# which the lint's count_matches reads anywhere. The dismissed amend nets zero.
awk -v f="$cl_tmp/cands" '
  /^## Raw Content/ { while ((getline l < f) > 0) print l }
  /^unpromoted_candidates:/ { print "unpromoted_candidates: 8"; next }
  { print }
' "$cl_note" >"$cl_tmp/n" && cat "$cl_tmp/n" >"$cl_note"
cl_k=8

cl_j="$cl_tmp/journal"
mkdir -p "$cl_j/_inbox" "$cl_j/entries"
cl_jrel="$(bash inbox-to-memory/scripts/new-record.sh "$cl_j" --journal --slug ledger-close-moves --note Lm0BilRev0 --source-scope 'x/ltm-migrate' 2>/dev/null)" ||
  cl_fail "fixture setup: new-record.sh --journal failed"
cl_jname="${cl_jrel##*/}"

cl_lint() { # <label>
  local out
  out="$(bash "$lint" "$cl_s" --drained 2>&1 || true)"
  grep -qx 'failures: 0' <<<"$out" || cl_fail "$1: lint-scope.sh --drained did not print failures: 0"$'\n'"$out"
}
cl_lint "fixture baseline"

cl_ln() { grep -nF -- "$1" "$cl_note" | head -1 | cut -d: -f1; }
# Sets cl_rc, cl_out (stdout) and cl_err.
cl_call() {
  cl_rc=0
  cl_out="$(bash "$cl" "$cl_s" "$@" 2>"$cl_tmp/err")" || cl_rc=$?
  cl_err="$(cat "$cl_tmp/err")"
}

# A refusal writes nothing: every file in the scope keeps its bytes.
# cl_refuse <label> <want-rc> <needle> <args...>
cl_refuse() {
  local label="$1" want="$2" n
  n="$(cl_ln "$3")"
  shift 3
  rm -rf "$cl_tmp/snap"
  cp -R "$cl_s" "$cl_tmp/snap"
  cl_call --note "$cl_nrel" --line "$n" "$@"
  [[ "$cl_rc" == "$want" ]] || cl_fail "$label exited $cl_rc, not $want: $cl_out"
  [[ -n "$cl_err" ]] || cl_fail "$label refused with nothing on stderr"
  diff -r "$cl_tmp/snap" "$cl_s" >/dev/null || cl_fail "$label changed a file"
}

# The Falsifier's nearest wrong keys first, while every flag is still open.
cl_refuse "an already-rewritten line" 1 'Already crystallized.' --record "$cl_r1"
cl_refuse "a flag inside an HTML comment" 1 'An example inside a comment.' --record "$cl_r1"
cl_refuse "a mid-line mention" 1 'flags go in the section' --record "$cl_r1"
cl_refuse "a dismissed line" 1 'Nothing new.' --record "$cl_r1" --update
cl_refuse "a line with no flag" 1 'Plain prose with no flag.' --record "$cl_r1"
cl_refuse "a Raw Content line" 1 'Verbatim transcript omitted' --record "$cl_r1"
cl_refuse "a missing record" 1 'EMEA dunning runs weekly.' --record _memory/decisions/no-such-record-Lm8Absent8.md
cl_refuse "an update-existing target that names another record" 1 'The close lands on June 30.' --record "$cl_r1" --update
cl_refuse "--amend on a memory candidate line" 1 'EMEA dunning runs weekly.' --record "$cl_r1" --amend
cl_refuse "a contradiction with neither --amend nor --supersedes" 1 'The ledger closes in June.' --record "$cl_r3"
cl_refuse "--supersedes with the record the flag supersedes" 1 'The ledger closes in June.' --record _memory/context/regional-ledger-open-through-September-Lm4OldCls4.md --supersedes 'September close'
cl_refuse "--update on a journal candidate" 1 'Retiring a ledger moves its close date' --record "$cl_j/$cl_jrel" --update
cl_refuse "--amend with --supersedes" 2 'The ledger closes in June.' --record "$cl_r3" --amend --supersedes 'September close'
cl_rc=0
bash "$cl" "$cl_s" --note "$cl_nrel" --record "$cl_r1" >/dev/null 2>&1 || cl_rc=$?
[[ "$cl_rc" == 2 ]] || cl_fail "a missing --line exited $cl_rc, not 2"

# cl_ok <label> <needle> <want-line> <args...>: the line comes out exactly as
# SKILL.md phase 5 writes it, the note's diff is that line plus the
# unpromoted_candidates line, and the lint still passes.
cl_ok() {
  local label="$1" want="$3" n got
  n="$(cl_ln "$2")"
  shift 3
  cp "$cl_note" "$cl_tmp/before"
  cl_call --note "$cl_nrel" --line "$n" "$@"
  [[ "$cl_rc" == 0 ]] || cl_fail "$label exited $cl_rc: $cl_err"
  got="$(sed -n "${n}p" "$cl_note")"
  [[ "$got" == "$want" ]] || cl_fail "$label wrote '$got', not '$want'"
  cl_k=$((cl_k - 1))
  grep -qx "unpromoted_candidates: $cl_k" "$cl_note" || cl_fail "$label left unpromoted_candidates off $cl_k"
  [[ "$(diff "$cl_tmp/before" "$cl_note" | grep -c '^<')" == 2 &&
    "$(diff "$cl_tmp/before" "$cl_note" | grep -c '^>')" == 2 ]] ||
    cl_fail "$label changed other than the candidate and count lines:"$'\n'"$(diff "$cl_tmp/before" "$cl_note")"
  cl_lint "$label"
}

cl_ok "project form" 'EMEA dunning runs weekly.' \
  '- [[emea-invoices-use-shared-ledger-Lm1EmeLdg1|memory]] EMEA dunning runs weekly.' --record "$cl_r1"
cl_ok "client form" 'Finance closes against one ledger per region.' \
  '1. [[dunning-notices-need-ops-signoff-Lm2DunOps2|memory]] Finance closes against one ledger per region.' --record "$cl_r2"

# A record write that fails: a PATH shim cat fails on $work/rec. The record
# does not list the note yet, so the write really runs, and a redirect into it
# would have truncated it. The scope must stay diff -r identical.
cl_real_cat="$(command -v cat)"
mkdir -p "$cl_tmp/shim"
cl_shim() { # <glob the shim cat fails on>
  printf '#!/bin/sh\ncase "$1" in %s) exit 1 ;; esac\nexec "%s" "$@"\n' "$1" "$cl_real_cat" >"$cl_tmp/shim/cat"
  chmod 0755 "$cl_tmp/shim/cat"
}
cl_old_path="$PATH"
cl_shim '*/rec'
PATH="$cl_tmp/shim:$PATH"
cl_refuse "a failed record write" 1 'The close lands on June 30.' --record "$cl_r3" --update
# The note write failing after the record was replaced: the record has to come
# back from rec.orig, so the scope stays diff -r identical.
cl_shim '*/note'
cl_refuse "a failed note write after the record write" 1 'The close lands on June 30.' --record "$cl_r3" --update
PATH="$cl_old_path"
# The note's staging failing while the record is already staged. The cat shims
# above fail only the later replace_file writes, so they can't tell whether the
# record's write runs before the note is staged. An awk shim that fails on the
# rewritten candidate line (the only L1 holding "[[") fails exactly that
# staging; both files must then keep their bytes, or source_refs would be
# edited while the candidate stays open.
mkdir -p "$cl_tmp/awkshim"
printf '#!/bin/sh\ncase "$L1" in *"[["*) exit 1 ;; esac\nexec "%s" "$@"\n' "$(command -v awk)" >"$cl_tmp/awkshim/awk"
chmod 0755 "$cl_tmp/awkshim/awk"
cp "$cl_note" "$cl_tmp/note.pre"
cp "$cl_s/$cl_r3" "$cl_tmp/rec.pre"
PATH="$cl_tmp/awkshim:$cl_old_path"
cl_call --note "$cl_nrel" --line "$(cl_ln 'The close lands on June 30.')" --record "$cl_r3" --update
PATH="$cl_old_path"
[[ "$cl_rc" != 0 ]] || cl_fail "a failed note staging exited 0: $cl_out"
cmp -s "$cl_tmp/note.pre" "$cl_note" || cl_fail "a failed note staging changed the note"
cmp -s "$cl_tmp/rec.pre" "$cl_s/$cl_r3" || cl_fail "a failed note staging changed the record"

cp "$cl_s/$cl_r3" "$cl_tmp/r3.before"
cl_ok "update-existing form" 'The close lands on June 30.' \
  '- [[regional-ledger-closes-June-Lm3LdgCls3|memory — updated]] The close lands on June 30.' --record "$cl_r3" --update
grep -qx 'source_refs: \[Lm9Earlie9, Lm0BilRev0\]' "$cl_s/$cl_r3" || cl_fail "--update did not append Lm0BilRev0: $(grep '^source_refs:' "$cl_s/$cl_r3")"
[[ "$(diff "$cl_tmp/r3.before" "$cl_s/$cl_r3" | grep -c '^[<>]')" == 2 ]] || cl_fail "--update changed other than one record line"
[[ "$cl_out" == *"added Lm0BilRev0"* ]] || cl_fail "--update printed '$cl_out'"

# Second identical --update on that record: the id is already listed.
cp "$cl_s/$cl_r3" "$cl_tmp/r3.before"
cl_ok "update-existing form, target with .md" 'Postings after June go to the shared ledger.' \
  '- [[regional-ledger-closes-June-Lm3LdgCls3|memory — updated]] Postings after June go to the shared ledger.' --record "$cl_r3" --update
cmp -s "$cl_tmp/r3.before" "$cl_s/$cl_r3" || cl_fail "a second --update changed the record"
[[ "$cl_out" == *"already lists Lm0BilRev0"* ]] || cl_fail "second --update printed '$cl_out'"

cl_ok "journal form" 'Retiring a ledger moves its close date' \
  "[[../../journal/entries/${cl_jname%.md}|journal]] Retiring a ledger moves its close date seen at billing review" --record "$cl_j/$cl_jrel"
# A read-only note must stop --update before the record's source_refs change.
# Root ignores the mode bit, so the case cannot run there.
if [[ "$(id -u)" == 0 ]]; then
  echo "inbox-to-memory smoke: skipping read-only note case (running as root)"
else
  chmod 0444 "$cl_note"
  cl_refuse "--update with a read-only note" 1 'Finance may sign off a notice too.' --record "$cl_r2" --amend --update
  chmod 0644 "$cl_note"
fi
# mv would replace a symlinked note with a plain file and leave its target open.
mv "$cl_note" "$cl_tmp/real-note"
ln -s "$cl_tmp/real-note" "$cl_note"
cl_refuse "a symlinked note" 1 'Finance may sign off a notice too.' --record "$cl_r2" --amend --update
rm "$cl_note"
mv "$cl_tmp/real-note" "$cl_note"

# A note write that fails after the writability check: a PATH shim cat fails
# on $work/note. Neither file may change, so the scope is diff -r identical to
# its snapshot.
cl_shim '*/note'
PATH="$cl_tmp/shim:$PATH"
cl_refuse "a failed note write" 1 'Finance may sign off a notice too.' --record "$cl_r2" --amend --update
PATH="$cl_old_path"

cl_ok "Amend form" 'Finance may sign off a notice too.' \
  '- [[dunning-notices-need-ops-signoff-Lm2DunOps2|memory — updated]] Finance may sign off a notice too. | claims: only ops signs off' --record "$cl_r2" --amend --update
cl_ok "Supersede form" 'The ledger closes in June.' \
  '- [[regional-ledger-closes-June-Lm3LdgCls3|memory — supersedes September close]] The ledger closes in June. | claims: open through September' --record "$cl_r3" --supersedes 'September close'

# The project line is now rewritten, so a second call on it is refused.
cl_refuse "a line this script already rewrote" 1 'EMEA dunning runs weekly.' --record "$cl_r1"

# Supersede's record edits go to ltm once the scope is migrated (row 102): the
# lint and ltm validate both have to pass after ltm supersede and the script.
if command -v ltm >/dev/null 2>&1; then
  cl_l="$cl_tmp/ltm/scope"
  lm_stage "$cl_l"
  cp "$lm_map" "$cl_tmp/ltm/scope.facets.yaml"
  bash inbox-to-memory/scripts/migrate-scope.sh "$cl_l" --to-ltm --facet-map "$cl_tmp/ltm/scope.facets.yaml" --apply >/dev/null 2>&1 ||
    cl_fail "ltm case setup: migrate-scope.sh --to-ltm --apply failed"
  cl_new="$(bash inbox-to-memory/scripts/new-record.sh "$cl_l" --type Decision --slug ledger-per-region --note Lm0BilRev0 --status accepted)" ||
    cl_fail "ltm case setup: new-record.sh failed"
  cl_newid="$(sed -n "s/^id: '\(.*\)'$/\1/p" "$cl_l/$cl_new")"
  # new-record.sh ids can open with "-", which ltm reads as an option without --.
  (cd "$cl_l" && ltm supersede -- Lm1EmeLdg1 "$cl_newid" >/dev/null) || cl_fail "ltm supersede Lm1EmeLdg1 $cl_newid failed"
  cl_lnote="$cl_l/$cl_nrel"
  awk '
    /^## Raw Content/ { print "- [contradicts accepted: [[emea-invoices-use-shared-ledger-Lm1EmeLdg1|shared ledger]]] One ledger per region."; print "" }
    /^unpromoted_candidates:/ { print "unpromoted_candidates: 1"; next }
    { print }
  ' "$cl_lnote" >"$cl_tmp/ltm/n" && cat "$cl_tmp/ltm/n" >"$cl_lnote"
  cl_n="$(grep -nF -- 'One ledger per region.' "$cl_lnote" | head -1 | cut -d: -f1)"
  cl_rc=0
  cl_err="$(bash "$cl" "$cl_l" --note "$cl_nrel" --line "$cl_n" --record "$cl_new" --supersedes 'shared ledger' 2>&1 >/dev/null)" || cl_rc=$?
  [[ "$cl_rc" == 0 ]] || cl_fail "the ltm supersede case exited $cl_rc: $cl_err"
  cl_got="$(sed -n "${cl_n}p" "$cl_lnote")"
  cl_want="- [[ledger-per-region-$cl_newid|memory — supersedes shared ledger]] One ledger per region."
  [[ "$cl_got" == "$cl_want" ]] || cl_fail "the ltm supersede case wrote '$cl_got', not '$cl_want'"
  cl_out="$(bash "$lint" "$cl_l" --drained 2>&1 || true)"
  grep -qx 'failures: 0' <<<"$cl_out" || cl_fail "ltm supersede case: lint-scope.sh --drained did not print failures: 0"$'\n'"$cl_out"
  (cd "$cl_l" && ltm validate . >/dev/null 2>&1) || cl_fail "ltm validate failed after ltm supersede and the script"
else
  echo "crystallize-line.sh: ltm not on PATH, skipping the ltm supersede case (row 102)"
fi

rm -rf "$cl_tmp"
[[ "$cl_bad" == 0 ]] || exit 1

# ---------------------------------------------------------------------------
# detect-scope.sh (#420)
# ---------------------------------------------------------------------------

dt=inbox-to-memory/scripts/detect-scope.sh
require_file "$dt"
[[ -x "$dt" ]] || { echo "$dt must be executable" >&2; exit 1; }
bash -n "$dt"

dt_tmp="$(mktemp -d "${TMPDIR:-/tmp}/i2m-detect.XXXXXX")"
dt_bad=0
dt_fail() {
  echo "detect-scope.sh: $1" >&2
  dt_bad=1
}
# Phase 1's consumer is the agent reading stdout, so every case compares the
# exact three lines. Roots print physical (pwd -P), so expectations do too.
dt_expect() { # <label> <start-dir> <root-dir> <tier> <mode>
  local out want rc=0
  out="$(bash "$dt" "$2" 2>/dev/null)" || rc=$?
  want="root: $(cd "$3" && pwd -P)"$'\n'"tier: $4"$'\n'"mode: $5"
  [[ "$rc" == 0 ]] || dt_fail "$1 exited $rc"
  [[ "$out" == "$want" ]] || dt_fail "$1 printed '$out', not '$want'"
}
dt_lint_accepts() { # <label> <root-dir>
  local err
  err="$(bash "$lint" "$2" 2>&1 >/dev/null || true)"
  if grep -q 'not an opted-in scope' <<<"$err"; then
    dt_fail "$1: lint-scope.sh refuses the root detect-scope.sh printed"
  fi
}

dt_tiers="$fixtures/evals/scope-tiers"
dt_expect "criterion 1 (project from its notes/)" "$dt_tiers/projects/claims-intake/notes" "$dt_tiers/projects/claims-intake" project unknown
dt_expect "pursuits parent is a project too" "$dt_tiers/pursuits/underwriting-assist" "$dt_tiers/pursuits/underwriting-assist" project unknown
dt_expect "criterion 2 (client root)" "$dt_tiers" "$dt_tiers" client lightweight
dt_expect "criterion 3 (journal)" "$fixtures/journal-v1" "$fixtures/journal-v1" journal unknown
# A root holding both markers is a journal: entries/ is checked before _memory/,
# and nothing else pinned that order.
mkdir -p "$dt_tmp/both/_inbox" "$dt_tmp/both/_memory" "$dt_tmp/both/entries"
dt_expect "both markers is a journal (entries/ checked first)" "$dt_tmp/both" "$dt_tmp/both" journal unknown
dt_lint_accepts "project root" "$dt_tiers/projects/claims-intake"
dt_lint_accepts "client root" "$dt_tiers"

# Falsifier, both checks, on a copy so the checked-in fixture stays read-only.
cp -R "$dt_tiers" "$dt_tmp/tiers"
rm -rf "$dt_tmp/tiers/projects/claims-intake/_inbox"
dt_expect "falsifier 1 (project queue removed falls to the client)" "$dt_tmp/tiers/projects/claims-intake/notes" "$dt_tmp/tiers" client lightweight
rm -rf "$dt_tmp/tiers/_inbox"
dt_rc=0
dt_out="$(bash "$dt" "$dt_tmp/tiers" 2>/dev/null)" || dt_rc=$?
[[ "$dt_rc" == 1 ]] || dt_fail "falsifier 2 (client queue removed) exited $dt_rc, not 1"
[[ -z "$dt_out" ]] || dt_fail "falsifier 2 printed '$dt_out' on stdout"

# Criterion 5: the mode comes from the CLAUDE.md line, never a default.
cp -R "$dt_tiers" "$dt_tmp/mode"
sed 's/\*\*Memory mode:\*\* lightweight/**Memory mode:** canonical/' "$dt_tiers/CLAUDE.md" >"$dt_tmp/mode/CLAUDE.md"
dt_expect "mode edited to canonical" "$dt_tmp/mode" "$dt_tmp/mode" client canonical
grep -v 'Memory mode:' "$dt_tiers/CLAUDE.md" >"$dt_tmp/mode/CLAUDE.md"
dt_expect "mode line removed" "$dt_tmp/mode" "$dt_tmp/mode" client unknown
rm "$dt_tmp/mode/CLAUDE.md"
dt_expect "no CLAUDE.md" "$dt_tmp/mode" "$dt_tmp/mode" client unknown

# Criterion 6: nothing opted in above the start, and nothing created.
mkdir -p "$dt_tmp/empty/a/b"
dt_before="$(find "$dt_tmp/empty" | sort)"
dt_rc=0
dt_out="$(bash "$dt" "$dt_tmp/empty/a/b" 2>/dev/null)" || dt_rc=$?
[[ "$dt_rc" == 1 ]] || dt_fail "an unopted start exited $dt_rc, not 1"
[[ -z "$dt_out" ]] || dt_fail "an unopted start printed '$dt_out' on stdout"
[[ "$dt_before" == "$(find "$dt_tmp/empty" | sort)" ]] || dt_fail "an unopted start created files"

dt_rc=0
bash "$dt" "$dt_tmp/does-not-exist" >/dev/null 2>&1 || dt_rc=$?
[[ "$dt_rc" == 2 ]] || dt_fail "a nonexistent start exited $dt_rc, not 2"
dt_rc=0
bash "$dt" a b >/dev/null 2>&1 || dt_rc=$?
[[ "$dt_rc" == 2 ]] || dt_fail "two arguments exited $dt_rc, not 2"

# Drift pin: the opted-in condition is copied from lint-scope.sh, so a change to
# either copy has to fail here. Both are read live; nothing is hard-coded.
dt_cond() { # <file> <scope-var>
  awk '/^ *if \{ \[\[ ! -d "\$[a-z_]*\/_inbox" \]\]/ {on=1} on {print} on && /then$/ {exit}' "$1" | sed -e 's/^ *//' -e "s/\$$2/\$S/g"
}
dt_lint_cond="$(dt_cond "$lint" scope)"
dt_det_cond="$(dt_cond "$dt" dir)"
[[ -n "$dt_lint_cond" ]] || dt_fail "could not find the opted-in condition in lint-scope.sh"
[[ "$dt_lint_cond" == "$dt_det_cond" ]] || dt_fail "the opted-in condition drifted from lint-scope.sh"$'\n'"lint: $dt_lint_cond"$'\n'"detect: $dt_det_cond"

# The mode pattern is new-record.sh's fallback grep, so pin the two copies too.
dt_pat='\*\*Memory mode:\*\* (lightweight|canonical)'
grep -qF -- "$dt_pat" inbox-to-memory/scripts/new-record.sh || dt_fail "new-record.sh no longer holds the mode pattern detect-scope.sh copies"
grep -qF -- "$dt_pat" "$dt" || dt_fail "detect-scope.sh's mode pattern drifted from new-record.sh"

rm -rf "$dt_tmp"
[[ "$dt_bad" == 0 ]] || exit 1

echo "inbox-to-memory smoke: ok"
