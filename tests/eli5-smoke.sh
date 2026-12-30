#!/usr/bin/env bash
# Pin eli5's invocation mode, its triggers, and the rules that tell a file from
# text. No script backs any of them, so a dropped sentence changes behavior and
# nothing else goes red.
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

# Guards against a migration regressing. The trailing `return 0` matters: under
# `set -e`, a function ending on a failed grep aborts the script.
refute_text() {
  local file="$1"
  local text="$2"
  grep -Fq -- "$text" "$file" && {
    echo "unexpected text in $file: $text" >&2
    exit 1
  }
  return 0
}

skill=eli5/SKILL.md
ledger=_maintenance/eli5/RATIONALE.md
require_file "$skill"
require_file eli5/README.md
require_file "$ledger"

# work-issue and work-wave can only reach a skill whose description survives.
refute_text "$skill" "disable-model-invocation: true"
description="$(sed -n 's/^description: //p' "$skill")"
for trigger in "asks for it in plainer words" "plain-language summary of a file" "Never for restating your own messages unasked"; do
  grep -Fq -- "$trigger" <<<"$description" || { echo "eli5 description lost its trigger: $trigger" >&2; exit 1; }
done

# A sentence that mentions a file is still about the last message.
require_text "$skill" "The whole argument is the path of an existing file"
require_text "$skill" "/eli5 the part about README.md"
# Restating the last message on a typo would pass for an answer.
require_text "$skill" "eli5: no file at <path>"
require_text "$skill" "eli5: no file at <path>\` and stop"
require_text "$skill" "Never fall back to the last message"
require_text "$skill" "it has no spaces, and it contains \`/\` or ends in \`.md\`"
# A caller pastes the result straight into its own message.
require_text "$skill" "Return only the summary"

require_text "$ledger" "| 1 | \`eli5\` is model-invocable"
require_text "$ledger" "| 2 | The argument is a file only when the whole argument is an existing path"
for doc in eli5/README.md README.md; do
  refute_text "$doc" "fires when you type it"
  refute_text "$doc" "fires only when you type it"
done
# The file test stays prose; a script is a cut the ledger records.
[[ ! -e eli5/scripts ]] || { echo "unexpected path: eli5/scripts" >&2; exit 1; }

echo "eli5 smoke: OK"
