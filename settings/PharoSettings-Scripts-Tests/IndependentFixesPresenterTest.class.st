Class {
	#name : 'IndependentFixesPresenterTest',
	#superclass : 'TestCase',
	#instVars : [
		'previousFixes'
	],
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'running' }
IndependentFixesPresenterTest >> setUp [

	super setUp.
	previousFixes := IndependentFix fixes.
	IndependentFix reset
]

{ #category : 'running' }
IndependentFixesPresenterTest >> tearDown [

	IndependentFix instVarNamed: 'fixes' put: previousFixes.
	super tearDown
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFirstFixIsSelected [

	| presenter |
	IndependentFix fixes
		add: (IndependentFix new message: 'Fix the first mock');
		add: (IndependentFix new message: 'Fix the second mock').
	presenter := IndependentFixesPresenter new.
	self assert: presenter messageText text asString equals: 'Fix the first mock'.
	self assert: presenter showButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testNothingToShowWithoutFix [

	self deny: IndependentFixesPresenter new showButton isEnabled
]
