#!/usr/bin/env bash
# Write the mechanical half of a phase 5 crystallization: rewrite one approved
# candidate line in a note to its wiki link and, with --update, append the
# note's id to the record's source_refs. Which record answers which candidate,
# and whether a contradiction is an Amend or a Supersede, is the user's call
# and stays in SKILL.md; this script only types what was already decided.
# Done by hand, a wrong basename or a duplicate source_refs entry passed the
# lint (#417).
#
# A line is edited only when it still opens with its flag: after optional
# indentation and a list marker, `[memory candidate: …]`, `[journal
# candidate: …]` or `[contradicts accepted: …]`, outside every HTML comment and
# above `## Raw Content`, with no `| dismissed:` suffix. A flag mentioned
# mid-line, or quoted in a comment, is prose about a candidate, and a line
# already rewritten to `[[…|memory]]` is done.
#
# Each file changes in exactly one line, plus the note's
# unpromoted_candidates line, which drops by one because the lint recounts it
# from the body and would otherwise fail the note after every call. This never
# goes through yq, for the reason stamp-confirmed.sh gives: reserializing
# reshapes quoting and flow style the author chose and turns a one-field change
# into a diff over the whole block.
#
# Every refusal runs before the first write, so a refusal writes nothing. Exit
# 0 written, 1 refused with one stderr line per problem (new-record.sh's phase
# 5 convention), 2 usage. A write that still fails after those checks also
# exits 1. Each file is replaced through a temp file and mv, never written in
# place, because a redirect truncates before it writes: a failed write into the
# destination, or a failed restore the same way, loses the old bytes under a
# size limit or a full disk. A record edit must not outlive a candidate that
# stayed open, so a failed note write puts the record back.
#
# The only bash here is 3.2.57, Apple's: no associative arrays, no mapfile, no
# ${x,,}.
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
usage: crystallize-line.sh <scope-root> --note <note-path> --line <n> --record <record-path>
         [--update] [--amend | --supersedes <old-label>]

  --note        the groomed note holding the approved candidate line
  --line        1-based line number of that candidate in the note
  --record      the record (or journal entry) that answers it. Note and
                record paths are absolute, or relative to <scope-root>.
  --update      also append the note's id to the record's source_refs
  --amend       a [contradicts accepted: ...] line resolved as Amend
  --supersedes  a [contradicts accepted: ...] line resolved as Supersede;
                --record is the new record, <old-label> names the old one
USAGE
}

fail_usage() {
  echo "$1" >&2
  exit 2
}

problems=0
refuse() {
  echo "$1" >&2
  problems=$((problems + 1))
}

stop_if_refused() {
  [[ $problems -eq 0 ]] || exit 1
}

resolve_path() {
  case "$2" in
    /*) printf '%s\n' "$2" ;;
    *) printf '%s\n' "$1/$2" ;;
  esac
}

# Line number and value of a frontmatter key, tab-separated; nothing if absent.
frontmatter_key() {
  awk -v key="$2" '
    { sub(/\r$/, "") }
    NR == 1 { if ($0 == "---") next; else exit }
    $0 == "---" { exit }
    index($0, key ":") == 1 { v = substr($0, length(key) + 2); sub(/^[[:space:]]+/, "", v); print NR "\t" v; exit }
  ' "$1"
}

# Exit 0 when line n is one lint-scope.sh's extract_body would hand its token
# scan. Mirrors that function rule for rule, so the two can't disagree about
# what counts as the body.
in_body() {
  awk -v n="$2" '
    { sub(/\r$/, "") }
    f && /^## Raw Content/ { exit }
    f && /<!--/ { in_comment = 1 }
    f && in_comment { if (/-->/) in_comment = 0; next }
    f && NR == n { found = 1; exit }
    /^---$/ { c++; if (c == 2) f = 1 }
    END { exit (found ? 0 : 1) }
  ' "$1"
}

unquote() {
  local v="$1"
  v="${v#"${v%%[![:space:]]*}"}"
  v="${v%"${v##*[![:space:]]}"}"
  v="${v#[\"\']}"
  v="${v%[\"\']}"
  printf '%s' "$v"
}

case "${1:-}" in
  -h | --help)
    usage
    exit 0
    ;;
  "" | -*)
    usage
    exit 2
    ;;
esac
scope="${1%/}"
shift
note="" line_no="" record="" update=0 amend=0 supersedes="" supersedes_set=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --update) update=1; shift; continue ;;
    --amend) amend=1; shift; continue ;;
  esac
  [[ $# -ge 2 ]] || fail_usage "$1 needs a value"
  case "$1" in
    --note) note="$2" ;;
    --line) line_no="$2" ;;
    --record) record="$2" ;;
    --supersedes) supersedes="$2"; supersedes_set=1 ;;
    *) fail_usage "unknown argument: $1" ;;
  esac
  shift 2
done

[[ -d "$scope" ]] || fail_usage "not a directory: $scope"
[[ -n "$note" ]] || fail_usage "--note is required"
[[ -n "$line_no" ]] || fail_usage "--line is required"
[[ -n "$record" ]] || fail_usage "--record is required"
[[ "$line_no" =~ ^[1-9][0-9]*$ ]] || fail_usage "--line must be a positive integer: $line_no"
[[ $amend -eq 0 || $supersedes_set -eq 0 ]] || fail_usage "--amend and --supersedes are exclusive"
if [[ $supersedes_set -eq 1 ]]; then
  # The label lands inside [[…|…]], where either character ends the link early.
  case "$supersedes" in
    "" | *']'* | *'|'*) fail_usage "--supersedes needs a label with no ] or |" ;;
  esac
fi

note_full="$(resolve_path "$scope" "$note")"
rec_full="$(resolve_path "$scope" "$record")"
[[ -f "$note_full" ]] || refuse "$note: note not found"
[[ -f "$rec_full" ]] || refuse "$record: record not found"
stop_if_refused

rec_base="${rec_full##*/}"
rec_base="${rec_base%.md}"
rec_id="$(frontmatter_key "$rec_full" id | cut -f2-)"
rec_id="$(unquote "$rec_id")"

