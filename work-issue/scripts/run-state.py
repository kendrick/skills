#!/usr/bin/env python3
"""Read a pull request's review state, gather a resume probe, and map it to a phase.

    work-issue/scripts/run-state.py review PR [--since ISO8601] [--author LOGIN] [--invoker LOGIN] [--unanswered] [--save PATH]
    work-issue/scripts/run-state.py review PR --input BUNDLE.json [--save PATH]
    work-issue/scripts/run-state.py probe --run-dir DIR --root ROOT (--issue N | --pr M) [--pr-bundle FILE] [--herdr-state STATE] [--author LOGIN]
    work-issue/scripts/run-state.py phase --probe PROBE.json
    work-issue/scripts/run-state.py commit-style --run-dir DIR
    work-issue/scripts/run-state.py adopt M --pr-json FILE --bundle FILE --run-dir DIR --root ROOT --default DEFAULT --invoker LOGIN [--max-review-rounds R] [--dry-run]
    work-issue/scripts/run-state.py reuse-baseline --wave-baseline PATH --base-sha SHA --install CMD --verify CMD --out PATH
    work-issue/scripts/run-state.py verify-cmd --plan PATH
    work-issue/scripts/run-state.py scoped-cmd --plan PATH --report PATH
    work-issue/scripts/run-state.py stamp --timing TIMING_LOG <label> start|end [--now ISO8601]
    work-issue/scripts/run-state.py left-out --run-dir RUN_DIR --pr-body FILE

Neither `review` nor `phase` is a gate. `review` answers `findings`, `cleared`, or
`pending` on its first stdout line, then lists every item that bore on the
answer. `phase` answers where a half-finished run resumes. The skill reads both
answers and decides what to do with them, so neither one ever exits 1.
`findings` is an answer.

Without `--since`, every item on the pull request counts, and an approving
reaction sits there forever. PR #100 of this repo carried a `+1` beside five
finding threads from the same reviewer, so the reaction was a verdict on one
push rather than on the pull request. `--since` takes the last push's timestamp, and
every item before it is ignored. An item stamped the same second as the cutoff
counts: the marker is written just before the push, both carry one-second
precision, and a strict comparison lost a review that landed in that second.

`--input` reads the shape the `gh` calls below produce, so the fixtures under
tests/fixtures/work-issue/review/ exercise the state rules with no network.
Nothing shells out while `--input` is given.

`--save PATH` writes the gathered bundle to PATH as JSON, whether or not
`--input` was given. A thread's or a review's deciding line carries an id, a
URL, and (for a review) a state and timestamp — never the body a reply has to
quote. The skill reads the saved file for that body instead of asking `gh`
again.

`probe` reads git, RUN_DIR, and a bundle `review --save` wrote, and prints the
JSON `phase --probe` reads, every field present. It never calls `gh` or
`herdr`: the bundle carries GitHub's answer and `--herdr-state` carries
herdr's. A field it cannot answer is null, with one stderr line saying why.

`adopt` turns a pull request this skill did not open into a run dir that
enters at Step 6. It reads the `gh pr view` JSON and a `review --save` bundle
the skill saved, plus git, and never calls `gh` itself. It exits 1 with one
`run-state: adopt:` line per refusal, every refusal checked before it exits.

`commit-style` prints `bare` or `full`, the commit-message style for the run's
in-branch commits. It reads DIR/merge_methods.json, the `{"squash", "merge",
"rebase"}` bundle Step 0 fetched once, and answers `bare` only when `squash` is
JSON true and both `merge` and `rebase` are JSON false. A `null` (a token that
cannot administer the repo reads every setting as null), a missing key, a
missing file, or a file that does not parse answers `full`, the second two with
one stderr line naming the file; reading `null` as false would skip the prose
pass on every repo the token cannot see into. DIR/full_commit_pass, an empty
marker the run writes when the user overrules at the confirmation, forces `full` and
survives a resume. It never calls `gh` and never exits 1.

`reuse-baseline` copies a work-wave baseline to --out when its base SHA and
both recorded commands match the lane's exactly. It exits 1 with one
`run-state: reuse-baseline:` line per mismatch or missing or malformed header
line, and leaves --out unwritten. It never calls `gh` or git.

`verify-cmd` prints the first backticked span on the plan's first bullet line
that opens with `Verify with` (bold and the colon optional), which is the
command the lane gates on. It keys
on the plan alone and never reads a wave baseline, so a wave whose VERIFY_CMD
grows from A+B to A+B+C leaves a lane's gate where it was. It exits 1 with one
`run-state: verify-cmd:` stderr line when the plan has no such line or the line
has no backticked span, and Step 1 falls back to the harvested VERIFY_CMD.

`scoped-cmd` prints the done-when command of every `## Waves` task that owns a
path in the repair report's `files_changed`, in table order, repeats dropped. One
command prints as written; two or more print as `sh -c '<cmd>'` joined by
` && `, so a `;`, `&` or `#` inside one task's span can't let the line pass
after another task's check fails. A task's command is the first backticked
span in its Done when cell whose first word resolves on PATH, so
`` `a.py` exists `` names none. It reads `files_changed` and nothing else,
never the finding or `left`, so a report that merely mentions an unowned
file cannot move the answer. It exits 1 with one `run-state: scoped-cmd:`
stderr line, and the gate runs VERIFY_CMD instead, when a changed path
matches no task, a matched task names no command, a matched task's Done when
cell has an unclosed backtick span (a `|` inside the span splits the cell),
the plan has no task rows, or `files_changed` is empty or missing.

`stamp` appends a step's `start` or `end` line to the timing log, reading
which labels are open through the pairing `budget` uses. Where that pairing
leaves the label open, `start` first writes `<label> end` at the log's newest
stamp, and `end` closes the label at `--now`. A label the pairing already
closed gets no `end`. `--now` is written as given, else as the current UTC
second. A missing log reads as empty, so `end` on one writes nothing. A `poll`
or unknown label, a bad `--now`, and a malformed or unreadable log each exit 3
before `stamp` writes anything.

`left-out` prints three blocks, `add:`, `remove:` and `queue:`, each header
followed by its lines: the "Left out" entries the body lacks, the
`adversarial-review:` entries no recorded review carries any more, and the
`queue.md` rows a `LISTED` finding is still owed. It reads each
RUN_DIR/redteam/ar-state*.txt file's first line as that review's run directory,
asks `ledger.py state --json` for its findings, and keys every comparison on
`<review>/<id>`. It computes and never edits: the orchestrator applies the
output. A missing `ledger.py`, an unreadable body or `queue.md`, a state file
with no path line, or a failed `ledger.py` run exits 3 with one
`run-state: left-out:` line and nothing on stdout.

Exit codes: 0 with an answer on stdout; 1 only from `adopt`, `reuse-baseline`,
`verify-cmd` and `scoped-cmd`, as above; 3 usage, a `gh` failure, an unwritable `--save`
path, a `reuse-baseline` --out with no directory, or input this script cannot
read (an unparseable bundle, a bundle missing a top-level key, a probe missing
a field, a wave baseline, plan or report that cannot be read, or a report that is not JSON once one
enclosing fence is stripped), in every subcommand.

Stdlib only, so the skill stays copy-in portable.
"""
import argparse
import fnmatch
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

# Seconds one `gh` attempt gets. gh() tries a timed-out call twice, so a call
# can hold a lane for twice this. RUN_STATE_GH_TIMEOUT overrides it at call
# time so the smoke suite can drive a hang without waiting a minute.
GH_TIMEOUT = 60

# One page size for both paginated connections below, kept as a module
# constant rather than a literal in each query. A scratch run can lower it to
# prove the paging loop against a PR with only a handful of reviews or
# threads.
PAGE_SIZE = 100

# Only these two review states bear on the answer. A COMMENTED review is
# carried by its threads, and PENDING is a draft only its author can see.
DECIDING_REVIEWS = ("APPROVED", "CHANGES_REQUESTED")

# A comment from a reviewer is a finding unless it says nothing but "yes".
# The set is short on purpose. A comment this script cannot read as a bare
# approval becomes a finding, which costs a human one triage row. The opposite
# error advances a run past a review nobody answered.
BARE_APPROVALS = frozenset(
    (
        "",
        "+1",
        "1",
        "lgtm",
        "lgtms",
        "approved",
        "approve",
        "ship it",
        "shipit",
        "looks good",
        "looks good to me",
        "looks good thanks",
        "nice work",
        "thumbsup",
    )
)

# Codex posts PR-level comments that are neither a finding nor a bare "yes".
# The status comment opens with this marker, lands seconds after `@codex
# review`, and is edited in place. The no-issues verdict opens with the second
# string and is Codex's approval. Both scored `findings` on every wave-1 PR
# (#199, #200, #201, #202), costing each lane a triage round (#204). Match the
# body's opening, never its author: a finding comment can quote either string
# and must still count, and a human comment opening with the marker is still a
# status display.
#
# Codex later began writing the verdict behind a leading
# `<!-- codex-review-receipt:v1 -->` marker, so a cleared review on
# long-term-memory-kit#78 scored `findings` (#237). `classify` matches the
# verdict against the visible opening, after any leading HTML comments, rather
# than against that one marker, so Codex's next marker doesn't reopen the bug.
# `STATUS_MARKER` is matched against the raw opening, because that HTML comment
# is what marks a status comment.
# In a repo with no Codex cloud environment, `@codex review` gets the setup
# notice instead, which scored `findings` on PR #219 (#221). The notice scores
# nothing, like the status comment. `SETUP_NOTICE_OPENING` stops at the link
# text, so a moved settings URL doesn't break the match.
# When Codex's review quota runs out, `@codex review` gets a usage-limit notice
# instead, which scored `findings` on rootstock#90 (#520). It scores nothing too,
# but `classify` prints a line for it so a poll-cap stop can say Codex declined
# rather than leave an hour of `pending` unexplained. `USAGE_LIMIT_OPENING` stops
# before the dashboard link for the same reason the setup constant stops at its link text.
STATUS_MARKER = "<!-- codex-pull-request-review-summary -->"
NO_ISSUES_OPENING = "Codex Review: Didn't find any major issues"
SETUP_NOTICE_OPENING = "To use Codex here, [create an environment for this repo]"
USAGE_LIMIT_OPENING = "You have reached your Codex usage limits"

# On a public repo anyone can comment, and a finding's text reaches a worker
# that has a shell. These are the associations GitHub gives people the repo let in.
INSIDE_ASSOCIATIONS = frozenset(("OWNER", "MEMBER", "COLLABORATOR"))

_STRIPPABLE = "*_`~#>!.,:;?()[]\"' \t\n👍✅🎉"

PROBE_FIELDS = (
    ("herdr_agent_state", "enum", ("working", "blocked", "idle", "done", "absent")),
    ("branch_local", "bool", ()),
    ("branch_remote", "bool", ()),
    ("run_dir", "bool", ()),
    ("draft_plan", "bool", ()),
    ("base_sha", "bool", ()),
    ("baseline", "bool", ()),
    ("base_sha_state", "enum", ("current", "not-merge-base", "not-ancestor", "absent")),
    ("pr_state", "enum", ("OPEN", "MERGED", "CLOSED")),
    ("review_state", "enum", ("findings", "cleared", "pending")),
    ("has_waves", "bool", ()),
    ("wave_tasks", "int", ()),
    ("wave_reports", "int", ()),
    ("wave_unreported_committed", "int", ()),
    ("self_reviews", "int", ()),
    ("build_final", "bool", ()),
    ("redteam_rounds", "int", ()),
    ("redteam_last_failed", "bool", ()),
    ("redteam_failed_twice", "bool", ()),
    ("redteam_stop_answered", "bool", ()),
    ("repair_after_last_round", "bool", ()),
    ("trigger_fired", "enum", ("yes", "no", "absent")),
    ("ar_complete", "bool", ()),
    ("conflict", "bool", ()),
    ("rebase_in_progress", "bool", ()),
    ("ahead_of_origin", "bool", ()),
    ("triage_rounds", "int", ()),
    ("triage_newer_than_since", "bool", ()),
    ("triage_inscope_rows", "int", ()),
    ("repair_reports", "int", ()),
    ("newest_repair_report", "bool", ()),
    ("triage_rows_unanswered", "int", ()),
    ("deferred_comment_needed", "bool", ()),
    ("triage_blocking_rows", "int", ()),
    ("max_review_rounds", "int", ()),
    ("review_loop", "bool", ()),
    ("triage_stop_rows", "int", ()),
    ("repair_ar_settled", "bool", ()),
    ("review_over_budget", "bool", ()),
    ("repair_diff_triggers", "bool", ()),
    ("redteam_repair_diff_triggers", "bool", ()),
    ("adopted", "bool", ()),
    ("queue_unfiled_rows", "int", ()),
)

# A bundle's `state` is optional to `check_bundle`, so every review fixture
# written before it existed still reads, and required by `probe`.
PR_STATES = ("OPEN", "MERGED", "CLOSED")

BUNDLE_KEYS = (
    ("author", (str, type(None))),
    ("reactions", (list,)),
    ("reviews", (list,)),
    ("threads", (list,)),
    ("comments", (list,)),
)

# `poll` is a real label in a timing.log but never a build or review phase:
# it exists only so the external-reviewer wait stays visible without adding
# wall-clock time to either total. `1` (isolate/baseline) and `5` (publish)
# are read and ignored the same way.
TIMING_LABELS = frozenset(("1", "2", "3", "4", "5", "6", "7", "8", "poll"))
BUILD_LABELS = ("2", "3")
REVIEW_LABELS = ("4", "6", "7", "8")

DEFAULT_BUDGET_RATIO = 2.0


class InputError(Exception):
    """Input this script cannot read: bad JSON, a missing key, a bad timestamp.

    Carries every problem rather than the first. A bundle or probe written by
    hand is usually wrong in more than one place, and one problem per run turns
    that into one round trip per typo."""

    def __init__(self, problems):
        self.problems = list(problems)
        super().__init__("; ".join(self.problems))


class GhError(Exception):
    """`gh` could not be run, timed out, exited non-zero, or answered non-JSON."""


def load_json(path, label):
    if path == "-":
        try:
            text = sys.stdin.read()
        except OSError as e:
            raise InputError([f"{label}: cannot read stdin: {e}"])
    else:
        try:
            with open(path, encoding="utf-8") as handle:
                text = handle.read()
        except OSError as e:
            raise InputError([f"{label}: {e.strerror or e}: {path}"])
    try:
        return json.loads(text)
    except ValueError as e:
        raise InputError([f"{label}: not JSON: {e}"])


def decode_stream(text, label):
    """Every JSON document in `text`, concatenated.

    `gh api --paginate` prints one document per page with nothing between them,
    so json.loads sees trailing data and fails as soon as a pull request runs to
    a second page. raw_decode reads the documents one at a time."""
    decoder = json.JSONDecoder()
    docs = []
    index = 0
    length = len(text)
    while index < length:
        while index < length and text[index].isspace():
            index += 1
        if index >= length:
            break
        try:
            doc, index = decoder.raw_decode(text, index)
        except ValueError as e:
            raise GhError(f"{label}: not JSON: {e}")
        docs.append(doc)
    return docs


def gh_timeout():
    """Seconds one `gh` attempt gets: GH_TIMEOUT, or RUN_STATE_GH_TIMEOUT when set.

    A bad override raises rather than falling back to 60s, so a typo in a test
    fails loudly instead of waiting a minute without anyone noticing."""
    raw = os.environ.get("RUN_STATE_GH_TIMEOUT")
    if raw is None:
        return GH_TIMEOUT
    if raw.isascii() and raw.isdigit() and int(raw) > 0:
        return int(raw)
    raise GhError(f"RUN_STATE_GH_TIMEOUT must be a positive integer, got {raw}")


def gh(args, label):
    """Run one read-only `gh` call, retrying a timeout once.

    A single slow API response ended a Step 6 poll on PR #213 (round-2 check 5,
    `timed out after 60s`) while a REST read of the same reviews answered a
    minute later. Only TimeoutExpired retries: a non-zero exit, a non-JSON
    reply, and an OSError would fail the same way again. Every call here is a
    read, so repeating one can't repeat a write."""
    timeout = gh_timeout()
    for attempt in (1, 2):
        try:
            completed = subprocess.run(
                ["gh"] + args,
                capture_output=True,
                text=True,
                timeout=timeout,
            )
        except OSError as e:
            raise GhError(f"{label}: {e}")
        except subprocess.TimeoutExpired:
            if attempt == 2:
                raise GhError(f"{label}: timed out after {timeout}s")
            continue
        break
    if completed.returncode != 0:
        why = (completed.stderr or completed.stdout or "").strip()
        raise GhError(f"{label}: {' '.join(why.split())[:300] or 'exit ' + str(completed.returncode)}")
    return decode_stream(completed.stdout, label)


def flatten_pages(docs, label):
    rows = []
    for doc in docs:
        if isinstance(doc, list):
            rows.extend(doc)
        else:
            raise GhError(f"{label}: expected a JSON array, got {type(doc).__name__}")
    return rows


# Reviews and review threads are separate connections, each with its own
# cursor. One query per connection is the simplest shape that pages either
# one to exhaustion without tangling its cursor with the other's. The author
# only needs to ride on one query, and reviews is the one that runs first.
REVIEWS_QUERY = """
query($owner: String!, $name: String!, $pr: Int!, $pageSize: Int!, $after: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $pr) {
      author { login }
      state
      headRefOid
      reviews(first: $pageSize, after: $after) {
        nodes { state author { login __typename } authorAssociation submittedAt databaseId body url }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
"""

# Twenty is a bound, not a measurement: a review thread that runs past twenty
# comments after the reviewer's follow-up is not a shape any run has seen, and
# an unbounded tail would page per thread on every poll. Raise it here if one
# ever does.
THREADS_QUERY = """
query($owner: String!, $name: String!, $pr: Int!, $pageSize: Int!, $after: String) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $pr) {
      reviewThreads(first: $pageSize, after: $after) {
        nodes {
          id
          isResolved
          root: comments(first: 1) {
            nodes { author { login __typename } authorAssociation createdAt body databaseId url }
          }
          latest: comments(last: 20) {
            nodes { author { login __typename } authorAssociation createdAt body databaseId url }
          }
        }
        pageInfo { hasNextPage endCursor }
      }
    }
  }
}
"""


def _login(node):
    return (node or {}).get("login")


def _outside(kind, association):
    """True when an account is neither a bot nor someone the repo let in.

    Bots pass on type because GitHub reports an installed app's association as
    `NONE`, the same as a stranger's, and only an app installed on the repo can
    comment as one. A deleted account has no type and reads as outside."""
    return kind != "Bot" and association not in INSIDE_ASSOCIATIONS


def _author_fields(node):
    """A GraphQL item's author, whether they are outside, and its body.

    An outside commenter's body is withheld, because the agent quotes findings
    out of the saved bundle. The URL still leads a human to the text."""
    author = node.get("author") or {}
    outside = _outside(author.get("__typename"), node.get("authorAssociation"))
    return {
        "author": author.get("login"),
        "outside": outside,
        "body": None if outside else node.get("body"),
    }


def _reactor_outside(owner, name, reaction, cache):
    """`_outside` for a reaction, whose REST shape carries no association.

    Only a `+1` can clear a round, so only a `+1` costs a lookup, one per login.
    The bot test is the `[bot]` suffix, because this endpoint gives Codex's
    type as `User`. No person can hold that login: usernames take no brackets."""
    login = _login(reaction.get("user"))
    if reaction.get("content") != "+1" or (login or "").endswith("[bot]"):
        return False
    if not login:
        return True
    if login not in cache:
        path = f"repos/{owner}/{name}/collaborators/{login}/permission"
        docs = gh(["api", path], f"gh api {path}")
        cache[login] = (docs[0] if docs else {}).get("permission") not in ("admin", "write")
    return cache[login]


