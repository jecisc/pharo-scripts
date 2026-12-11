---
name: pr-review
description: Review a pull request the way the user wants it reviewed. Use when the user asks to review a PR, a pull request or a branch's change for a PR, or to give feedback on a PR's code.
---

# Pull request review

Review the code of the pull request. Report what matters for the code, in the user's terse style.

## Rules
- Do not talk about formatting: indentation, line breaks, spacing, naming style that a formatter would fix, or line length.
- Do not talk about problems in the description. The only exception is when the code really differs from the description: then say what the code does and what the description claims, in one or two sentences.

## Steps

1. Read the PR: its title, description, and diff. Use `gh pr view` and `gh pr diff`, or the Pharo tools for Pharo code in the image.
2. Read the surrounding code of each change when the diff alone does not show what a line does.
3. Look for real problems: bugs, wrong behaviour, missing cases, broken contracts, unnecessary complexity, and missing tests for a new behaviour, missing or obsolete documentation.
4. Check the rules above before you write the review. Drop any comment that breaks a rule.
5. Write the review as comments on the code. Give one comment per problem, naming the file and line.

## Output
- Start with your evalutation (approved, approved after changes, reject...) in bold
- A short list of comments, most important first. Each comment says the problem and, when it helps, the fix.
- If there is no real problem, say so in one line. Do not invent comments.
- Use the user's style: short sentences, no filler, no praise.

## Posting

Do not post comments on GitHub unless the user asks. Show them in the reply first.
