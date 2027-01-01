#!/usr/bin/env python3
"""Find issue N's plan, or sort work-issue's arguments into issues and plans.

    find-plan.py --repo OWNER/NAME --issue N [--docs DIR]
    find-plan.py --repo OWNER/NAME [--single] --targets TARGET [TARGET ...]

--issue searches the directories WORK_ISSUE_PLAN_DIRS lists, a colon-separated
list. Unset means ~/.claude/plans when that is a directory (where Claude Code's
plan mode saves) and nothing otherwise. The empty string turns the search off.
It prints one line:

  planned <path>   one file is issue N's plan and names only this repository
  weak <path>      one file is issue N's plan, but names no repository, or
                   names this one beside others with no header line to settle it
  unplanned        no such file, or several weak ones (`weak: <path>` on stderr)

--docs DIR searches that one directory instead, for the repository's own
docs/plans. It prints `given <path>`, the last match by name, or `unplanned`,
which a missing DIR also is, since most repositories have none. A file there is
this repository's unless its header line says otherwise.

--targets takes issue numbers, `#N`, issue or pull-request URLs, and plan
paths, and prints one line per piece of work:

  issue <N> [<path>]   pull <N>   no-issue <path>

--single refuses arguments that come to more than one piece of work.

Exit codes follow the validator convention:
  0  the lines above
  1  a refusal, one line per problem on stderr
  3  usage error, a set directory that is not a directory, or an unreadable file

A set-but-missing directory exits 3 instead of reading as "unplanned": a typo in
the variable would otherwise plan an issue that already has a plan.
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


# A bare owner/name can't be the rule: plans cite paths like work-issue/SKILL.md
# that have the same shape. Only a GitHub URL or the cross-repo issue shorthand
# counts as naming a repository.
# Sentence punctuation after the name is skipped in the lookahead, so a URL
# ending a sentence still reads as the repo it names rather than `name.`.
# Markdown emphasis delimiters (`*`, `_`, `~`) get the same pass, so
# `**https://github.com/o/r**` names o/r. An interior `_` stays in the name;
# a trailing one is read as emphasis (see RATIONALE Known Limitations).
URL_REF = re.compile(
    r"github\.com/([A-Za-z0-9-]+)/([A-Za-z0-9._-]+?)(?:\.git)?"
    r"(?=[.,;:*_~]*(?:[/#?\s)\]>\"'`]|$))"
)
# GitHub reserves these first segments for its own pages (screenshots, boards,
# settings), so a URL under one names no repository and must not drop a plan.
RESERVED_OWNERS = frozenset({
    "apps", "codespaces", "collections", "enterprises", "explore", "features",
    "issues", "login", "marketplace", "new", "notifications", "orgs",
    "organizations", "pulls", "search", "settings", "sponsors", "topics",
    "user-attachments", "users",
})
SHORTHAND_REF = re.compile(r"(?<![\w./-])([A-Za-z0-9-]+)/([A-Za-z0-9._-]+)#[0-9]+")
SUPERSEDED = re.compile(r"\.(?:v[0-9]+|pre-amend)\.md$")
# Header lines count only above the first `##`, so a plan that documents this
# format in its body doesn't declare itself another issue's plan.
HEADER = re.compile(
    r"^[>\s]*(?:[-*]\s+)?\**(Issue|Repo):\**\s*`?([A-Za-z0-9-]+/[A-Za-z0-9._-]+)(?:#([1-9][0-9]*))?`?\s*$",
    re.M,
)
ISSUE_URL = re.compile(r"github\.com/([A-Za-z0-9-]+/[A-Za-z0-9._-]+)/issues/([1-9][0-9]*)")
ISSUE_SHORTHAND = re.compile(r"(?<![\w./-])([A-Za-z0-9-]+/[A-Za-z0-9._-]+)#([1-9][0-9]*)\b")
BARE_ISSUE = re.compile(r"(?<![\w/&])#([1-9][0-9]*)\b|\bissues?[ /]([1-9][0-9]*)\b", re.I)
# No letter or digit may touch the number. Plan mode ends its filenames in a hex
# suffix, and `26c9263f` once made a plan for #281 answer issue 26.
NAME_NUMBER = re.compile(r"(?<![0-9A-Za-z])[1-9][0-9]*(?![0-9A-Za-z])")
NAME_DATE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}(?![0-9A-Za-z])")
TARGET_NUMBER = re.compile(r"#?([1-9][0-9]*)")
TARGET_URL = re.compile(
    r"(?:https?://)?github\.com/([A-Za-z0-9-]+/[A-Za-z0-9._-]+)/(issues|pull)/([1-9][0-9]*)(?:[/?#].*)?"
)


def positive_int(value):
    if not re.fullmatch(r"[0-9]+", value) or int(value) < 1:
        raise argparse.ArgumentTypeError(f"not a positive integer: {value!r}")
    return int(value)


def plan_dirs():
    raw = os.environ.get("WORK_ISSUE_PLAN_DIRS")
    if raw is None:
        default = os.path.join(os.path.expanduser("~"), ".claude", "plans")
        return [default] if os.path.isdir(default) else []
    return [os.path.abspath(p) for p in raw.split(":") if p]


def die(code, *lines):
    for line in lines:
        sys.stderr.write(f"{line}\n")
    sys.exit(code)


def read_plan(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        die(3, f"unreadable: {path}")


class Plan:
    """What one plan file says about its repository and its issue."""

    def __init__(self, path, repo):
        text = read_plan(path)
        want = repo.lower()
        head = {}
        for m in HEADER.finditer(re.split(r"^##\s", text, maxsplit=1, flags=re.M)[0]):
            head.setdefault(m[1], (m[2].lower(), int(m[3]) if m[3] else None))
        issue_repo, self.issue_line = head.get("Issue", (None, None))
        # Issue numbers are per repository, so another tracker's #28 isn't this
        # repository's #28, even under a Repo: line that names this one.
        declared = {issue_repo} if issue_repo not in (None, want) else {r for r, _ in head.values()}

        named = {
            f"{m[1]}/{m[2]}".lower()
            for rx in (URL_REF, SHORTHAND_REF)
            for m in rx.finditer(text)
            if not (rx is URL_REF and m[1].lower() in RESERVED_OWNERS)
        }
        # A bare owner/name in prose can't name an unknown repository, since paths
        # share its shape, but it can be matched against the one we want.
        if re.search(rf"(?<![\w./-]){re.escape(want)}(?![\w-])", text.lower()):
            named.add(want)
        name = os.path.basename(path)
        slug = re.escape(want.replace("/", "-"))
        if re.search(rf"(?<![0-9a-z]){slug}(?![0-9a-z])", name.lower()):
            named.add(want)
        # A header settles the repository; otherwise every mention counts.
        self.declared = bool(declared)
        self.repos = declared or named
        self.ours = want in self.repos
        self.only_ours = self.repos == {want}

        qualified = [(m[1].lower(), int(m[2])) for rx in (ISSUE_URL, ISSUE_SHORTHAND) for m in rx.finditer(text)]
        rest = ISSUE_SHORTHAND.sub(" ", ISSUE_URL.sub(" ", text))
        self.cites = {n for r, n in qualified if r == want}
        self.cites |= {int(m[1] or m[2]) for m in BARE_ISSUE.finditer(rest)}
        self.cites_elsewhere = any(r != want for r, _ in qualified)
        numbers = {int(n) for n in NAME_NUMBER.findall(NAME_DATE.sub("", name))}
        self.named_issues = numbers & self.cites

    def foreign(self):
        return bool(self.repos) and not self.ours

    def is_for(self, issue):
        if self.issue_line:
            return self.issue_line == issue
        return issue in self.named_issues

    def issue(self):
        """The issue this plan implements, or None where the text can't say."""
        if self.issue_line:
            return self.issue_line
        for found in (self.named_issues, self.cites):
            if len(found) == 1:
                return next(iter(found))
        return None


