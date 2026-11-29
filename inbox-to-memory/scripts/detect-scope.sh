#!/usr/bin/env bash
# detect-scope.sh [<start-dir>] — phase 1 in one call: walk up from <start-dir>
# (default: the cwd) to the nearest opted-in directory and print
#
#   root: <physical path>
#   tier: project|client|journal
#   mode: lightweight|canonical|unknown
#
# Exit 0 on a hit. Exit 1 with empty stdout when nothing from the start up to /
# is opted in; the caller then asks whether to scaffold. Exit 2 on a usage error
# or a start that isn't a directory. Read-only: it never creates anything.
#
# A directory is the scope root exactly when it is the nearest ancestor-or-self
# that holds _memory/ or entries/ AND holds _inbox/ or notes/_inbox/. The marker
# sits at the directory itself. The queue sits there or at notes/_inbox/ (client
# and project scaffolds use notes/; only the journal scaffold puts it at the
# root). Those two spots only: a queue any deeper belongs to a nested scope, and
# a client root that claimed it would act on its own projects' inputs.
# The condition below is copied from lint-scope.sh, which is authoritative; the
# smoke suite fails when the two copies differ.
#
# tier: entries/ means journal (checked first, so a root with both markers is a
# journal). Otherwise project when the root's parent directory is named
# pursuits or projects, else client. normalize-entities.sh draws the same line.
#
# mode: the first `**Memory mode:** lightweight|canonical` in <root>/CLAUDE.md,
# the pattern new-record.sh falls back to. It does not read memory-bank.yaml,
# which new-record.sh lets win when one exists, so a scope whose bank and
# CLAUDE.md disagree reports CLAUDE.md's mode here while new-record.sh files by
# the bank's. A missing file, a missing line, or an unfilled {{MEMORY_MODE}}
# placeholder prints unknown, never a guessed default: the wrong mode flags
# candidates against the wrong type set. A journal has no such line, so it
# prints unknown too. Nothing else in CLAUDE.md is read.
#
# root prints physical (pwd -P) so every caller can reproduce the spelling; on
# macOS a /tmp start reports /private/tmp/....
set -euo pipefail

usage() { echo "usage: detect-scope.sh [<start-dir>]" >&2; }

start=""
for arg in "$@"; do
  case "$arg" in
    -*) usage; exit 2 ;;
    *)
      [[ -z "$start" ]] || { usage; exit 2; }
      start="$arg"
      ;;
  esac
done
start="${start:-.}"

if [[ ! -d "$start" ]]; then
  echo "not a directory: $start" >&2
  exit 2
fi

dir="$(cd "$start" && pwd -P)"
while :; do
  if { [[ ! -d "$dir/_inbox" ]] && [[ ! -d "$dir/notes/_inbox" ]]; } ||
     { [[ ! -d "$dir/_memory" ]] && [[ ! -d "$dir/entries" ]]; }; then
    [[ "$dir" != "/" ]] || { echo "no opted-in scope at or above $start" >&2; exit 1; }
    dir="$(dirname "$dir")"
    continue
  fi
  break
done

if [[ -d "$dir/entries" ]]; then
  tier=journal
else
  case "$(basename "$(dirname "$dir")")" in
    pursuits | projects) tier=project ;;
    *) tier=client ;;
  esac
fi

mode="$(grep -oE '\*\*Memory mode:\*\* (lightweight|canonical)' "$dir/CLAUDE.md" 2>/dev/null | head -n 1 | sed 's/.* //' || true)"

printf 'root: %s\ntier: %s\nmode: %s\n' "$dir" "$tier" "${mode:-unknown}"