def _paginate_pr_connection(owner, name, pr, query, field, label):
    """Every node of one pull-request connection (`reviews` or
    `reviewThreads`), followed to its last page.

    A fixed `first: 100` with no `pageInfo` silently drops everything past the
    hundredth review or thread. A pull request that had accumulated that many
    over several review rounds could then report `cleared` over a finding
    nobody read. Returns the nodes and the last page's `pullRequest` object,
    so a caller can also read `author` or confirm the pull request exists off
    whichever connection it paged."""
    nodes = []
    pull = {}
    after = None
    while True:
        args = [
            "api",
            "graphql",
            "-F",
            f"owner={owner}",
            "-F",
            f"name={name}",
            "-F",
            f"pr={pr}",
            "-F",
            f"pageSize={PAGE_SIZE}",
            "-f",
            f"query={query}",
        ]
        if after is not None:
            args += ["-f", f"after={after}"]
        docs = gh(args, label)
        payload = docs[0] if docs else {}
        repository = ((payload.get("data") or {}).get("repository")) or {}
        pull = repository.get("pullRequest") or {}
        connection = pull.get(field) or {}
        nodes.extend(connection.get("nodes") or [])
        page_info = connection.get("pageInfo") or {}
        after = page_info.get("endCursor")
        if not page_info.get("hasNextPage") or after is None:
            break
    return nodes, pull


def gather(pr):
    """The bundle shape, read from `gh`.

    Four calls, because no one of them has all of it, plus one permission
    lookup for each human who left a `+1`. REST carries the
    reactions and the issue comments. GraphQL carries the author, the
    reviews, and the review threads with their resolved flag. Reviews and
    threads are two calls, not one, because each paginates on its own
    cursor. Every bundle fixture goes through `--input`, so only a hand run
    reaches the calls past the first. The suite's #215 case drives the first,
    `gh repo view`, through a stub `gh` that times out once."""
    repo_docs = gh(["repo", "view", "--json", "nameWithOwner"], "gh repo view")
    name_with_owner = (repo_docs[0] if repo_docs else {}).get("nameWithOwner", "")
    if "/" not in name_with_owner:
        raise GhError(f"gh repo view: no owner/name in {name_with_owner!r}")
    owner, name = name_with_owner.split("/", 1)

    reactions = flatten_pages(
        gh(
            ["api", "--paginate", f"repos/{owner}/{name}/issues/{pr}/reactions"],
            f"gh api repos/{owner}/{name}/issues/{pr}/reactions",
        ),
        "reactions",
    )
    comments = flatten_pages(
        gh(
            ["api", "--paginate", f"repos/{owner}/{name}/issues/{pr}/comments"],
            f"gh api repos/{owner}/{name}/issues/{pr}/comments",
        ),
        "comments",
    )

    review_nodes, reviews_pull = _paginate_pr_connection(
        owner, name, pr, REVIEWS_QUERY, "reviews", "gh api graphql (reviews)"
    )
    if not reviews_pull:
        raise GhError(f"gh api graphql: no pull request {pr} in {name_with_owner}")
    thread_nodes, _ = _paginate_pr_connection(
        owner, name, pr, THREADS_QUERY, "reviewThreads", "gh api graphql (reviewThreads)"
    )

    threads = []
    for node in thread_nodes:
        roots = ((node.get("root") or {}).get("nodes")) or []
        root = roots[0] if roots else {}
        # The thread's recent comments ride along with the root. A reviewer who
        # answers inside an old thread after a repair push writes no new root,
        # and a bundle carrying only roots scored that thread against the old
        # date. The whole tail travels, not the last comment alone: when the
        # author answers after the reviewer, the last comment is the author's
        # and the reviewer's follow-up sat behind it unseen.
        tail = [
            {
                **_author_fields(c),
                "created_at": c.get("createdAt"),
                "id": c.get("databaseId"),
                "url": c.get("url"),
            }
            for c in (((node.get("latest") or {}).get("nodes")) or [])
        ]
        latest = tail[-1] if tail else {}
        opener = _author_fields(root)
        threads.append(
            {
                "id": node.get("id"),
                "is_resolved": node.get("isResolved"),
                "root_created_at": root.get("createdAt"),
                "root_author": opener["author"],
                "root_outside": opener["outside"],
                "root_body": opener["body"],
                "root_comment_id": root.get("databaseId"),
                "root_url": root.get("url"),
                "last_comment_at": latest.get("created_at"),
                "last_comment_author": latest.get("author"),
                "last_comment_body": latest.get("body"),
                "last_comment_id": latest.get("id"),
                "last_comment_url": latest.get("url"),
                "comments": tail,
            }
        )

    reactors = {}
    return {
        "state": reviews_pull.get("state"),
        "author": _login(reviews_pull.get("author")),
        "head_sha": reviews_pull.get("headRefOid"),
        "reactions": [
            {
                "content": r.get("content"),
                "user": _login(r.get("user")),
                "outside": _reactor_outside(owner, name, r, reactors),
                "created_at": r.get("created_at"),
            }
            for r in reactions
        ],
        "reviews": [
            {
                "state": n.get("state"),
                **_author_fields(n),
                "submitted_at": n.get("submittedAt"),
                "id": n.get("databaseId"),
                "url": n.get("url"),
            }
            for n in review_nodes
        ],
        "threads": threads,
        "comments": [
            {
                **_author_fields(
                    {
                        "author": {
                            "login": _login(c.get("user")),
                            "__typename": (c.get("user") or {}).get("type"),
                        },
                        "authorAssociation": c.get("author_association"),
                        "body": c.get("body"),
                    }
                ),
                "created_at": c.get("created_at"),
                "id": c.get("id"),
                "url": c.get("html_url"),
            }
            for c in comments
        ],
    }


def parse_ts(value, label, problems):
    """`value` as an aware UTC datetime, or None when it is null or unreadable.

    Downstream, None reads as older than any cutoff. A thread whose root
    comment GitHub did not return therefore cannot set the state on a timestamp
    that is not there."""
    if value is None:
        return None
    if not isinstance(value, str) or not value.strip():
        problems.append(f"{label}: {value!r} is not an ISO 8601 timestamp")
        return None
    raw = value.strip()
    if raw[-1] in "Zz":
        raw = raw[:-1] + "+00:00"
    try:
        moment = datetime.fromisoformat(raw)
    except ValueError:
        problems.append(f"{label}: {value!r} is not an ISO 8601 timestamp")
        return None
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=timezone.utc)
    return moment.astimezone(timezone.utc)


def show_ts(moment):
    return moment.strftime("%Y-%m-%dT%H:%M:%SZ") if moment else "unknown"


def show_or_unknown(value):
    """`value`, or `unknown` where an older bundle has no value for it.

    An `--input` fixture written before this field existed has no
    `root_comment_id`, review `url`, or comment `url` at all. `check_bundle`
    does not require them, and `classify` reads the gap as null through
    `.get`. The reply target is optional information about a deciding item,
    not a condition of reading one."""
    return "unknown" if value is None else value


def normalize_login(login):
    """A login as it compares.

    REST spells an app `chatgpt-codex-connector[bot]` and GraphQL spells the
    same account `chatgpt-codex-connector`. Leave the suffix on and the two
    halves of one bundle disagree about whether a reaction and a thread came
    from the same reviewer. GitHub logins are case-insensitive, so the fold to
    lowercase happens here too."""
    if not isinstance(login, str):
        return ""
    name = login.strip()
    if name.lower().endswith("[bot]"):
        name = name[: -len("[bot]")]
    return name.lower()


def visible_opening(body):
    """The body as a reader sees it start, past any leading HTML comments.

    GitHub renders no `<!-- ... -->`, so Codex can put a machine marker ahead
    of its verdict and the reader still sees the verdict first (#237). An
    unterminated `<!--` stops the strip and stays in place. The comment then
    opens with no known string and scores as a finding, which costs one triage
    round rather than silently approving a malformed comment."""
    if not isinstance(body, str):
        return ""
    text = body.lstrip()
    while text.startswith("<!--"):
        end = text.find("-->", 4)
        if end < 0:
            break
        text = text[end + 3 :].lstrip()
    return text


def is_bare_approval(body):
    if not isinstance(body, str):
        return False
    text = " ".join(body.split()).strip(_STRIPPABLE).lower()
    text = re.sub(r"^:(\+1|thumbsup|white_check_mark|tada):$", "thumbsup", text)
    return text.strip(_STRIPPABLE) in BARE_APPROVALS


def severity(body):
    """P0, P1, P2, or `-`, read from the bold run that opens a finding's body.

    Codex writes the severity as a badge or word inside the first `**...**` of
    the body, past any leading HTML comment (`visible_opening`). The run ends
    at the first `**` on that line, and the first P0, P1, or P2 token inside
    it decides. A body that doesn't open with `**`, or whose opening `**`
    never closes on that line, reads `-`. Matching anywhere in the body read
    a P2 that said "not a P1" as P1 and one that said "a P0 elsewhere" as P0
    (#389)."""
    if not isinstance(body, str):
        return "-"
    text = visible_opening(body)
    if not text.startswith("**"):
        return "-"
    run = text[2:].split("\n", 1)[0]
    end = run.find("**")
    if end < 0:
        return "-"
    found = re.search(r"(?<![A-Za-z0-9])P[012](?![A-Za-z0-9])", run[:end])
    return found.group(0) if found else "-"


def require_keys(obj, keys, label, problems):
    missing = [key for key in keys if key not in obj]
    if missing:
        problems.append(f"{label}: missing {', '.join(missing)}")
        return False
    return True


def check_bundle(bundle):
    problems = []
    if not isinstance(bundle, dict):
        raise InputError([f"bundle: expected a JSON object, got {type(bundle).__name__}"])
    for key, types in BUNDLE_KEYS:
        if key not in bundle:
            problems.append(f"bundle: missing {key}")
        elif not isinstance(bundle[key], types):
            wanted = " or ".join(t.__name__ for t in types)
            problems.append(
                f"bundle: {key} is {type(bundle[key]).__name__}, expected {wanted}"
            )
    if "state" in bundle and bundle["state"] not in PR_STATES:
        problems.append(
            f"bundle: state is {bundle['state']!r}, expected one of {', '.join(PR_STATES)}"
        )
    if "head_sha" in bundle and not isinstance(bundle["head_sha"], (str, type(None))):
        problems.append(
            f"bundle: head_sha is {type(bundle['head_sha']).__name__}, expected str or NoneType"
        )
    if problems:
        raise InputError(problems)
    for index, thread in enumerate(bundle["threads"]):
        if not isinstance(thread, dict):
            problems.append(f"threads[{index}]: expected an object")
            continue
        require_keys(
            thread,
            ("id", "is_resolved", "root_created_at", "root_author", "root_body"),
            f"threads[{index}]",
            problems,
        )
    for index, reaction in enumerate(bundle["reactions"]):
        if not isinstance(reaction, dict):
            problems.append(f"reactions[{index}]: expected an object")
            continue
        require_keys(
            reaction, ("content", "user", "created_at"), f"reactions[{index}]", problems
        )
    for index, review in enumerate(bundle["reviews"]):
        if not isinstance(review, dict):
            problems.append(f"reviews[{index}]: expected an object")
            continue
        require_keys(
            review, ("state", "author", "submitted_at"), f"reviews[{index}]", problems
        )
    for index, comment in enumerate(bundle["comments"]):
        if not isinstance(comment, dict):
            problems.append(f"comments[{index}]: expected an object")
            continue
        require_keys(
            comment, ("author", "created_at", "body"), f"comments[{index}]", problems
        )
    if problems:
        raise InputError(problems)


def self_logins(author, invoker=None):
    """The normalized logins whose items are the run's own voice.

    An adopted run replies as whoever invoked it, often not the pull request's
    author. With the author alone, the run's own replies score as a reviewer's
    follow-up. A missing invoker adds no key, since an empty key matches every
    item with no author."""
    keys = {normalize_login(author)}
    if invoker:
        keys.add(normalize_login(invoker))
    return keys


def drop_outside(bundle, self_keys):
    """The bundle without its outside commenters' items, and what was dropped.

    One filter ahead of every reader, so a scan added later can't forget the
    test. An item with no `outside` key, from a bundle saved before the key
    existed, stays. A self login's item stays too, since it scores as nothing.

    A thread an outsider opened survives only on an inside reply, and then on
    the reply's terms: the opener's date and text are blanked, so a stranger's
    `P0` can't rank a maintainer's follow-up. Each dropped entry is (kind,
    login, timestamp, url)."""

    def outside(flag, login):
        return bool(flag) and normalize_login(login) not in self_keys

    dropped = []

    def keep(kind, items, who):
        kept = []
        for item in items:
            if outside(item.get("outside"), item.get(who)):
                dropped.append((kind, item, who))
            else:
                kept.append(item)
        return kept

    trusted = dict(bundle)
    trusted["reactions"] = keep("reaction", bundle["reactions"], "user")
    trusted["reviews"] = keep("review", bundle["reviews"], "author")
    trusted["comments"] = keep("comment", bundle["comments"], "author")
    trusted["threads"] = []
    for thread in bundle["threads"]:
        if thread["is_resolved"]:
            trusted["threads"].append(thread)
            continue
        root_out = outside(thread.get("root_outside"), thread["root_author"])
        tail = [c for c in (thread.get("comments") or []) if isinstance(c, dict)]
        if root_out:
            root = {
                "author": thread["root_author"],
                "created_at": thread["root_created_at"],
                "url": thread.get("root_url"),
            }
            dropped.append(("thread", root, "author"))
            # A short thread's tail repeats its root.
            tail = [c for c in tail if c.get("id") != thread.get("root_comment_id")]
        inside = keep("thread", tail, "author")
        if root_out and not inside:
            continue
        if root_out or len(inside) != len(tail):
            thread = dict(thread, comments=inside)
            for key in ("at", "author", "body", "id", "url"):
                thread[f"last_comment_{key}"] = None
        if root_out:
            thread.update(root_created_at=None, root_body=None)
        trusted["threads"].append(thread)
    return trusted, [
        (kind, item.get(who), item.get("created_at") or item.get("submitted_at"), item.get("url"))
        for kind, item, who in dropped
        if (kind != "reaction" or item["content"] == "+1")
        and (kind != "review" or item["state"] in DECIDING_REVIEWS)
    ]


def thread_unanswered(thread, self_keys):
    """True when an unresolved thread's newest comment is not a self login's.

    An adopted pull request's open threads predate any SINCE this run could
    write, so the first adopted pass reads who spoke last instead of when.
    The newest comment is the tail's last entry, else `last_comment_author`,
    else the root, since an older bundle carries less of the thread."""
    if thread.get("is_resolved"):
        return False
    tail = [c for c in (thread.get("comments") or []) if isinstance(c, dict)]
    if tail:
        newest = tail[-1].get("author")
    elif thread.get("last_comment_author"):
        newest = thread.get("last_comment_author")
    else:
        newest = thread.get("root_author")
    return normalize_login(newest) not in self_keys


def classify(bundle, since, author, invoker=None, unanswered=False):
    """The state and the lines that justify it.

    The lines cover every item past the cutoff, not only the ones that set the
    state. This script answered `findings` for PR #100 while an approving
    reaction sat on it, and a human reading that answer needs to see the
    reaction that lost.

    `invoker` joins `author` as a self login. `unanswered` replaces the SINCE
    test for threads only, with `thread_unanswered`; reviews, comments, and
    reactions are still scored against SINCE.

    An outside commenter's items set no state. Each prints an `ignored:` line,
    so a human can still open one worth reading."""
    problems = []
    self_keys = self_logins(author, invoker)
    bundle, dropped = drop_outside(bundle, self_keys)
    lines = []
    findings = False
    approving = False

    def newer(moment):
        # Inclusive: GitHub stamps to the second and so does pushed_at, and the
        # marker is written just before the push, so an event in the cutoff's
        # own second reviewed the new push. Strict `>` lost it for good.
        return moment is not None and (since is None or moment >= since)

    # A verdict Codex finishes after a push still names the commit it read, and
    # on working-memory-kit#95 one for d1841ef cleared 15d5c7d, which nobody had
    # reviewed (#519). Only non-self text counts, since the run's own replies
    # can quote an old SHA. Timestamps parse into a scratch list because the
    # loops below report a bad one.
    stale_sha = None
    head_sha = bundle.get("head_sha")
    if isinstance(head_sha, str) and head_sha:
        named = []
        timed_items = [
            (c, c.get("created_at")) for c in bundle["comments"]
        ] + [(r, r.get("submitted_at")) for r in bundle["reviews"]]
        for position, (item, stamp) in enumerate(timed_items):
            if normalize_login(item.get("author")) in self_keys:
                continue
            moment = parse_ts(stamp, "reviewed-commit scan", [])
            body = item.get("body")
            match = REVIEWED_COMMIT.search(body) if isinstance(body, str) else None
            if match and newer(moment):
                named.append((moment, position, match.group(1).lower()))
        if named and not head_sha.lower().startswith(max(named)[2]):
            stale_sha = max(named)[2]
    stale_note = f"(reviewed {stale_sha}, head {head_sha[:10]})" if stale_sha else ""

    for index, thread in enumerate(bundle["threads"]):
        created = parse_ts(
            thread["root_created_at"], f"threads[{index}].root_created_at", problems
        )
        if thread["is_resolved"]:
            continue
        if unanswered:
            if not thread_unanswered(thread, self_keys):
                continue
            findings = True
            lines.append(
                f"thread {thread['id']} unresolved, created {show_ts(created)}, "
                f"unanswered, {severity(thread['root_body'])}, reply-to "
                f"{show_or_unknown(thread.get('root_comment_id'))} "
                f"{show_or_unknown(thread.get('root_url'))}"
            )
            continue
        # An unresolved thread counts on its root, or on a later comment from
        # anyone but the author: the reviewer's "still wrong" after a repair
        # push lands as a reply, not as a new thread. The comment that counts
        # is the newest one not by the author, read from the thread's tail
        # where the bundle carries one; a bundle from before the tail existed
        # carries only the last comment, and that is what it is read from.
        tail = [c for c in (thread.get("comments") or []) if isinstance(c, dict)]
        reviewer_tail = [
            c for c in tail if normalize_login(c.get("author")) not in self_keys
        ]
        if tail:
            reply = reviewer_tail[-1] if reviewer_tail else {}
        else:
            reply = {
                "author": thread.get("last_comment_author"),
                "created_at": thread.get("last_comment_at"),
                "url": thread.get("last_comment_url"),
            }
        last = parse_ts(reply.get("created_at"), f"threads[{index}].reply", problems)
        reviewer_replied = (
            newer(last) and normalize_login(reply.get("author")) not in self_keys
        )
        if not newer(created) and not reviewer_replied:
            continue
        findings = True
        stamp = f"created {show_ts(created)}"
        if reviewer_replied and not newer(created):
            # The reply is the finding here, so its URL rides along; the
            # reply-to id stays the root's, which is where a reply is posted.
            stamp = (
                f"created {show_ts(created)}, reply {show_ts(last)} "
                f"{show_or_unknown(reply.get('url'))}"
            )
        lines.append(
            f"thread {thread['id']} unresolved, {stamp}, "
            f"{severity(thread['root_body'])}, reply-to "
            f"{show_or_unknown(thread.get('root_comment_id'))} "
            f"{show_or_unknown(thread.get('root_url'))}"
        )

    for index, reaction in enumerate(bundle["reactions"]):
        created = parse_ts(
            reaction["created_at"], f"reactions[{index}].created_at", problems
        )
        if reaction["content"] != "+1" or not newer(created):
            continue
        if normalize_login(reaction["user"]) in self_keys:
            continue
        if stale_sha:
            lines.append(
                f"stale reaction +1 by {reaction['user']} {show_ts(created)} {stale_note}"
            )
            continue
        approving = True
        lines.append(f"reaction +1 by {reaction['user']} {show_ts(created)}")

    for index, review in enumerate(bundle["reviews"]):
        submitted = parse_ts(
            review["submitted_at"], f"reviews[{index}].submitted_at", problems
        )
        state = review["state"]
        if state not in DECIDING_REVIEWS or not newer(submitted):
            continue
        if normalize_login(review["author"]) in self_keys:
            continue
        if state == "CHANGES_REQUESTED":
            findings = True
        else:
            approving = True
        lines.append(
            f"review {state} by {review['author']} {show_ts(submitted)} "
            f"{show_or_unknown(review.get('url'))}"
        )

    for index, comment in enumerate(bundle["comments"]):
        created = parse_ts(
            comment["created_at"], f"comments[{index}].created_at", problems
        )
        if not newer(created):
            continue
        if normalize_login(comment["author"]) in self_keys:
            continue
        opening = comment["body"].lstrip() if isinstance(comment["body"], str) else ""
        if opening.startswith(STATUS_MARKER):
            continue
        visible = visible_opening(comment["body"])
        if visible.startswith(NO_ISSUES_OPENING):
            if stale_sha:
                lines.append(
                    f"stale approval by {comment['author']} {show_ts(created)} "
                    f"{show_or_unknown(comment.get('url'))} {stale_note}"
                )
                continue
            approving = True
            lines.append(
                f"comment approval by {comment['author']} {show_ts(created)} "
                f"{show_or_unknown(comment.get('url'))}"
            )
            continue
        if visible.startswith(SETUP_NOTICE_OPENING):
            continue
        if visible.startswith(USAGE_LIMIT_OPENING):
            lines.append(
                f"usage-limit notice by {comment['author']} {show_ts(created)} "
                f"{show_or_unknown(comment.get('url'))}"
            )
            continue
        if is_bare_approval(comment["body"]):
            continue
        findings = True
        lines.append(
            f"comment by {comment['author']} {show_ts(created)} "
            f"{show_or_unknown(comment.get('url'))}"
        )

    for kind, login, stamp, url in dropped:
        moment = parse_ts(stamp, "outside commenter", problems)
        if newer(moment) or (unanswered and kind == "thread"):
            lines.append(
                f"ignored: outside commenter {show_or_unknown(login)} "
                f"{show_ts(moment)} {show_or_unknown(url)}"
            )

    if problems:
        raise InputError(problems)

    if findings:
        state = "findings"
    elif approving:
        state = "cleared"
    else:
        state = "pending"
    return state, lines


