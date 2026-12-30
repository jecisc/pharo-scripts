---
name: multiple-independent-fixes-process
description: Prepare Pharo changes, one branch per fix and one or several commits per branch, then open a window in a Pharo image where the user reviews and commits them one by one. Use for any Pharo change the user reviews before committing: one change, a series of commits on one branch, or several unrelated fixes, in one or several repositories.
---

# Multiple independent fixes

The result is one Pharo image open on the user's screen, holding every fix, with the window `IndependentFixesPresenter` listing them. For each fix there is an empty branch in the user's local clone and its prepared commits with their messages, set in the window. The user reviews, corrects and commits each fix from that window. You never commit, push or open a pull request in this process, unless the user asks for it in their message.

## The tool

The classes of the user's settings (`~/Library/Preferences/pharo/settings`, package `PharoSettings-Scripts`, tag `FixesReview`), loaded in every new image:

- `IndependentFix`: a fix, with its repository, branch, commits and notes. `show` checks out its branch in the clone and loads only the code of its first commit not made yet. The uncommitted code of the fix shown before in the same repository is kept in the image. `hide` gives the start code back.
- `IndependentFixCommit`: a prepared commit of a fix, with its message, its code and the change that the user requests in it.
- `IndependentFixesPresenter`: the review window. It shows the progress of each fix (4/6), its state and its notes. When the user makes a commit, the next one of the fix opens by itself, unless a change is requested. `IndependentFixesPresenter open` opens it. It is also in the scripts of the image.

