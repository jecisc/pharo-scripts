"
I am the window of Iceberg that writes a pull request, with a better choice of its base for an `IndependentFix`: the repository and the branch the fix comes from. I am opened by `IndependentFixesPresenter>>#newPullRequestPresenterFor:`.
"
Class {
	#name : 'IndependentFixPullRequestPresenter',
	#superclass : 'IceGitHubCreatePullRequestPresenter',
	#category : 'PharoSettings-Scripts-FixesReview',
	#package : 'PharoSettings-Scripts',
	#tag : 'FixesReview'
}

{ #category : 'private' }
IndependentFixPullRequestPresenter >> gitBase [
	"Iceberg answers the parent of any fork. An organization works in its own fork, such as pharo-vcs/libgit2-pharo-bindings: only the fork of a person is there to send changes to its parent."

	^ ((self gitRepositoryInfo at: 'owner') at: 'type') = 'Organization'
		  ifTrue: [ self gitRepositoryInfo ]
		  ifFalse: [ super gitBase ]
]

{ #category : 'accessing' }
IndependentFixPullRequestPresenter >> selectBaseBranchOf: aFix [
	"Keep the default branch of the repository when it is possible, or when the branches moved since the start of the fix."

	| names |
	names := aFix baseBranchNamesOf: self baseRemote.
	(names includes: baseBranchList selectedItem) ifTrue: [ ^ self ].
	names
		detect: [ :name | self baseBranchNames includes: name ]
		ifFound: [ :name | baseBranchList selectItem: name ]
]