text="$(sed -n "${line_no}p" "$note_full")"
in_body "$note_full" "$line_no" ||
  refuse "$note:$line_no: not a body line (frontmatter, an HTML comment, Raw Content, or past the end)"
stop_if_refused

re_split='^([[:space:]]*([-*] |[0-9]+\. )?)(\[.*)$'
re_scope='^\[memory candidate: (project|client)\](.*)$'
re_update='^\[memory candidate: update existing \[\[([^]|]+)(\|[^]]*)?\]\]\](.*)$'
re_journal='^\[journal candidate: ([^]]*)\](.*)$'
re_contra='^\[contradicts accepted: \[\[([^]|]+)(\|[^]]*)?\]\]\](.*)$'

kind="" lead="" target="" new=""
if [[ "$text" == *'| dismissed:'* ]]; then
  refuse "$note:$line_no: dismissed, which settles the flag"
elif [[ "$text" =~ $re_split ]]; then
  lead="${BASH_REMATCH[1]}"
  rest="${BASH_REMATCH[3]}"
  if [[ "$rest" =~ $re_scope ]]; then
    kind=scope
    new="[[$rec_base|memory]]${BASH_REMATCH[2]}"
  elif [[ "$rest" =~ $re_update ]]; then
    kind=update target="${BASH_REMATCH[1]}"
    new="[[$rec_base|memory — updated]]${BASH_REMATCH[3]}"
  elif [[ "$rest" =~ $re_journal ]]; then
    kind=journal
    pattern="${BASH_REMATCH[1]}" tail="${BASH_REMATCH[2]}"
    # macOS realpath has no --relative-to; find-candidates.sh already needs python3.
    rel="$(python3 -c 'import os, sys; print(os.path.relpath(sys.argv[1], os.path.dirname(sys.argv[2])))' "$rec_full" "$note_full")"
    new="[[${rel%.md}|journal]] $pattern$tail"
  elif [[ "$rest" =~ $re_contra ]]; then
    kind=contra target="${BASH_REMATCH[1]}"
    tail="${BASH_REMATCH[3]}"
    if [[ $supersedes_set -eq 1 ]]; then
      new="[[$rec_base|memory — supersedes $supersedes]]$tail"
    elif [[ $amend -eq 1 ]]; then
      new="[[$rec_base|memory — updated]]$tail"
    else
      refuse "$note:$line_no: a contradiction needs --amend or --supersedes, the user's call"
    fi
  fi
fi
[[ -n "$kind" || $problems -gt 0 ]] || refuse "$note:$line_no: no unresolved candidate flag opens the line"

if [[ -n "$kind" && "$kind" != contra ]] && [[ $amend -eq 1 || $supersedes_set -eq 1 ]]; then
  refuse "$note:$line_no: --amend and --supersedes apply only to a [contradicts accepted: ...] line"
fi

# The flag already names its record, so a --record that disagrees is the
# wrong-link slip this script exists to stop. Supersede is exempt: its flag
# names the old record and --record is the new one.
if [[ "$kind" == update || ("$kind" == contra && $amend -eq 1) ]]; then
  case "$target" in
    "$rec_base" | "$rec_base.md") ;;
    *) [[ -n "$rec_id" && "$target" == "$rec_id" ]] ||
      refuse "$note:$line_no: the flag names [[$target]], not $record" ;;
  esac
fi
# Supersede's flag names the old record; a --record that is that same record
# would link the new line back at the one being replaced, and the lint passes it.
if [[ "$kind" == contra && $supersedes_set -eq 1 ]]; then
  case "$target" in
    "$rec_base" | "$rec_base.md") refuse "$note:$line_no: --record is the record the flag supersedes, [[$target]]" ;;
    *) [[ -z "$rec_id" || "$target" != "$rec_id" ]] ||
      refuse "$note:$line_no: --record is the record the flag supersedes, [[$target]]" ;;
  esac
