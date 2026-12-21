---
name: issue-report
description: Write an issue report for a project tracker (bug, feature request, enhancement or cleanup) with the information the user wants for each kind. Use every time you write, draft, rewrite or review an issue, a bug report, a feature request or a cleanup request, for GitHub or any other tracker, asked or not.
---

# Issue reports

The reader is a maintainer who does not know the work in progress. They must understand the problem and be able to act on it from the report alone.

## Steps

1. Choose the kind in the table. If the issue fits none of them, stop: tell the user what does not fit and ask them how to refine this skill. Do not force it into the closest kind.
2. Find the repository that owns the code. For Pharo, the virtual machine, NewTools, Spec and others have their own trackers.
3. Search the open and closed issues of that repository for a duplicate. If there is one, give its link to the user instead of a new report.
4. Collect the information of the kind. Run the snippet before writing what it gives.
5. Write the report, then show the draft to the user. Post it only when they say so.

| Kind | When |
|---|---|
| Bug | Something behaves differently from what is expected |
| Feature request | Something does not exist and is wanted |
| Enhancement or cleanup | Something exists and works, and could be better or simpler |

## Bug

1. **Description**: what goes wrong, for whom and when, in a few sentences.
2. **Steps to reproduce**, when it can be reproduced: numbered steps, with a snippet of code if possible. The snippet runs as is in a fresh image, needs nothing from the current work and is as small as possible. Say so when running it freezes, closes or damages the image. If you cannot reproduce it, say so and give what you know.
3. **Expected and current behavior**: the two side by side, for the steps above.
4. **Screenshot**, if it is a UI problem and one can be taken.
5. **Versions**: OS, Pharo and VM.
6. **Additional context**, optional: suspected cause, possible fix, workaround, links.

## Feature request

1. **Description**: what is wanted.
2. **Problem it solves**: what cannot be done today, or is painful.
3. **Alternatives**, if there are some: other solutions, and why they are not enough.
4. **Additional context**, optional.

## Enhancement or cleanup

1. **Description**: what exists today and what to change, naming the classes and methods.
2. **Expected improvement**: what gets better, with numbers when it is about speed or memory.
3. **Versions**: OS, Pharo and VM.
4. **Additional context**, optional.

## Getting the versions

Take them from the image where the problem was seen, never from memory:

```smalltalk
{ OSPlatform current name. OSPlatform current version. SystemVersion current. Smalltalk vm version }
```

On macOS, `OSPlatform` answers 1000 as version: use `sw_vers -productVersion` and `uname -m`.

## Templates of the repository

If the repository has templates in `.github/ISSUE_TEMPLATE/`, use the one of the kind: keep its headings, title form and label, and put the information above under the matching ones. Add a heading for what the template misses. Leave out its instructions and the headings with nothing to say.

## Writing

- The title names the problem or the wish, not the cause: "Evaluating a block freezes the image after a become".
- Start with what a user sees. Internals go in the additional context.
- Be concise: short sentences, simple words, no text that repeats another section. Explain at more length only when the issue is complex to understand.
- Separate what was checked from what is supposed: "Suspected cause", "not checked".
- Do not mention local files, branches or image names that the reader cannot open, nor private information.
- Never write that the issue was opened, written or found with Claude or another agent: no "Generated with Claude Code", no attribution line, no mention in the text.
