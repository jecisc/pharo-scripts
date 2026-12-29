---
name: multiple-independent-fixes-process
description: Work through a list of independent improvements or fixes in Pharo projects, one branch per fix, then open a window in a Pharo image where the user reviews and commits each one. Use for any Pharo change the user reviews before committing: one change or several unrelated ones, in one or several repositories.
---

# Multiple independent fixes

The result is one Pharo image open on the user's screen, holding every fix, with the window `IndependentFixesPresenter` listing them. For each fix there is an empty branch in the user's local clone and its commit message, set in the window. The user reviews, corrects and commits each fix from that window. You never commit, push or open a pull request in this process, unless the user asks for it in their message.

## The tool

Two classes of the user's settings (`~/Library/Preferences/pharo/settings`, package `PharoSettings-Scripts`, tag `FixesReview`), loaded in every new image:

- `IndependentFix`: a fix, with its repository, branch and commit message. `show` checks out its branch in the clone and loads its code only. The uncommitted code of the fix shown before in the same repository is kept in the image. `hide` gives the start code back.
- `IndependentFixesPresenter`: the review window. `IndependentFixesPresenter open` opens it. It is also in the scripts of the image.

Read their class comments before using them. An image made before these classes existed does not have them: run `repository_reload` on the repository `pharo` located at `~/Library/Preferences/pharo`. Check first that the image holds no change of its own in this repository, because the reload replaces them.

## 1. Set the list

Write the list of the fixes: for each, the problem, the repository and a branch name. Show it to the user as tasks. Split a change that does two things. If a fix needs another one to work, they are not independent: make one fix of them, or tell the user which must be merged first.

Check each problem before fixing it: reproduce it, or read the code that causes it. Say which problems do not exist or are fixed already, and drop them.

## 2. Prepare the clones

The branches are made in the user's clones, usually under `~/Library/Preferences/pharo/GitRepositories/<owner>/<project>`. For each repository:

1. Run `git status --short --branch`. If there are uncommitted changes, or another image works in this clone, stop and ask the user.
2. Note the current branch, to tell the user at the end.
3. Run `git fetch origin`, find the branch that pull requests target (often `dev` or `development`, not always the default one), and create each branch from it: `git branch --no-track <branch> origin/<base>`.

Name the branches after the change, such as `fix-link-adapter`.

## 3. Prepare the image

Create one image for the review, not disposable, with `display: interactive`, and from a template that has the projects loaded when there is one. The user will commit from it, so it must hold nothing else in these repositories.

In Iceberg, each repository must point to the user's clone, not to a copy in `pharo-local/iceberg`. Change it with `repository location: aFileReference`, or register the clone if it is missing. Then check out the base in Iceberg, so that the image holds the code that the branches start from. `repository_change_list` must report no difference before you go on: `show` refuses a repository with changes that belong to no fix.

## 4. Write each fix

```smalltalk
fix := IndependentFix inRepositoryNamed: 'Bloc' branch: 'fix-pull-in-scaled-parent' message: 'Fix BlPullHandler when the parent is scaled'.
fix show
```

Add a fix before any commit on its branch: it is `committed` once the branch moves. Then, with the fix shown:

1. Write a test that fails because of the problem, and run it. If a test makes no sense, say why in the report.
2. Fix the code in the image, with the pharo-coding rules and those of the project. Format the methods you change. Update the class comments.
3. Run the tests of the project. Compare a failure with the same test without the fix (`fix hide`) before calling it old.
4. If the fix adds a package, add it to the repository (`fix repository workingCopy addPackageNamed:`) and to the baseline.
5. Load the clear-commit-messages skill. Write the commit message and set it with `fix message:`. Write the pull request description too, with its reproduction snippet when the fix is a bug or a missing feature, and set it with `fix pullRequestDescription:` (and `fix pullRequestTitle:` when the title is not the commit subject). Without it, the review window opens the pull request with the commit body as its description.
6. Send `fix show` again to keep the code, then save the image. Until the user commits, the code exists in the image only.

Fixes of different repositories can be loaded at the same time. Run the tests of each fix once with the others hidden, because the CI will not have them.

Use `show` to change the branch, never the checkout of Iceberg or git, which loses the uncommitted code. The tool keeps Pharo code only. A fix that changes other files (a README, a workflow) or removes a whole package is done by hand: tell the user.

## 5. Check before showing

- Show each fix in turn. The right branch is checked out, only the packages of the fix are modified (`fix repository modifiedPackages`) and the diff holds nothing else.
- `fix isCommitted` is false for all, and the clones are clean for `git status`.

Test committing only on copies of the clones, in a disposable copy of the image. Point its repositories to the copies first.

## 6. Open the review

Close the other windows you opened, open the window from the UI process, press its button for the first fix, and take a screenshot to check what the user sees. Then save the image.

```smalltalk
World defer: [ IndependentFixesPresenter new open; showSelectedFix ]
```

A headless image makes the windows tiny, so do this in an interactive one.

## Report

- The name of the image, and how to use the window: select a fix, press "Check out the branch and open the commit window", correct the code if needed, commit. Corrections are kept when another fix is shown.
- For each fix: the repository, the branch, and the problem in one sentence. The commit message and the pull request title and description are in the window: do not repeat them here.
- The branch each clone was on before, and that nothing is committed or pushed.
- What was not checked, and the problems that were dropped.

## After the review

Only when the user asks: check with `git log` what they committed, push each branch, and open one pull request per fix. Ask which remote to push to when the clone has several. When all is done, `IndependentFix fixes do: [ :fix | fix isShown ifTrue: [ fix hide ] ]` then `IndependentFix reset` end the review, and the clones can go back to their first branch.