fi
# A journal entry's source_refs are <scope-path>::<note-id> compounds, and
# --update appends the bare note id.
[[ "$kind" == journal && $update -eq 1 ]] &&
  refuse "$note:$line_no: --update does not apply to a journal entry, whose source_refs are compound"
stop_if_refused

refs_line="" refs_new=""
if [[ $update -eq 1 ]]; then
  note_id="$(unquote "$(frontmatter_key "$note_full" id | cut -f2-)")"
  [[ -n "$note_id" ]] || refuse "$note: no id: in its frontmatter"
  refs="$(frontmatter_key "$rec_full" source_refs)"
  re_refs='^(\[)(.*)(\][[:space:]]*)$'
  if [[ -z "$refs" ]]; then
    refuse "$record: no source_refs: in its frontmatter"
  elif [[ "${refs#*$'\t'}" =~ $re_refs ]]; then
    open="${BASH_REMATCH[1]}" inner="${BASH_REMATCH[2]}" close="${BASH_REMATCH[3]}"
    listed=0
    IFS=, read -r -a items <<<"$inner"
    for item in ${items[@]+"${items[@]}"}; do
      [[ "$(unquote "$item")" == "$note_id" ]] && listed=1
    done
    if [[ $listed -eq 1 ]]; then
      echo "source_refs: $record already lists $note_id"
    else
      refs_line="${refs%%$'\t'*}"
      if [[ -z "$(unquote "$inner")" ]]; then
        refs_new="source_refs: $open$note_id$close"
      else
        refs_new="source_refs: $open$inner, $note_id$close"
      fi
    fi
  else
    refuse "$record: source_refs is not an inline [ ... ] list"
  fi
fi
stop_if_refused

# A flag the lint counted is gone, so its count goes with it. A note with no
# positive count was already off before this call and is left for the lint.
count_line="" count_new=""
count="$(frontmatter_key "$note_full" unpromoted_candidates)"
if [[ -n "$count" && "${count#*$'\t'}" =~ ^([0-9]+)[[:space:]]*$ && "${BASH_REMATCH[1]}" -gt 0 ]]; then
  count_line="${count%%$'\t'*}"
  count_new="unpromoted_candidates: $((BASH_REMATCH[1] - 1))"
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/i2m-crystallize.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# ENVIRON, not -v: awk -v expands backslash escapes, and a claim may hold one.
replace_lines() { # <file> <n1> <n2>, texts in L1 and L2
  awk -v a="$2" -v b="$3" '
    NR == a { print ENVIRON["L1"]; next }
    NR == b { print ENVIRON["L2"]; next }
    { print }
  ' "$1"
}

# <dst> <new>: a redirect into <dst> truncates it before writing, so the new
# bytes land in a sibling temp first; cp -p keeps the mode, and mv is a rename
# within one directory, so <dst> holds either its old bytes or the new ones.
replace_file() {
  local tmp
  tmp="$(mktemp "$(dirname "$1")/.crystallize.XXXXXX")" || return 1
  if cp -p "$1" "$tmp" && cat "$2" >"$tmp" && mv -f "$tmp" "$1"; then
    return 0
  fi
  rm -f "$tmp"
  return 1
}

# Check both destinations before the first write: a read-only note found after
# the record changed would leave source_refs edited and the candidate open. A
# symlink is refused because mv would swap the link for a plain file.
check_dest() { # <label> <path>
  [[ -L "$2" ]] && refuse "$1: is a symlink; pass its target"
  [[ -w "$2" ]] || refuse "$1: not writable"
  [[ -w "$(dirname "$2")" ]] || refuse "$1: its directory is not writable"
}
check_dest "$note" "$note_full"
[[ -z "$refs_line" ]] || check_dest "$record" "$rec_full"
stop_if_refused

# Stage every output before either destination changes: a staging write that
# fails under set -e exits past the rollback, and the trap deletes rec.orig.
if [[ -n "$refs_line" ]]; then
  cp "$rec_full" "$work/rec.orig"
  L1="$refs_new" L2="" replace_lines "$rec_full" "$refs_line" 0 >"$work/rec"
fi
L1="$lead$new" L2="$count_new" replace_lines "$note_full" "$line_no" "${count_line:-0}" >"$work/note"
if [[ -n "$refs_line" ]]; then
  replace_file "$rec_full" "$work/rec" || {
    echo "$record: write failed; left unchanged" >&2
    exit 1
  }
  echo "source_refs: added $note_id to $record"
fi
if ! replace_file "$note_full" "$work/note"; then
  restored="$record restored"
  if [[ -n "$refs_line" ]]; then
    replace_file "$rec_full" "$work/rec.orig" ||
      restored="$record NOT restored: remove $note_id from its source_refs"
    echo "$note: write failed and left unchanged; $restored" >&2
  else
    echo "$note: write failed; left unchanged" >&2
  fi
  exit 1
fi
echo "rewrote: $note:$line_no"
