#!/usr/bin/env python3
"""Decide whether work-issue's Step 0 asks "Go?" or starts the run.

    start-or-ask.py --started-by user|model|grant
                    --plan given|planned|weak|drafted|conversation
                    --isolation settled|ask
                    [--plan-file PATH --copy RUN_DIR/plan.md] [--dry-run]

--started-by  user: the user's own message is the skill command.
              model: anything else that carries no answered confirmation.
              grant: a caller's brief carries an answered confirmation.
--plan        given: routes 1 to 3, where somebody pointed at the plan.
              planned and weak: find-plan.py's words, from route 4.
              drafted: the Plan block wrote it in this run.
              conversation: route 5.
--plan-file   the original file PLAN resolved to, and --copy the file the run
              builds from. Required with `--plan given` and `--plan planned`.
--dry-run     always asks, and lists the other reasons that hold, even under a
              grant.

Prints one line, `start` or `ask: <reason>[; <reason>...]`.

Exit 0 on either answer, 3 on a usage error or a file it cannot read.
"""
import argparse
import os
import re
import sys


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse defaults to 2; the repo's validators use 3 for usage errors.
        self.print_usage(sys.stderr)
        sys.stderr.write(f"{self.prog}: error: {message}\n")
        sys.exit(3)


# The line work-issue's Plan block writes. Stricter than find-plan.py's reading of
# it, because a miss here only asks.
ISSUE_LINE = re.compile(rb"^Issue:\s*\S+/\S+#[1-9][0-9]*\s*$", re.M)

PLAN_REASONS = {
    "weak": "the plan is a weak match, so check that it is this repository's",
    "drafted": "this run drafted the plan",
    "conversation": "the plan is only in the conversation",
}


def read(path):
    try:
        with open(path, "rb") as handle:
            return handle.read()
    except OSError as err:
        sys.stderr.write(f"start-or-ask: {path}: {err.strerror}\n")
        sys.exit(3)


def main():
    ap = _Parser(prog="start-or-ask.py", allow_abbrev=False)
    ap.add_argument("--started-by", required=True, choices=("user", "model", "grant"))
    ap.add_argument("--plan", required=True, choices=("given", "planned", *PLAN_REASONS))
    ap.add_argument("--isolation", required=True, choices=("settled", "ask"))
    ap.add_argument("--plan-file")
    ap.add_argument("--copy")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    if args.plan not in PLAN_REASONS and not (args.plan_file and args.copy):
        ap.error(f"--plan {args.plan} needs --plan-file and --copy")

    reasons = []
    if args.dry_run:
        # Ahead of the grant: drive.py halts on a dry run with no "Go?".
        reasons.append("--dry-run shows the question and starts nothing")
    # drive.py shows the dry run's message and passes the yes on as a grant, so a
    # reason left out here never reaches the user.
    if args.dry_run or args.started_by != "grant":
        if args.started_by == "model":
            reasons.append("the user did not type the command")
        if args.plan in PLAN_REASONS:
            reasons.append(PLAN_REASONS[args.plan])
        else:
            text = read(args.plan_file)
            # Plan mode saves its draft into a directory route 4 searches, before
            # anybody approves it, and work-issue leaves the header out of a draft.
            if args.plan == "planned" and not ISSUE_LINE.search(re.split(rb"(?m)^##\s", text)[0]):
                reasons.append(f"{args.plan_file} has no plain `Issue: owner/name#N` line, so it may be a draft nobody approved")
            # divvy-up appends a `## Waves` table to the copy, so an unedited plan
            # is the copy's opening with only that table, or nothing, after it.
            # A plan edited or cut short after a dry run is not, and starting
            # would build the old text. A second heading past the table is plan
            # text the source no longer holds.
            body, copy = text.rstrip(), read(args.copy)
            if not (copy.startswith(body) and re.match(rb"\s*(?:## Waves\s(?!.*^## )|\Z)", copy[len(body):], re.S | re.M)):
                reasons.append(
                    f"{args.plan_file} changed after the run copied it to {args.copy}, and a yes builds the copy "
                    f"(to build the edit, say no, move {os.path.dirname(args.copy)} into closed/ beside it, and type the command again)"
                )
        if args.isolation == "ask":
            reasons.append("the isolation choice is open")
    print(f"ask: {'; '.join(reasons)}" if reasons else "start")


if __name__ == "__main__":
    main()