def cmd_review(args):
    if not re.fullmatch(r"[1-9][0-9]*", args.pr):
        sys.stderr.write(f"run-state: review PR must be a number, got {args.pr!r}\n")
        return 3

    problems = []
    since = parse_ts(args.since, "--since", problems) if args.since else None
    if problems:
        for problem in problems:
            sys.stderr.write(f"run-state: {problem}\n")
        return 3

    try:
        if args.input:
            bundle = load_json(args.input, "bundle")
            check_bundle(bundle)
        else:
            bundle = gather(args.pr)
            check_bundle(bundle)
        author = args.author or bundle.get("author")
        state, lines = classify(
            bundle, since, author, invoker=args.invoker, unanswered=args.unanswered
        )
        if args.save:
            try:
                with open(args.save, "w", encoding="utf-8") as handle:
                    json.dump(bundle, handle, indent=2)
                    handle.write("\n")
            except OSError as e:
                raise InputError([f"--save {args.save}: {e.strerror or e}"])
    except (InputError, GhError) as e:
        for problem in getattr(e, "problems", [str(e)]):
            sys.stderr.write(f"run-state: {problem}\n")
        return 3

    print(state)
    for line in lines:
        print(line)
    return 0


def check_probe(probe):
    """Every field present. Null is allowed and reads as unknown.

    An absent field means the prose that gathers the probe skipped a command.
    Reading that as a false answers with a phase nobody probed for."""
    if not isinstance(probe, dict):
        raise InputError([f"probe: expected a JSON object, got {type(probe).__name__}"])
    problems = []
    for name, kind, allowed in PROBE_FIELDS:
        if name not in probe:
            problems.append(f"probe: missing field {name}")
            continue
        value = probe[name]
        if value is None:
            continue
        if kind == "bool" and not isinstance(value, bool):
            problems.append(f"probe: {name} is {value!r}, expected a boolean")
        elif kind == "int" and (isinstance(value, bool) or not isinstance(value, int)):
            problems.append(f"probe: {name} is {value!r}, expected an integer")
        elif kind == "enum" and value not in allowed:
            problems.append(
                f"probe: {name} is {value!r}, expected one of {', '.join(allowed)}"
            )
    if problems:
        raise InputError(problems)


def flag(probe, name):
    return bool(probe[name])


def count(probe, name):
    value = probe[name]
    return 0 if value is None else int(value)


def budget_stop(row):
    """Row `row`'s answer when review time has passed its budget.

    The probe carries only the verdict, so the reason names the command that
    prints both totals rather than the totals themselves. Only row 16 offers
    deferral: rows 10, 11, and 20 stop before any triage round exists, and row 17's
    round is already repaired, so neither has an unrepaired row to defer (#240)."""
    defer = (
        ", or defer the newest round's in-scope rows not yet queued"
        if row == 16 else ""
    )
    return (
        "stop",
        f"row {row}: review time is over budget against build time; print "
        "`run-state.py budget --timing RUN_DIR/timing.log` for both totals and "
        "ask whether to stop here or raise the ratio (appends "
        f"`budget-raised <ratio>` to timing.log){defer}",
    )


def unknown_fields_stop(names):
    """The stop for null probe fields, shared by the generic check and row 1 so
    the two reasons cannot drift."""
    return (
        "stop",
        "unknown probe fields: " + ", ".join(names)
        + "; a null here would read as no, so gather them again per references/resume.md",
    )


def null_fields(probe):
    """The fields `phase_of`'s generic null check stops on, in table order.

    A module-level function so `resume_checks.py invariants` and `liveness`
    can stub it out: it reads every field, and their search splits on every
    field `phase_of` tests."""
    return [
        name
        for name, _, _ in PROBE_FIELDS
        if name not in ("pr_state", "review_state") and probe[name] is None
    ]


def phase_of(probe):
    """The Resume table, in its own order, first match wins.

    One branch per row, even where two rows answer the same phase. Rows 8 and 9
    both land on Step 3 and rows 12 and 13 both on Step 5, at different points
    inside the step, and the reason line names the point. Folding two rows
    together loses it, and leaves the table in references/resume.md with no
    branch here to fail against."""
    pr_state = probe["pr_state"]
    review_state = probe["review_state"]
    if pr_state in ("MERGED", "CLOSED"):
        # Row 1 answers before the generic null check below, so it reads this
        # field's null itself: a count that could not be read must not pass as
        # an empty queue and let cleanup delete a run with findings unfiled (#183).
        unfiled = probe["queue_unfiled_rows"]
        if unfiled is None:
            return unknown_fields_stop(["queue_unfiled_rows"])
        if unfiled > 0:
            return (
                "stop",
                "row 1: the PR is " + pr_state + " and queue_unfiled_rows is " + str(unfiled)
                + "; file or dismiss each queued row, then offer cleanup",
            )
        return "done", "row 1: the PR is " + pr_state + ", so offer cleanup and stop"
    # A null anywhere else is a probe that could not answer, and every row
    # below reads a null as "no": no branch, no run dir, no report. A transient
    # failed `git ls-remote` would then restart a run three steps in as fresh.
    # `pr_state` and `review_state` are the two fields where null is an answer
    # (no pull request yet), so they are exempt.
    unknown = null_fields(probe)
    if unknown:
        return unknown_fields_stop(unknown)
    herdr = probe["herdr_agent_state"]
    branch_anywhere = flag(probe, "branch_local") or flag(probe, "branch_remote")
    wave_tasks = count(probe, "wave_tasks")
    wave_reports = count(probe, "wave_reports")
    every_wave_report = wave_tasks > 0 and wave_reports >= wave_tasks
    redteam_rounds = count(probe, "redteam_rounds")
    redteam_clean = redteam_rounds > 0 and not flag(probe, "redteam_last_failed")
    triage_rounds = count(probe, "triage_rounds")
    repair_reports = count(probe, "repair_reports")
    # The Nth round is the capped one, not the one after it: with the default
    # of 2, round 1 is repaired and round 2 is answered and queued (#159).
    max_review_rounds = count(probe, "max_review_rounds")
    # #230: with the review loop on, no round is capped and the budget stop ends repair.
    at_review_cap = triage_rounds > 0 and triage_rounds >= max_review_rounds and not flag(probe, "review_loop")
    # Rows 10, 11, 20, 16, and row 17's item-1 and re-fire legs each start another review
    # cycle, and only those are gated. Rows past them publish, reply to, or
    # report on work already done, and stopping there would strand it. On
    # cambium #23/#26, about 50 min of build drew about 5 h of review.
    over_budget = flag(probe, "review_over_budget")
    # Step 7 has repaired the newest triage round, so Step 8 item 1 owes it a
    # reproducer, a re-fire, or both (#369).
    open_repair = pr_state == "OPEN" and flag(probe, "newest_repair_report")

    if herdr == "working":
        return "wait", "row 2: the herdr agent is working; wait and re-probe"
    if herdr == "blocked":
        return "stop", "row 3: the herdr agent is blocked; show its UI and stop"
    # Step 5 item 2 rewrites base_sha after every proven rebase (#137), so a
    # base that has drifted from the live merge-base is a rebase nobody
    # recorded, and every review after it diffs other merged PRs as this
    # change. On cambium #78 the file held f08cc20 while the real merge-base
    # was 3d6209f. Row 12's state goes first: a rebase stopped on a conflict,
    # or finished by hand, is the one Step 5 item 2 is about to record.
    base_state = probe["base_sha_state"]
    if base_state in ("not-merge-base", "not-ancestor") and not (
        flag(probe, "conflict") or flag(probe, "rebase_in_progress")
    ):
        if base_state == "not-ancestor":
            return (
                "stop",
                "base_sha mismatch (not-ancestor): RUN_DIR/base_sha is not an ancestor "
                "of the branch, so a diff from it reads commits the branch never had; "
                "the default branch was rewritten or the file was edited by hand, so "
                "stop for a human",
            )
        # An adopted run's branch is the PR head, so issue-<N> names a branch
        # it doesn't have. It never rebases either, so a drifted base is
        # someone else's merge or rebase of DEFAULT into the head.
        if flag(probe, "adopted"):
            return (
                "stop",
                "base_sha mismatch (not-merge-base): RUN_DIR/base_sha is not the live "
                "merge-base of origin/<DEFAULT> and the branch, so every later review would "
                "diff against a base the branch has left; an adopted run never rebases, so "
                "whoever merged or rebased origin/<DEFAULT> into <BRANCH> moved it; if that "
                "move stands, write git merge-base origin/<DEFAULT> <BRANCH> to it and "
                "re-invoke, else stop for a human",
            )
        return (
            "stop",
            "base_sha mismatch (not-merge-base): RUN_DIR/base_sha is not the live "
            "merge-base of origin/<DEFAULT> and the branch, so every later review would "
            "diff against a base the branch has left; if this run's own rebase finished "
            "before Step 5 item 2 rewrote the file, write git merge-base "
            "origin/<DEFAULT> issue-<N> to it and re-invoke, else stop for whoever "
            "rebased the branch",
        )
    # Row 21. herdr reads `done` once the worker ends its turn, which can be
    # before a background suite finishes and the worker writes its report. On
    # #379's lane in wave-378-379 row 7 would have reverted that finished,
    # unreported edit. A listed agent may still hold the task, so the run
    # checks the task's tree instead of reverting; only `absent` reaches row
    # 7's revert. The branch, base_sha, and baseline legs keep this row off
    # rows 5 and 6 and row 7's Step 1 leg. A commit on an unreported task's
    # paths is row 7's stop, which never reverts, so this row leaves it there.
    if (
        herdr in ("idle", "done")
        and branch_anywhere
        and flag(probe, "has_waves")
        and flag(probe, "base_sha")
        and flag(probe, "baseline")
        and wave_reports < wave_tasks
        and count(probe, "self_reviews") == 0
        and count(probe, "wave_unreported_committed") == 0
    ):
        return (
            "wait",
            f"row 21: the herdr agent is {herdr} and {wave_reports} of {wave_tasks} wave tasks "
            "count as reported; check each unreported task in the lowest wave holding one "
            "as row 21's Resume at cell says, and revert nothing",
        )
    # Row 19. An adopted run has a branch and no plan, so row 6 would send it
    # to the plan gate on every resume. It never rebases, so a rebase in its
    # tree is someone else's, and rows 4 through 13 read a build and a publish
    # it never makes. Like row 16's "on to row 17", it falls through to row 14.
    adopted = flag(probe, "adopted")
    if adopted:
        if flag(probe, "conflict") or flag(probe, "rebase_in_progress"):
            return (
                "stop",
                "row 19: an adopted pull request has a rebase in progress, which this "
                "run never starts; finish or abort it, then re-invoke",
            )
        if triage_rounds == 0:
            return "6", "row 19: an adopted pull request with no triage round yet; run Step 6's first adopted pass"
    if not adopted:
        if not branch_anywhere and not flag(probe, "run_dir"):
            return "0", "row 4: no branch anywhere and no run dir, so this issue is fresh"
        # Ahead of every read of the Waves table, branch or no branch: the
        # recap's shape line comes from divvy-up, so plan.md already holds a
        # table nobody approved, and row 7 would build it. base_sha ends the wait:
        # Step 1 is its first writer and runs only after a yes, and a run approved
        # before Step 0 deleted the draft on a yes still has one beside its reports.
        if flag(probe, "run_dir") and flag(probe, "draft_plan") and not flag(probe, "base_sha"):
            return "0", "row 5: a drafted plan is waiting for an answer; resume at the recap"
        if flag(probe, "run_dir") and not branch_anywhere:
            # Step 0 writes plan.md's Waves table before Step 1 makes the branch,
            # so a stop between the two is a live run, not a dead one: the table
            # is the gate's own artifact, and archiving it re-ran the gate.
            if flag(probe, "has_waves"):
                return "0", "row 5: the gate ran but Step 1 never created the branch; resume at the confirmation, then Step 1"
            return "0", "row 5: a run dir with no branch anywhere; move it to closed/ first"
        if branch_anywhere and not flag(probe, "has_waves"):
            return (
                "0",
                "row 6: the branch exists but plan.md has no ## Waves table; resume at the plan "
                "gate, or, where plan.md is missing, move the run dir to closed/ and run Step 0 "
                "from item 2",
            )
        # Step 1 ends by writing base_sha and baseline.txt, and every later gate
        # reads them. A run that stopped inside Step 1 has the branch and the Waves
        # table and none of the reports, which used to read as "resume at wave 0"
        # and dispatched workers with no fixed point and no baseline.
        if flag(probe, "has_waves") and not (flag(probe, "base_sha") and flag(probe, "baseline")):
            return "1", "row 7: the Waves table is written but Step 1 left no base_sha or baseline.txt; resume at Step 1"
        # The wave legs end once a self-review exists, because Step 3 writes
        # one only after every wave settles. Past that point a dirty wave-owned
        # path is a repair's uncommitted edit, and reading it as an unreported
        # task stopped the run instead of resuming the repair at row 9, 10, or
        # 16 (#147).
        # A `## Waves` table with no numbered task row passes check-plan.py's
        # has_waves but gives wave_tasks 0, so every wave leg below misses and a
        # stray rebase sent it to row 12's publish of a build that never ran
        # (invariants, #148). Nothing in the write order makes this table and
        # no step can fill it unattended.
        if flag(probe, "has_waves") and wave_tasks == 0 and count(probe, "self_reviews") == 0:
            return "stop", "row 7: plan.md's ## Waves table has no task rows; fix the table, then re-invoke"
        if flag(probe, "has_waves") and wave_reports < wave_tasks and count(probe, "self_reviews") == 0:
            # A commit past base_sha on an unreported task's owned paths is a
            # gated wave whose report is missing, not a half-written one. On
            # cambium #78 a filename glob read five committed waves as 0 of 5,
            # and this row's revert would have thrown them away.
            committed = count(probe, "wave_unreported_committed")
            if committed > 0:
                return (
                    "stop",
                    f"row 7: {wave_reports} of {wave_tasks} wave tasks count as reported, but "
                    f"{committed} unreported task(s) own paths a commit in git log "
                    "base_sha..HEAD touched; the reports and git log disagree, so stop "
                    "rather than revert committed work",
                )
            return "2", f"row 7: {wave_reports} of {wave_tasks} wave tasks count as reported (a report, clean owned paths, and a gate marker, or a commit where no gated/ exists); resume at that wave"
        if every_wave_report and count(probe, "self_reviews") == 0:
            return "3", "row 8: every wave report is in and no self-review; resume at the code-review invocation"
        if count(probe, "self_reviews") > 0 and not flag(probe, "build_final"):
            return "3", "row 9: a self-review with no build-final report; resume at the fix dispatch"
        if flag(probe, "build_final") and redteam_rounds == 0:
            if over_budget:
                return budget_stop(10)
            return "4", "row 10: a build-final report with no red-team round yet"
        # A failed round owns the run until a later round is clean. Which way it
        # resumes turns on order, not on counts: a repair report that predates the
        # failed round is the code that round just refuted, and re-running the
        # round over it re-tests unchanged code. Two failed rounds in a row is
        # Step 4's stop, and a resume that kept cycling past it would never honor
        # the stop.
        # A failed round under an open PR's repair report is Step 8 item 1's,
        # and row 17 resumes it inside Step 8 (#369). A conflict or a rebase in
        # progress keeps it here, since row 12 below would publish a refuted round.
        if (
            flag(probe, "build_final")
            and flag(probe, "redteam_last_failed")
            and not (
                open_repair
                and not (flag(probe, "conflict") or flag(probe, "rebase_in_progress"))
            )
        ):
            if flag(probe, "redteam_failed_twice") and not flag(probe, "redteam_stop_answered"):
                return "stop", "row 10: two red-team rounds in a row failed; stop and report with the evidence"
            if over_budget:
                return budget_stop(10)
            if flag(probe, "repair_after_last_round"):
                return "4", "row 10: the newest red-team round failed and a repair followed it; run round k+1"
            return "4", "row 10: the newest red-team round failed and no repair has followed it; dispatch the repair"
        # `ar_complete` reads Step 4's record of adversarial-review's final ledger
        # state, not its run directory: the directory exists from that skill's
        # preflight onward, and a review interrupted after preflight left one
        # behind that this row once took for a finished review.
        # `trigger_fired` is three-valued. A run that stopped after its clean
        # round file but before Step 4 wrote trigger.txt has no verdict, and a
        # bool read that as "no" and let row 13 publish a diff whose trigger was
        # never evaluated.
        trigger = probe["trigger_fired"]
        if redteam_clean and trigger == "absent":
            if over_budget:
                return budget_stop(11)
            return "4", "row 11: red-team is clean and trigger.txt is not written yet; resume at the trigger"
        if redteam_clean and trigger == "yes" and not flag(probe, "ar_complete"):
            if over_budget:
                return budget_stop(11)
            return "4", "row 11: trigger.txt says fired and adversarial-review has not finished"
        # #362: Step 4 runs the build review while round 1's reproducer runs, so
        # that review covers the HEAD before any red-team repair. Pre-PR only:
        # after a triage round, a diff from an old red-team base reads the
        # triage repair's lines as this repair's.
        if (
            redteam_clean
            and trigger != "absent"
            and triage_rounds == 0
            and flag(probe, "redteam_repair_diff_triggers")
        ):
            if over_budget:
                return budget_stop(20)
            return (
                "4",
                "row 20: red-team is clean over a red-team repair whose own diff from "
                "redteam-repair-base-<k> hits a money, authz, or schema trigger row, and "
                "its re-fire has not settled; resume at Step 4 item 4's repair re-fire, "
                "from the matcher where trigger-redteam-repair-<k>.txt is absent, else "
                "at the adversarial-review invocation",
            )
        if flag(probe, "conflict") or flag(probe, "rebase_in_progress"):
            return "5", "row 12: a rebase conflict is in progress; resume at Step 5 item 1"
        # A review repair committed at Step 7 is also "ahead of origin" with a clean
        # build red-team behind it, and that belongs to row 17 (red-team the repair,
        # then push and reply), never to a fresh publish.
        if (
            redteam_clean
            and trigger != "absent"
            and triage_rounds == 0
            and (pr_state is None or flag(probe, "ahead_of_origin"))
        ):
            return "5", "row 13: red-team is clean, the trigger is recorded, no triage round yet, and the branch is unpublished or ahead of origin"
    # Step 8 item 2 pushes before item 1 red-teams the repair (#369), so a
    # stop between the two leaves a pushed repair with no reproducer round
    # newer than its report, or a failed round whose routing hasn't finished,
    # under a `pending` or `findings` review with no reply owed. Rows 14 and 15
    # would poll or triage past it and nothing would red-team the repair, so
    # row 17 takes it. The item-1 leg needs the repair pushed: an unpushed
    # repair still owes Step 8's capture and push, which row 17's push leg
    # below runs with no budget gate, so over budget it pushes before anything
    # stops. Rows 14 and 15 skip both, or the poll strands an unpushed repair.
    # A failed newest round means item 2 already pushed the repair, since
    # Step 4 never finishes on one and item 1 runs only after the push. The
    # round's red-team repair puts HEAD ahead of origin again, and pushing it
    # before round k+1 answers ships code nobody verified, so the failed round
    # outranks the push leg.
    awaiting_item1 = open_repair and (
        flag(probe, "repair_after_last_round") or flag(probe, "redteam_last_failed")
    )
    item1_failed = awaiting_item1 and flag(probe, "redteam_last_failed")
    # A clean round over item 1's red-team repair still owes Step 4 item 4's
    # re-fire before anything pushes, ahead or not: item 2's rebase can orphan
    # redteam-repair-base-<k>, and the field then reads false with the re-fire
    # never run. The field reads a base older than the newest repair report as
    # Step 4's, so only item 1's own base reaches here.
    redteam_refire_pending = (
        open_repair and redteam_clean and flag(probe, "redteam_repair_diff_triggers")
    )
    item1_pending = (
        item1_failed
        or redteam_refire_pending
        or (awaiting_item1 and not flag(probe, "ahead_of_origin"))
    )
    # Defined here so rows 14 and 15 can skip it; row 17 explains it below.
    refire_pending = (
        open_repair
        and (count(probe, "triage_blocking_rows") > 0 or flag(probe, "repair_diff_triggers"))
        and not flag(probe, "repair_ar_settled")
        and not flag(probe, "ahead_of_origin")
    )
    # Rows 14 and 15 skip all of it, and an unpushed repair too: once the
    # re-fire settles, item 1's red-team repair is still ahead of origin with
    # nothing awaiting item 1, and a poll would strand it unpushed. A pushed
    # repair's own re-fire counts too: push-first lets the next review land
    # before it settles, and a new triage round stops tracking it (#478).
    step8_owed = (
        awaiting_item1
        or redteam_refire_pending
        or refire_pending
        or (open_repair and flag(probe, "ahead_of_origin"))
    )
    # Step 8 pushes before it replies, so a stop between those two leaves rows
    # that still owe a reply under a review that now reads `pending`. Without
    # this guard the poll preempts row 17 and the old findings are never
    # answered.
    if (
        pr_state == "OPEN"
        and review_state == "pending"
        and count(probe, "triage_rows_unanswered") == 0
        and not flag(probe, "deferred_comment_needed")
        and not step8_owed
    ):
        return "6", "row 14: the PR is open and no review has landed since the last push; keep polling"
    if (
        pr_state == "OPEN"
        and review_state == "findings"
        and not flag(probe, "triage_newer_than_since")
        and not step8_owed
    ):
        return "6", "row 15: the PR has findings and no triage round newer than SINCE"
    # Counted totals cannot say whether the newest round was repaired: an
    # all-queued round writes no repair report on purpose, so one queued round
    # followed by a repaired one has two rounds and one report, and a count
    # comparison re-dispatches a repair that already landed.
    if (
        triage_rounds > 0
        and count(probe, "triage_inscope_rows") > 0
        and not flag(probe, "newest_repair_report")
    ):
        # A fresh review of new code nearly always finds something, so an
        # uncapped loop let P2 threads hold a lane in repair indefinitely. A
        # round at the cap is never repaired, so it gets no repair report and
        # would match this row forever if it answered Step 8 here; it falls
        # through to row 17's replies instead. Only an in-scope P0 or blocking
        # row stops it: queueing one ships a known blocker, and repairing it
        # breaks the cap, so that call goes to a human. The cap is checked
        # before the budget because a capped round starts no review cycle,
        # and a budget stop here stranded its replies.
        if at_review_cap:
            stop_rows = count(probe, "triage_stop_rows")
            if stop_rows > 0:
                return (
                    "stop",
                    f"row 16: the newest triage round is at the review round cap "
                    f"({triage_rounds} of {max_review_rounds}) and holds {stop_rows} "
                    "in-scope P0 or blocking row(s), which the cap never queues; stop and "
                    "report the blocker to a human",
                )
        elif over_budget:
            return budget_stop(16)
        else:
            return "7", "row 16: the newest triage round has in-scope rows and no repair report of its own"
    # Step 8 item 1's leg: the reproducer has not answered the repair
    # (`item1_pending`), or its re-fire has not settled. A repair is a candidate
    # for adversarial-review when its triage round held a P0, P1, or blocking
    # row, or when its own diff hits a money, authz, or schema trigger row: a
    # reviewer can label a real blocker P2 (#162). Step 8 item 1's reading
    # then settles it, and a `fired: no` there sets repair_ar_settled (#120).
    # One with neither gets the
    # reproducer and moves on. `repair_diff_triggers` reads the repair's diff
    # alone, since the whole branch already fired the trigger at Step 4.
    # The reason names the reproducer first: `repair_ar_settled` is false until
    # a file exists, which includes a stop before the reproducer ran.
    # Re-firing after every repair ran cambium #23/#26 to 7 cycles per lane,
    # because each fix drew a new advisory and the review never came back
    # empty. `repair_ar_settled` is also true where the repair's own trigger
    # re-evaluation said `fired: no`, so a P1 repair with no trigger-table hit
    # doesn't wait on a review nobody will run.
    # Like the item-1 leg, it needs the repair pushed (#369). Item 1 runs after
    # item 2's push, so an unpushed candidate takes the push leg first, and a
    # budget stop can't leave it unpushed.
    if item1_pending or refire_pending:
        if item1_pending and flag(probe, "redteam_failed_twice"):
            return "stop", "row 17: two red-team rounds in a row failed; stop and report with the evidence"
        if over_budget:
            return budget_stop(17)
        push_guard_note = (
            "; item 2 pushes only where local HEAD is ahead of origin, so a "
            "pushed repair is not pushed again"
        )
        # Item 1's failed round routes before the re-fire, so
        # adversarial-review runs only over code a round has cleared.
        if item1_failed:
            # A failed round with no repair after it owes the repair dispatch,
            # as row 10 says, since a second reproducer round would re-test the
            # code the first round refuted.
            if not flag(probe, "repair_after_last_round"):
                return (
                    "8",
                    "row 17: the pushed repair's newest reproducer round failed and "
                    "no red-team repair has followed it; resume at Step 8 item 1 at "
                    "the red-team repair dispatch" + push_guard_note,
                )
            return (
                "8",
                "row 17: the pushed repair's newest reproducer round failed and a "
                "red-team repair has followed it; resume at Step 8 item 1 at round "
                "k+1, and push the red-team repair only once a round is clean",
            )
        if redteam_refire_pending:
            return (
                "8",
                "row 17: item 1's newest reproducer round is clean over a red-team "
                "repair whose own diff from redteam-repair-base-<k> hits a money, "
                "authz, or schema trigger row, and its re-fire has not settled; "
                "resume at Step 8 item 1 at Step 4 item 4's repair re-fire, from the "
                "matcher where trigger-redteam-repair-<k>.txt is absent, else at the "
                "adversarial-review invocation, and push the red-team repair only "
                "once the re-fire settles",
            )
        if not refire_pending:
            return (
                "8",
                "row 17: the pushed repair has no reproducer round newer than its "
                "report; resume at Step 8 item 1 at the reproducer" + push_guard_note,
            )
        return (
            "8",
            "row 17: the repaired triage round held a P0, P1, or blocking row, "
            "or the repair's own diff hits a money, authz, or schema trigger row, "
            "and the repair's adversarial-review has not settled; resume at "
            "Step 8 item 1 from the reproducer where trigger-repair-<k>.txt is "
            "absent, else at the adversarial-review invocation" + push_guard_note,
        )
    # Post-PR only: Step 8 pushes and replies but never opens a pull request,
    # so a repair with no PR behind it belongs to row 10 (unverified) or row
    # 13 (clean), never here. The repair-report leg still stands alone: a
    # post-PR repair round may have no triage round of its own.
    # An owed deferred-findings comment reaches Step 8 on its own. A worker's
    # open plan_concerns row (open: true or no open field) lands in the queue at Step 4, before any triage round
    # or repair report exists, and a resume that required one of those first
    # matched no row at all and stranded the run.
    # A capped round reads as all-queued here: it has in-scope rows and, under
    # --max-review-rounds 1, no repair report anywhere, so a stop between the
    # deferred comment and the replies fell through to row 18 with replies owed.
    if pr_state == "OPEN" and (
        flag(probe, "deferred_comment_needed")
        or (
            (
                repair_reports > 0
                or (triage_rounds > 0 and count(probe, "triage_inscope_rows") == 0)
                or at_review_cap
            )
            and (flag(probe, "ahead_of_origin") or count(probe, "triage_rows_unanswered") > 0)
        )
    ):
        return (
            "8",
            "row 17: the deferred-findings comment is owed, or a repair report or an "
            "all-queued or capped triage round leaves work unpushed or a triage row unanswered",
        )
    if pr_state == "OPEN" and review_state == "cleared":
        return "done", "row 18: the PR is open and the review is cleared; print the final report"
    # `findings` never clears itself: resolving is the reviewer's act, and a
    # queue-only round pushes nothing, so SINCE never moves past the threads
    # it answered. Once rows 15 through 17 find nothing left to do, the run
    # is finished with this round and waits on the reviewer.
    if pr_state == "OPEN" and review_state == "findings" and flag(probe, "triage_newer_than_since"):
        return "done", "row 18: every finding is answered and the queue is published; print the final report and wait on the reviewer"
    return (
        "stop",
        "no resume row matches this probe; gather it again per references/resume.md",
    )


