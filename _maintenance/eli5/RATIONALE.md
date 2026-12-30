# eli5—rationale

Evidence tiers: **[E]** measured or observed in a real run, **[P]** practitioner reasoning from prior art, **[C]** convention inherited from this repo or its neighbors.

## Where This Came From

This ledger covers the change in kendrick/skills#543, which lets other skills call `eli5` and lets it summarize a file. It covers nothing older. `eli5` predates the rationale bar in `AGENTS.md`, so the register, the rewrite rules, and the upstream mashup are unledgered; a later change to one of those is the moment to add its row.

## Decision Ledger

| # | Decision | Why | Tier |
|---|---|---|---|
| 1 | `eli5` is model-invocable, and its description names two triggers | A description stripped from the agent is stripped from sibling skills too, and `work-issue` and `work-wave` need file summaries for their recaps (#544). A misfire costs one short message. | [P] |
| 2 | The argument is a file only when the whole argument is an existing path | Matching a path anywhere would turn "the part about README.md" into a file summary. | [P] |
| 3 | A path-shaped argument with no file prints an error | Falling back to the last message would answer a typo with something that looks right. | [P] |
| 4 | A file gets only the summary back | The caller pastes it into its own message. | [P] |

## Deliberately Not Built

| Cut | Why | Pinned by |
| --- | --- | --- |
| `disable-model-invocation: true` | Decision 1. No sibling skill could reach `eli5` with it set. | `refute_text eli5/SKILL.md "disable-model-invocation: true"`, and `refute_text` of "fires only when you type it" on both READMEs |
| A script for the file test | Telling a file from text is one existence test on the whole argument, which the agent runs with its own tools. | The suite fails if `eli5/scripts` exists. |
| URLs, directories, and several files in one call | #543's Non-Goals. | Nothing pins it. |

## Known Limitations

- **A word with a slash reads as a path.** `and/or` typed alone, with no such file, gets the missing-path message.
- **No suite checks whether the agent restates its own messages unasked.** The description tells it not to, and only a live session shows whether the agent obeys.
