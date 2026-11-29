# inbox-to-memory

A Claude Code skill that drains a folder of meeting artifacts into groomed notes and durable memory records.

If your calendar generates more paper than insight—transcripts, slide decks, PDFs, half-finished scratch notes—this gives the pile a queue. Drop everything into `_inbox/`, say "process the inbox," and each input becomes one groomed markdown note: frontmatter on top, extracted quotes and tensions and action items below it, and at the bottom a pointer to the verbatim original, kept in its own file under `notes/raw/`. Along the way the skill flags candidates for longer-term memory, and you approve each one before any record is created.

Records land in one of three tiers: a single project, a client (any organization or relationship you work with repeatedly), or a cross-cutting journal for patterns that outlive both.

## Install

The preferred route is the `skills` CLI:

```bash
npx skills add https://github.com/kendrick/skills
```

Prefer to manage it by hand? Clone the collection and copy this directory in:

```bash
git clone git@github.com:kendrick/skills.git
cp -R skills/inbox-to-memory ~/.claude/skills/inbox-to-memory
```

## Use

**Process mode** (the default). From anywhere inside a set-up directory:

```
> process the inbox
```

The skill finds the nearest opted-in directory, grooms every file in `_inbox/` into a note under `notes/`, flags memory and journal candidates inline, and stops for your sign-off before crystallizing anything. When it finishes, the inbox is empty: text sources are deleted (their text lives on in `notes/raw/<id>.md`, which the note points to), binaries move to `notes/attachments/`.

**Scaffold mode.** In a fresh directory:

```
> scaffold a new project here
```

A short interview (four questions at most) stands up the substrate for a project, a client, or the journal. Existing structure is never clobbered.

Both modes, their phases, and the record schema are specified in [SKILL.md](SKILL.md).

## What's Here

```
inbox-to-memory/
├── SKILL.md          # the skill — both modes inline
├── assets/           # templates emitted at scaffold and crystallize time
│   ├── claude-md/    # CLAUDE.md per scope
│   ├── readme/       # README.md per scope
│   ├── records/      # Decision, Context, PolicyRule, Exception, Journal
│   └── ...           # note, personal, working-state, journal, memory-bank.yaml templates
├── scripts/
│   ├── scaffold_digest.py  # computes and stamps the scaffold_digest a scaffolded file carries
│   ├── lint-scope.sh       # what the verify phase runs
│   ├── detect-scope.sh     # walks up to the nearest opted-in scope and prints its root, tier and memory mode
│   ├── migrate-scope.sh    # brings a v1 scope onto the v2 contract, and v2 records onto long-term-memory-kit's format
│   ├── collapse-vtt.sh     # merges VTT cues into speaker turns
│   ├── crystallize-line.sh # rewrites an approved candidate line to its wiki link and appends the note's id to source_refs
│   ├── bench-fixture.sh    # builds a qmd bench fixture from accepted records
│   ├── find-candidates.sh  # merges grep and qmd vec hits for phase 2.5
│   ├── normalize-entities.sh  # maps phase 2.5's entities through the scope's and client root's alias tables
│   ├── reflow-raw.sh       # repairs transcripts groomed before turns were blank-line separated
│   ├── split-raw.sh        # moves a note's raw text into its notes/raw/ sidecar
│   ├── dispose-source.sh   # writes an input's raw sidecar, then deletes or files the input once the sidecar checks out
│   ├── new-record.sh       # writes a phase 5 record or journal entry from its template, and the scope's memory-bank.yaml when it has none
│   ├── stale-records.sh    # lists accepted records whose last_confirmed (or date, without one) is older than N days
│   ├── stamp-confirmed.sh  # stamps a note's date onto the records it confirms
│   └── verify-migration.sh # checks a migration against git history: links resolve, nothing renamed or deleted
└── references/       # progressive-disclosure reading
    ├── extraction-heuristics.md
    ├── scope-decisions.md
    ├── scaffold-layout.md
    ├── memory-bank-schema.md
    ├── machine-contracts.md
    ├── migration.md
    └── retrieval-funnel.md
```

## Gotchas

- The skill only operates on opted-in directories: ones holding `_memory/` or `entries/`, plus an `_inbox/` either alongside those or under `notes/`. Anywhere else, it refuses and offers to scaffold instead.
- IDs come from the `nanoid` CLI (`nanoid -s 10`), which must be installed globally.
- The verify step runs `scripts/lint-scope.sh` over the scope, and it parses YAML with `yq`. Install that alongside `nanoid` (`brew install yq`). Neither ships with macOS, and a missing one fails for a reason that has nothing to do with your notes.
- qmd is optional. Phase 2.5 searches your records by meaning only after the `memory-index` skill registers the scope with qmd. Until then, `scripts/find-candidates.sh` falls back to grep and prints a `vec off:` line. The closing report carries that line, so you can tell a grep-only run from a search that found nothing.
- Notes written before the v2 contract keep working untouched; nothing forces a migration. When you do want one, `scripts/migrate-scope.sh` rewrites frontmatter only and never touches a body. It dry-runs by default and wants a clean working tree before it writes. With `--to-ltm`, it moves a scope's memory records onto [long-term-memory-kit](https://github.com/kendrick/long-term-memory-kit)'s format, so `ltm validate` can check them. It rewrites every record or none, and takes each bare facet's prefix from a map you write. See [references/migration.md](references/migration.md).
- Draining the inbox is destructive by design: after grooming, text sources are gone from `_inbox/` and binaries have moved. The content survives under `notes/`, where `notes/raw/` keeps each text source verbatim. If you want pristine originals kept elsewhere, copy before you drop.
- Nothing crystallizes into memory without your sign-off. Every record requires your explicit per-candidate approval, and candidates you pass on keep their `[memory candidate: ...]` flag as a record of what was considered. One date is the exception. When an input restates a claim an accepted record already makes, the run stamps that input's date onto the record's `last_confirmed` and names it in the closing report, so `git status` can show modified memory files after a run where you approved nothing. No record is created and nothing a record claims is edited — only the date saying when the claim was last seen to hold.

## License

MIT, per the [collection license](../LICENSE). This skill is part of the [skills collection](..).