HERDR_STATES = ("working", "blocked", "idle", "done", "absent")

GIT_TIMEOUT = 60

# The installed sibling Step 0 already refuses to run without, found beside
# this skill rather than on PATH or relative to the caller's cwd.
MATCH_TRIGGERS = (
    Path(__file__).resolve().parents[2] / "adversarial-review" / "scripts" / "match-triggers.py"
)
# Called by path for the same reason: a copy would freeze the fold and the
# outcome names upstream owns.
LEDGER = Path(__file__).resolve().parents[2] / "adversarial-review" / "scripts" / "ledger.py"

# grep's [[:space:]] and \s, spelled out: Python's \s also matches Unicode
# spaces, which neither the vendored parser nor the old grep did.
_WS = "[ \t\r\f\v]"
WAVES_HEADING = re.compile(rf"^{_WS}*## Waves{_WS}*$")
TABLE_LINE = re.compile(rf"^{_WS}*\|")
NUMBERED_ROW = re.compile(rf"^{_WS}*\|{_WS}*[0-9]+{_WS}*\|")
TRIAGE_ROUND = re.compile(r"round-([0-9]+)\.md")
SINCE_HEADING = re.compile(r"# Triage round .* since ([^ ]*)")
QUEUE_ROW = re.compile(r"^\| [0-9]+ \|")
SEPARATOR_CELL = re.compile(r":?-+:?")

GATHERERS = {}


class ProbeError(Exception):
    """One field could not be answered. `probe` prints it and writes null."""


class ProbeContext:
    """What every gatherer reads: RUN_DIR, the work tree, the branch, and the
    bundle. The branch is `issue-<N>`, or an adopted pull request's head, and
    the tree is the worktree holding it, found from ROOT. `invoker` is the
    adopted run's second self login, None on any other run."""

    def __init__(self, run_dir, tree, branch, bundle, author, herdr_state, review_state, invoker=None):
        self.run_dir = run_dir
        self.tree = tree
        self.branch = branch
        self.bundle = bundle
        self.author = author
        self.invoker = invoker
        self.herdr_state = herdr_state
        self.review_state = review_state
        self._remote = None

    def git(self, *args):
        return run_git(self.tree, *args)

    def path(self, *parts):
        return self.run_dir.joinpath(*parts)

    def git_ok(self, *args):
        """stdout of a git call that has to succeed, else ProbeError."""
        done = self.git(*args)
        if done.returncode != 0:
            raise ProbeError(git_failure(args, done))
        return done.stdout

    def branch_local(self):
        done = self.git("show-ref", "--verify", "--quiet", f"refs/heads/{self.branch}")
        if done.returncode in (0, 1):
            return done.returncode == 0
        raise ProbeError(git_failure(("show-ref",), done))

    def branch_remote(self):
        """The live remote's answer, asked once per probe. `ls-remote` exit 2
        is no such branch; any other failure, no network included, raises."""
        if self._remote is None:
            done = self.git("ls-remote", "--exit-code", "--heads", "origin", self.branch)
            if done.returncode == 0:
                self._remote = True
            elif done.returncode == 2:
                self._remote = False
            else:
                self._remote = ProbeError(git_failure(("ls-remote", "origin"), done))
        if isinstance(self._remote, ProbeError):
            raise self._remote
        return self._remote


