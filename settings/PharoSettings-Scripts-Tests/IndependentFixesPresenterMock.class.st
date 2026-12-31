"
I keep the failure of a pull request instead of opening a window that waits for the user.

## Variables

### Instance variables

- **failure** (`String`): what the user would read. Nil when nothing failed.
"
Class {
	#name : 'IndependentFixesPresenterMock',
	#superclass : 'IndependentFixesPresenter',
	#instVars : [
		'failure'
	],
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'accessing' }
IndependentFixesPresenterMock >> failure [

	^ failure
]

{ #category : 'private' }
IndependentFixesPresenterMock >> informPullRequestFailure: aString [

	failure := aString
]
