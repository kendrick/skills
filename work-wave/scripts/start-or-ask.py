#!/usr/bin/env python3
"""Decide whether work-wave's Step 3 asks "Go?", starts, or restarts the wave.

    start-or-ask.py --wave-dir WAVE_DIR --lane issue-N=given|planned|weak:PATH
                    [--lane ...] [--dry-run]

--lane  one per issue in the wave, held lanes included, with how this
        invocation found its plan. given: the arguments, docs/plans/, or a link
        in the issue. planned and weak: find-plan.py's words.

Prints one line:

  start                       every plan is settled and no choice is open
  ask: <reason>[; ...]        somebody has to answer first
  restart: <reason>[; ...]    a plan changed after the wave read it, so the
                              footprints and couplings describe another plan

WAVE_DIR/plans/issue-N.md is the wave's copy of the file Step 1 proved lane N
on: the plan.md of the lane's own work-issue run where one had started, else
the lane's plan. A lane with a run restarts the wave when the run's plan.md is
not the wave's copy, and asks when the lane's plan is not the run's plan.md. A
lane with no run restarts it when the lane's plan is not the wave's copy.

A pair counts as an open choice while its Answer cell reads `unclear`, in any
case, even once its Resolution is settled. A wave interrupted between the two
would otherwise resume as one with nothing left to ask.

Exit 0 on any answer, 3 on a usage error, a file it cannot read, --lane flags
that don't match the wave's lanes, or a coupling.md with fewer rows than the
wave has pairs of lanes. Stdlib only.
"""
import argparse
import importlib.util
import re
import sys
from pathlib import Path

_spec = importlib.util.spec_from_file_location("wave_state", Path(__file__).with_name("wave-state.py"))
ws = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ws)

# Vendored verbatim from work-issue/scripts/start-or-ask.py. Upstream is
# authoritative: fix a bug there first, then re-copy. Vendored 2026-12-30.
# ---------------------------------------------------------------------------
# The line work-issue's Plan block writes. Stricter than find-plan.py's reading of
# it, because a miss here only asks.
ISSUE_LINE = re.compile(rb"^Issue:\s*\S+/\S+#[1-9][0-9]*\s*$", re.M)
# ---------------------------------------------------------------------------
# end vendored

LANE = re.compile(r"issue-([1-9][0-9]*)=(given|planned|weak):(.+)")


def fail(message):
    sys.stderr.write(f"start-or-ask: {message}\n")
    sys.exit(3)


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse defaults to 2; the repo's validators use 3 for usage errors.
        self.print_usage(sys.stderr)
        fail(message)


def read(path):
    try:
        return Path(path).read_bytes()
    except OSError as err:
        fail(f"{path}: {err.strerror}")


def same_plan(text, copy):
    """Whether copy is text, with nothing after it but an optional `## Waves` table."""
    # divvy-up appends that table to a run's plan.md, so a longer copy can still
    # be the same plan.
    body = text.rstrip()
    # Vendored verbatim from work-issue/scripts/start-or-ask.py. Upstream is
    # authoritative: fix a bug there first, then re-copy. Vendored 2026-12-30.
    # -----------------------------------------------------------------------
    if not (copy.startswith(body) and re.match(rb"\s*(?:## Waves\s(?!.*^## )|\Z)", copy[len(body):], re.S | re.M)):
    # -----------------------------------------------------------------------
    # end vendored
        return False
    return True


def rows(wave_dir, name, header):
    try:
        return ws.table_rows(read(wave_dir / name).decode("utf-8", "replace"), header, name)
    except ws.Unknown as err:
        fail(err)


def main():
    ap = _Parser(prog="start-or-ask.py", allow_abbrev=False)
    ap.add_argument("--wave-dir", required=True)
    ap.add_argument("--lane", action="append", required=True)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    wave_dir = Path(args.wave_dir).absolute()
    named = ws.WAVE_NAME.fullmatch(wave_dir.name)
    if not named:
        fail(f"--wave-dir {args.wave_dir}: the directory name must be wave-<N>[-<N>...]")
    lanes = {}
    for spec in args.lane:
        m = LANE.fullmatch(spec)
        if not m or int(m[1]) in lanes:
            fail(f"--lane {spec!r} is a repeat, or not issue-N=given|planned|weak:PATH")
        lanes[int(m[1])] = (m[2], m[3])
    if sorted(lanes) != sorted(int(n) for n in named[1].split("-")):
        fail(f"--lane names {sorted(lanes)}, and the wave is {wave_dir.name}")

    restart, ask = [], []
    for n, (found, path) in sorted(lanes.items()):
        text, proved = read(path), read(wave_dir / "plans" / f"issue-{n}.md")
        started = wave_dir.parent.parent / "work-issue" / f"issue-{n}" / "plan.md"
        if started.is_file():
            # The run builds its own copy. A run that began after the wave read its
            # plans may have copied an edited one, which the proof never covered.
            copy = read(started)
            if not same_plan(proved, copy):
                restart.append(f"{started} is not the plan the wave read for issue-{n}")
            if not same_plan(text, copy):
                ask.append(f"{path} changed after issue-{n}'s run copied it, and that run builds the copy")
        elif proved != text:
            restart.append(f"{path} is not the plan the wave read for issue-{n}")
        if found == "weak":
            ask.append(f"issue-{n}'s plan is a weak match, so check that {path} is this repository's")
        # Plan mode saves drafts nobody approved into the directory that
        # `planned` is found in, and work-issue asks about these too.
        elif found == "planned" and not ISSUE_LINE.search(re.split(rb"(?m)^##\s", text)[0]):
            ask.append(f"{path} has no `Issue:` line, so it may be a draft nobody approved")
    couplings = rows(wave_dir, "coupling.md", ["Pair", "Answer", "Evidence", "Resolution"])
    pairs = len(lanes) * (len(lanes) - 1) // 2
    if len(couplings) < pairs:
        fail(f"coupling.md answers {len(couplings)} of {pairs} lane pairs")
    for cells in couplings:
        if ws.bare(cells[1]).lower().startswith("unclear") or ws.bare(cells[-1]).startswith("ask"):
            ask.append(f"the coupling of {ws.bare(cells[0])} is the user's call")
    for cells in rows(wave_dir, "order.md", ["Order", "Lane", "After", "Why"]):
        if ws.bare(cells[0]) == "held":
            ask.append(f"{ws.bare(cells[1])} is held")
    if args.dry_run:
        ask.append("--dry-run shows the question and starts nothing")
    if restart:
        print(f"restart: {'; '.join(restart)}")
    else:
        print(f"ask: {'; '.join(ask)}" if ask else "start")


if __name__ == "__main__":
    main()