def run_git(tree, *args):
    # No prompt: a credential helper waiting on a terminal would hang the
    # probe past its timeout instead of answering null.
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0")
    return subprocess.run(
        ["git", "-C", str(tree), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="surrogateescape",
        timeout=GIT_TIMEOUT,
        env=env,
    )


def git_failure(args, done):
    why = " ".join((done.stderr or "").split())[:200]
    return f"git {' '.join(args)}: exit {done.returncode}" + (f": {why}" if why else "")


def gatherer(name):
    def register(fn):
        GATHERERS[name] = fn
        return fn

    return register


def read_text(path):
    with open(path, encoding="utf-8", errors="surrogateescape") as handle:
        return handle.read()


def read_or_none(path):
    """The file's text, or None where it does not exist. Any other read
    failure raises: a file that exists and can't be read is not an absent one."""
    try:
        return read_text(path)
    except FileNotFoundError:
        return None


def first_line(path):
    text = read_or_none(path)
    return None if text is None else text.split("\n", 1)[0]


def chomp(text):
    """What `$(cat FILE)` gives: trailing newlines gone, nothing else."""
    return text.rstrip("\n")


def find_count(directory, pattern):
    """`find DIR -name PATTERN | wc -l`: entries at any depth, 0 with no DIR."""
    total = 0
    for _, dirs, files in os.walk(directory):
        total += sum(1 for name in dirs + files if fnmatch.fnmatchcase(name, pattern))
    return total


def _round_number(name):
    digits = re.findall(r"[0-9]+", name)
    return int(digits[-1]) if digits else -1


def newest_by_mtime(directory, pattern):
    """Entries of DIR matching PATTERN, newest first, as `ls -t` orders them,
    with a tie going to the higher round number. For the fields whose
    resume.md row reads the newest round by file time."""
    try:
        names = [n for n in os.listdir(directory) if fnmatch.fnmatchcase(n, pattern)]
    except FileNotFoundError:
        return []
    paths = [directory / n for n in names]
    return sorted(
        paths, key=lambda p: (p.stat().st_mtime_ns, _round_number(p.name)), reverse=True
    )


def newest_round_by_k(directory):
    """`(k, path)` of the highest-numbered `round-<k>.md`, or None.

    By number, never by file time: Step 8 writes reply URLs into a round
    after the push that answers it, so an answered earlier round can be the
    newest file on disk (#139)."""
    try:
        names = os.listdir(directory)
    except FileNotFoundError:
        return None
    rounds = []
    for name in names:
        match = TRIAGE_ROUND.fullmatch(name)
        if match:
            rounds.append((int(match.group(1)), match.group(1), directory / name))
    if not rounds:
        return None
    _, k, path = max(rounds)
    return k, path


def triage_table(path):
    """`(columns, rows)` of a triage round's table: header names to field
    index, and each body row's fields split on `|`.

    Escaped `\\|` pipes drop before the split so a quoted `\\|\\|` can't shift a
    column. The first pipe-table line is the header, the separator row is
    skipped, and the table ends at the first non-table line after it."""
    columns = None
    rows = []
    for line in read_text(path).split("\n"):
        line = line.replace("\\|", "")
        if not TABLE_LINE.match(line):
            if columns is not None:
                break
            continue
        fields = line.split("|")
        if columns is None:
            columns = {}
            for index, field in enumerate(fields):
                columns.setdefault(squeeze(field), index)
            continue
        cells = [squeeze(f) for f in fields[1:]]
        if cells and all(not c or SEPARATOR_CELL.fullmatch(c) for c in cells):
            continue
        rows.append(fields)
    return columns or {}, rows


def squeeze(text):
    """A cell with its spaces and tabs dropped, as the old awk compared it:
    `in scope` reads `inscope`, and a padded `P0` reads `P0`."""
    return re.sub(r"[ \t]", "", text)


def cell(fields, index):
    return squeeze(fields[index]) if index < len(fields) else ""


def owed_scope(text):
    """True when a Scope cell, squeezed as `cell()` squeezes it, begins `inscope`
    and not `inscope;queued:`. A queued row is deferred, by the review round cap
    or by a human at a stop, so Step 7 owes it no repair and the cap has no
    blocker to ship in it. Only the Scope cell decides: a reply lands at Step 8,
    after row 16 has already read the round, and `queue.md` also holds
    out-of-scope and worker rows. Both gatherers that read Scope call this, so
    their readings can't drift apart."""
    text = squeeze(text)
    return text.startswith("inscope") and not text.startswith("inscope;queued:")


def waves_rows(text):
    """The `## Waves` table's lines and no others. The table ends at its first
    non-table line, where the vendored parser ends it. Takes plan text rather
    than ctx so `scoped-cmd`, which reads a plan path with no RUN_DIR, parses
    the table the gatherers parse."""
    if text is None:
        return []
    rows = []
    in_section = False
    started = False
    for line in text.split("\n"):
        if WAVES_HEADING.match(line):
            in_section = True
            continue
        if not in_section:
            continue
        if TABLE_LINE.match(line):
            started = True
            rows.append(line)
        elif started:
            break
    return rows


def wave_tasks_rows(text):
    """`(wave, task, owned paths, done when)` per task row, as the vendored
    parser reads the cells: each loses only its outer spaces and tabs, so
    `my task` and `docs/my notes.md` keep theirs, and paths split on commas.
    A row with no Done when cell reads as an empty one."""
    tasks = []
    for line in waves_rows(text):
        cells = [c.strip(" \t") for c in line.split("|")]
        wave = cells[1] if len(cells) > 1 else ""
        task = cells[2] if len(cells) > 2 else ""
        owned = re.sub(r"[ \t]*,[ \t]*", ",", cells[3] if len(cells) > 3 else "")
        done = cells[5] if len(cells) > 5 else ""
        if re.fullmatch(r"[0-9]+", wave) and task:
            tasks.append((wave, task, owned, done))
    return tasks


def owned_paths(owned):
    # Bash's IFS=, split: a trailing comma ends the list rather than naming an
    # empty path.
    parts = owned.split(",")
    if parts and parts[-1] == "":
        parts.pop()
    return parts


def reported(ctx, wave, task):
    return (
        ctx.path("reports", f"{wave}-{task}.json").is_file()
        or ctx.path("reports", f"{task}.json").is_file()
    )


@gatherer("herdr_agent_state")
def g_herdr_agent_state(ctx):
    """herdr's answer for the issue agent, passed in by `--herdr-state`.
    Rows 2 and 3 outrank every RUN_DIR row: an agent still `working` is
    waited on rather than duplicated by a second dispatch into its tree."""
    return ctx.herdr_state


@gatherer("branch_local")
def g_branch_local(ctx):
    """`refs/heads/<BRANCH>` exists in the repo."""
    return ctx.branch_local()


@gatherer("branch_remote")
def g_branch_remote(ctx):
    """origin has BRANCH, asked of the live remote. No origin, or no
    answer from it, is null rather than a no."""
    return ctx.branch_remote()


@gatherer("run_dir")
def g_run_dir(ctx):
    """RUN_DIR exists. Read, never created: a probe that made it would turn a
    fresh issue into row 5's dead run."""
    return ctx.run_dir.is_dir()


@gatherer("draft_plan")
def g_draft_plan(ctx):
    """Whether this run's drafted plan is on disk. The recap is owed only while
    `base_sha` is absent, since a run approved earlier can still hold a draft."""
    return ctx.path("draft-plan.md").is_file()


@gatherer("base_sha")
def g_base_sha(ctx):
    """Step 1's last write, with `baseline`. Row 7 sends a run missing either
    back to Step 1 rather than dispatching workers against no fixed point."""
    return ctx.path("base_sha").is_file()


@gatherer("baseline")
def g_baseline(ctx):
    """`baseline.txt` exists; see `base_sha`."""
    return ctx.path("baseline.txt").is_file()


def default_branch(ctx):
    """origin's default branch, from the live remote's HEAD symref.

    SKILL.md resolves DEFAULT with `gh repo view`, which `probe` never calls;
    a GitHub remote's HEAD names the same branch."""
    out = ctx.git_ok("ls-remote", "--symref", "origin", "HEAD")
    for line in out.split("\n"):
        match = re.match(r"ref: refs/heads/(\S+)\tHEAD$", line)
        if match:
            return match.group(1)
    raise ProbeError("git ls-remote --symref origin HEAD: origin names no default branch")


@gatherer("base_sha_state")
def g_base_sha_state(ctx):
    """`current` where the file holds the live merge-base of origin/<DEFAULT>
    and the branch; `not-merge-base` where it is an ancestor but not that
    merge-base, which an unrecorded rebase leaves; `not-ancestor` where the
    branch never had it; `absent` with no file, or no issue branch locally or
    on origin, which rows 4 through 7 own. Null where the branch survives only
    on origin, since no row owns that run, and where git can't answer. An empty
    file is null too: Step 5 item 2 writes only once `git merge-base`
    resolves, so an empty file is a write that went wrong (#137). It reads
    refs rather than HEAD, so a rebase stopped mid-way still reads `current`."""
    base_file = ctx.path("base_sha")
    if not base_file.is_file():
        return "absent"
    if not ctx.branch_local():
        # ls-remote exit 2 is no such branch; the branch on origin alone, or
        # an origin that can't answer, is a run no row owns.
        try:
            return "absent" if ctx.branch_remote() is False else None
        except ProbeError:
            return None
    base = chomp(read_text(base_file))
    if not base:
        return None
    done = ctx.git("merge-base", "--is-ancestor", base, ctx.branch)
    if done.returncode == 1:
        return "not-ancestor"
    if done.returncode != 0:
        raise ProbeError(git_failure(("merge-base", "--is-ancestor"), done))
    default = default_branch(ctx)
    merge_base = chomp(ctx.git_ok("merge-base", f"origin/{default}", ctx.branch))
    return "current" if merge_base == base else "not-merge-base"


@gatherer("pr_state")
def g_pr_state(ctx):
    """The bundle's `state`; null with no bundle, which phase reads as no
    pull request yet."""
    return None if ctx.bundle is None else ctx.bundle["state"]


@gatherer("review_state")
def g_review_state(ctx):
    """`review`'s answer on an OPEN bundle against SINCE; null with no bundle,
    and null on a MERGED or CLOSED one, which row 1 ends before any row reads
    this. Scored before any gatherer runs, since an OPEN bundle that can't be
    scored exits 3 rather than reading as no pull request."""
    return ctx.review_state


@gatherer("has_waves")
def g_has_waves(ctx):
    """plan.md has a `## Waves` heading, whitespace allowed on either side,
    because the vendored parser strips the line before comparing, and a
    column-1 match sent an indented table back to row 6's plan gate on every
    invocation."""
    text = read_or_none(ctx.path("plan.md"))
    return text is not None and any(WAVES_HEADING.match(l) for l in text.split("\n"))


@gatherer("wave_tasks")
def g_wave_tasks(ctx):
    """Numbered rows of the Waves table and no other. A cut that ran to the
    next `## ` heading counted a numbered row under a `### ` heading inside the
    section. Whitespace-tolerant inside the row, for a compact
    `|0|one|a.py|sonnet|done||`, and ahead of it, for an indented table."""
    return sum(1 for line in waves_rows(read_or_none(ctx.path("plan.md"))) if NUMBERED_ROW.match(line))


@gatherer("wave_reports")
def g_wave_reports(ctx):
    """Tasks, not files, that count as reported: a report under either name
    Step 2 writes, clean owned paths, and gate evidence, which is Step 3's
    `gated/<wave>-<task>` marker, or, on a run with no `gated/` directory, a
    commit in `git log <base_sha>..HEAD` on its owned paths. A report is the
    worker's word and never says the gate ran; dirty owned paths say it did
    not. A run that writes markers counts only markers, since an earlier
    wave's commit on a shared path would pass a later task whose gate never
    ran. A filename glob read five committed waves on cambium #78 as 0 of 5.
    A git status or log that fails is null."""
    base = chomp(read_or_none(ctx.path("base_sha")) or "")
    has_gated = ctx.path("gated").is_dir()
    counted = 0
    failures = []
    for wave, task, owned, _ in wave_tasks_rows(read_or_none(ctx.path("plan.md"))):
        if not reported(ctx, wave, task):
            continue
        paths = owned_paths(owned)
        if owned:
            done = ctx.git("status", "--porcelain", "--untracked-files=all", "--", *paths)
            if done.returncode != 0:
                failures.append(git_failure(("status",), done))
                continue
            if chomp(done.stdout):
                continue
        if ctx.path("gated", f"{wave}-{task}").is_file():
            counted += 1
            continue
        # With no range or no paths there is nothing for git log to read, and
        # git log with no paths reads the whole tree.
        if not base or not owned or has_gated:
            continue
        done = ctx.git("log", "--format=%H", f"{base}..HEAD", "--", *paths)
        if done.returncode != 0:
            failures.append(git_failure(("log",), done))
        elif chomp(done.stdout):
            counted += 1
    if failures:
        raise ProbeError(failures[0])
    return counted


@gatherer("wave_unreported_committed")
def g_wave_unreported_committed(ctx):
    """Tasks `wave_reports` does not count, with no report or a report beside
    dirty owned paths, whose owned paths a commit in `git log
    <base_sha>..HEAD` touched. Only the orchestrator commits, so that is
    committed work whose report is missing, and row 7 stops on it rather than
    reverting. A reported task with clean paths is skipped: with no gate
    evidence it has no commit either. A missing or empty `base_sha` is 0, since
    Step 1 writes it before any wave can commit, which keeps row 7's Step 1
    leg reachable. A base that doesn't resolve is null."""
    base_file = ctx.path("base_sha")
    if not (base_file.exists() and base_file.stat().st_size > 0):
        return 0
    base = chomp(read_text(base_file))
    counted = 0
    failures = []
    for wave, task, owned, _ in wave_tasks_rows(read_or_none(ctx.path("plan.md"))):
        if not owned:
            continue
        paths = owned_paths(owned)
        if reported(ctx, wave, task):
            done = ctx.git("status", "--porcelain", "--untracked-files=all", "--", *paths)
            if done.returncode != 0:
                failures.append(git_failure(("status",), done))
                continue
            if not chomp(done.stdout):
                continue
        if not base:
            failures.append("base_sha holds only newlines")
            continue
        done = ctx.git("log", "--format=%H", f"{base}..HEAD", "--", *paths)
        if done.returncode != 0:
            failures.append(git_failure(("log",), done))
        elif chomp(done.stdout):
            counted += 1
    if failures:
        raise ProbeError(failures[0])
    return counted


@gatherer("self_reviews")
def g_self_reviews(ctx):
    """`review/self-*.md` files."""
    return find_count(ctx.path("review"), "self-*.md")


@gatherer("build_final")
def g_build_final(ctx):
    """`reports/build-final.json` exists."""
    return ctx.path("reports", "build-final.json").is_file()


@gatherer("redteam_rounds")
def g_redteam_rounds(ctx):
    """`redteam/round-*.json` files."""
    return find_count(ctx.path("redteam"), "round-*.json")


def unfence(text):
    """Return `text` without one enclosing ``` or ```json fence, else unchanged."""
    # redteam.md tells the reproducer to answer in one fenced json block and
    # the orchestrator to save it verbatim, so a well-formed round starts with
    # ```json; parsing it raw made every such round null (#220 review). A
    # worker report follows the same contract (worker-prompt.md), and a fenced
    # one stopped scoped-cmd with exit 3 (#368 review). Strip exactly one
    # enclosing fence and nothing more. Prose around the fence
    # still fails, since digging a block out of it would be tidying a verdict.
    # split("\n"), not splitlines(): the rejoin must leave the block's bytes,
    # including any raw line separator inside a string, exactly as read.
    # Trailing whitespace after a fence's info string still makes one fenced
    # block, so rstrip() both fence lines.
    lines = text.strip().split("\n")
    if len(lines) >= 2 and lines[0].rstrip() in ("```", "```json") and lines[-1].rstrip() == "```":
        return "\n".join(lines[1:-1])
    return text


def round_failed(path):
    # A whole-file regex read a verdict's quoted `output` as the verdict itself
    # (#214), and wave 34-87-123-198 took false `row 10` stops from it. Walk the
    # parsed fields instead of the text. The walk is keyless because rounds vary
    # in shape: some carry `claims`, some `verdicts`, some only `left_checks`.
    text = unfence(read_text(path))
    try:
        # strict=False: pasted command output leaves raw control chars inside
        # strings, and issue-113's round-3.json was nulled by a raw newline
        # while holding a real `holds: false`.
        data = json.loads(text, strict=False)
    except ValueError as e:
        raise ValueError(f"{Path(path).name}: not JSON: {e}") from e

    def walk(node):
        if isinstance(node, dict):
            if node.get("verdict") == "NOT_REPRODUCED" or node.get("holds") is False:
                return True
            node = list(node.values())
        return isinstance(node, list) and any(walk(v) for v in node)

    return walk(data)


@gatherer("redteam_last_failed")
def g_redteam_last_failed(ctx):
    """The newest round, by file time, has a `verdict` field of NOT_REPRODUCED
    or a `holds` field of false, which routes the same way. The newest only: an
    earlier round's failures are why a later round exists. A round that does not
    parse by `round_failed`'s rule makes the field null."""
    rounds = newest_by_mtime(ctx.path("redteam"), "round-*.json")
    return bool(rounds) and round_failed(rounds[0])


@gatherer("redteam_failed_twice")
def g_redteam_failed_twice(ctx):
    """The two newest rounds both failed, by the same `verdict` and `holds`
    fields. Step 4 stops after two failed rounds, and row 10 has to honor that
    stop rather than start a third cycle. A clean newest round makes the field
    false without reading the older round. The field is null when the newest
    round does not parse by `round_failed`'s rule, or when the newest round
    failed and the older one does not parse."""
    rounds = newest_by_mtime(ctx.path("redteam"), "round-*.json")[:2]
    # A clean newest round already settles the answer. Parsing the older round
    # anyway would turn an unparseable one into a null that stops the run.
    if not rounds or not round_failed(rounds[0]):
        return False
    return len(rounds) == 2 and round_failed(rounds[1])


@gatherer("redteam_stop_answered")
def g_redteam_stop_answered(ctx):
    """`redteam/continue.log` holds a `redteam-continue <k>` line whose k is
    the newest round's number, by the order `redteam_last_failed` reads. The
    line is the human's answer to row 10's two-failed-rounds stop (#327), and
    it buys round k+1 only. Once round k+1 lands it is the newest round, no
    line names it, and a failed k+1 stops again. No log is false without
    reading the rounds, so a run nobody answered never nulls on an odd round
    name. A malformed line, or a newest round whose name carries no number,
    makes the field null, as a bad `budget-raised` line does, because a typo
    read as no answer would re-stop a run the human already released."""
    text = read_or_none(ctx.path("redteam", "continue.log"))
    if text is None:
        return False
    answered = set()
    for line_no, raw_line in enumerate(text.splitlines(), start=1):
        if not raw_line.strip():
            continue
        found = re.fullmatch(r"redteam-continue ([1-9][0-9]*)", raw_line.strip())
        if not found:
            raise ProbeError(f"continue.log:{line_no}: expected 'redteam-continue <k>': {raw_line!r}")
        answered.add(int(found.group(1)))
    rounds = newest_by_mtime(ctx.path("redteam"), "round-*.json")
    if not rounds:
        return False
    newest = re.fullmatch(r"round-([0-9]+)\.json", rounds[0].name)
    if not newest:
        raise ProbeError(f"{rounds[0].name}: newest round's name carries no round number")
    return int(newest.group(1)) in answered


@gatherer("repair_after_last_round")
def g_repair_after_last_round(ctx):
    """The newest repair report of either kind is newer than the newest
    red-team round. Order, not count: a repair older than the failed round is
    the code that round refuted. A tie goes to the round, as `ls -t` sorts it
    ahead of the reports on equal times."""
    candidates = [
        (p.stat().st_mtime_ns, 0, p)
        for p in newest_by_mtime(ctx.path("reports"), "redteam-repair-*.json")
        + newest_by_mtime(ctx.path("reports"), "repair-*.json")
    ] + [(p.stat().st_mtime_ns, 1, p) for p in newest_by_mtime(ctx.path("redteam"), "round-*.json")]
    if not candidates:
        return False
    return max(candidates, key=lambda c: (c[0], c[1]))[1] == 0


@gatherer("trigger_fired")
def g_trigger_fired(ctx):
    """`yes`, `no`, or `absent` from `redteam/trigger.txt`'s first line, exactly.
    Three values, because a missing file is not a `no`: a run that stopped
    between its clean round and the trigger never evaluated it, and row 13
    must not publish it."""
    line = first_line(ctx.path("redteam", "trigger.txt"))
    return {"fired: yes": "yes", "fired: no": "no"}.get(line, "absent")


@gatherer("ar_complete")
def g_ar_complete(ctx):
    """`redteam/ar-state.txt` holds `UNVERIFIED: 0`. Step 4 writes it from
    `ledger.py state` after reading the report, so it exists only for a review
    that finished. The run directory under `.adversarial-review/runs/` is not
    the signal: it exists from preflight onward."""
    text = read_or_none(ctx.path("redteam", "ar-state.txt"))
    return text is not None and "UNVERIFIED: 0" in text


@gatherer("conflict")
def g_conflict(ctx):
    """`conflict.txt` exists. Step 5 item 2 removes it once the rebase is
    proven, so a marker with no rebase in progress is a run that stopped
    between items 1 and 2."""
    return ctx.path("conflict.txt").is_file()


@gatherer("rebase_in_progress")
def g_rebase_in_progress(ctx):
    """A rebase-merge or rebase-apply directory exists in the tree's git dir,
    resolved through `--git-path`, because in a linked worktree the
    hardcoded spelling under `.git/` does not exist. A relative answer is
    relative to the tree, not to the caller's cwd."""
    for name in ("rebase-merge", "rebase-apply"):
        where = Path(chomp(ctx.git_ok("rev-parse", "--git-path", name)))
        if not where.is_absolute():
            where = ctx.tree / where
        if where.is_dir():
            return True
    return False


@gatherer("ahead_of_origin")
def g_ahead_of_origin(ctx):
    """The branch has commits `origin/<BRANCH>` lacks; where origin has no
    such branch, commits past BASE_SHA. No local branch has nothing ahead,
    and no base_sha has no fixed point to count from, so both are false."""
    if not ctx.branch_local():
        return False
    if ctx.branch_remote():
        spec = f"origin/{ctx.branch}..{ctx.branch}"
    else:
        base = chomp(read_or_none(ctx.path("base_sha")) or "")
        if not base:
            return False
        spec = f"{base}..{ctx.branch}"
    return int(chomp(ctx.git_ok("rev-list", "--count", spec))) > 0


@gatherer("triage_rounds")
def g_triage_rounds(ctx):
    """`triage/round-*.md` files."""
    return find_count(ctx.path("triage"), "round-*.md")


@gatherer("triage_newer_than_since")
def g_triage_newer_than_since(ctx):
    """The newest round, by its number k, was triaged against the SINCE now in
    `pushed_at`: its first line's recorded `since` equals `pushed_at` as a
    string. Never the file time: Step 8 writes reply URLs into a round after
    the push, so a file-time check read every answered round as current, and
    on PR #134 a P0 posted after the replies resumed as done (#139). Line 1
    alone, since a quoted finding further down can look like a heading. No
    round is false; a heading with no `since`, or no `pushed_at`, is null,
    because that round can't say which push it answered."""
    newest = newest_round_by_k(ctx.path("triage"))
    if newest is None:
        return False
    match = SINCE_HEADING.fullmatch(first_line(newest[1]) or "")
    recorded = match.group(1) if match else ""
    pushed = chomp(read_or_none(ctx.path("pushed_at")) or "")
    if not recorded or not pushed:
        return None
    return recorded == pushed


def newest_round_table(ctx, by_k):
    """The newest triage round's table, or None with no round."""
    if by_k:
        newest = newest_round_by_k(ctx.path("triage"))
        return None if newest is None else triage_table(newest[1])
    rounds = newest_by_mtime(ctx.path("triage"), "round-*.md")
    return triage_table(rounds[0]) if rounds else None


@gatherer("triage_inscope_rows")
def g_triage_inscope_rows(ctx):
    """Rows of the newest round, by number, that Step 7 still owes: Scope cell
    begins `in scope` and not `in scope; queued:`. A queued cell, whether the
    cap's `review round cap reached (N)` or a human's deferral, is not counted,
    so row 16 skips an all-queued round and row 17's all-queued leg takes it.
    No Scope column is null."""
    table = newest_round_table(ctx, by_k=True)
    if table is None:
        return 0
    columns, rows = table
    if "Scope" not in columns:
        return None
    return sum(1 for r in rows if owed_scope(cell(r, columns["Scope"])))


@gatherer("repair_reports")
def g_repair_reports(ctx):
    """`reports/repair-*.json`: Step 7's triage repairs only. Step 4's are
    `redteam-repair-<k>.json` and don't match, which keeps a build repair from
    reading as a triage round's."""
    return find_count(ctx.path("reports"), "repair-*.json")


@gatherer("newest_repair_report")
def g_newest_repair_report(ctx):
    """`reports/repair-<k>.json` exists for the newest round k. Row 16 reads
    this rather than comparing counts, because an all-queued round writes no
    repair report and the counts drift apart."""
    newest = newest_round_by_k(ctx.path("triage"))
    return newest is not None and ctx.path("reports", f"repair-{newest[0]}.json").is_file()


URL = re.compile(r"https?://")


@gatherer("triage_rows_unanswered")
def g_triage_rows_unanswered(ctx):
    """Rows, across every round, whose Reply cell holds no URL. Not cut off at
    SINCE: Step 8 pushes before it replies, so the rows it owes are always
    older than the push that answered them. A round with no Reply column is
    null, since it can't say which rows were answered."""
    try:
        names = sorted(n for n in os.listdir(ctx.path("triage")) if fnmatch.fnmatchcase(n, "round-*.md"))
    except FileNotFoundError:
        return 0
    total = 0
    for name in names:
        columns, rows = triage_table(ctx.path("triage", name))
        if "Reply" not in columns:
            return None
        index = columns["Reply"]
        total += sum(1 for r in rows if not (index < len(r) and URL.search(r[index])))
    return total


@gatherer("deferred_comment_needed")
def g_deferred_comment_needed(ctx):
    """Some `queue.md` row is missing, whole, from the `## Deferred findings`
    comment of the author or, on an adopted run, the invoker. The whole row, because a Status moved from `queued` to
    `filed #M` is a row the comment no longer carries: comparing Sources alone
    missed that, and testing for the heading alone missed a later round's
    rows. True with no comment, false with no queue rows, and false with no
    bundle, where there is no pull request; null there would stop every
    pre-PR resume, a fresh issue included."""
    if ctx.bundle is None:
        return False
    queue = read_or_none(ctx.path("queue.md"))
    rows = [l for l in (queue or "").split("\n") if QUEUE_ROW.match(l)]
    if not rows:
        return False
    self_keys = self_logins(ctx.author, ctx.invoker)
    carried = []
    seen_heading = False
    # The heading opens the section for good, across later comments too, as
    # the awk over the concatenated bodies read it.
    for comment in ctx.bundle["comments"]:
        if normalize_login(comment.get("author")) not in self_keys:
            continue
        body = comment.get("body") if isinstance(comment.get("body"), str) else ""
        for line in body.split("\n"):
            if line.startswith("## Deferred findings"):
                seen_heading = True
            if seen_heading:
                carried.append(line)
    return any(not any(row in line for line in carried) for row in rows)


def count_rows(table, severities, need_scope):
    if table is None:
        return 0
    columns, rows = table
    if "Severity" not in columns or (need_scope and "Scope" not in columns):
        return None
    total = 0
    for r in rows:
        if cell(r, columns["Severity"]) not in severities:
            continue
        if need_scope and not owed_scope(cell(r, columns["Scope"])):
            continue
        total += 1
    return total


@gatherer("triage_blocking_rows")
def g_triage_blocking_rows(ctx):
    """Rows of the newest round, by file time, whose Severity cell is P0, P1,
    or blocking. The cell and nothing else, because a quoted finding can say
    "P1" on a row the reviewer marked lower. No Severity column is null
    rather than 0; no round is 0."""
    return count_rows(newest_round_table(ctx, by_k=False), ("P0", "P1", "blocking"), False)


@gatherer("max_review_rounds")
def g_max_review_rounds(ctx):
    """The `--max-review-rounds` value Step 0 wrote, and 2 with no file, so a
    run started before the flag existed is capped at the default rather than
    stopped on a field nobody could have written."""
    text = read_or_none(ctx.path("max_review_rounds"))
    if text is None:
        return 2
    try:
        return int(text.strip())
    except ValueError:
        raise ProbeError(f"max_review_rounds holds {text.strip()!r}, not a number")


@gatherer("review_loop")
def g_review_loop(ctx):
    """Whether `--review-loop` turned the review loop on. The file's presence
    is the mode; its content is the request comment, which only the agent
    reads when it posts."""
    return ctx.path("review_loop").is_file()


@gatherer("triage_stop_rows")
def g_triage_stop_rows(ctx):
    """In-scope rows of the newest round, by file time, whose Severity is P0
    or blocking. Narrower than `triage_blocking_rows` because a capped round
    holding P1 rows has to reach Step 8, and in-scope only because the cap
    queues only in-scope rows. A `queued:` Scope cell is not counted: the cap
    or a human already deferred that row, so it is no blocker the cap would
    ship, and counting it stopped every resume at row 16 again. No Severity or
    no Scope column is null."""
    return count_rows(newest_round_table(ctx, by_k=False), ("P0", "blocking"), True)


@gatherer("repair_ar_settled")
def g_repair_ar_settled(ctx):
    """For the newest round k, `redteam/trigger-repair-<k>.txt` starts
    `fired: no` or `redteam/ar-state-repair-<k>.txt` holds `UNVERIFIED: 0`.
    The repair's own files, apart from Step 4's, which record the build's
    review. False with neither."""
    newest = newest_round_by_k(ctx.path("triage"))
    if newest is None:
        return False
    k = newest[0]
    if first_line(ctx.path("redteam", f"trigger-repair-{k}.txt")) == "fired: no":
        return True
    text = read_or_none(ctx.path("redteam", f"ar-state-repair-{k}.txt"))
    return text is not None and "UNVERIFIED: 0" in text


@gatherer("review_over_budget")
def g_review_over_budget(ctx):
    """`budget`'s verdict on `timing.log`, with no `--now`: a crashed step's
    open start closes at the last stamp the run recorded, so the hours it sat
    dead stay out. No log is false; a malformed log is null rather than under
    budget."""
    try:
        text = read_text(ctx.path("timing.log"))
    except FileNotFoundError:
        text = ""
    try:
        return budget_over(text)[2]
    except InputError as e:
        raise ProbeError("; ".join(e.problems))


def _diff_triggers(diff_text):
    """`diff_text` hits trigger row 1, 2, or 4 when `match-triggers.py rows
    --only 1,2,4` reads it. A matcher failure, or no matcher, is null, never a
    quiet false."""
    if not MATCH_TRIGGERS.is_file():
        raise ProbeError(f"no matcher at {MATCH_TRIGGERS}")
    matched = subprocess.run(
        [sys.executable, str(MATCH_TRIGGERS), "rows", "--only", "1,2,4"],
        input=chomp(diff_text) + "\n",
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="surrogateescape",
        timeout=GIT_TIMEOUT,
    )
    if matched.returncode != 0:
        raise ProbeError(f"match-triggers.py: exit {matched.returncode}")
    return bool(chomp(matched.stdout))


def _base_diff_triggers(ctx, base_file):
    """The diff from the SHA in `base_file` to HEAD hits trigger row 1, 2, or
    4. A base no longer an ancestor of HEAD is false, since a rebase orphans it
    and a diff from it reads upstream lines as the repair's (#137). A diff or
    matcher failure is null, never a quiet false."""
    base = chomp(read_text(base_file))
    if ctx.git("merge-base", "--is-ancestor", base, "HEAD").returncode == 1:
        return False
    diff = ctx.git("diff", f"{base}..HEAD")
    if diff.returncode != 0:
        raise ProbeError(git_failure(("diff",), diff))
    return _diff_triggers(diff.stdout)


@gatherer("repair_diff_triggers")
def g_repair_diff_triggers(ctx):
    """The repair's own diff, saved by Step 8 to `redteam/repair-diff-<k>.patch`
    for the newest round k, hits trigger row 1, 2, or 4 (money, authz, schema),
    since a reviewer can label a real blocker P2. The repair's diff and never
    the branch's: re-reading the branch after every repair re-fired every
    repair, the loop #151 removed. The saved patch and never a live `git diff`:
    Step 8 item 2 pushes, and may rebase, before item 1 reads the diff, and a
    diff from the orphaned `repair-base-<k>` reads upstream lines as the
    repair's (#137, #369). No patch file is false, so the repair rests on
    severity alone. An unreadable patch or a matcher failure is null, never a
    quiet false."""
    newest = newest_round_by_k(ctx.path("triage"))
    if newest is None:
        return False
    patch = read_or_none(ctx.path("redteam", f"repair-diff-{newest[0]}.patch"))
    if patch is None:
        return False
    return _diff_triggers(patch)


@gatherer("redteam_repair_diff_triggers")
def g_redteam_repair_diff_triggers(ctx):
    """Step 4's re-fire over a red-team repair is pending: the newest
    `redteam-repair-base-<k>` by k, diffed to HEAD, hits trigger row 1, 2, or
    4, and neither `trigger-redteam-repair-<k>.txt` reads `fired: no` nor
    `ar-state-redteam-repair-<k>.txt` holds `UNVERIFIED: 0`. A `fired: no`
    settles it as `repair_ar_settled` does, else a repair whose lines all read
    `mentions` resumes at row 20 forever. The settled check folds in here,
    where Step 8 keeps `repair_ar_settled` apart, because Step 8's severity
    condition can fire with no trigger line and Step 4 has no such condition,
    so row 20 needs one field. No base, or a base a rebase orphaned, is false;
    a diff or matcher failure is null (#362).

    A base older than the newest `reports/repair-*.json` is false too. Step 8
    item 1 writes its own base after Step 7's report, so an older one is a
    Step 4 base from before the PR, and its diff to HEAD now carries the
    triage repair's lines, which row 17's `repair_diff_triggers` already reads.
    Without this, a pre-PR repair that printed no row and so wrote no
    trigger file would re-fire after the PR (#369)."""
    bases = [
        (_round_number(p.name), p)
        for p in ctx.path("redteam").glob("redteam-repair-base-*")
        if re.fullmatch(r"redteam-repair-base-[0-9]+", p.name) and p.is_file()
    ]
    if not bases:
        return False
    k, base_file = max(bases, key=lambda b: b[0])
    reports = newest_by_mtime(ctx.path("reports"), "repair-*.json")
    if reports and base_file.stat().st_mtime_ns < reports[0].stat().st_mtime_ns:
        return False
    if first_line(ctx.path("redteam", f"trigger-redteam-repair-{k}.txt")) == "fired: no":
        return False
    state = read_or_none(ctx.path("redteam", f"ar-state-redteam-repair-{k}.txt"))
    if state is not None and "UNVERIFIED: 0" in state:
        return False
    return _base_diff_triggers(ctx, base_file)


@gatherer("adopted")
def g_adopted(ctx):
    """`adopted.json` exists. Adoption writes it last, so its presence means
    every file row 19 and Step 6 read is already there."""
    return ctx.path("adopted.json").is_file()


@gatherer("queue_unfiled_rows")
def g_queue_unfiled_rows(ctx):
    """`queue.md` rows whose Status cell, read with its whitespace dropped, is
    exactly `queued`. Only that cell, so a Source, a Recommendation, or a
    `Deferred findings` comment can't move the count, and `filed #M` or
    `dismissed: <reason>` drops the row out. 0 with no queue.md, null where no
    header ends in a Status column (#183).

    Rows are every QUEUE_ROW line in the file, as g_deferred_comment_needed
    reads them, because queue.md is appended across steps and rounds and a
    blank line between appends hid every row after it from triage_table.
    Status is read as the row's last cell, since it is the queue's last column
    and an unescaped `|` in a quoted repro (`grep -c foo f | wc -l`) shifted it
    out of its header index, so a queued row read as settled."""
    path = ctx.path("queue.md")
    if not path.is_file():
        return 0

    def last_cell(line):
        return squeeze(line.replace("\\|", "").rstrip().rstrip("|").rsplit("|", 1)[-1])

    lines = read_text(path).split("\n")
    if not any(
        TABLE_LINE.match(l) and not QUEUE_ROW.match(l) and last_cell(l) == "Status"
        for l in lines
    ):
        raise ProbeError("queue.md has no Status column")
    return sum(1 for l in lines if QUEUE_ROW.match(l) and last_cell(l) == "queued")


def rebasing_branch(tree):
    """The ref a rebase in `tree` is rewriting, else None. A tree git cannot
    read, or one with no rebase, answers None, which leaves `find_tree` to
    report the branch as checked out nowhere."""
    for name in ("rebase-merge", "rebase-apply"):
        done = run_git(tree, "rev-parse", "--git-path", f"{name}/head-name")
        if done.returncode != 0:
            return None
        where = Path(chomp(done.stdout))
        if not where.is_absolute():
            where = Path(tree) / where
        try:
            return chomp(read_text(where))
        except OSError:
            continue
    return None


def find_tree(root, branch, terminal=False):
    """`(tree, problem)`: the worktree holding `branch`, else ROOT where no
    local `branch` exists, since rows 1 and 4 through 7 own those runs.
    `terminal` (a MERGED or CLOSED bundle) takes ROOT for a `branch` in no
    worktree too: row 1 answers from `pr_state` alone, and a merge usually
    leaves ROOT back on main with the branch still local.

    A local `branch` that no worktree has checked out is a problem, not
    ROOT: ROOT's HEAD is another branch, and reading its status and log
    counted a committed, reported task as unreported, so row 7 re-dispatched
    it (PR #177 review). A second flag naming TREE would be one more value an
    agent could pass wrong on a resume."""
    done = run_git(root, "worktree", "list", "--porcelain")
    if done.returncode != 0:
        return None, git_failure(("worktree", "list"), done)
    current = None
    detached = []
    for line in done.stdout.split("\n"):
        if line.startswith("worktree "):
            current = line[len("worktree "):]
        elif line == f"branch refs/heads/{branch}" and current:
            return Path(current), None
        elif line == "detached" and current:
            detached.append(current)
    # A rebase stopped on a conflict detaches HEAD, so the porcelain list names
    # no branch for that tree, and row 12's rebase leg was unreachable behind
    # this function's exit 3 (#147). git records the branch being rebased in
    # head-name under the tree's own git dir.
    for tree in detached:
        if rebasing_branch(tree) == f"refs/heads/{branch}":
            return Path(tree), None
    local = run_git(root, "show-ref", "--verify", "--quiet", f"refs/heads/{branch}")
    if local.returncode == 0 and not terminal:
        return None, (
            f"{branch} exists locally but is not checked out in any worktree, so "
            f"no tree shows its work; check it out (or git worktree add a tree "
            f"for it) and re-run"
        )
    if local.returncode not in (0, 1):
        return None, git_failure(("show-ref",), local)
    return root, None


def probe_since(run_dir, root, branch):
    """SINCE as SKILL.md defines it: `pushed_at`, else the committer date of
    the branch head. `(moment, problems)`; a None moment is no SINCE at all.

    Only an absent `pushed_at` falls back. One that exists but is empty,
    unreadable, or not a timestamp is a damaged cutoff: falling back to the
    commit date read a `garbage` marker beside a 13:00 commit as a 13:00
    cutoff, and a 12:00 finding scored `pending` (PR #177 review)."""
    problems = []
    try:
        pushed = read_or_none(run_dir / "pushed_at")
    except OSError as e:
        return None, [f"pushed_at: {e.strerror or e}"]
    if pushed is not None:
        moment = parse_ts(chomp(pushed), "pushed_at", problems)
        return (moment, []) if moment is not None else (None, problems)
    problems.append("no pushed_at")
    done = run_git(root, "log", "-1", "--format=%cI", f"refs/heads/{branch}")
    if done.returncode == 0 and chomp(done.stdout):
        moment = parse_ts(chomp(done.stdout), f"{branch} committer date", problems)
        if moment is not None:
            return moment, []
    problems.append(f"no {branch} branch to read a committer date from")
    return None, problems


def probe_field_ok(kind, allowed, value):
    if value is None:
        return True
    if kind == "bool":
        return isinstance(value, bool)
    if kind == "int":
        return isinstance(value, int) and not isinstance(value, bool)
    return value in allowed


def read_adopted(run_dir, pr):
    """`(adopted, problem)` from RUN_DIR/adopted.json, for `probe --pr`.

    BRANCH and the invoker come from this one file rather than from flags, so
    a resume can't pass a head or a login that disagrees with what adoption
    recorded. Every way the file can be wrong is a problem, never a default:
    an empty head would probe `refs/heads/` and read every field as no."""
    path = run_dir / "adopted.json"
    try:
        data = json.loads(read_text(path))
    except FileNotFoundError:
        return None, f"no {path}; adopt the pull request first"
    except (OSError, ValueError) as e:
        return None, f"cannot read {path}: {e}"
    if not isinstance(data, dict):
        return None, f"expected a JSON object, got {type(data).__name__}"
    if data.get("pr") != pr or isinstance(data.get("pr"), bool):
        return None, f"pr is {data.get('pr')!r}, expected {pr}"
    if not isinstance(data.get("head"), str) or not data["head"]:
        return None, f"head is {data.get('head')!r}, expected a branch name"
    if not isinstance(data.get("invoker"), str):
        return None, f"invoker is {data.get('invoker')!r}, expected a login"
    return data, None


def cmd_probe(args):
    def usage(problems):
        for problem in problems:
            sys.stderr.write(f"run-state: probe: {problem}\n")
        return 3

    names = [name for name, _, _ in PROBE_FIELDS]
    missing = [n for n in names if n not in GATHERERS]
    extra = [n for n in GATHERERS if n not in names]
    if missing or extra:
        return usage(
            [f"no gatherer for {n}" for n in missing]
            + [f"a gatherer for {n}, which PROBE_FIELDS does not name" for n in extra]
        )
    if args.issue is not None and not re.fullmatch(r"[1-9][0-9]*", args.issue):
        return usage([f"--issue must be a number, got {args.issue!r}"])
    if args.pr is not None and not re.fullmatch(r"[1-9][0-9]*", args.pr):
        return usage([f"--pr must be a number, got {args.pr!r}"])
    herdr_state = args.herdr_state
    if herdr_state is None:
        # Under HERDR a defaulted `absent` skips row 2's wait and dispatches a
        # second agent into a tree one is still working in.
        if os.environ.get("HERDR_ENV") == "1":
            return usage(["HERDR_ENV=1 but no --herdr-state; read the issue agent's state from herdr and pass it"])
        herdr_state = "absent"
    root = Path(args.root).absolute()
    try:
        inside = run_git(root, "rev-parse", "--is-inside-work-tree")
    except (OSError, subprocess.TimeoutExpired) as e:
        return usage([f"--root {args.root}: {e}"])
    if inside.returncode != 0 or chomp(inside.stdout) != "true":
        return usage([f"--root {args.root} is not a git work tree"])
    run_dir = Path(args.run_dir).absolute()
    invoker = None
    if args.pr is None:
        branch = f"issue-{args.issue}"
    else:
        adopted, problem = read_adopted(run_dir, int(args.pr))
        if problem:
            return usage([f"adopted.json: {problem}"])
        branch = adopted["head"]
        invoker = adopted["invoker"]

    bundle = None
    review_state = None
    if args.pr_bundle:
        try:
            bundle = load_json(args.pr_bundle, "bundle")
            check_bundle(bundle)
        except InputError as e:
            return usage(e.problems)
        if "state" not in bundle:
            return usage(["bundle: missing state; save it with this script's review --save"])
    author = args.author or (bundle or {}).get("author")
    # A merged or closed PR is row 1 whatever else is missing, and cleanup can
    # leave no pushed_at and no branch, so its review is never scored: `phase`
    # reads row 1 before anything reads review_state (PR #177 review).
    if bundle is not None and bundle["state"] == "OPEN":
        since, problems = probe_since(run_dir, root, branch)
        if since is None:
            return usage([f"review_state: no SINCE to score the bundle against: {'; '.join(problems)}"])
        try:
            review_state, _ = classify(bundle, since, author, invoker=invoker)
        except InputError as e:
            return usage(e.problems)

    tree, problem = find_tree(
        root, branch, terminal=bundle is not None and bundle["state"] in ("MERGED", "CLOSED")
    )
    if tree is None:
        return usage([problem])
    ctx = ProbeContext(
        run_dir, tree, branch, bundle, author, herdr_state, review_state, invoker
    )
    probe = {}
    for name, kind, allowed in PROBE_FIELDS:
        try:
            value = GATHERERS[name](ctx)
        except Exception as e:  # one field's failure is that field's null
            sys.stderr.write(f"run-state: probe: {name}: {e}\n")
            value = None
        if not probe_field_ok(kind, allowed, value):
            sys.stderr.write(f"run-state: probe: {name}: gathered {value!r}, not a {kind}\n")
            value = None
        probe[name] = value
    print(json.dumps(probe, indent=2))
    return 0


def _overlap_seconds(start, end, spans):
    """Seconds of [start, end) that any of `spans` covers. `spans` is sorted
    and non-overlapping, so no second is subtracted twice."""
    covered = 0.0
    for span_start, span_end in spans:
        low = max(start, span_start)
        high = min(end, span_end)
        if high > low:
            covered += (high - low).total_seconds()
    return covered


def _merge(spans):
    merged = []
    for start, end in sorted(spans):
        if merged and start <= merged[-1][1]:
            merged[-1] = (merged[-1][0], max(merged[-1][1], end))
        else:
            merged.append((start, end))
    return merged


def pair_timing_log(text, source):
    """`(events, intervals, open_starts, raised)` from a timing.log's text.

    `events` holds `(phase, kind, moment, token)` per stamped line, `token`
    being the timestamp as written. `intervals` maps a label to its closed
    `(start, end)` pairs, `open_starts` to the starts nothing closed, and
    `raised` is the last `budget-raised` value or None. `budget` and `stamp`
    both read openness here: a count of a label's `start` and `end` lines
    disagreed with this pairing after a crash and wrote an `end` it rejects
    (#403). Every malformed line is collected before raising, same
    discipline as `check_bundle`: a hand-edited log is usually wrong in more
    than one place, and one problem per run turns that into one round trip
    per typo.
    """
    problems = []
    events = []
    raised = None
    for line_no, raw_line in enumerate(text.splitlines(), start=1):
        line = raw_line.strip()
        if not line:
            continue
        at = f"{source}:{line_no}"
        parts = line.split()
        if parts[0] == "budget-raised":
            if len(parts) != 2:
                problems.append(f"{at}: 'budget-raised' takes exactly one value: {raw_line!r}")
                continue
            try:
                raised = float(parts[1])
            except ValueError:
                problems.append(f"{at}: budget-raised value {parts[1]!r} is not a number")
            continue
        if len(parts) != 3:
            problems.append(f"{at}: expected '<phase> <start|end> <timestamp>': {raw_line!r}")
            continue
        phase, kind, ts_raw = parts
        if phase not in TIMING_LABELS:
            problems.append(f"{at}: unknown phase {phase!r}")
            continue
        if kind not in ("start", "end"):
            problems.append(f"{at}: expected 'start' or 'end', got {kind!r}")
            continue
        moment = parse_ts(ts_raw, at, problems)
        if moment is None:
            continue
        events.append((phase, kind, moment, ts_raw))
    if problems:
        raise InputError(problems)

    # A phase may run many cycles, so each label gets its own FIFO of open
    # starts rather than a single pending slot: "next end of same label"
    # pairs the earliest unclosed start, not the most recent.
    open_starts = {}
    intervals = {}
    seen = None
    for phase, kind, moment, _ in events:
        if kind == "start" and phase != "poll":
            # Steps run one at a time, so a new step's start ends any other
            # step a crash left open. The resume table often jumps a run to a
            # different step than the one that crashed, and `stamp`'s
            # close-first rule only reaches the label about to start: a `3`
            # left open grew build with the clock and hid every review minute.
            # The close lands on the newest stamp before this line, the last
            # thing the run recorded, so a crash's dead hours count toward
            # nothing. An open `poll` closes the same way: a nested poll
            # writes `poll end` before the next start, so only a crashed one
            # is still open here, and left open it ran to the log's end and
            # its subtraction ate every later review minute. A `poll start`
            # closes nothing, since it opens inside a running `6`.
            for other, pending in open_starts.items():
                if other == phase:
                    continue
                while pending:
                    intervals.setdefault(other, []).append((pending.pop(0), seen))
        if kind == "start":
            open_starts.setdefault(phase, []).append(moment)
        else:
            pending = open_starts.get(phase)
            if not pending:
                problems.append(f"{source}: {phase!r} end with no open start")
                continue
            intervals.setdefault(phase, []).append((pending.pop(0), moment))
        seen = moment if seen is None else max(seen, moment)
    if problems:
        raise InputError(problems)
    return events, intervals, open_starts, raised


def parse_timing_log(text, label, now=None):
    """`(build_seconds, review_seconds, raised_ratio)` from a timing.log's text.

    `raised_ratio` is the last `budget-raised <ratio>` line's value, or None
    if the log never raised it—the caller decides what it yields to. An
    unpaired start closes at `now` when given, else at the log's latest
    stamp. Raises InputError on a malformed log, every problem at once.
    """
    events, intervals, open_starts, raised = pair_timing_log(text, label)
    moments = [moment for _, _, moment, _ in events]

    # Without `now`, the resume probe closes a crashed run's open start at
    # the last thing the run recorded, so the hours it sat dead stay out. An
    # in-run check passes `now`, or a Step 4 still running reads as 0 min of
    # review for as long as it runs, since its own start is the newest stamp.
    close_at = now if now is not None else (max(moments) if moments else None)
    for phase, pending in open_starts.items():
        for start in pending:
            intervals.setdefault(phase, []).append((start, max(start, close_at)))

    def seconds(phase):
        return sum((end - start).total_seconds() for start, end in intervals.get(phase, ()))

    # Step 6 writes its poll inside its own `6` bracket, so ignoring `poll`
    # lines alone still counted the reviewer's wait as review. Subtracting
    # the covered time zeroes a poll nested in a bracket, before it, or after it.
    polls = _merge(intervals.get("poll", ()))
    build_seconds = sum(seconds(p) for p in BUILD_LABELS)
    review_seconds = sum(
        (end - start).total_seconds() - _overlap_seconds(start, end, polls)
        for p in REVIEW_LABELS
        for start, end in intervals.get(p, ())
    )
    return build_seconds, review_seconds, raised


def cmd_budget(args):
    now = None
    if args.now is not None:
        problems = []
        now = parse_ts(args.now, "--now", problems)
        if problems:
            for problem in problems:
                sys.stderr.write(f"run-state: {problem}\n")
            return 3
    try:
        with open(args.timing, encoding="utf-8") as handle:
            text = handle.read()
    except FileNotFoundError:
        # Every run started before this change has no log. Reading a missing
        # log as `over: no` rather than failing keeps those old runs off the
        # stop this feature adds; a probe that turned this into `null` would
        # halt them instead.
        text = ""
    except (OSError, UnicodeDecodeError) as e:
        # Only absence means "no log yet". A directory, an unreadable file, or
        # a binary file is a log that exists and can't be read, and reading
        # that as under budget fails in the permissive direction.
        why = e.strerror if isinstance(e, OSError) and e.strerror else e
        sys.stderr.write(f"run-state: --timing {args.timing}: {why}\n")
        return 3

    try:
        build_seconds, review_seconds, over = budget_over(text, args.ratio, now)
    except InputError as e:
        for problem in e.problems:
            sys.stderr.write(f"run-state: {problem}\n")
        return 3

    ratio_text = "n/a" if build_seconds == 0 else f"{review_seconds / build_seconds:.2f}"
    print(
        f"build: {round(build_seconds / 60)}m review: {round(review_seconds / 60)}m "
        f"ratio: {ratio_text} over: {'yes' if over else 'no'}"
    )
    return 0


def budget_over(text, ratio=None, now=None):
    """`(build_seconds, review_seconds, over)` for a timing.log's text.

    One threshold rule for `budget` and the probe's `review_over_budget`, so
    the stop the probe reports is the one `budget` prints. Raises InputError
    on a malformed log."""
    build_seconds, review_seconds, raised = parse_timing_log(text, "timing.log", now)
    # A flag typed for this one check outranks the log, and the log's last
    # raise outranks the 2.0 the issue set. `--ratio` has no preset value
    # so an explicit `--ratio 2.0` still counts as explicit.
    if ratio is not None:
        threshold = ratio
    elif raised is not None:
        threshold = raised
    else:
        threshold = DEFAULT_BUDGET_RATIO
    # Zero seconds, not zero rounded minutes: a 25 s build rounds to 0m, and
    # gating on that read 5 h of review as under budget.
    if build_seconds == 0:
        return build_seconds, review_seconds, False
    return build_seconds, review_seconds, review_seconds / build_seconds > threshold


def cmd_stamp(args):
    def fail(problems):
        for problem in problems:
            sys.stderr.write(f"run-state: stamp: {problem}\n")
        return 3

    # Checked here rather than by argparse `choices`, whose error prints a
    # usage line too, and a caller reading stderr gets two lines for one typo.
    # `poll` stays hand-written: Step 6 nests it inside its own `6` bracket.
    problems = []
    if args.label == "poll" or args.label not in TIMING_LABELS:
        problems.append(f"label {args.label!r} is not a step from 1 to 8")
    if args.kind not in ("start", "end"):
        problems.append(f"expected 'start' or 'end', got {args.kind!r}")
    now = args.now
    if now is not None:
        # `parse_ts` strips its input and reads `2026-01-01 09:00:00+00:00`
        # too, but `pair_timing_log` splits the log into lines and each line
        # on whitespace. A `--now` holding either kind of break, a leading CR
        # included, reads back as malformed lines, and every later `budget`
        # and `stamp` exits 3.
        if now.splitlines() != [now] or now.split() != [now]:
            problems.append(f"--now: {now!r} is not one token free of whitespace and line breaks")
        else:
            parse_ts(now, "--now", problems)
    else:
        now = show_ts(datetime.now(timezone.utc))
    if problems:
        return fail(problems)
    try:
        with open(args.timing, encoding="utf-8", newline="") as handle:
            text = handle.read()
    except FileNotFoundError:
        text = ""
    except (OSError, UnicodeDecodeError) as e:
        why = e.strerror if isinstance(e, OSError) and e.strerror else e
        return fail([f"--timing {args.timing}: {why}"])
    try:
        events, _, open_starts, _ = pair_timing_log(text, "timing.log")
    except InputError as e:
        return fail(e.problems)

    # Open means `budget`'s own pairing left a start unclosed, so a label a
    # later step's start already ended gets no `end`, which `budget` rejects.
    is_open = bool(open_starts.get(args.label))
    lines = []
    if is_open:
        # The close lands on the newest stamp as written, so a hand-written
        # fractional second never yields an `end` earlier than its own start.
        latest = max((moment, token) for _, _, moment, token in events)[1]
        lines.append(f"{args.label} end {now if args.kind == 'end' else latest}")
    if args.kind == "start":
        lines.append(f"{args.label} start {now}")
    if not lines:
        return 0
    lead = "\n" if text and not text.endswith("\n") else ""
    try:
        with open(args.timing, "a", encoding="utf-8") as handle:
            handle.write(lead + "".join(line + "\n" for line in lines))
    except OSError as e:
        return fail([f"--timing {args.timing}: {e.strerror or e}"])
    return 0

# Codex ends its review body with this line, naming the commit it read. A
# finding scored against a newer head commit's date reads as older than SINCE
# and is lost, which is the silent loss #118 was filed to prevent. Codex bolds
# the label, writing **Reviewed commit:** `1c94013c2f` on PR #273, so the
# pattern takes an optional `**` after the colon. Git resolves uppercase hex
# too; the match is lowercased so a refusal names the SHA as git spells it.
REVIEWED_COMMIT = re.compile(r"Reviewed commit:(?:\*\*)?\s*`?([0-9a-fA-F]{7,40})`?")
QUEUE_HEADER = "| # | Source | Finding | Outside because | Recommendation | Status |"
QUEUE_SEPARATOR = "|---|---|---|---|---|---|"
PR_JSON_KEYS = (
    ("number", int),
    ("url", str),
    ("state", str),
    ("isCrossRepository", bool),
    ("headRefName", str),
    ("baseRefName", str),
    ("closingIssuesReferences", list),
)


def check_pr_json(pr_json, pr):
    """The problems with a saved `gh pr view --json` document, as usage errors.

    The skill saves the file before adopting, so a missing key means the
    `--json` list went wrong, and exits 3 instead of refusing the pull request."""
    if not isinstance(pr_json, dict):
        return [f"pr-json: expected a JSON object, got {type(pr_json).__name__}"]
    problems = []
    for key, kind in PR_JSON_KEYS:
        value = pr_json.get(key)
        if not isinstance(value, kind) or (kind is int and isinstance(value, bool)):
            problems.append(f"pr-json: {key} is {value!r}, expected a {kind.__name__}")
    for index, ref in enumerate(pr_json.get("closingIssuesReferences") or []):
        number = ref.get("number") if isinstance(ref, dict) else None
        if not isinstance(number, int) or isinstance(number, bool):
            problems.append(f"pr-json: closingIssuesReferences[{index}] has no issue number")
    if not problems and pr_json["number"] != pr:
        problems.append(f"pr-json: number is {pr_json['number']}, not {pr}")
    if not problems and not pr_json["headRefName"]:
        problems.append("pr-json: headRefName is empty")
    return problems


def reviewed_commit(bundle, self_keys):
    """The SHA, lowercased, that the newest non-self review names in a
    `Reviewed commit:` line, bold or plain, or None. Newest by
    `submitted_at`, since a later review read a later push and its findings
    are scored from that push's date."""
    problems = []
    named = []
    for index, review in enumerate(bundle["reviews"]):
        if normalize_login(review["author"]) in self_keys:
            continue
        body = review.get("body")
        match = REVIEWED_COMMIT.search(body) if isinstance(body, str) else None
        if not match:
            continue
        moment = parse_ts(review["submitted_at"], f"reviews[{index}].submitted_at", problems)
        named.append((moment or datetime.min.replace(tzinfo=timezone.utc), index, match.group(1).lower()))
    if problems:
        raise InputError(problems)
    return max(named)[2] if named else None


def deferred_rows(bundle, self_keys):
    """Body rows of the newest self-posted `## Deferred findings` table.

    Adoption seeds `queue.md` from them, so a second adoption appends to the
    rows already posted and Step 8 edits that comment instead of posting a
    second one. The rows travel byte for byte, because the probe compares
    queue rows to the comment whole."""
    problems = []
    newest = None
    for index, comment in enumerate(bundle["comments"]):
        if normalize_login(comment["author"]) not in self_keys:
            continue
        if not visible_opening(comment["body"]).startswith("## Deferred findings"):
            continue
        moment = parse_ts(comment["created_at"], f"comments[{index}].created_at", problems)
        key = (moment or datetime.min.replace(tzinfo=timezone.utc), index)
        if newest is None or key > newest[0]:
            newest = (key, comment["body"])
    if problems:
        raise InputError(problems)
    if newest is None:
        return []
    table = []
    for line in newest[1].split("\n"):
        if TABLE_LINE.match(line):
            table.append(line)
        elif table:
            break
    # The header and the separator are the comment's, and the queue writes its own.
    return table[2:]


def adopt_git(root, *args):
    """stdout of a git call in ROOT, stripped, or None where git refused."""
    done = run_git(root, *args)
    return chomp(done.stdout).strip() if done.returncode == 0 else None


def commit_date(root, ref):
    """`ref`'s committer date in `pushed_at`'s shape, or None. SINCE is read
    back from `pushed_at` as a string, so `%cI`'s local offset is moved to UTC
    and written the way `date -u +%FT%TZ` writes it."""
    raw = adopt_git(root, "log", "-1", "--format=%cI", ref)
    moment = parse_ts(raw, ref, []) if raw else None
    return show_ts(moment) if moment else None


def cmd_adopt(args):
    """Refuse, or print and (without `--dry-run`) write, an adopted run.

    Usage errors go first, so a refusal is never read off input that didn't
    parse. Every refusal is checked before the exit, so one pass names all
    of them. Refs on origin are checked after the refusals, because a fork's
    head isn't on origin and "fetch it" would send the user after a branch
    that can't arrive."""

    def usage(problems):
        for problem in problems:
            sys.stderr.write(f"run-state: adopt: {problem}\n")
        return 3

    if not re.fullmatch(r"[1-9][0-9]*", args.pr):
        return usage([f"PR must be a positive integer, got {args.pr!r}"])
    pr = int(args.pr)
    rounds = args.max_review_rounds if args.max_review_rounds is not None else "2"
    if not re.fullmatch(r"[1-9][0-9]*", rounds):
        return usage([f"--max-review-rounds must be a positive integer, got {rounds!r}"])
    try:
        pr_json = load_json(args.pr_json, "pr-json")
        bundle = load_json(args.bundle, "bundle")
        check_bundle(bundle)
    except InputError as e:
        return usage(e.problems)
    problems = check_pr_json(pr_json, pr)
    if problems:
        return usage(problems)
    root = Path(args.root).absolute()
    if adopt_git(root, "rev-parse", "--is-inside-work-tree") != "true":
        return usage([f"--root {args.root} is not a git work tree"])
    run_dir = Path(args.run_dir).absolute()
    if not args.dry_run:
        # Step 6 reads CRITERIA from issue.md and Step 7 gates on
        # baseline.txt, and adopted.json would mark the dir resumable without them.
        missing = [n for n in ("issue.md", "baseline.txt") if not (run_dir / n).is_file()]
        if missing:
            return usage([f"no {run_dir / n}; write it before adopting" for n in missing])

    head = pr_json["headRefName"]
    default = args.default
    self_keys = self_logins(bundle["author"], args.invoker)
    bundle, _ = drop_outside(bundle, self_keys)
    try:
        named = reviewed_commit(bundle, self_keys)
        seed = deferred_rows(bundle, self_keys)
    except InputError as e:
        return usage(e.problems)

    refusals = []
    if pr_json["state"] != "OPEN":
        refusals.append(f"PR #{pr} is {pr_json['state']}, not OPEN")
    if pr_json["isCrossRepository"]:
        refusals.append(f"PR #{pr}'s head is on a fork, and this run pushes only to origin")
    if head == default:
        refusals.append(f"PR #{pr}'s head is {default}, the default branch, which this run never pushes")
    if pr_json["baseRefName"] != default:
        refusals.append(f"PR #{pr} targets {pr_json['baseRefName']}, not {default}")
    sha = None
    if named:
        sha = adopt_git(root, "rev-parse", "--verify", "-q", f"{named}^{{commit}}")
        if sha is None:
            refusals.append(
                f"a review names reviewed commit {named}, which this clone lacks; "
                f"git fetch origin {named} and re-run"
            )
    if refusals:
        for refusal in refusals:
            sys.stderr.write(f"run-state: adopt: {refusal}\n")
        return 1

    for ref in (default, head):
        if adopt_git(root, "rev-parse", "--verify", "-q", f"origin/{ref}^{{commit}}") is None:
            return usage([f"origin/{ref} does not resolve in {root}; git fetch origin {ref} and re-run"])
    head_sha = adopt_git(root, "rev-parse", f"origin/{head}^{{commit}}")
    since = commit_date(root, sha or head_sha)
    base_sha = adopt_git(root, "merge-base", f"origin/{default}", f"origin/{head}")
    if since is None or base_sha is None:
        return usage([f"git could not read SINCE or the merge-base of origin/{default} and origin/{head}"])
    triage = sum(1 for t in bundle["threads"] if thread_unanswered(t, self_keys))
    issues = [ref["number"] for ref in pr_json["closingIssuesReferences"]]

    print(f"adopt: PR #{pr} {pr_json['url']}")
    print(f"head: {head}")
    print("issues: " + (" ".join(f"#{k}" for k in issues) if issues else "none; the pull request body is the spec"))
    if sha:
        print(f"since: {since} (reviewed commit {sha})")
    else:
        print(f"since: {since} (head commit {head_sha}; no review names one)")
    print(f"base_sha: {base_sha}")
    print(f"threads to triage: {triage}")
    if args.dry_run:
        return 0

    adopted = {
        "pr": pr,
        "head": head,
        "invoker": args.invoker,
        "issues": issues,
        "reviewed_commit": sha,
    }
    try:
        (run_dir / "base_sha").write_text(base_sha + "\n", encoding="utf-8")
        (run_dir / "pushed_at").write_text(since + "\n", encoding="utf-8")
        (run_dir / "max_review_rounds").write_text(rounds + "\n", encoding="utf-8")
        queue = run_dir / "queue.md"
        if seed and not queue.exists():
            queue.write_text(
                "\n".join([QUEUE_HEADER, QUEUE_SEPARATOR] + seed) + "\n", encoding="utf-8"
            )
        # Last, because its presence is what tells a re-invocation that
        # adoption finished; a dir without it is adopted again from scratch.
        (run_dir / "adopted.json").write_text(json.dumps(adopted, indent=2) + "\n", encoding="utf-8")
    except OSError as e:
        return usage([f"cannot write to {run_dir}: {e.strerror or e}"])
    return 0


def cmd_phase(args):
    try:
        probe = load_json(args.probe, "probe")
        check_probe(probe)
    except InputError as e:
        for problem in e.problems:
            sys.stderr.write(f"run-state: {problem}\n")
        return 3
    phase, reason = phase_of(probe)
    print(f"phase: {phase} reason: {reason}")
    return 0


def cmd_commit_style(args):
    run_dir = Path(args.run_dir)
    if not run_dir.is_dir():
        sys.stderr.write(f"run-state: --run-dir {args.run_dir}: not a directory\n")
        return 3
    if (run_dir / "full_commit_pass").exists():
        print("full")
        return 0
    path = run_dir / "merge_methods.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, ValueError) as e:
        sys.stderr.write(f"run-state: {path}: {e}; using the full commit pass\n")
        print("full")
        return 0
    # `is True` / `is False` keep null and absent keys on the full pass.
    bare = (
        isinstance(data, dict)
        and data.get("squash") is True
        and data.get("merge") is False
        and data.get("rebase") is False
    )
    print("bare" if bare else "full")
    return 0


def cmd_reuse_baseline(args):
    """Copy a work-wave baseline into baseline.txt when its base SHA and both commands match.

    The wave's file opens with four header lines read by position, `exit:`,
    `base: <ref> <sha>`, `install:` and `verify:`, then VERIFY_CMD's output
    tail. On a match, --out gets the `exit:` line and the tail, byte for byte,
    which is the format Step 1 writes itself.

    The match is exact string equality, with no whitespace folding and no
    short-SHA prefix match. A near miss only costs the lane its own VERIFY_CMD
    run. A false match hands the workers a baseline from another tree, so their
    gate charges them with a failure the tree already had, which #188 added the
    baseline to stop.

    The guard never reads the `exit:` value or the tail. A red wave baseline is
    still the truth about that SHA, so it is copied as it is.

    Exits 0 on a match, 1 with one stderr line per mismatch, 3 on an unreadable
    wave file, a missing --out directory, or a mistyped flag. Step 1 runs
    VERIFY_CMD on any non-zero exit.
    """
    out = Path(args.out)
    if not out.parent.is_dir():
        sys.stderr.write(f"run-state: reuse-baseline: --out {args.out}: directory does not exist\n")
        return 3
    try:
        with open(args.wave_baseline, "rb") as f:
            lines = f.read().splitlines(keepends=True)
    except OSError as e:
        sys.stderr.write(f"run-state: reuse-baseline: {args.wave_baseline}: {e.strerror or e}\n")
        return 3

    values = {}
    problems = []
    for i, key in enumerate(("exit", "base", "install", "verify")):
        prefix = f"{key}: ".encode()
        line = lines[i].rstrip(b"\r\n") if i < len(lines) else b""
        value = line[len(prefix):].decode("utf-8", "replace")
        if not line.startswith(prefix):
            problems.append(f"{args.wave_baseline} has no {key} line")
            continue
        # The format is the contract, so a malformed exit or base line can't match either.
        if (key == "exit" and not re.fullmatch(r"-?\d+", value)) or (
            key == "base" and len(value.split()) < 2
        ):
            problems.append(f"{args.wave_baseline} has a malformed {key} line: {value}")
            continue
        values[key] = value
    if problems:
        for problem in problems:
            sys.stderr.write(f"run-state: reuse-baseline: {problem}\n")
        return 1

    wave_sha = values["base"].split()[-1]
    if wave_sha != args.base_sha:
        problems.append(f"base {wave_sha} is not BASE_SHA {args.base_sha}")
    if values["install"] != args.install:
        problems.append(f"install {values['install']} is not INSTALL_CMD {args.install}")
    if values["verify"] != args.verify:
        problems.append(f"verify {values['verify']} is not VERIFY_CMD {args.verify}")
    if problems:
        for problem in problems:
            sys.stderr.write(f"run-state: reuse-baseline: {problem}\n")
        return 1

    # The probe reads baseline.txt's existence as "Step 1 finished", so a
    # half-written copy would resume as done. Write beside it, then rename.
    tmp = out.parent / f".{out.name}.tmp"
    try:
        tmp.write_bytes(lines[0] + b"".join(lines[4:]))
        os.replace(tmp, out)
    except OSError as e:
        sys.stderr.write(f"run-state: reuse-baseline: cannot write {args.out}: {e.strerror or e}\n")
        return 3
    print(f"reused: {args.wave_baseline}")
    return 0


def cmd_verify_cmd(args):
    """Print the command the plan's `- Verify with:` line names.

    A lane gates on its own plan's suites. The wave's VERIFY_CMD chains every
    lane's suites (#434: seven suites, about 29 minutes, where one lane's plan
    named a 207 s suite), so keying the gate on it made each lane pay for suites
    its diff never touched. The answer comes from the plan alone, so a change to
    the wave's baseline cannot move it.

    Exits 0 with the command, 1 with one stderr line where the plan has no
    `Verify with` bullet line or the first such line has no backticked span, and 3
    on an unreadable plan.
    """
    try:
        with open(args.plan, "rb") as f:
            text = f.read().decode("utf-8", "replace")
    except OSError as e:
        sys.stderr.write(f"run-state: verify-cmd: {args.plan}: {e.strerror or e}\n")
        return 3
    for line in text.splitlines():
        # Plans spell the line `- Verify with:`, `- **Verify with:**`, and `- Verify with` with no colon.
        if not re.match(r"\s*[-*]\s+\**Verify with\**:?\**(?=\s)", line):
            continue
        m = re.search(r"`([^`]+)`", line)
        if m:
            print(m.group(1))
            return 0
        sys.stderr.write(f"run-state: verify-cmd: {args.plan}: the Verify with line has no backticked command\n")
        return 1
    sys.stderr.write(f"run-state: verify-cmd: {args.plan}: no '- Verify with:' line\n")
    return 1


def cmd_scoped_cmd(args):
    """Print the done-when commands of the tasks that own the repair's files.

    A repair touches a few files, and the full VERIFY_CMD the push runs again
    re-proves all of them (#368). The plan's own done-when for the owning tasks
    is the narrower check. Only `files_changed` is read: a finding or `left`
    entry that names a file the repair never touched must not widen or narrow
    the gate.

    Exits 0 with the command printed as written when one task matches, and
    with each command as `sh -c '<cmd>'` joined by ` && ` when several do.
    Exits 1 with one stderr line where any fallback to the full VERIFY_CMD
    applies, an unclosed backtick span in a matched Done when cell included,
    and 3 on an unreadable plan or report, or a report that is not JSON once
    `unfence` strips one enclosing fence.
    """
    try:
        with open(args.plan, "rb") as f:
            plan = f.read().decode("utf-8", "replace")
        with open(args.report, "rb") as f:
            raw = f.read().decode("utf-8", "replace")
    except OSError as e:
        sys.stderr.write(f"run-state: scoped-cmd: {e.filename}: {e.strerror or e}\n")
        return 3
    try:
        # strict=False: a report's `verify_output` is pasted command output, and
        # a raw control char there must not stop a gate that reads only
        # `files_changed`.
        report = json.loads(unfence(raw), strict=False)
    except ValueError as e:
        sys.stderr.write(f"run-state: scoped-cmd: {args.report}: not JSON: {e}\n")
        return 3

    def fallback(why):
        sys.stderr.write(f"run-state: scoped-cmd: {why}; run VERIFY_CMD\n")
        return 1

    changed = report.get("files_changed") if isinstance(report, dict) else None
    if not isinstance(changed, list) or not changed or not all(isinstance(c, str) and c for c in changed):
        return fallback(f"{args.report}: files_changed is empty or missing")

    tasks = [(owned_paths(owned), done) for _, _, owned, done in wave_tasks_rows(plan)]
    if not tasks:
        return fallback(f"{args.plan}: no ## Waves task rows")

    def owns(owned, path):
        # `docs` and `docs/` are one territory, as vendored paths_overlap reads them (#162).
        return any(path == o.rstrip("/") or path.startswith(o.rstrip("/") + "/") for o in owned if o.rstrip("/"))

    for path in changed:
        if not any(owns(owned, path) for owned, _ in tasks):
            return fallback(f"{path} is owned by no task")
    commands = []
    for owned, done in tasks:
        if not any(owns(owned, path) for path in changed):
            continue
        # wave_tasks_rows splits cells on every `|`, so a span holding `||` or
        # a pipe reaches here cut in two. An odd backtick count is that cut;
        # gating on the span before it would skip the part of the check after it.
        if done.count("`") % 2:
            return fallback("a task owning a changed path has a Done when cell with an unclosed backtick span, which a `|` inside the span leaves")
        cmd = next((s for s in re.findall(r"`([^`]+)`", done) if s.split() and shutil.which(s.split()[0])), None)
        if cmd is None:
            return fallback("a task owning a changed path has a done-when that names no command")
        if cmd not in commands:
            commands.append(cmd)
    # Joined bare, `false && true ; true` exits 0: the `;` ends the AND-list,
    # and a trailing `&` backgrounds it.
    # Each command runs as its own `sh -c` process. Wrapped as `( cmd )`, a `#`
    # comments out the `)`. Wrapped as `(eval 'cmd')`, dash and zsh ignore a
    # `set -e` inside it, since it sits left of `&&`. A lone command prints
    # bare: no `&&` surrounds it, so it keeps its errexit in the gate's shell.
    if len(commands) == 1:
        print(commands[0])
    else:
        print(" && ".join(f"sh -c {shlex.quote(c)}" for c in commands))
    return 0


AR_STATE = re.compile(r"^ar-state(?:-(redteam-repair|repair)-(\d+))?\.txt$")
BODY_ENTRY = re.compile(r"^\s*(?:[-*+]\s*)?adversarial-review:(.*)$")
HEADING = re.compile(r"^ {0,3}(#{1,6})\s+(.*)$")


def _code_span(command):
    """`command` as a Markdown code span, or `none recorded` where no
    REPRODUCED event gave it one. The fence is one backtick longer than the
    longest run inside, so a command holding backticks still renders whole."""
    if command is None:
        return "none recorded"
    run = max((len(m) for m in re.findall(r"`+", command)), default=0)
    fence = "`" * (run + 1)
    pad = " " if command.startswith("`") or command.endswith("`") else ""
    return f"{fence}{pad}{command}{pad}{fence}"


def cmd_left_out(args):
    """Print the "Left out" lines and `queue.md` rows the recorded reviews owe.

    Steps 5 and 8 apply what this prints. Read from prose, the same set
    difference missed entries and shipped an advisory nobody announced (#409).
    Every comparison keys on `<review>/<id>`, because ids restart with each
    review and two advisories can share one repro command (#278).

    It reads body entries only from the "Left out" section: the lines after a
    Markdown heading whose text holds `Left out` in any case, up to the next
    heading of the same or higher level. "Not independently verified" carries
    `adversarial-review:` entries too, and none of them is ever LISTED or
    ESCALATED, so a whole-body scan put every one under `remove:`.

    Everything prints at once at the end, so a refusal never leaves a partial
    `add:` that reads as nothing owed.
    """
    def fail(problem):
        sys.stderr.write(f"run-state: left-out: {problem}\n")
        return 3

    # Checked before anything else: a run with no recorded review still has
    # to say its sibling is missing rather than print three empty sets.
    if not LEDGER.is_file():
        return fail(f"no ledger.py at {LEDGER}")
    queue_path = Path(args.run_dir) / "queue.md"
    try:
        body = read_text(args.pr_body)
        queue = read_or_none(queue_path) or ""
    except OSError as e:
        return fail(f"{e.filename}: {e.strerror or e}")

    redteam = Path(args.run_dir) / "redteam"
    states = []
    if redteam.is_dir():
        for entry in redteam.iterdir():
            m = AR_STATE.match(entry.name)
            if m:
                # The order the reviews ran: the build's, Step 4's re-fires, then
                # Step 8's. It numbers the `queue:` rows.
                family = {None: 0, "redteam-repair": 1, "repair": 2}[m.group(1)]
                states.append((family, int(m.group(2) or 0), entry))
    reviews = []
    for _, _, path in sorted(states):
        try:
            first = read_text(path).split("\n", 1)[0].strip()
        except OSError as e:
            return fail(f"{path}: {e.strerror or e}")
        # A state file from before the path line has no review to name, and
        # guessing one would carry another review's findings.
        if not first or first.startswith("blocking (REPRODUCED):"):
            return fail(f"{path}: first line names no review run directory")
        reviews.append((os.path.basename(first.rstrip("/")), Path(first)))

    carried = {}
    for name, review_dir in reviews:
        try:
            ran = subprocess.run(
                [sys.executable, str(LEDGER), "state", "--json", "--ledger", str(review_dir / "ledger.jsonl")],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="surrogateescape",
                # Not a git call; it borrows git's bound so one hung child can't stall the run.
                timeout=GIT_TIMEOUT,
            )
        except subprocess.TimeoutExpired:
            return fail(f"{name}: ledger.py state timed out after {GIT_TIMEOUT}s")
        if ran.returncode != 0:
            why = chomp(ran.stderr).splitlines()
            return fail(f"{name}: ledger.py state exited {ran.returncode}: {why[0] if why else 'no stderr'}")
        try:
            rows = json.loads(ran.stdout)
            if not isinstance(rows, list):
                raise ValueError("not a list")
        except ValueError as e:
            return fail(f"{name}: ledger.py state printed no JSON list: {e}")
        for row in rows:
            if isinstance(row, dict) and row.get("outcome") in ("LISTED", "ESCALATED"):
                carried.setdefault(f"{name}/{row.get('id')}", (row, review_dir))

    def entry_key(rest):
        token = (rest.split() or [""])[0]
        return token.strip("`")

    def flat(text):
        # Collapse every whitespace run to one space, since a newline in a
        # claim would end the body line or the queue row early.
        return " ".join(str(text or "").split())

    body_keys = set()
    remove = []
    section = None
    for line in body.splitlines():
        h = HEADING.match(line)
        if h:
            if section is not None and len(h.group(1)) <= section:
                section = None
            if section is None and "left out" in h.group(2).casefold():
                section = len(h.group(1))
            continue
        m = BODY_ENTRY.match(line) if section is not None else None
        if m:
            key = entry_key(m.group(1))
            body_keys.add(key)
            if key not in carried:
                remove.append(line)

    queued = set()
    top = 0
    for line in queue.splitlines():
        cells = [c.strip() for c in re.split(r"(?<!\\)\|", line.strip())]
        if len(cells) < 4 or cells[0]:
            continue
        if cells[1].isdigit():
            top = max(top, int(cells[1]))
        m = re.match(r"`([^`]+)`", cells[3])
        if m:
            queued.add(m.group(1))

    add, rows_out = [], []
    for key, (row, review_dir) in carried.items():
        claim, repro = flat(row.get("claim")), row.get("repro_command")
        # left-out reads the body and queue.md back with splitlines(), which also breaks at U+2028 and \x85, so the same call decides what counts as multi-line.
        if repro is not None and str(repro).splitlines() not in ([str(repro)], []):
            # Joining the lines would publish a different command, so point at the ledger that holds the exact one.
            span = f"multi-line; run it from {review_dir}/ledger.jsonl"
        else:
            span = _code_span(None if repro is None else str(repro))
        if key not in body_keys:
            add.append(f"- adversarial-review: {key} {claim} (repro: {span})")
        if row.get("outcome") == "LISTED" and key not in queued:
            top += 1
            # An unescaped `|` would split the row into extra cells.
            c, cell = claim.replace("|", "\\|"), span.replace("|", "\\|")
            rows_out.append(f'| {top} | adversarial-review | `{key}`: "{c}" (repro: {cell}) | listed advisory | `file-issue` — {c} | queued |')

    sys.stdout.write("".join(f"{line}\n" for line in ["add:", *add, "remove:", *remove, "queue:", *rows_out]))
    return 0


class Parser(argparse.ArgumentParser):
    # argparse exits 2 on bad usage; the repo's validator convention is 3.
    def error(self, message):
        self.print_usage(sys.stderr)
        print(f"{self.prog}: error: {message}", file=sys.stderr)
        sys.exit(3)


def parse_args(argv=None):
    ap = Parser(
        description="Read a PR's review state, or map a resume probe to a phase."
    )
    sub = ap.add_subparsers(dest="command", required=True)

    r = sub.add_parser("review", help="findings, cleared, or pending for one PR")
    r.add_argument("pr", metavar="PR", help="pull request number")
    r.add_argument("--since", metavar="ISO8601", help="ignore items at or before this")
    r.add_argument("--author", metavar="LOGIN", help="the PR author, who cannot clear it")
    r.add_argument("--invoker", metavar="LOGIN", help="the login an adopted run replies as; a second self login beside --author")
    r.add_argument("--unanswered", action="store_true", help="count an unresolved thread whose newest comment is not a self login's, whatever its age")
    r.add_argument(
        "--input",
        metavar="BUNDLE_JSON",
        help="read a gathered bundle instead of calling gh; '-' for stdin",
    )
    r.add_argument(
        "--save",
        metavar="PATH",
        help="write the gathered bundle as JSON to PATH; allowed with --input",
    )
    r.set_defaults(func=cmd_review)

    p = sub.add_parser("phase", help="where a half-finished run resumes")
    p.add_argument("--probe", metavar="PROBE_JSON", required=True)
    p.set_defaults(func=cmd_phase)

    b = sub.add_parser("budget", help="build vs. review minutes from a timing.log, and whether review is over budget")
    b.add_argument("--timing", metavar="TIMING_LOG", required=True, help="path to timing.log; a missing file reads as under budget")
    b.add_argument("--ratio", metavar="RATIO", type=float, help="review:build ratio that trips 'over'; beats any 'budget-raised' line, which beats 2.0")
    b.add_argument("--now", metavar="ISO8601", help="close open starts at this UTC moment rather than the log's latest stamp")
    b.set_defaults(func=cmd_budget)

    st = sub.add_parser("stamp", help="append a step's start or end to timing.log, closing it first where budget's pairing leaves it open")
    st.add_argument("--timing", metavar="TIMING_LOG", required=True, help="path to timing.log; a missing file reads as empty")
    st.add_argument("label", metavar="LABEL", help="the step, 1 through 8")
    st.add_argument("kind", metavar="start|end")
    st.add_argument("--now", metavar="ISO8601", help="the stamp to write, as given; defaults to the current UTC second")
    st.set_defaults(func=cmd_stamp)

    lo = sub.add_parser("left-out", help="print the Left out lines and queue.md rows the recorded adversarial-review runs owe the pull request")
    lo.add_argument("--run-dir", metavar="RUN_DIR", required=True, help="RUN_DIR; reads redteam/ar-state*.txt and queue.md")
    lo.add_argument("--pr-body", metavar="FILE", required=True, help="the pull request body as it stands, saved to a file")
    lo.set_defaults(func=cmd_left_out)

    c = sub.add_parser("commit-style", help="bare or full: the commit-message style for in-branch commits")
    c.add_argument("--run-dir", metavar="DIR", required=True, help="RUN_DIR; reads merge_methods.json and full_commit_pass")
    c.set_defaults(func=cmd_commit_style)

    rb = sub.add_parser("reuse-baseline", help="copy a work-wave baseline into baseline.txt when its base SHA and commands match")
    rb.add_argument("--wave-baseline", metavar="PATH", required=True, help="the wave's no-branch baseline, as --wave-baseline handed it")
    rb.add_argument("--base-sha", metavar="SHA", required=True, help="the BASE_SHA Step 1 writes to RUN_DIR/base_sha")
    rb.add_argument("--install", metavar="CMD", required=True, help="the resolved INSTALL_CMD, or absent")
    rb.add_argument("--verify", metavar="CMD", required=True, help="the resolved VERIFY_CMD")
    rb.add_argument("--out", metavar="PATH", required=True, help="RUN_DIR/baseline.txt; written only on a match")
    rb.set_defaults(func=cmd_reuse_baseline)

    vc = sub.add_parser("verify-cmd", help="print the command the plan's '- Verify with:' line names")
    vc.add_argument("--plan", metavar="PATH", required=True, help="the issue's plan file")
    vc.set_defaults(func=cmd_verify_cmd)

    sc = sub.add_parser("scoped-cmd", help="print the done-when commands of the plan tasks that own a repair's changed files")
    sc.add_argument("--plan", metavar="PATH", required=True, help="the issue's plan file")
    sc.add_argument("--report", metavar="PATH", required=True, help="the repair report; only files_changed is read")
    sc.set_defaults(func=cmd_scoped_cmd)

    g = sub.add_parser("probe", help="gather the resume probe that phase reads")
    g.add_argument("--run-dir", metavar="DIR", required=True, help="RUN_DIR; read, never created")
    g.add_argument("--root", metavar="ROOT", required=True, help="the repo's work tree; the issue branch's worktree is found from it")
    which = g.add_mutually_exclusive_group(required=True)
    which.add_argument("--issue", metavar="N", help="the issue number")
    which.add_argument("--pr", metavar="M", help="an adopted pull request's number; BRANCH and the invoker come from RUN_DIR/adopted.json")
    g.add_argument("--pr-bundle", metavar="FILE", help="a bundle `review PR --save FILE` wrote; omit where there is no pull request")
    g.add_argument("--herdr-state", metavar="STATE", choices=HERDR_STATES, help="the issue agent's state from herdr: " + ", ".join(HERDR_STATES))
    g.add_argument("--author", metavar="LOGIN", help="the PR author; defaults to the bundle's author")
    g.set_defaults(func=cmd_probe)

    a = sub.add_parser("adopt", help="turn a pull request this skill did not open into a run that enters at Step 6")
    a.add_argument("pr", metavar="M", help="the pull request number")
    a.add_argument("--pr-json", metavar="FILE", required=True, help="gh pr view M --json number,url,state,isCrossRepository,headRefName,baseRefName,closingIssuesReferences,body, saved")
    a.add_argument("--bundle", metavar="FILE", required=True, help="a bundle `review M --save FILE` wrote")
    a.add_argument("--run-dir", metavar="DIR", required=True, help="RUN_DIR, <COMMON>/work-issue/pr-<M>/")
    a.add_argument("--root", metavar="ROOT", required=True, help="a work tree of the repo, with origin fetched")
    a.add_argument("--default", metavar="DEFAULT", required=True, help="the repo's default branch")
    a.add_argument("--invoker", metavar="LOGIN", required=True, help="the login this run replies as")
    a.add_argument("--max-review-rounds", metavar="R", help="written to RUN_DIR/max_review_rounds; 2 without it")
    a.add_argument("--dry-run", action="store_true", help="print the six lines and write nothing")
    a.set_defaults(func=cmd_adopt)

    return ap.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
