"
I keep what I would show instead of opening windows that wait for the user. What I defer waits for `IndependentFixesPresenterMock>>#runDeferredBlocks`, so that the tests do not depend on the process of the interface.

## Variables

### Instance variables

- **failure** (`String`): what the user would read. Nil when nothing failed.
- **failureTitle** (`String`): the title of the window that shows the failure. Nil when nothing failed.
- **shownFix** (`IndependentFix`): the last fix whose commit window would open. Nil when there is none.
- **deferredBlocks** (`SharedQueue`): the blocks that wait to run.
"
Class {
	#name : 'IndependentFixesPresenterMock',
	#superclass : 'IndependentFixesPresenter',
	#instVars : [
		'failure',
		'failureTitle',
		'shownFix',
		'deferredBlocks'
	],
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'private' }
IndependentFixesPresenterMock >> defer: aBlock [

	deferredBlocks nextPut: aBlock
]

{ #category : 'accessing' }
IndependentFixesPresenterMock >> failure [

	^ failure
]

{ #category : 'accessing' }
IndependentFixesPresenterMock >> failureTitle [

	^ failureTitle
]

{ #category : 'private' }
IndependentFixesPresenterMock >> informFailure: aString titled: aTitle [

	failure := aString.
	failureTitle := aTitle
]

{ #category : 'initialization' }
IndependentFixesPresenterMock >> initialize [

	deferredBlocks := SharedQueue new.
	super initialize
]

{ #category : 'private' }
IndependentFixesPresenterMock >> openCommitWindowOn: aFix [

	shownFix := aFix
]

{ #category : 'actions' }
IndependentFixesPresenterMock >> runDeferredBlocks [

	[ deferredBlocks isEmpty ] whileFalse: [ deferredBlocks next value ]
]

{ #category : 'accessing' }
IndependentFixesPresenterMock >> shownFix [

	^ shownFix
]
