---
name: clear-commit-messages
description: Write commit messages, PR titles and PR descriptions in the user's own terse style, matching how they wrote before agents. Use every time you write or propose a commit message, a PR title or a PR description, asked or not (in a reply, in a draft for the user to open, on a fix of the review window, or with gh). Also use when the user asks to rewrite or review one, or to add screenshots to a PR.
---

# Commit and PR messages in the user's style

The user's messages are short. Write the way they did before agents: a clear subject, a body only when it adds something, and no template.

Load this skill before writing any of these texts, even a draft shown in a reply. A pull request description is a text of its own.

## Commit subject

- Imperative, starting with a verb: "Fix", "Add", "Remove", "Clean", "Move", "Rename", "Manage", "Deprecate", "Declare".
- No trailing period.
- Name the exact class, method or package, with `>>` for methods: "Remove dead code in UIManager", "Rename ParseTreeRules", "Fix bug when adding an extension method overriding a trait method".
- Aim for about 45 characters. Keep it under 72.
- Say what the commit does, not what was wrong with the code. A one-word subject is fine for trivial changes: "Typo", "Fix tests", "Class comment".

## Commit body

- Skip the body when the subject says everything. This is the most common case.
- Add a body only when the reason is not obvious from the diff. Use one or two plain sentences, not a paragraph about the history.
- Length of the body follows the difficulty of the change. A simple change gets a short body, and a hard-to-explain change can take several sentences and bullets. Do not pad a simple change, and do not squeeze a complex one.
- For several changes in one commit, use `-` bullets, one per change, naming the concrete classes or methods:

```
Remove dead code

- Remove #items from DTReRunConfiguration because it is never called
- Remove printing methods from KeyMapping because they call dead code
```

- If the commit fixes an issue, add a footer line: `Fixes #17606`.
- Do not hard-wrap. Each sentence or bullet stays on one line.
- Never add attribution lines to commit messages or PR descriptions, such as `Co-Authored-By: Claude` or "Generated with Claude Code". Keep only footers that already exist for a reason the user has, such as an issue link.

## Pull request

- Title: same rule as the commit subject.
- Description, written for the reviewer, in this order:
  1. What was wrong or missing, in one or two plain sentences.
  2. When the change fixes a bug or adds a missing feature: a short snippet that reproduces the problem, and what it gives before and after the change. This is required: the maintainers use it to check the change.
     - Keep it minimal and complete, so that it runs as is in a Playground on the base branch. Run it without the change and with it before writing what it gives.
     - Skip it only when there is nothing to reproduce, such as for a refactoring, documentation or a change that only adds tests.
  3. When the change is visible on the screen: a screenshot before and one after, in the format of "Before/after screenshots" below.
  4. What the change does, as bullets naming the classes or methods when there are several changes. Explain how it works only when it is not obvious from the diff.
  5. The related PRs as a plain list of links, and a `Next step:` line when there is follow-up work.
- Use the first person when useful, for example "I propose to deprecate it" or "I'd like a review from @name".
- Use bullets for several changes. Use headings, other tables or other code samples only for a large change that is hard to explain otherwise.
- Do not use a fixed template.
- Do not mention the tests you launched while doing the changes. The CI will run everything again.

### Before/after screenshots

One sentence says what is shown, then a table puts the two states side by side:

```markdown
A blue column, once its long button is replaced by a short one:

| Before | After |
|---|---|
| ![The column keeps the width of the long button](./shrink-weighted-column-before.png) | ![The column takes the width of the short button](./shrink-weighted-column-after.png) |
```

- The text in the brackets says what to see in the screenshot.
- With several scenes, add a first column with their names, titled after what they are: `| Window | Before | After |`.
- When nothing existed before, such as for a new dialog, show only the result under its sentence, without the table.
- Take the two screenshots of the same scene, framed in the same way: the first on the base branch, the second with this change alone. Show only the window or the widget that changes.
- `gh` uploads them and replaces their paths in the text. Put the screenshots and a file with the description in one folder, and run there `gh pr edit <url> --body-file description.md --attach ./name-before.png --attach ./name-after.png`. `gh pr create` and `gh pr comment` have the same options.
- Iceberg does not upload them: a pull request opened there gets them afterwards, once the user agrees.
- `--body-file` replaces the whole description. On an open pull request, start from the text that `gh pr view <url> --json body --jq .body` gives.

## What to leave out

- The tests that were run for the PR. CI takes care of it.
- The history of the work in the session. A bug introduced and fixed during the same session is not mentioned.
- Motivation that is not in the diff or the conversation. Leave out the "why" if it is not known.
- Filler: "This commit aims to", "various improvements", "enhance", "robust", "seamless", "comprehensive".
- A list of files touched. Name the behavior or the classes instead.

## Phrases to avoid

- "Previously", "Visible changes:", "Since Pharo N", and "Now, ..." at the start of a sentence. These describe a style written with agents, not the user's style.
- Long bodies that repeat the subject.

## Checks before writing

- Could the subject be shorter?
- Does the body say something the subject does not, and that a reviewer needs? If not, remove it.
- Is every bullet one line?
- Is there any Claude attribution line? If so, remove it.
- For a PR that fixes a bug or adds a missing feature: does the description have a snippet, run on the base branch, with what it gives before and after?
- For a PR whose change is visible on the screen: does the description have its screenshots, in the format above?
- Is the PR description more than a copy of the commit body?
