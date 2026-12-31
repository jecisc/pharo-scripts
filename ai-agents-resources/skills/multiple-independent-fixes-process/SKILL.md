---
name: multiple-independent-fixes-process
description: Prepare Pharo changes, one branch per fix and one or several commits per branch, then open a window in a Pharo image where the user reviews and commits them one by one. Use for any Pharo change the user reviews before committing: one change, a series of commits on one branch, or several unrelated fixes, in one or several repositories.
---

# Multiple independent fixes

The result is one Pharo image open on the user's screen, with the window `IndependentFixesPresenter` listing the fixes. Each fix has an empty branch in the user's clone and its prepared commits, held in the image. The user reviews, corrects and commits them from the window. Never commit, push or open a pull request, unless the user asks for it in their message.

The tool is in the user's settings (`~/Library/Preferences/pharo`, package `PharoSettings-Scripts`), loaded in every new image. This page is enough to use it. Read the class comments only when something surprises you. For what comes after the window is open (a requested change, a conflict, a base branch that moved, the end of the review), read [FOLLOW-UP.md](FOLLOW-UP.md).

## 1. Set the list

Check each problem first: reproduce it, or read the code that causes it. Drop the ones that do not exist or are fixed already, and tell the user.

Make two fixes when each can have its own pull request, and two commits of one fix when one needs the other. If a fix must be merged after another one, say it in its notes.

## 2. Prepare the clones

In each clone of the user (`~/Library/Preferences/pharo/GitRepositories/<owner>/<project>`):

1. `git status --short --branch`. If there are uncommitted changes, or another image works in this clone, stop and ask the user. Note the branch for the report.
2. `git fetch origin`, find the branch that pull requests target (often `dev` or `development`), then `git branch --no-track <branch> origin/<base>`.

## 3. Prepare the image

Create one image for the review, not disposable, with `display: interactive`, from a template that has the projects when there is one.

Each repository must point to the user's clone (`repository location: aFileReference`), with the base checked out in Iceberg.

Then call `repository_change_list` on each of them, and on the repository `pharo` at `~/Library/Preferences/pharo`, whose review classes can be old even in a new image. All must report no difference. If the image refers to another commit than HEAD, run `repository_reload` and check again. If packages differ on the same commit, ask the user.

In an image that you did not just create, a reload can destroy work: ask the user first if the repository has `modifiedPackages`, or if `IndependentFix fixes` is not empty.

## 4. Write each fix

```smalltalk
fix := IndependentFix inRepositoryNamed: 'Bloc' branch: 'fix-pull-in-scaled-parent' message: 'Fix BlPullHandler when the parent is scaled'.
fix show
```

With the fix shown:

1. Write a test that fails because of the problem, then fix the code in the image. If a test makes no sense, say why in the report.
2. Run the tests of the project. Before calling a failure old, run the same test with `fix hide`.
3. Add a new package to the repository (`fix repository workingCopy addPackageNamed:`) and to the baseline.
4. Set the texts, written with the clear-commit-messages skill: `fix commits last message:`, `fix pullRequestDescription:`, and `fix pullRequestTitle:` when it is not the commit subject.
5. Set `fix notes:` when the user must know something before acting, such as a pull request to integrate first.
6. Send `fix keepChanges`, then save the image: until the user commits, the code exists only there.

Change the branch with `show` only. A checkout by Iceberg or git loses the uncommitted code. When fixes of several repositories are loaded together, run the tests of each one with the others hidden.

**Files that the image cannot write** (a README, a workflow, a package for another version of Pharo): with the commit shown, change them in the clone, stage them with `git add` or `git rm`, then send `fix keepChanges`. They follow the commit, and `show` and `hide` refuse to lose the ones that are not staged. If such a file does not belong to the fix, ask the user before you commit or stash it. The removal of a whole package is not kept: tell the user to do it by hand.

### Several commits in a fix

When a commit is written and tested, `fix addCommit: 'Clean the protocols'` starts the next one over it. Add them in the order the user must make them.

While you write a commit, run the tests of the classes it changes. Run all the tests once, on the last commit. If they fail, `showCommit:` finds the commit that breaks them. Then run all the tests on an earlier commit alone only when it can break without the next ones, such as one that removes, renames or moves something.

- `fix showCommit: (fix commits at: 2)` loads one of them to correct it, and `fix keepChanges` keeps the correction. The next ones are merged with it when they are shown.
- `fix removeCommit: aCommit` forgets one, such as one that changed nothing.

## 5. Check and open the review

- Show each fix, and each of its commits: `fix repository modifiedPackages` and the diff hold nothing else than this change.
- Send `fix show` last to each fix. `fix progress` is then `1/n`, and `fix isCommitted` is false.
- To test committing, use a copy of the image made with `run-in-copy.sh` (skill pharo-recipes), after a save. Point its repositories to copies of the clones first.

Close the other windows you opened, then open the window with its first fix, take a screenshot to check it, and save the image:

```smalltalk
World defer: [ IndependentFixesPresenter new open; showSelectedFix ]
```

## Report

- The name of the image. Each fix in one sentence, with its repository, its branch and its number of commits. The texts are in the window: do not repeat them.
- The branch each clone was on before, and that nothing is committed or pushed.
- What was not checked, and the problems you dropped.