def plans_for(issue, repo, d):
    try:
        names = os.listdir(d)
    except OSError:
        die(3, f"unreadable: {d}")
    for name in names:
        path = os.path.join(d, name)
        if not name.endswith(".md") or SUPERSEDED.search(name) or not os.path.isfile(path):
            continue
        plan = Plan(path, repo)
        if plan.is_for(issue):
            yield path, plan


def find_docs(issue, repo, d):
    found = []
    if os.path.isdir(d):
        # A link to another repository is ordinary in this one's own plans, so
        # only a header line makes a file here foreign.
        found = [p for p, plan in plans_for(issue, repo, os.path.abspath(d)) if not (plan.declared and plan.foreign())]
    print(f"given {max(found)}" if found else "unplanned")


def find(issue, repo):
    planned, weak = set(), set()
    for d in plan_dirs():
        if not os.path.isdir(d):
            die(3, f"not a directory: {d}")
        for path, plan in plans_for(issue, repo, d):
            if not plan.foreign():
                (planned if plan.only_ours else weak).add(path)
    if len(planned) > 1:
        die(1, *(f"ambiguous: {p}" for p in sorted(planned)))
    if planned:
        print(f"planned {planned.pop()}")
    elif len(weak) == 1:
        print(f"weak {weak.pop()}")
    else:
        for p in sorted(weak):
            sys.stderr.write(f"weak: {p}\n")
        print("unplanned")


