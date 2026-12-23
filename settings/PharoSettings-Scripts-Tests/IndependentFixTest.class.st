Class {
	#name : 'IndependentFixTest',
	#superclass : 'TestCase',
	#instVars : [
		'folder',
		'repository',
		'previousFixes',
		'firstFix',
		'secondFix',
		'remoteFolder'
	],
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'helpers' }
IndependentFixTest >> addRemote [
	"A bare repository on the disk, so that nothing goes out of the machine."

	remoteFolder := (FileLocator temp / UUID new asString36) asFileReference.
	(LGitRepository on: remoteFolder) initBare: true.
	repository addRemote: ((IceGitRemote url: 'file://' , remoteFolder fullName)
		 name: 'origin';
		 yourself)
]

{ #category : 'helpers' }
IndependentFixTest >> addedPackageName [

	^ 'IndependentFix-AddedMock'
]

{ #category : 'helpers' }
IndependentFixTest >> commit: aMessage [

	repository workingCopy commitChanges: repository workingCopyDiff withMessage: aMessage
]

{ #category : 'helpers' }
IndependentFixTest >> commitFirstFix [

	firstFix show.
	self mock compile: 'first ^ 1'.
	self commit: firstFix message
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
IndependentFixTest >> newPullRequestThatDoes: aBlock [

	^ IndependentFixPullRequestMock new
		  title: 'Corrected title';
		  body: 'Corrected description';
		  headRemote: repository origin;
		  sendBlock: aBlock;
		  yourself
]

{ #category : 'helpers' }
IndependentFixTest >> openPullRequestOfFirstFixWithDescription: aDescription [

	self addRemote.
	self commitFirstFix.
	firstFix openPullRequest: ((self newPullRequestThatDoes: [ { ('html_url' -> 'https://example.com/pull/1') } asDictionary ])
		 body: aDescription;
		 yourself)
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
	remoteFolder ifNotNil: [ :aFolder | aFolder ensureDeleteAll ].
	{
		self packageName.
		self addedPackageName } do: [ :name | PackageOrganizer default packageNamed: name ifPresent: [ :package | package removeFromSystem ] ].
	IndependentFix instVarNamed: 'fixes' put: previousFixes.
	super tearDown
]

{ #category : 'tests' }
IndependentFixTest >> testAddPicturesToPullRequest [
	"Only the pictures that the description names are sent, because the user can have removed some of them."

	self openPullRequestOfFirstFixWithDescription: (String cr join: #( 'It was cut.' '![After](./after.png)' )).
	firstFix pictures: {
		(folder / 'before.png').
		(folder / 'after.png') }.
	self withGitHubScript: 'echo "$@" > arguments.txt; cat "$5" > description.txt' do: [ firstFix addPicturesToPullRequest ].
	self assert: (folder / 'arguments.txt') contents trimRight equals: 'pr edit https://example.com/pull/1 --body-file pull-request-description.md --attach ./after.png'.
	self assert: (folder / 'description.txt') contents equals: (String lf join: #( 'It was cut.' '![After](./after.png)' ))
]

{ #category : 'tests' }
IndependentFixTest >> testAddPicturesToPullRequestTellsWhyItFails [

	self openPullRequestOfFirstFixWithDescription: '![After](./after.png)'.
	firstFix pictures: { (folder / 'after.png') }.
	self withGitHubScript: 'echo "You are not logged in" >&2; exit 1' do: [
		self
			should: [ firstFix addPicturesToPullRequest ]
			raise: Error
			whoseDescriptionIncludes: 'You are not logged in'
			description: 'The message of the tool is lost' ]
]

{ #category : 'tests' }
IndependentFixTest >> testAddPicturesToPullRequestWithoutPicture [

	self openPullRequestOfFirstFixWithDescription: 'It was cut.'.
	self withGitHubScript: 'exit 1' do: [ firstFix addPicturesToPullRequest ]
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
IndependentFixTest >> testOnlyACommittedFixCanHaveAPullRequest [

	self deny: firstFix canOpenPullRequest.
	self commitFirstFix.
	self assert: firstFix canOpenPullRequest.
	self deny: secondFix canOpenPullRequest
]

{ #category : 'tests' }
IndependentFixTest >> testOpenPullRequestPushesTheBranchOfTheFix [
	"Another fix is checked out, and its branch must not be pushed."

	self addRemote.
	self commitFirstFix.
	secondFix show.
	firstFix openPullRequest: (self newPullRequestThatDoes: [
		 self assert: (repository origin branches collect: [ :branch | branch shortname ] as: Array) equals: #( 'first-fix' ).
		 { ('html_url' -> 'https://example.com/pull/1') } asDictionary ]).
	self assert: firstFix pullRequestUrl equals: 'https://example.com/pull/1'.
	self deny: firstFix canOpenPullRequest
]

{ #category : 'tests' }
IndependentFixTest >> testPullRequestKeepsTheCorrectedTextWhenItFails [

	self addRemote.
	self commitFirstFix.
	self should: [ firstFix openPullRequest: (self newPullRequestThatDoes: [ IceError signal: 'Refused' ]) ] raise: IceError.
	self assert: firstFix pullRequestTitle equals: 'Corrected title'.
	self assert: firstFix pullRequestDescription equals: 'Corrected description'.
	self assert: firstFix canOpenPullRequest
]

{ #category : 'tests' }
IndependentFixTest >> testPullRequestTextComesFromTheCommitMessage [

	firstFix message: (String cr join: #( 'Fix the mock' '' 'It was broken.' 'It works.' )).
	self assert: firstFix pullRequestTitle equals: 'Fix the mock'.
	self assert: firstFix pullRequestDescription equals: (String cr join: #( 'It was broken.' 'It works.' ))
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

{ #category : 'helpers' }
IndependentFixTest >> withGitHubScript: aString do: aBlock [
	"Give the name of the command line tool of GitHub to a script, so that nothing goes out of the machine."

	| script |
	script := folder / 'gh'.
	script writeStreamDo: [ :stream |
		stream
			<< '#!/bin/sh';
			lf;
			<< aString;
			lf ].
	LibC runCommand: 'chmod +x "' , script fullName , '"'.
	OSEnvironment current setEnv: 'PATH' value: folder fullName , ':' , (OSEnvironment current at: 'PATH') during: aBlock
]
