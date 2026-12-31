---
name: pharo-project-cleaning
description: Clean a Pharo project against a fixed checklist (class comments, package comments, protocols, package tags, tests, nil and emptiness checks, code rules), with the Chanel code cleaner for the mechanical rules, then propose the commits. Use when the user asks to clean, tidy, polish or check the code quality of a whole project or package set, not one branch's changes.
---

# Pharo project cleaning

## Choosing the commits

Count the violations of each check after you find them.

- **Few violations** (up to about 20 in the task): propose one commit for the whole check.
- **Many violations** (more than about 20): propose one commit per package, or per group of related classes, so each commit can be reviewed alone.
- **Class comments** are one commit for the whole project, however many classes they cover: each one only changes a comment, so they are reviewed together.
- **Package comments** are one commit for the whole project too, for the same reason.

Plan the list of commits, then prepare them all, in order, as the commits of one fix on one branch (multiple-independent-fixes-process, section "Several commits in a fix"). The user reviews and commits them one after the other in the review window, which shows the progress, such as 4/6. Use a second branch only for changes that need a pull request of their own.

## Rules for working

- Work in the running image through the Pharo MCP. Edit with `method_compile` and `class_update`, not by hand in the Tonel files (see the project's AGENTS.md and pharo-image-sync).
- Never commit or open a PR without the user's explicit OK, in that message.
- Write every class comment with the pharo-class-comment skill, every package comment with the pharo-package-comment skill, and every commit message with the clear-commit-messages skill. Load the two comment skills only when a comment is missing or outdated.
- Format each method you change by hand with the Pharo formatter (`ast formattedCode`, line endings converted as the project's AGENTS.md says). Chanel formats the methods it rewrites. Do not reformat a method whose code did not update. A change of whitespace or of the final period alone is a reformat, not a code update: never recompile a method only for that. Moving a method to another protocol does not update its code either.
- Work in batches, one prepared commit per batch: `fix addCommit: 'Subject'`, the changes of this batch only, the tests of the classes it changes, `fix keepChanges`, then save the image. If a batch changed nothing, keep its empty commit for the next batch, with the new subject: `fix commits last message: 'Subject'`. Do not run a batch before adding its commit: `addCommit:` puts the code already written in the commit before. If the last batch changed nothing, remove its empty commit: `fix removeCommit: fix commits last`. Start the next batch without waiting: the user validates each commit in the window. If a batch needs a decision of the user, ask before preparing the ones that depend on it.
- Run all the tests once, after the last batch, and only in the image of the review: the CI of the project checks the other versions of Pharo after the push. If the project has no CI, or if its CI misses a version that the project supports, run the tests once, after the last batch, in the oldest version that the CI does not check.
- When the user requests a change in a commit, correct this commit (section "Requested changes" of `FOLLOW-UP.md` in multiple-independent-fixes-process): the commits after it follow.

## Checklist

Work through these in order. Each one is a batch.

1. Class comments: write the missing ones and update the outdated ones with pharo-class-comment. `ChanelManualChecks` lists the missing ones, and the suspects: the comments with unknown names, without some of the variables, or that several classes have. Read only the suspects against the code of their class, not the other comments. A suspect can be right, such as a comment that names an example. A comment is outdated when it contradicts the code, names a class, method or variable that no longer exists, or has a list of variables that misses one. Correct only what is outdated and keep the rest of the text: a comment that is right but in another style stays as it is.
2. Package comments: see [Package comments](#package-comments).
3. Protocols: Chanel, group `protocols`, then [Protocols](#protocols).
4. Package tags: see [Package tags](#package-tags).
5. The groups `expressions`, `tests`, `conditionals` and `initialization` (items 5 to 8), each with its commit: see [Run several groups](#run-several-groups). `expressions`: nil, emptiness, aliases, negations, messages on collections and on files.
6. `tests`: assertions and names of tests.
7. `conditionals`: conditionals, minimum and maximum.
8. `initialization`: `super` calls and `nil` in `initialize`, `setUp` and `tearDown`.
9. Dead code, unnecessary returns of self and unused variables: Chanel, group `deadCode`, then [Unused variables](#unused-variables).
10. Abstract methods: see [Abstract methods](#abstract-methods).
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

Chanel is a tool of the image: never add it to the baseline of the project. The script loads version 3.6 or later. Chanel works from Pharo 9 to 15. In another version, apply by hand the rules of `resources/doc/documentation.md` of Chanel.

Each line of the manual checks gives a check, its number of results and their names. Use it to plan the commits, then in these batches: class comments, package comments, protocols, package tags, unused variables and abstract methods. A check without a line has no violation, except the outdated class comments: the ones that are wrong without naming anything unknown are not listed. After a change, list them again with `(ChanelManualChecks on: packages) contents`.

### Run a group

Find the oldest Pharo version the project supports (its CI, its README or its baseline): Chanel then avoids the messages this version does not have. With the commit of the batch added, run one group:

```smalltalk
| packages |
packages := (PackageOrganizer default packages select: [ :package | package name beginsWith: 'MyProject' ]) asArray.
(Chanel perfume: packages group: #protocols forPharo: 11) contents
```

- Select the packages of the project only, and check their names: a prefix can match another project.
- Before Pharo 12, `PackageOrganizer` is `RPackageOrganizer`.
- If the project also supports another Smalltalk, such as GemStone, ask the user before the groups `expressions`, `tests` and `conditionals`: the new messages can be missing there.
- Run the groups in the order of the checklist, because some prepare the next ones.
- To split a big batch, give fewer packages. The group `protocols` always takes all of them, because an override follows only a method of the packages it was given.
- The report gives the number of changes of each cleaner. It writes the old and new code of the changes to check in a file: read that file, not the diff.

### Run several groups

The script `run-groups` runs groups one after the other and stops after the first one that changes something, because each group is one commit:

```smalltalk
(script value: 'run-groups') value: (packages collect: [ :package | package name ]) value: #( expressions tests conditionals initialization ) value: 11
```

1. Add an empty commit, then run the script.
2. If a group changed something, give the commit the subject of this group (`fix commits last message:`), check the report and finish the batch.
3. Start again with the groups of the line `Groups left`, until it says `none`.

### Check the report

A line `FAILED` names a cleaner that raised an error. The other cleaners ran. Its changes before the error are in the image: check them, finish its work by hand, and propose the bug as an improvement of Chanel.

Every `CHECK` ends in one decision: keep the change, or put the old code back with `method_compile` in its old protocol. Give the reason of each one you put back in the report.

When you put code back, protect the method with a pragma, so that the next cleaning keeps it. Name only the cleaner of the change, because `<ignoreChanel>` stops all of them:

```smalltalk
testUnreadTemporary

	<ignoreChanelCleaners: #( ChanelUnreadTemporaryCleaner )>
	| temporary |
	temporary := 1
```

This pragma protects neither a variable (see [Unused variables](#unused-variables)) nor the name of a test class.

| Reason in the report | What to look at |
|---|---|
| does not understand the new message | Find what the receiver can be. If it can be an instance of a class listed at the end of the report, the change breaks the code. Put it back, or add the missing method to the class if the user agrees. |
| the collection can contain nil | Put it back only when the collection can contain `nil` and the block can return true for it. |
| can receive Float nan | Put it back only when the numbers can be `Float nan`, such as the result of a computation on data. |
| the receiver was evaluated twice | Put it back when the receiver changes something, such as `stream next`. |
| the values can be something else than numbers | Find what the values can be. Put it back for strings, points, or objects that do not understand `min:` and `max:`. |
| a value was evaluated twice | Put it back when the value changes something, such as `stream next`. |
| the super call can be missing on purpose | Look for a comment or a superclass whose method must not run. |
| #initialize can be a reset, or nil can replace a value of the superclass | Look for senders of `initialize` other than `new`, and for a value set by `initialize` in the superclasses. For a reset, propose a method `reset`. |
| the temporary can be there on purpose in a test | Read the test: the flaw can be its subject. |
| the message left from the assignment can be without effect | Keep the change. Remove the message too when it only reads something, such as `self name size`. |
| the node can be a tag, or its evaluation can have an effect | A literal used as a tag becomes a pragma or `flag:`. Reading a slot or building an array with sends can have an effect. |
| the removed method has a comment | Put it back when the comment says something the superclass or the trait does not. |
| the old protocol can fit better than the one of the other project | Put it back when the project has its similar methods in the old protocol. A `defaultName` that goes from `accessing` to `defaults` is right. |
| the removed variable can be needed by another project or by saved objects | See [Unused variables](#unused-variables). |

A renamed test class: look for its old name in strings and in the files of the repository, such as the CI.

The batch is ready when every `CHECK` has its decision and the tests of the changed classes pass.

## Package comments

Every package of the project has a comment, test packages included, except the baselines (`BaselineOf*`): ignore them when `ChanelManualChecks` lists them. Write the missing ones with the pharo-package-comment skill, which says where Pharo keeps them and what they hold.

## Protocols

The group `protocols` moves `initialize`, `reset`, the tests and the old protocol names, classifies the unclassified methods, and moves the overrides of methods of the project. Then do these with its report:

- **Classified methods**: the system guesses. Correct the protocols that do not fit, and give one to the methods still unclassified.
- **Methods already in a wrong protocol**: Chanel does not move them. `ChanelManualChecks` lists the methods beginning with `is` or `has` outside of `testing`: move the ones that answer a boolean without changing anything. It also lists the methods of `testing` that do not return a boolean: move them to the protocol of what they answer, often `accessing`. Then read the list of the methods by protocol, and move only the clear cases: a class-side method that answers a new instance goes to `instance creation`, and one there that creates nothing leaves it; another method that answers a boolean without changing anything goes to `testing`; a helper of a test class goes from `tests` to `helpers`. An override follows the method it overrides instead. When the protocol is only debatable, or is one that the project chose for its domain, leave the method.
- **Overrides moved**: each line gives the overridden method, its protocol and the old protocols of its overrides. When the old protocol was the right one, such as `hasChanges [accessing] <- testing`, the superclass is wrong: correct its protocol and run the group again.
- **Overrides of methods outside of the packages**: Chanel moves them too. The ones left in another protocol override a deprecated method: leave them, and name them in the report.
- **`initialization`**: when the overridden method is in `initialization` but the override only adds a setting of its own, without a call to `super`, put it back in its old protocol.

## Package tags

- Every class belongs to a tag of its package, never to the package root.
- Reuse an existing tag when one fits. Baselines are alone in their package and are exempt. Manifests stay in the tag `Manifest` that Pharo gives them.

## Unused variables

The group `deadCode` removes the instance, shared and class-instance variables that no method of the image uses. Do these with its report:

- **Variables removed**: search the name of each one in the image and in the files of the repository. Ask the user, in one question for all of them, whether saved objects (STON, Fuel) or a project that is not loaded need some of them.
- **Variables not removed because a literal has their name**: read the methods with this literal. Protect the variable if it is used by name, such as with `instVarNamed:` or a Famix pragma. Otherwise remove it.

When a variable is needed, a test fixture included, put it back in the class and protect it with a pragma, so that the next cleaning keeps it. The critiques of Pharo use the same pragmas:

```smalltalk
initialize

	<ignoreUnusedVariables: #( instanceVariable )>
	<ignoreUnusedClassVariables: #( SharedVariable )>
	super initialize
```

For a class-instance variable, put `ignoreUnusedVariables:` in a method of the class side.

Chanel does not remove a variable that only its own accessors use, but `ChanelManualChecks` lists the ones whose accessors have no sender. Propose to remove the variable with its accessors. Keep it when the accessors are public API.

## Abstract methods

Three checks on `subclassResponsibility`, on the instance side and the class side:

- **Not marked abstract**: a class has abstract methods, its own or inherited, and has subclasses or defines one of these methods itself, but `isAbstract` answers false. This is the default answer, even for a class that defines abstract methods.
- **Not implemented**: a class without subclasses inherits an abstract method, and is not marked abstract. Sending the method raises an error.
- **Not declared**: all the direct subclasses (two or more) implement a method that their superclass does not understand.

`ChanelManualChecks` lists them. Do not use `ReSubclassResponsibilityNotDefinedRule` and `ReMissingSubclassResponsibilityRule` for that: they only look at direct subclasses and ignore `isAbstract`.

Fixing a class that is not marked abstract:

- Check first that nothing creates instances of the class itself. If something does, the class is concrete and lacks implementations: treat it as "not implemented".
- Define `isAbstract` on the class side, in the protocol `testing`, as `^ self == MyClass`. Never `^ true`: the subclasses would inherit it and be abstract too. Compare the class, not its name, so that a rename keeps the method right. Correct in the same way the methods listed as always false: on the class side, `self class` is a metaclass.

Fixing a method that is not implemented:

- Decide first whether the class is concrete. If nothing creates instances of it, such as a class made for the users of a framework to subclass, it is abstract: mark it as above and implement nothing.
- Otherwise read the senders and the sibling implementations, then implement the method with a real answer. Never add `^ nil` or an empty method only to silence the check.
- In a stub or a mock, a simple neutral value of the right type is a real answer.
- If the method makes no sense for the class, use `shouldNotImplement` when nothing can send it to an instance. If something can, the method may be declared too high in the hierarchy: ask the user.
- If most subclasses would give the same answer, a default in the superclass may be better than an abstract method: ask the user.

Fixing a method that is not declared:

- Declare it in the superclass with `self subclassResponsibility`, in the protocol of the implementations, with a comment saying what it answers. If all the implementations have the same code, move that code to the superclass and remove them instead.
- Declare it in the package of the implementations: when they are extension methods, the declaration is an extension of the same package, so that the superclass's package gets no new dependency.
- Leave it when the subclasses share the name by coincidence and nobody sends it without knowing the exact class.

Declaring a method can reveal a class that does not implement it or that is not marked abstract: run `ChanelManualChecks` again after the fixes.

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
