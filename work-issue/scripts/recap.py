#!/usr/bin/env python3
"""Print the fixed parts of the recap for a plan work-issue drafted.

    recap.py --draft RUN_DIR/draft-plan.md --save-to PATH --branch BRANCH
             --default DEFAULT [--no-publish]

Prints the draft's path, where a yes saves it, the choices the planner made,
the ones it left to the user, and what a yes grants. The choices are the bodies
of the draft's `## Settled Choices` and `## Choices to Confirm` sections, word
for word, so a rerun after an interruption shows the same ones.

Exit 0 with the text, 1 when a section is missing or empty (one line per
problem on stderr, for the planner), 3 on a usage error or an unreadable draft.
"""
import argparse
import re
import sys

SETTLED, CONFIRM = "Settled Choices", "Choices to Confirm"


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse defaults to 2; the repo's validators use 3 for usage errors.
        self.print_usage(sys.stderr)
        sys.stderr.write(f"{self.prog}: error: {message}\n")
        sys.exit(3)


def section(text, heading):
    body, inside, fence, width = [], False, None, 0
    for line in text.splitlines():
        flat = line.expandtabs(4)
        # A list item that ends takes its unclosed fence with it.
        if fence and flat.strip() and len(flat) - len(flat.lstrip()) < width:
            fence = None
        # Backticks after a backtick run make it inline code, not a fence.
        mark = re.match(r"(\s*(?:(?:[-*+]|\d+[.)]) {1,4})*)(`{3,}(?!.*`)|~{3,})(.*)", flat)
        if mark and not fence:
            fence, width = mark[2], len(mark[1]) if mark[1].strip() else 0
        elif mark and not mark[1].strip() and mark[2].startswith(fence) and not mark[3].strip():
            fence = None
        elif not fence and re.match(r"#{1,2} ", line):
            inside = line.rstrip() == f"## {heading}"
            continue
        if inside:
            body.append(line)
    return "\n".join(body).strip()


def main():
    ap = _Parser(prog="recap.py", allow_abbrev=False)
    ap.add_argument("--draft", required=True)
    ap.add_argument("--save-to", required=True)
    ap.add_argument("--branch", required=True)
    ap.add_argument("--default", required=True)
    ap.add_argument("--no-publish", action="store_true")
    args = ap.parse_args()
    if args.branch == args.default:
        ap.error(f"--branch is the default branch: {args.default}")
    try:
        with open(args.draft, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    except OSError as err:
        sys.stderr.write(f"recap: {args.draft}: {err.strerror}\n")
        sys.exit(3)

    bodies = {h: section(text, h) for h in (SETTLED, CONFIRM)}
    missing = [h for h, body in bodies.items() if not body]
    for h in missing:
        sys.stderr.write(f"recap: {args.draft} needs a `## {h}` section; write `None.` where there are none\n")
    if missing:
        sys.exit(1)

    grant = "save the plan, execute, and commit each passing wave"
    if not args.no_publish:
        grant = (
            f"save the plan, execute, commit each passing wave, push `{args.branch}` to origin, "
            f"open a PR against `{args.default}`, and push repair commits, without asking again. "
            f"Never `{args.default}`"
        )
    print(
        f"Plan: `{args.draft}` (planned this run), saved to `{args.save_to}` on yes.\n\n"
        f"Choices the planner made:\n\n{bodies[SETTLED]}\n\n"
        f"Choices to confirm, where a yes takes the default:\n\n{bodies[CONFIRM]}\n\n"
        f"On yes: {grant}."
    )


if __name__ == "__main__":
    main()