def sort_targets(targets, repo, single):
    issues, pulls, paths, problems = {}, [], [], []
    for t in targets:
        number, url = TARGET_NUMBER.fullmatch(t), TARGET_URL.fullmatch(t)
        if number:
            issues.setdefault(int(number[1]), None)
        elif url and url[1].lower() != repo.lower():
            problems.append(f"another repository: {t}")
        elif url and url[2] == "pull":
            pulls.append(int(url[3]))
        elif url:
            issues.setdefault(int(url[3]), None)
        else:
            paths.append(os.path.abspath(t))

    given, no_issue = set(issues), []
    for path in dict.fromkeys(paths):
        plan = Plan(path, repo)
        # A number typed beside the plan settles what its text leaves open.
        beside = given & plan.cites
        if plan.foreign() and (
            plan.declared or (not beside and (plan.cites or plan.cites_elsewhere))
        ):
            problems.append(f"another repository's plan: {path}")
            continue
        issue = plan.issue()
        if issue is None and len(beside) == 1:
            issue = next(iter(beside))
        if issue is None and plan.cites:
            cited = ", ".join(f"#{n}" for n in sorted(plan.cites))
            problems.append(f"cites several issues ({cited}), pass the number beside it: {path}")
        elif issue is None:
            no_issue.append(path)
        elif issues.get(issue):
            problems.append(f"two plans for #{issue}: {issues[issue]} and {path}")
        else:
            issues[issue] = path

    lines = [f"issue {n} {p}" if p else f"issue {n}" for n, p in issues.items()]
    lines += [f"pull {n}" for n in dict.fromkeys(pulls)] + [f"no-issue {p}" for p in no_issue]
    if single and not problems and len(lines) > 1:
        problems = [f"more than one piece of work: {line}" for line in lines]
    if problems:
        die(1, *problems)
    print("\n".join(lines))


def main():
    ap = _Parser(prog="find-plan.py", description=__doc__.split("\n")[0])
    ap.add_argument("--repo", required=True)
    ap.add_argument("--single", action="store_true")
    ap.add_argument("--docs", metavar="DIR")
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--issue", type=positive_int)
    mode.add_argument("--targets", nargs="+", metavar="TARGET")
    args = ap.parse_args()
    if args.repo.count("/") != 1 or not all(args.repo.split("/")):
        ap.error(f"--repo must be OWNER/NAME: {args.repo!r}")
    if args.single and not args.targets:
        ap.error("--single needs --targets")
    if args.docs is not None and args.targets:
        ap.error("--docs needs --issue")
    if args.targets:
        sort_targets(args.targets, args.repo, args.single)
    elif args.docs is not None:
        find_docs(args.issue, args.repo, args.docs)
    else:
        find(args.issue, args.repo)


if __name__ == "__main__":
    main()
