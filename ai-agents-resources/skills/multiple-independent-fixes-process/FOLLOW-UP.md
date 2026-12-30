# After the window is open

## Requested changes

The user asks in the chat, or with the button "Request a change". The next commit is not shown while a request is open. List the requests:

```smalltalk
IndependentFix fixes flatCollect: [ :fix | fix commits select: [ :commit | commit hasChangeRequest ] thenCollect: [ :commit | fix branchName -> commit title -> commit changeRequest ] ].
```

1. Show the commit with `fix showCommit:` and correct it. If it is made already, put the correction in the commit to review or in a new one, and tell the user.
2. Send `fix keepChanges`, then `commit changeRequest: nil`.
3. Send `fix showCommit: fix commits last`, which merges the next commits with the correction. Check the [conflicts](#conflicts) and run the tests.
4. Send `fix show` and save the image.

## Conflicts

When a commit changes a method or a file that was corrected before it, its own version wins, and the window names it. For each commit whose `conflicts` is not empty, check what it names, then send `conflicts removeAll`.

## The base branch moved

Without a commit made: `git fetch`, then `fix updateBaseTo: (fix repository remoteBranchNamed: 'origin/dev') commit` and `fix show`. Check the conflicts and run the tests. With commits made already it refuses: rebase with git.

## Another commit or fix

Add a fix before any commit is made on its branch: a commit is seen as made when the branch moves and nothing is left to commit.

## End of the review

Only when the user asks: check with `git log` what they committed, push each branch and open one pull request per fix. Ask which remote to use when the clone has several. Then `IndependentFix fixes do: [ :fix | fix isShown ifTrue: [ fix hide ] ]` and `IndependentFix reset` end the review, and the clones can go back to their first branch.
