Class {
	#name : 'IndependentFixPullRequestPresenterTest',
	#superclass : 'TestCase',
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'helpers' }
IndependentFixPullRequestPresenterTest >> newPresenterForForkOwnedBy: aType [
	"Without its initialization, which asks GitHub for the branches."

	^ IndependentFixPullRequestPresenter basicNew
		  instVarNamed: #gitRepositoryInfo put: {
				  ('full_name' -> 'owner/fork').
				  ('owner' -> { ('type' -> aType) } asDictionary).
				  ('parent' -> { ('full_name' -> 'other/parent') } asDictionary) } asDictionary;
		  yourself
]

{ #category : 'tests' }
IndependentFixPullRequestPresenterTest >> testBaseIsTheForkOfAnOrganization [

	self assert: ((self newPresenterForForkOwnedBy: 'Organization') gitBase at: 'full_name') equals: 'owner/fork'
]

{ #category : 'tests' }
IndependentFixPullRequestPresenterTest >> testBaseIsTheParentOfThePersonalFork [

	self assert: ((self newPresenterForForkOwnedBy: 'User') gitBase at: 'full_name') equals: 'other/parent'
]
