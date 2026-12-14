Class {
	#name : 'IndependentFixesPresenterTest',
	#superclass : 'IndependentFixTest',
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFirstFixIsSelected [

	| presenter |
	firstFix message: 'Fix the first mock'.
	presenter := IndependentFixesPresenter new.
	self assert: presenter messageText text asString equals: 'Fix the first mock'.
	self assert: presenter showButton isEnabled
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
IndependentFixesPresenterTest >> testPullRequestNeedsACommit [

	self deny: IndependentFixesPresenter new pullRequestButton isEnabled.
	self commitFirstFix.
	self assert: IndependentFixesPresenter new pullRequestButton isEnabled
]