Read their class comments before using them. An image can have an old version of them, even a new image: see [Check the review classes](#check-the-review-classes).

## 1. Set the list

Write the list of the fixes: for each, the problem, the repository and a branch name. Show it to the user as tasks. Split a change that does two things: into two fixes when each can have its own pull request, into two commits of one fix when they go together. If a fix needs another one to work, they are not independent: make them commits of one fix, or say which must be merged first in the notes of the fix.

Check each problem before fixing it: reproduce it, or read the code that causes it. Say which problems do not exist or are fixed already, and drop them.

## 2. Prepare the clones

The branches are made in the user's clones, usually under `~/Library/Preferences/pharo/GitRepositories/<owner>/<project>`. For each repository:

1. Run `git status --short --branch`. If there are uncommitted changes, or another image works in this clone, stop and ask the user.
2. Note the current branch, to tell the user at the end.
3. Run `git fetch origin`, find the branch that pull requests target (often `dev` or `development`, not always the default one), and create each branch from it: `git branch --no-track <branch> origin/<base>`.

Name the branches after the change, such as `fix-link-adapter`.

## 3. Prepare the image

Create one image for the review, not disposable, with `display: interactive`, and from a template that has the projects loaded when there is one. The user will commit from it, so it must hold nothing else in these repositories.

### Check the review classes

Do it before you create the first fix, also in an image made today, because it can be the copy of an older one. Call `repository_change_list` on the repository `pharo` located at `~/Library/Preferences/pharo`:

- No uncommitted changes: the classes are the current ones. Go on.
- The image refers to another commit than HEAD: the classes can be old. Run `repository_reload` on this repository, then call `repository_change_list` again: it must report no difference.
- The image refers to HEAD but some packages differ: they are changes made in this image or in the files. Ask the user.

In an image that you did not just create, the reload can destroy work. Check these two things first, and ask the user if one is not empty: `repository modifiedPackages` of this repository in Iceberg, which are the changes made in the image, and `IndependentFix fixes`, because the fixes made with an older version of the classes do not work anymore.

### Point to the clones

In Iceberg, each repository must point to the user's clone, not to a copy in `pharo-local/iceberg`. Change it with `repository location: aFileReference`, or register the clone if it is missing. Then check out the base in Iceberg, so that the image holds the code that the branches start from. `repository_change_list` must report no difference before you go on: `show` refuses a repository with changes that belong to no fix.

## 4. Write each fix

```smalltalk
fix := IndependentFix inRepositoryNamed: 'Bloc' branch: 'fix-pull-in-scaled-parent' message: 'Fix BlPullHandler when the parent is scaled'.
fix show
```

When several repositories have the same name, the one that has the branch is taken. Add a fix before any commit on its branch: a commit is made once the branch moves and nothing is left to commit. Then, with the fix shown:

1. Write a test that fails because of the problem, and run it. If a test makes no sense, say why in the report.
2. Fix the code in the image, with the pharo-coding rules and those of the project. Format the methods you change. Update the class comments.
3. Run the tests of the project. Compare a failure with the same test without the fix (`fix hide`) before calling it old.
4. If the fix adds a package, add it to the repository (`fix repository workingCopy addPackageNamed:`) and to the baseline.
5. Load the clear-commit-messages skill. Write the commit message and set it with `message:` on the commit (`fix commits last message:`). Write the pull request description too, with its reproduction snippet when the fix is a bug or a missing feature, and set it with `fix pullRequestDescription:` (and `fix pullRequestTitle:` when the title is not the commit subject). Without it, the review window opens the pull request with the commit body, or with the list of the commit subjects, as its description.
6. Set the notes with `fix notes:` when the user must know something before acting: `fix notes: 'Do not open the pull request before pharo-spec/Spec#1900 is integrated.'`. The window only shows them: it blocks nothing.
7. Send `fix keepChanges` to keep the code, then save the image. Until the user commits, the code exists in the image only.

Fixes of different repositories can be loaded at the same time. Run the tests of each fix once with the others hidden, because the CI will not have them.

Use `show` to change the branch, never the checkout of Iceberg or git, which loses the uncommitted code. A fix that removes a whole package is done by hand: tell the user.

The fix also holds the files that the image cannot write: a README, a workflow, or the Tonel files of a package that the image cannot load, such as one for another version of Pharo. With the commit shown, change the files in the clone, stage them with `git add` (`git rm` to remove one), then send `fix keepChanges`. They follow the commit: `show` and `hide` put them in the clone and take them away, staged. The window names them and shows their changes. The commit made from Iceberg takes them, and a commit without Pharo code opens in a window of its own.

A changed file that is not staged, or that was staged while no fix was shown, makes `show` and `hide` refuse to change the branch, because the checkout would overwrite it. If it does not belong to the fix, commit or stash it first, with the agreement of the user.

### Several commits in a fix

The first commit is the one of `inRepositoryNamed:branch:message:`. When its code is written and tested, add the next one:

```smalltalk
fix addCommit: 'Clean the protocols'.
```

The code before it stays loaded, and what you write from now on belongs to the new commit. Repeat for each commit, in the order the user must make them. Run the tests at the end of each commit, because each one must work without the next ones.

- `fix commits` gives them all. `fix showCommit: (fix commits at: 2)` loads one of them, over the ones before it, to read or correct it. `fix keepChanges` keeps the correction. The next commits are merged with it when they are shown.
- `fix removeCommit: (fix commits at: 2)` forgets a prepared commit with its code and its files, such as one that changed nothing. The commits after it stay.
- `fix show` always comes back to the first commit not made: send it when all are ready.
- What the user corrects in a commit is kept in the next ones. When a next commit changes the same method, its own code wins, and the window names the method so that the user checks it (`commit conflicts`).

### Requested changes

The user can ask for a change in the chat, or with the button "Request a change" of the window. The next commit is not shown while a request is open. To handle the requests:

```smalltalk
IndependentFix fixes flatCollect: [ :fix | fix commits select: [ :commit | commit hasChangeRequest ] thenCollect: [ :commit | fix branchName -> commit title -> commit changeRequest ] ].
```

1. Show the commit with `fix showCommit:` and correct it. If it is made already, put the correction in the commit to review or in a new one, and tell the user.
2. Send `fix keepChanges`, then `commit changeRequest: nil`.
3. Load the last commit with `fix showCommit: fix commits last`, which merges the ones after the correction. For each commit whose `conflicts` is not empty, check the methods it names, then send it `conflicts removeAll`. Run the tests.
4. Send `fix show` and save the image.

### Follow the base branch

When the base branch moved and the fix has no commit made, `fix updateBaseTo: (fix repository remoteBranchNamed: 'origin/dev') commit` starts it again from there, after a `git fetch`. The changes are merged at the next `show`. Read the conflicts of its commits, then run the tests again. With commits made already, it refuses: rebase with git.

## 5. Check before showing

- Show each fix in turn, and each of its commits with `showCommit:`. The right branch is checked out, only the packages of the fix are modified (`fix repository modifiedPackages`) and the diff holds nothing else.
- `fix isCommitted` is false for all, and the clones are clean for `git status`.
- `fix show` was sent last to each fix, so that the review starts at its first commit (`fix progress` is 1/6).

Test committing only on copies of the clones, in a copy of the image made with `run-in-copy.sh` (skill pharo-recipes), which works while the image runs. Save the image before, and point the repositories of the copy to the copies of the clones first.

## 6. Open the review

Close the other windows you opened, open the window from the UI process, press its button for the first fix, and take a screenshot to check what the user sees. Then save the image.

```smalltalk
World defer: [ IndependentFixesPresenter new open; showSelectedFix ]
```

A headless image makes the windows tiny, so do this in an interactive one.

## Report

- The name of the image, and how to use the window: select a fix, press "Check out the branch and open the commit window", correct the code if needed, commit. The next commit of the fix opens by itself. "Request a change" stops there and leaves the request for you. Corrections are kept when another fix is shown.
- For each fix: the repository, the branch, the number of commits, and the problem in one sentence. The commit message and the pull request title and description are in the window: do not repeat them here.
- The branch each clone was on before, and that nothing is committed or pushed.
- What was not checked, and the problems that were dropped.

## After the review

Only when the user asks: check with `git log` what they committed, push each branch, and open one pull request per fix. Ask which remote to push to when the clone has several. When all is done, `IndependentFix fixes do: [ :fix | fix isShown ifTrue: [ fix hide ] ]` then `IndependentFix reset` end the review, and the clones can go back to their first branch.
