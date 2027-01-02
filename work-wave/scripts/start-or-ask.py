#!/usr/bin/env python3
"""Decide whether work-wave's Step 3 asks "Go?", starts, restarts, or stops the wave.

    start-or-ask.py --wave-dir WAVE_DIR --lane issue-N=given|planned|weak|drafted:PATH
                    [--lane ...] [--dry-run]

--lane  one per issue in the wave, held lanes included, with how this
        invocation found its plan. given: the arguments, docs/plans/, or a link
        in the issue. planned and weak: find-plan.py's words. drafted: a plan
        this wave wrote, under WAVE_DIR/drafts/, which nobody has approved yet.

Prints one line:

  start                       every plan is settled and no choice is open
  ask: <reason>[; ...]        somebody has to answer first
  restart: <reason>[; ...]    a plan changed after the wave read it, so the
                              footprints and couplings describe another plan
  stop: <commands>[ — check first: <reason>[; ...]]
                              holding lanes left fewer than two to run, so each
                              issue is its own work-issue run. The reasons are
                              the ask reasons about a plan, kept because a typed
                              path skips work-issue's own check for a weak match
                              or a missing `Issue:` line. That a plan was drafted
                              is left off, since a yes saves it first

A restart outranks a stop, and a stop outranks an ask.

A lane is started when its work-issue run's plan.md exists and either holds a
`## Waves` heading or the branch issue-N exists, locally or on origin. The
repository is the one WAVE_DIR sits in, <COMMON>/work-wave/wave-<WAVE_ID>.

WAVE_DIR/plans/issue-N.md is the wave's copy of the file Step 1 proved lane N
on: the run's plan.md where the lane was started, else the lane's plan. A
started lane restarts the wave when the run's plan.md is not the wave's copy,
and asks when the lane's plan is not the run's plan.md. Any other lane restarts
it when the lane's plan is not the wave's copy.

A pair counts as an open choice while its Answer cell reads `unclear`, in any
case, even once its Resolution is settled. A wave interrupted between the two
would otherwise resume as one with nothing left to ask.

Exit 0 on any answer, 3 on a usage error, a file it cannot read, --lane flags
that don't match the wave's lanes, a branch lookup git could not answer, or a
coupling.md with fewer rows than the wave has pairs of lanes. Stdlib only.
"""
import argparse
import importlib.util
import re
import subprocess
import sys
from pathlib import Path


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), Path(__file__).with_name(f"{name}.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ws = load("wave-state")
trees = load("check-worktrees")

# Vendored verbatim from work-issue/scripts/start-or-ask.py. Upstream is
# authoritative: fix a bug there first, then re-copy. Vendored 2026-12-30.
# ---------------------------------------------------------------------------
# The line work-issue's Plan block writes. Stricter than find-plan.py's reading of
# it, because a miss here only asks.
ISSUE_LINE = re.compile(rb"^Issue:\s*\S+/\S+#[1-9][0-9]*\s*$", re.M)
# ---------------------------------------------------------------------------
# end vendored

# work-issue's has_waves reading, indent included: a stricter match here would
# call a run abandoned that its own work-issue goes on with.
WAVES = re.compile(rb"^[ \t\r\f\v]*## Waves[ \t\r\f\v]*$", re.M)
LANE = re.compile(r"issue-([1-9][0-9]*)=(given|planned|weak|drafted):(.+)")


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


def has_branch(common, branch):
    """Whether the branch exists locally or on origin. Exits 3 where git can't say."""
    for no, args in (
        (1, ("show-ref", "--verify", "--quiet", f"refs/heads/{branch}")),
        (2, ("ls-remote", "--exit-code", "--heads", "origin", branch)),
    ):
        try:
            # --git-dir, because a plain -C would climb to whatever repository
            # encloses a WAVE_DIR that isn't in one.
            done = trees.run_git(common, "--git-dir=.", *args)
        except (OSError, subprocess.TimeoutExpired) as err:
            fail(f"git {' '.join(args)}: {err}")
        if done.returncode == 0:
            return True
        if done.returncode != no:
            fail(trees.git_failure(args, done))
    return False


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
            fail(f"--lane {spec!r} is a repeat, or not issue-N=given|planned|weak|drafted:PATH")
        lanes[int(m[1])] = (m[2], m[3])
    if sorted(lanes) != sorted(int(n) for n in named[1].split("-")):
        fail(f"--lane names {sorted(lanes)}, and the wave is {wave_dir.name}")

    restart, ask = [], []
    for n, (found, path) in sorted(lanes.items()):
        text, proved = read(path), read(wave_dir / "plans" / f"issue-{n}.md")
        common = wave_dir.parent.parent
        run_plan = common / "work-issue" / f"issue-{n}" / "plan.md"
        copy = read(run_plan) if run_plan.is_file() else None
        # With neither a table nor a branch, work-issue moves the run to closed/ and
        # starts over from the lane's plan, so the run's copy is never built.
        if copy is not None and (WAVES.search(copy) or has_branch(common, f"issue-{n}")):
            # A run that began after the wave read its plans may have copied an
            # edited one, which the proof never covered.
            if not same_plan(proved, copy):
                restart.append(f"{run_plan} is not the plan the wave read for issue-{n}")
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
    unchecked = list(ask)
    # Kept off a stop's `check first:` list: Step 3 saves the drafts before it prints the commands.
    ask += [f"issue-{n}'s plan was drafted for this wave, so a yes approves it" for n in sorted(lanes) if lanes[n][0] == "drafted"]
    couplings = rows(wave_dir, "coupling.md", ["Pair", "Answer", "Evidence", "Resolution"])
    pairs = len(lanes) * (len(lanes) - 1) // 2
    if len(couplings) < pairs:
        fail(f"coupling.md answers {len(couplings)} of {pairs} lane pairs")
    for cells in couplings:
        if ws.bare(cells[1]).lower().startswith("unclear") or ws.bare(cells[-1]).startswith("ask"):
            ask.append(f"the coupling of {ws.bare(cells[0])} is the user's call")
    placed, held = [], []
    for cells in rows(wave_dir, "order.md", ["Order", "Lane", "After", "Why"]):
        lane = ws.LANE_CELL.fullmatch(ws.bare(cells[1]))
        if not lane or int(lane[1]) not in lanes:
            fail(f"order.md: lane cell {cells[1]!r} names no lane of the wave")
        n = int(lane[1])
        command = f"work-issue {n} {lanes[n][1]}"
        if ws.bare(cells[0]) == "held":
            ask.append(f"issue-{n} is held: {ws.bare(' | '.join(cells[3:]))}")
            held.append(f"{command} once {ws.bare(cells[2])} merges")
        else:
            placed.append(command)
    if args.dry_run:
        ask.append("--dry-run shows the question and starts nothing")
    if restart:
        print(f"restart: {'; '.join(restart)}")
    elif len(placed) < 2:
        print(f"stop: {'; '.join(placed + held)}{' — check first: ' + '; '.join(unchecked) if unchecked else ''}")
    else:
        print(f"ask: {'; '.join(ask)}" if ask else "start")


if __name__ == "__main__":
    main()
