Class {
	#name : 'IndependentFixesPresenterTest',
	#superclass : 'IndependentFixTest',
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'helpers' }
IndependentFixesPresenterTest >> rowsOf: aPresenter [
	"What the user reads in the table."

	^ aPresenter fixesTable items collect: [ :fix | aPresenter fixesTable columns collect: [ :column | column evaluation value: fix ] ]
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testChangeRequestIsShown [

	| presenter |
	presenter := IndependentFixesPresenter new.
	presenter requestChange: 'Rename the method'.
	self assert: firstFix commitToReview changeRequest equals: 'Rename the method'.
	self assert: (presenter notesText text asString includesSubstring: 'Rename the method').
	presenter requestChange: ' '.
	self deny: firstFix hasChangeRequest.
	self assertEmpty: presenter notesText text
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFirstFixIsSelected [

	| presenter |
	firstFix message: 'Fix the first mock'.
	presenter := IndependentFixesPresenter new.
	self assert: presenter messageText text asString equals: 'Fix the first mock'.
	self assert: presenter showButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFirstFixNotCommittedIsSelected [

	self commitFirstFix.
	secondFix message: 'Fix the second mock'.
	self assert: IndependentFixesPresenter new messageText text asString equals: 'Fix the second mock'
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testNotesAreShown [

	| presenter |
	firstFix notes: 'Do not open the pull request before another is integrated.'.
	presenter := IndependentFixesPresenter new.
	self assert: (presenter notesText text asString includesSubstring: 'before another is integrated').
	presenter fixesTable selectItem: secondFix.
	self assertEmpty: presenter notesText text
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testNothingToShowWithoutFix [

	| presenter |
	IndependentFix reset.
	presenter := IndependentFixesPresenter new.
	self deny: presenter showButton isEnabled.
	self deny: presenter pullRequestButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testProgressOfTheCommitsIsShown [

	| presenter |
	self prepareTwoCommits.
	firstFix show.
	self commit: firstFix message.
	presenter := IndependentFixesPresenter new.
	self assert: ((self rowsOf: presenter) first includes: '2/2').
	self assert: ((self rowsOf: presenter) second includes: '1/1').
	self assert: presenter messageText text asString equals: 'Second commit'
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testPullRequestNeedsACommit [

	| presenter |
	presenter := IndependentFixesPresenter new.
	self deny: presenter pullRequestButton isEnabled.
	self commitFirstFix.
	presenter refreshFixes.
	self assert: presenter pullRequestButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testRefreshAfterTheSelectedFixIsRemoved [

	| presenter |
	presenter := IndependentFixesPresenter new.
	presenter fixesTable selectItem: secondFix.
	IndependentFix fixes remove: secondFix.
	presenter refreshFixes.
	self assert: presenter fixesTable items size equals: 1.
	self assert: presenter fixesTable selectedItem equals: firstFix.
	IndependentFix fixes removeAll.
	presenter refreshFixes.
	self deny: presenter showButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testRefreshKeepsTheSelectedFix [

	| presenter |
	presenter := IndependentFixesPresenter new.
	presenter fixesTable selectItem: secondFix.
	IndependentFix fixes remove: firstFix.
	presenter refreshFixes.
	self assert: presenter fixesTable selectedItem equals: secondFix
]
