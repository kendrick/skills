#!/usr/bin/env python3
"""The fixed steps around the plans a wave drafts for its unplanned issues.

    drafts.py where --repo OWNER/NAME --root ROOT --issue N --title TITLE
    drafts.py check DRAFT --repo OWNER/NAME --issue N --criteria ISSUE.md
    drafts.py recap --wave-dir WAVE_DIR --default BRANCH
                    --lane issue-N=given|planned|weak|drafted:PATH [--lane ...]
                    --save issue-N=PATH [--save ...] [--aside PATH ...]
                    [--lane-flags=FLAGS]
    drafts.py save  --wave-dir WAVE_DIR --repo OWNER/NAME
                    --save issue-N=PATH [--save ...]

where  prints the path a yes saves issue N's plan to. The directory is the first
       one WORK_ISSUE_PLAN_DIRS lists, or ~/.claude/plans where that is unset.
check  runs every mechanical check on one draft and prints `OK`. It is the
       planner's {{CHECK}}, and the orchestrator runs it again on each draft.
recap  prints the recap's fixed parts: each issue's plan, the choices a planner
       recorded in its draft, word for word, and the wave's order, held lanes
       with the Evidence behind each hold, couplings to confirm, plans set aside, and what a yes grants.
save   copies WAVE_DIR/drafts/issue-N.md to each path, overwriting nothing, and
       asks find-plan.py to find each copy. All of them are saved or none is. A
       copy an interrupted save left in place counts as saved.

Exit 0 on success, 1 on a refusal or a failed check with one line per problem on
stderr, 3 on a usage error or a file that can't be read or written. Stdlib only.
"""
import argparse
import importlib.util
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), Path(__file__).with_name(f"{name}.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ws = load("wave-state")
order = load("order")
LANE = load("start-or-ask").LANE

# Vendored verbatim from work-issue/scripts/recap.py. Upstream is authoritative:
# fix a bug there first, then re-copy. Vendored 2027-01-01.
# ---------------------------------------------------------------------------
SETTLED, CONFIRM = "Settled Choices", "Choices to Confirm"
# ---------------------------------------------------------------------------
# end vendored

# Vendored verbatim from work-issue/scripts/recap.py. Upstream is authoritative:
# fix a bug there first, then re-copy. Vendored 2027-01-01.
# ---------------------------------------------------------------------------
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
# ---------------------------------------------------------------------------
# end vendored

SAVE = re.compile(r"issue-([1-9][0-9]*)=(/.+)")


def stop(code, *problems):
    for problem in problems:
        sys.stderr.write(f"drafts: {problem}\n")
    sys.exit(code)


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse defaults to 2; the repo's validators use 3 for usage errors.
        self.print_usage(sys.stderr)
        stop(3, message)


def read(path):
    try:
        return Path(path).read_bytes()
    except OSError as err:
        stop(3, f"{path}: {err.strerror}")


def text_of(path):
    return read(path).decode("utf-8", "replace")


def pairs(specs, pattern, flag):
    found = {}
    for spec in specs:
        m = pattern.fullmatch(spec)
        if not m or int(m[1]) in found:
            stop(3, f"{flag} {spec!r} is a repeat, or malformed")
        found[int(m[1])] = m.groups()[1:]
    return found


def sibling(name, *args):
    return subprocess.run([sys.executable, str(Path(__file__).with_name(name)), *args], capture_output=True, text=True)


def where(args):
    dirs = os.environ.get("WORK_ISSUE_PLAN_DIRS")
    first = "~/.claude/plans" if dirs is None else dirs.split(":")[0]
    fix = "set WORK_ISSUE_PLAN_DIRS to a plan directory outside this repository"
    if not first:
        stop(1, f"WORK_ISSUE_PLAN_DIRS names no directory to save a plan in; {fix}")
    plan_dir = Path(first).expanduser().absolute()
    if not plan_dir.is_dir():
        stop(1, f"{plan_dir} is not a directory; {fix}")
    if not os.access(plan_dir, os.W_OK | os.X_OK):
        stop(1, f"{plan_dir} is not writable; {fix}")
    # A plan inside the repo would land in a lane's pull request.
    root = Path(args.root).resolve()
    if root == plan_dir.resolve() or root in plan_dir.resolve().parents:
        stop(1, f"{plan_dir} is inside {root}; {fix}")
    # A title can run to 256 characters, and a file name stops at 255 bytes.
    slug = re.sub(r"[^a-z0-9]+", "-", args.title.lower()).strip("-")[:100].strip("-")
    path = plan_dir / f"{args.repo.replace('/', '-')}-{args.issue}-{slug}.md"
    if os.path.lexists(path):
        stop(1, f"{path} already exists; move it or pass it as the plan of issue {args.issue}")
    print(path)


def check(args):
    text, problems = text_of(args.draft), []
    head = re.split(r"(?m)^##\s", text)[0]
    for line in (f"Issue: {args.repo}#{args.issue}", f"Repo: {args.repo}"):
        if line not in head.splitlines():
            problems.append(f"{args.draft} needs the line `{line}` above its first `##` heading")
    problems += [
        f"{args.draft} needs a `## {h}` section; write `None.` where there are none"
        for h in (SETTLED, CONFIRM) if not section(text, h)
    ]
    for name, flags in (
        ("check-plan.py", (args.draft, "--issue", str(args.issue), "--criteria", args.criteria)),
        ("check-footprints.py", ("--extract", args.draft)),
    ):
        done = sibling(name, *flags)
        if done.returncode not in (0, 1):
            stop(3, f"{name}: {done.stderr.strip()}")
        if done.returncode:
            problems += done.stderr.strip().splitlines()
    if problems:
        stop(1, *problems)
    print("OK")


def recap(args):
    wave_dir = Path(args.wave_dir).absolute()
    lanes, saves = pairs(args.lane, LANE, "--lane"), pairs(args.save, SAVE, "--save")
    drafted = sorted(n for n, (found, _) in lanes.items() if found == "drafted")
    if sorted(saves) != drafted:
        stop(3, f"--save names {sorted(saves)}, and the drafted lanes are {drafted}")
    out = []
    for n, (found, path) in sorted(lanes.items()):
        if found != "drafted":
            out.append(f"## Issue {n}\n\nPlan: `{path}` ({found}).")
            continue
        text = text_of(path)
        bodies = [section(text, h) for h in (SETTLED, CONFIRM)]
        if not all(bodies):
            stop(1, f"{path} lacks a choices section; run drafts.py check on it")
        out.append(
            f"## Issue {n}\n\nPlan: `{path}` (drafted this run), saved to `{saves[n][0]}` on yes.\n\n"
            f"Choices the planner made:\n\n{bodies[0]}\n\n"
            f"Choices to confirm, where a yes takes the default:\n\n{bodies[1]}"
        )
    placed, held, ask, evidence = [], [], [], {}
    try:
        coupling = ["Pair", "Answer", "Evidence", "Resolution"]
        for cells in ws.table_rows(text_of(wave_dir / "coupling.md"), coupling, "coupling.md"):
            pair, why, resolution = ws.bare(cells[0]), " | ".join(cells[2:-1]), ws.bare(cells[-1])
            waits = order.ORDER.match(resolution) or order.HOLD.match(resolution)
            if waits:
                evidence.setdefault(f"issue-{waits[1]}", []).append(f"\n  - Evidence for {pair}: {why}")
            if ws.bare(cells[1]).lower().startswith("unclear"):
                ask.append(f"- {pair}: {why} Default: {resolution}.")
        for cells in ws.table_rows(text_of(wave_dir / "order.md"), ["Order", "Lane", "After", "Why"], "order.md"):
            lane, after = ws.bare(cells[1]), ws.bare(cells[2])
            if ws.bare(cells[0]) == "held":
                held.append(f"- {lane}, until {after} merges. {ws.bare(' | '.join(cells[3:]))}" + "".join(evidence.get(lane, [])))
            else:
                placed.append(lane + ("" if after == "—" else f" (after {after})"))
    except ws.Unknown as err:
        stop(3, str(err))
    wave = [f"Merge order: {', '.join(placed) or 'none'}."]
    for label, rows in (
        ("Held, out of this wave:", held),
        ("Couplings to confirm, where a yes takes the default:", ask),
        ("Set aside, each citing no issue. Run these after the wave merges:", [f"- `divvy-up {p}`" for p in args.aside]),
    ):
        if rows:
            wave.append(label + "\n\n" + "\n".join(rows))
    grant = "save each drafted plan to its path above"
    if len(placed) < 2:
        grant += ", and start nothing. Fewer than two lanes are left, so there is no wave to run"
    else:
        grant += (
            f". Each lane in the merge order runs `work-issue N <plan> --isolate --no-publish{args.lane_flags}` "
            "unattended through its red-team, then, once the merge test is green, runs again without `--no-publish` "
            f"to push `issue-N` and open a pull request against `{args.default}`, without asking again. "
            f"Never `{args.default}`"
        )
    wave.append(f"On yes: {grant}.")
    print("\n\n".join(out + ["## The Wave"] + wave))


def save(args):
    drafts = Path(args.wave_dir).absolute() / "drafts"
    plans = {Path(path): (n, read(drafts / f"issue-{n}.md")) for n, (path,) in sorted(pairs(args.save, SAVE, "--save").items())}
    taken = [f"{path} already exists and is not issue {n}'s draft; move it, and nothing was saved"
             for path, (n, text) in plans.items() if os.path.lexists(path) and read(path) != text]
    if taken:
        stop(1, *taken)
    made = []

    def undo(code, *problems):
        for path in made:
            path.unlink(missing_ok=True)
        stop(code, *problems)

    for path, (n, text) in plans.items():
        if os.path.lexists(path):
            continue
        # A link lands whole or not at all, and refuses a path that exists. Its
        # source sits in a new private directory, because a write to a name
        # somebody can guess follows a symlink left there and overwrites its target.
        try:
            with tempfile.TemporaryDirectory(prefix=".drafts-", dir=path.parent) as tmp:
                part = Path(tmp) / "plan"
                part.write_bytes(text)
                os.link(part, path)
                made.append(path)
        except OSError as err:
            undo(3, f"{path}: {err.strerror}; nothing was saved")
    for path, (n, _) in plans.items():
        done = sibling("find-plan.py", "--repo", args.repo, "--issue", str(n))
        word, _, found = done.stdout.strip().partition(" ")
        if done.returncode or word != "planned" or not os.path.samefile(found, path):
            undo(1, f"find-plan.py should find {path} for issue {n}, and printed: {(done.stdout + done.stderr).strip()}; nothing was saved")
    for path, (n, _) in plans.items():
        print(f"issue-{n} {path}")


def main():
    ap = _Parser(prog="drafts.py", allow_abbrev=False)
    sub = ap.add_subparsers(dest="command", required=True)
    for run, flags in (
        (where, ("--repo", "--root", "--title")),
        (check, ("--repo", "--criteria")),
        (recap, ("--wave-dir", "--default")),
        (save, ("--wave-dir", "--repo")),
    ):
        p = sub.add_parser(run.__name__, allow_abbrev=False)
        for flag in flags:
            p.add_argument(flag, required=True)
        if run in (where, check):
            p.add_argument("--issue", type=int, required=True)
        else:
            p.add_argument("--save", action="append", required=True)
        if run is check:
            p.add_argument("draft")
        if run is recap:
            p.add_argument("--lane", action="append", required=True)
            p.add_argument("--aside", action="append", default=[])
            p.add_argument("--lane-flags", default="")
        p.set_defaults(run=run)
    args = ap.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
