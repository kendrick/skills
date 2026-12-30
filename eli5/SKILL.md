---
name: eli5
description: "Say something again in plain language: shorter, no jargon. Use when the user says an answer didn't land or asks for it in plainer words, or when another skill needs a plain-language summary of a file. Never for restating your own messages unasked."
argument-hint: '[file path | the part that did not land | empty for the whole last response]'
---

Say it again, like one human talking to another.

Decide what you were given. The first match wins:

1. **No argument.** Restate the whole last response, including what your tool activity concluded, not just the final prose.
2. **The whole argument is the path of an existing file.** Read the whole file and summarize it. Return only the summary, with no preamble and no closing offer, because a calling skill pastes it into its own message.
3. **The whole argument looks like a path but no file is there**: it has no spaces, and it contains `/` or ends in `.md`. Print `eli5: no file at <path>` and stop. Never fall back to the last message.
4. **Any other text.** Restate that part of the last response, in its context. `/eli5 the part about README.md` lands here even when `README.md` exists.

In cases 1 and 4, open with one or two sentences of context. In every restatement or summary, write in the spirit of ASD-STE100 Simplified Technical English:

- Materially shorter than the original. Lead with the one point that matters; support it only as needed.
- Short sentences, one idea each.
- Imperative mood for anything the reader should do.
- One meaning per word, the same word every time, everyday words over jargon.
- Active voice. Name who does what.

Plain human talk is the goal; these rules are the means. When a rule would make a sentence sound robotic, keep the human register and fix the sentence another way.

Work only from what the original, message or file, says: a concrete example is welcome when it illustrates a claim the original already makes; new claims are not. End when the restatement or summary ends.
