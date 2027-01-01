---
name: pharo-project-cleaning
description: Clean a Pharo project against a fixed checklist (class comments, package comments, protocols, package tags, tests, nil and emptiness checks, code rules), with the Chanel code cleaner for the mechanical rules, then propose the commits. Use when the user asks to clean, tidy, polish or check the code quality of a whole project or package set, not one branch's changes.
---

# Pharo project cleaning

## Choosing the commits

- **Three commits, each for the whole project**: one for the class comments, one for the package comments, one for the moves of methods to other protocols. They change no code, so do not split them, however many changes they have.
- **The other checks**: one commit up to about 20 violations. Above, one commit per package or per group of related classes, so that each commit can be reviewed alone.

Plan the list of commits, then prepare them all, in order, as the commits of one fix on one branch (multiple-independent-fixes-process, section "Several commits in a fix"). The user reviews and commits them one after the other in the review window, which shows the progress, such as 4/6. Use a second branch only for changes that need a pull request of their own.

## Rules for working

- Work in the running image through the Pharo MCP. Edit with `method_compile` and `class_update`, not by hand in the Tonel files (see the project's AGENTS.md and pharo-image-sync).
- Never commit or open a PR without the user's explicit OK, in that message.
- Write every class comment with the pharo-class-comment skill, every package comment with the pharo-package-comment skill, and every commit message with the clear-commit-messages skill. Load the two comment skills only when a comment is missing or outdated.
- Format each method you change by hand with the Pharo formatter (`ast formattedCode`, line endings converted as the project's AGENTS.md says). Chanel formats the methods it rewrites. Never recompile a method only to reformat it: a change of whitespace or of the final period, or a move to another protocol, does not update its code.
- Work in batches, one prepared commit per batch: `fix addCommit: 'Subject'`, the changes of this batch only, its tests, `fix keepChanges`, then save the image. If a batch changed nothing, keep its empty commit for the next batch, with the new subject: `fix commits last message: 'Subject'`. Do not run a batch before adding its commit: `addCommit:` puts the code already written in the commit before. If the last batch changed nothing, remove its empty commit: `fix removeCommit: fix commits last`. Start the next batch without waiting: the user validates each commit in the window. If a batch needs a decision of the user, ask before preparing the ones that depend on it.
- **Run all the tests only once**, after the last batch, in the image of the review. This replaces the rules on tests of multiple-independent-fixes-process, and there is no run before the cleaning. If some fail, run only these again, with the fix hidden to know if they are old, then with `showCommit:` to find the commit to correct.
- The tests of a batch are the test classes of the classes whose code it changes, never a whole package. Batches of comments, protocols or tags have none.
- The CI checks the other versions of Pharo after the push. If it misses a version that the project supports, run the tests once in the oldest one it misses.
- When the user requests a change in a commit, correct this commit (section "Requested changes" of `FOLLOW-UP.md` in multiple-independent-fixes-process): the commits after it follow.

## Checklist

Work through these in order. Each one is a batch.

1. Class comments: write the missing ones and update the outdated ones with pharo-class-comment. `ChanelManualChecks` lists the missing ones, and the suspects: the comments with unknown names, without some of the variables, with variables that do not exist, or that several classes have. Read only the suspects against the code of their class, not the other comments. A suspect can be right, such as a comment that names an example. A comment is outdated when it contradicts the code, names a class, method or variable that no longer exists, or has a list of variables that misses one. Correct only what is outdated and keep the rest of the text: a comment that is right but in another style stays as it is.
2. Package comments: see [Package comments](#package-comments).
3. Protocols: Chanel, group `protocols`, then [Protocols](#protocols).
4. Package tags: see [Package tags](#package-tags).
5. The groups `expressions`, `tests`, `conditionals` and `initialization` (items 5 to 8), each with its commit: see [Run the groups](#run-the-groups). `expressions`: nil, emptiness, aliases, negations, messages on collections and on files.
6. `tests`: assertions and names of tests.
7. `conditionals`: conditionals, minimum and maximum.
8. `initialization`: `super` calls and `nil` in `initialize`, `setUp` and `tearDown`.
9. Dead code, unnecessary returns of self and unused variables: Chanel, group `deadCode`. When its report or `ChanelManualChecks` names variables, read [VARIABLES.md](VARIABLES.md).
10. Abstract methods: when `ChanelManualChecks` lists abstract methods, `isAbstract` methods or classes not marked abstract, read [ABSTRACT-METHODS.md](ABSTRACT-METHODS.md).
11. After the last batch: see [Improve Chanel and this skill](#improve-chanel-and-this-skill). It changes nothing in the project.

## Chanel

[Chanel](https://github.com/jecisc/Chanel) applies the mechanical rules. Your work is to check the changes that its report marks `CHECK`, and to do what it cannot do. Trust the other changes: read them only when a test fails.

### Prepare the image

Send the script `prepare-image` once in the image of the review, before the first fix is shown. It loads Chanel, then the project from the clone, points Iceberg to the clone and lists the manual checks:

```smalltalk
| script |
script := [ :name | OpalCompiler new source: (FileLocator home / 'Library/Preferences/pharo/ai-agents-resources/skills/pharo-project-cleaning/scripts' / (name , '.st')) contents withInternalLineEndings; evaluate ].
(script value: 'prepare-image') value: '/path/of/the/clone' value: 'src'
```

Chanel is a tool of the image: never add it to the baseline of the project. The script loads version 3.9.1 or later. Chanel works from Pharo 9 to 15. In another version, apply by hand the rules of `resources/doc/documentation.md` of Chanel.

Each line of the manual checks gives a check, its number of results and their names. Use it to plan the commits, then in the batches. A check without a line has no violation, except the outdated class comments: the ones that are wrong without naming anything unknown are not listed. After a change, list them again with `(ChanelManualChecks on: packages) contents`.

### Run the groups

With an empty commit added for the batch, send the script `run-groups` (`script` is the block above) with the names of the packages, the groups in order, and the oldest Pharo version that the project supports (its CI, its README or its baseline), so that Chanel avoids the messages this version does not have:

```smalltalk
packageNames := (PackageOrganizer default packages collect: [ :package | package name ]) select: [ :name | name beginsWith: 'MyProject' ].
(script value: 'run-groups') value: packageNames value: #( expressions tests conditionals initialization ) value: 11
```

It stops after the first group that changes something, because each group is one commit:

1. Give the commit the subject of this group (`fix commits last message:`), check the report and finish the batch.
2. Start again with the groups of the line `Groups left`, until it says `none`.

- Select the packages of the project only, and check their names: a prefix can match another project.
- Before Pharo 12, `PackageOrganizer` is `RPackageOrganizer`, in the scripts too.
- If the project also supports another Smalltalk, such as GemStone, ask the user before the groups `expressions`, `tests` and `conditionals`: the new messages can be missing there.
- To split a big batch, give fewer packages, but give all of them to the group `protocols`: an override follows its superclass, which must be clean too.
- The report writes a file with the old and new code of the changes to check, then the names of all the changed methods: read that file, not the diff.

### Check the report

When the report has a `CHECK` or a `FAILED`, or a test class was renamed, read [CHECKS.md](CHECKS.md): it says how to decide for each reason. The batch is ready when every `CHECK` has its decision and its tests pass.

## Package comments

Every package of the project has a comment, test packages included, except the baselines. Write the missing ones with the pharo-package-comment skill, which says where Pharo keeps them and what they hold.

## Protocols

The group `protocols` moves `initialize`, `reset`, the tests and the old protocol names, classifies the unclassified methods, and moves the overrides to the protocol of the method they override. Then do these with its report:

- **Classified methods**: the system guesses. Correct the protocols that do not fit, and give one to the methods still unclassified.
- **Methods already in a wrong protocol**: Chanel does not move them. `ChanelManualChecks` lists the methods beginning with `is` or `has` outside of `testing`: move the ones that answer a boolean without changing anything. It also lists the methods of `testing` that do not return a boolean: move them to the protocol of what they answer, often `accessing`. Then read the list of the methods by protocol, and move only the clear cases: a class-side method that answers a new instance goes to `instance creation`, and one there that creates nothing leaves it; another method that answers a boolean without changing anything goes to `testing`. An override follows the method it overrides instead. When the protocol is only debatable, or is one that the project chose for its domain, leave the method.
- **Overrides moved**: each line gives the overridden method, its protocol and the old protocols of its overrides. When the old protocol was the right one, such as `hasChanges [accessing] <- testing`, the superclass is wrong: correct its protocol and run the group again.
- **Overrides of methods outside of the packages** left in another protocol: they override a deprecated method: leave them, and name them in the report.
- **`initialization`**: when the overridden method is in `initialization` but the override only adds a setting of its own, without a call to `super`, put it back in its old protocol.

## Package tags

- Every class belongs to a tag of its package, never to the package root.
- Reuse an existing tag when one fits. Baselines are alone in their package and are exempt. Manifests stay in the tag `Manifest` that Pharo gives them.

## Improve Chanel and this skill

During the batches, note each time that:

- you applied the same mechanical change by hand several times: Chanel could do it;
- you put back a change of Chanel: a condition or a `CHECK` is missing in the cleaner;
- a `CHECK` was right every time: its condition is too wide, and costs reading for nothing;
- a script or a rule of this skill was wrong, slow, unclear or missing.

At the end, propose the improvements to the user. For each one, give the finding with an example of the project, how many times it occurred, and where to fix it:

- **Chanel**, when a rule on the AST or on the structure of the classes can decide without knowing the project. Look first in its documentation for a cleaner that does it already. Say which cases need a `CHECK`.
- **This skill**, when a judgement is needed. Prefer to correct or shorten a rule than to add one.
- **Nowhere**, when it occurred once and nothing says that it will occur in another project.

Change neither Chanel nor this skill before the user chooses. If there is nothing to improve, say it in one line.

## Report

For each check, say how many violations were found and fixed, what was left on purpose (with the reason), and which checks had no violations. For Chanel, give the number of changes of each group and the changes you put back. Say what was not verified, such as the tests of a package that could not run, and name the versions of Pharo left to the CI.

List the class comments you updated, with what was outdated in each. Say how many comments you did not read, because nothing in them was unknown.

Some packages of the repository can be missing from the image, such as the ones for older versions of Pharo. Do not clean them. List them with the reason they do not load, and ask the user what to do with them.
