# Planner Brief

The instructions a planner gets when an issue has no plan. Fill the placeholders and hand over everything under **The Brief**; where no planning skill is installed, follow it yourself.

| Placeholder | Fill with |
|---|---|
| `{{ISSUE_FILE}}` | the path of a file holding the issue's title and body |
| `{{OWNER_NAME}}` | the repository, as `owner/name` |
| `{{N}}` | the issue number |
| `{{PLAN_OUT}}` | the path the plan is saved to |
| `{{CHECK}}` | the command that checks the saved plan and exits 0 when it passes |
| `{{NOTES}}` | what to change in the plan already at `{{PLAN_OUT}}`; empty on a first draft |

## The Brief

Plan issue #{{N}} of {{OWNER_NAME}}. Read `{{ISSUE_FILE}}` and the code it touches, then save one plan to `{{PLAN_OUT}}`. That file is the only one you write: leave the code as it is and commit nothing. Stop once the plan is saved and checked, without asking how to run it. This save path and this ending outrank the ones in any planning skill you are following.

Revision notes, empty on a first draft:

{{NOTES}}

Where there are notes, revise the plan already at `{{PLAN_OUT}}`. Change what they ask for and whatever that change makes wrong, and keep the rest as it is.

The plan holds:

- **Header.** These two lines, each on a line of its own, plain text, above the first `##` heading:

  ```
  Issue: {{OWNER_NAME}}#{{N}}
  Repo: {{OWNER_NAME}}
  ```

- **Verification.** One `- Verify with:` line for the whole plan, its command in backticks.
- **`## Settled Choices`.** One bullet for each choice you made between real alternatives, with its reason. The user approves the plan from this list, so a choice missing here is one nobody approved.
- **`## Choices to Confirm`.** One bullet for each question the issue and the code don't settle, with the default the plan builds. The tasks build that default.
- **Tasks.** One `## Task <k>: <name>` section each, holding:
  - a `**Files:**` list of bare repo-relative paths in backticks, one for every file the task creates or changes, its tests included. Two tasks that can run at the same time share no path;
  - the test to write first, and how it fails before the change;
  - a "Done when" that a command can check.

Write both choices sections as bullets only, and `None.` under one that has nothing to list. Cover every acceptance criterion in the issue with a task. Settle every point: each task can be built one way only, and no marker such as `TBD` is left.

Then run this, and fix the plan until it exits 0:

```
{{CHECK}}
```
