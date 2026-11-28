#!/usr/bin/env python3
"""Route one build report at Step 5 and write its gate record.

    gate-lane.py classify --report FILE --pr-urls FILE --recheck-exit N [--contract PATH ...]
    gate-lane.py record --wave-dir WAVE_DIR <the same inputs> --recheck-output FILE --merge-test <k|none>

`classify` prints `contract-change: <paths>` (or `none`) and `route: <route>`,
and writes nothing. A `files_changed` entry is a contract change when it
equals a `--contract` path or sits inside one ending in `/`; every
`contract_changed` entry is one. The route is the first of these that matches:
`early-publish` (`pr` non-null, or a non-blank line in --pr-urls), `reprompt`
(a `run_dir`, `worktree`, or `head` that isn't absolute or 40-hex), `recheck-failed`
(--recheck-exit non-zero), else the report's `status`. A null `worktree` or
`head` is valid on a refused or failed report (ledger row 72), as in
handback.py.

`record` writes WAVE_DIR/gate/issue-N.md, N read from the report's `lane`:
the route line, the re-check's exit and output, then the merge-test record
and its `result:` line, or `merge test: none`. A `reprompt` route writes
nothing, because a re-prompt has no record.

Exit codes follow the validator convention: 0 on done, stopped, failed, or
refused (and on any record written), 1 on early-publish, recheck-failed, or
reprompt from `classify`, 3 on usage, an unreadable input, a `status` outside
the four, a `lane` that isn't issue-N, a merge-test record that is missing or
has no `result:` line, or `record` on a reprompt route. Stdlib only.
"""
import argparse
import importlib.util
import json
import os
import re
import sys
import tempfile
from pathlib import Path


def _load(name, filename):
    # Siblings of this script, loaded the way order.py loads wave-state.py, so
    # the path test and the report shape can't drift from the originals.
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


footprints = _load("check_footprints", "check-footprints.py")
handback = _load("handback", "handback.py")

STOPS = {"early-publish", "recheck-failed", "reprompt"}


class Fail(Exception):
    pass


class Parser(argparse.ArgumentParser):
    # argparse exits 2 on bad usage; the repo's validator convention is 3.
    def error(self, message):
        self.print_usage(sys.stderr)
        print(f"{self.prog}: error: {message}", file=sys.stderr)
        sys.exit(3)


def read_text(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError as e:
        raise Fail(f"cannot read {path}: {e}")


def load_report(path):
    try:
        report = json.loads(read_text(path))
    except (ValueError, RecursionError) as e:
        raise Fail(f"{path}: not JSON: {e}")
    if not isinstance(report, dict):
        raise Fail(f"{path}: not a JSON object")
    status = report.get("status")
    if not isinstance(status, str) or status not in handback.STATUSES:
        raise Fail(f"{path}: status {status!r} is not one of {', '.join(sorted(handback.STATUSES))}")
    lane = report.get("lane")
    if not isinstance(lane, str) or not re.fullmatch(r"issue-[1-9][0-9]*", lane):
        raise Fail(f"{path}: lane {lane!r} does not look like issue-N")
    for key in ("files_changed", "contract_changed"):
        v = report.get(key)
        if not isinstance(v, list) or not all(isinstance(i, str) for i in v):
            raise Fail(f"{path}: {key} is not a list of strings")
    return report


def absolute(value):
    return isinstance(value, str) and os.path.isabs(value)


def reprompt(report):
    nullable = report["status"] in handback.NULL_HEAD
    worktree, head = report.get("worktree"), report.get("head")
    if not absolute(report.get("run_dir")):
        return True
    if not (nullable and worktree is None) and not absolute(worktree):
        return True
    return not (nullable and head is None) and not (isinstance(head, str) and handback.SHA.fullmatch(head))


def contract_change(report, contracts):
    hit = set(report["contract_changed"])
    for path in report["files_changed"]:
        for c in contracts:
            if (footprints.path_within(path, c) if c.endswith("/") else path == c):
                hit.add(path)
    return sorted(hit)


def classify(args):
    report = load_report(args.report)
    has_url = any(line.strip() for line in read_text(args.pr_urls).splitlines())
    # An early publish wins over every other route: a pull request opened
    # before the merge test has to stop the wave whatever else the report says
    # (ledger rows 19 and 40).
    if report.get("pr") is not None or has_url:
        route = "early-publish"
    elif reprompt(report):
        route = "reprompt"
    elif args.recheck_exit != 0:
        route = "recheck-failed"
    else:
        route = report["status"]
    changed = contract_change(report, args.contract)
    return report, route, "contract-change: " + (", ".join(changed) if changed else "none")


def merge_test_line(wave_dir, k):
    if k == "none":
        return "merge test: none"
    if not re.fullmatch(r"[0-9]+", k):
        raise Fail(f"--merge-test must be a number or none, got {k}")
    rel = f"merge-test/{k}.md"
    for line in read_text(os.path.join(wave_dir, rel)).splitlines():
        if line.startswith("result:"):
            return f"merge test: {rel}\n{line}"
    raise Fail(f"{rel} has no result: line")


def run(args):
    report, route, change = classify(args)
    if args.cmd == "classify":
        print(change)
        print(f"route: {route}")
        return 1 if route in STOPS else 0
    if route == "reprompt":
        raise Fail(f"{args.report} routes reprompt; a re-prompt writes no gate record")
    text = f"route: {route}\nfootprint re-check: exit {args.recheck_exit}\n"
    output = read_text(args.recheck_output)
    text += output + ("" if output.endswith("\n") or not output else "\n")
    text += merge_test_line(args.wave_dir, args.merge_test) + "\n"
    gate = Path(args.wave_dir, "gate")
    path = gate / f"{report['lane']}.md"
    try:
        gate.mkdir(parents=True, exist_ok=True)
        # Replace in one rename: a torn record that doesn't open on a route
        # line stops the next resume (ledger row 43).
        fd, tmp = tempfile.mkstemp(dir=gate, prefix=".gate-lane-")
        with os.fdopen(fd, "w") as f:
            f.write(text)
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except OSError as e:
        raise Fail(f"cannot write {path}: {e}")
    print(path)
    return 0


def main(argv=None):
    ap = Parser(description="Route a build report and write its gate record.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("classify", "record"):
        p = sub.add_parser(name)
        p.add_argument("--report", required=True)
        p.add_argument("--pr-urls", required=True)
        p.add_argument("--recheck-exit", required=True, type=int)
        p.add_argument("--contract", action="append", default=[])
        if name == "record":
            p.add_argument("--wave-dir", required=True)
            p.add_argument("--recheck-output", required=True)
            p.add_argument("--merge-test", required=True)
    args = ap.parse_args(argv)
    try:
        return run(args)
    except Fail as e:
        print(f"gate-lane: {e}", file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main())
