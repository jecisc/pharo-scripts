Class {
	#name : 'IndependentFixTest',
	#superclass : 'TestCase',
	#instVars : [
		'folder',
		'repository',
		'previousFixes',
		'firstFix',
		'secondFix'
	],
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'helpers' }
IndependentFixTest >> addedPackageName [

	^ 'IndependentFix-AddedMock'
]

{ #category : 'helpers' }
IndependentFixTest >> commit: aMessage [

	repository workingCopy commitChanges: repository workingCopyDiff withMessage: aMessage
]

{ #category : 'helpers' }
IndependentFixTest >> createClassNamed: aName inPackage: aPackageName [

	((Object << aName)
		 tag: 'Mock';
		 package: aPackageName) install.
	repository workingCopy addPackageNamed: aPackageName
]

{ #category : 'helpers' }
IndependentFixTest >> mock [

	^ self class environment at: #IndependentFixMock
]

{ #category : 'helpers' }
IndependentFixTest >> newFixOnBranch: aBranchName [

	^ IndependentFix inRepositoryNamed: self repositoryName branch: aBranchName message: 'Fix the mock'
]

{ #category : 'helpers' }
IndependentFixTest >> packageName [

	^ 'IndependentFix-Mock'
]

{ #category : 'helpers' }
IndependentFixTest >> repositoryName [

	^ 'IndependentFixTestRepository'
]

{ #category : 'running' }
IndependentFixTest >> setUp [
	"A git repository with one package, and two branches starting from its only commit."

	super setUp.
	previousFixes := IndependentFix fixes.
	IndependentFix reset.
	folder := (FileLocator temp / UUID new asString36) asFileReference.
	repository := IceRepositoryCreator new
		              location: folder;
		              subdirectory: 'src';
		              createNewRepositoryNamed: self repositoryName.
	repository register.
	self createClassNamed: #IndependentFixMock inPackage: self packageName.
	self commit: 'First commit'.
	#( 'first-fix' 'second-fix' ) do: [ :name | repository createBranch: name inCommit: repository headCommit ].
	firstFix := self newFixOnBranch: 'first-fix'.
	secondFix := self newFixOnBranch: 'second-fix'
]

{ #category : 'running' }
IndependentFixTest >> tearDown [

	repository ifNotNil: [ :aRepository | aRepository forget ].
	folder ifNotNil: [ :aFolder | aFolder ensureDeleteAll ].
	{
		self packageName.
		self addedPackageName } do: [ :name | PackageOrganizer default packageNamed: name ifPresent: [ :package | package removeFromSystem ] ].
	IndependentFix instVarNamed: 'fixes' put: previousFixes.
	super tearDown
]

{ #category : 'tests' }
IndependentFixTest >> testCorrectionAfterACommitIsToReview [

	firstFix show.
	self mock compile: 'first ^ 1'.
	self commit: firstFix message.
	self mock compile: 'first ^ 2'.
	self deny: firstFix isCommitted.
	firstFix hide.
	self deny: firstFix isCommitted
]

{ #category : 'tests' }
IndependentFixTest >> testFixThatAddsAPackage [

	firstFix show.
	self createClassNamed: #IndependentFixAddedMock inPackage: self addedPackageName.
	secondFix show.
	self deny: (PackageOrganizer default hasPackage: self addedPackageName).
	self deny: (repository workingCopy includesPackageNamed: self addedPackageName).
	firstFix show.
	self assert: (self class environment includesKey: #IndependentFixAddedMock).
	self commit: firstFix message.
	firstFix hide.
	self deny: (PackageOrganizer default hasPackage: self addedPackageName).
	firstFix show.
	self assert: (self class environment includesKey: #IndependentFixAddedMock).
	self deny: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testHideLoadsTheCodeWithoutTheFix [

	firstFix show.
	self mock compile: 'first ^ 1'.
	firstFix hide.
	self deny: firstFix isShown.
	self deny: (self mock includesSelector: #first).
	self deny: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testShowAfterACheckoutMadeWithIceberg [
	"The changes are lost by the checkout, so the fix comes back as it was the last time it was hidden or shown."

	firstFix show.
	self mock compile: 'first ^ 1'.
	firstFix show.
	repository discardChanges.
	secondFix branch checkout.
	self deny: firstFix isShown.
	firstFix show.
	self assert: repository headDescription equals: 'first-fix'.
	self assert: (self mock includesSelector: #first)
]

{ #category : 'tests' }
IndependentFixTest >> testShowAfterACommit [

	firstFix show.
	self mock compile: 'first ^ 1'.
	self deny: firstFix isCommitted.
	self commit: firstFix message.
	self assert: firstFix isCommitted.
	secondFix show.
	self assert: firstFix isCommitted.
	self deny: (self mock includesSelector: #first).
	self deny: repository isModified.
	firstFix show.
	self assert: (self mock includesSelector: #first).
	self deny: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testShowKeepsTheChangesOfTheOtherFix [

	firstFix show.
	self mock compile: 'first ^ 1'.
	secondFix show.
	self assert: repository headDescription equals: 'second-fix'.
	self deny: firstFix isShown.
	self deny: repository isModified.
	self deny: (self mock includesSelector: #first).
	firstFix show.
	self assert: repository headDescription equals: 'first-fix'.
	self assert: (self mock includesSelector: #first).
	self assert: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testShowRefusesChangesThatBelongToNoFix [

	self mock compile: 'unrelated ^ 1'.
	self should: [ firstFix show ] raise: Error.
	self assert: (self mock includesSelector: #unrelated)
]
