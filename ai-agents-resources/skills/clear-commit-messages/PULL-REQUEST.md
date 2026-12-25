# Pull requests in the user's style

The rules of [SKILL.md](SKILL.md) apply too.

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

## Before/after screenshots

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

## Checks before writing

- For a PR that fixes a bug or adds a missing feature: does the description have a snippet, run on the base branch, with what it gives before and after?
- For a PR whose change is visible on the screen: does the description have its screenshots, in the format above?
- Is the PR description more than a copy of the commit body?
