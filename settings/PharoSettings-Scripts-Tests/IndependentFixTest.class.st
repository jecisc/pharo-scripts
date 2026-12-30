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
IndependentFixTest >> commitFileOnAllBranches [
	"A file that the image does not know, in the commit that the two fixes start from."

	self writeFile: 'NOTES.md' contents: 'one'.
	self git: 'add NOTES.md'.
	self git: 'commit -m "Add notes"'.
	#( 'first-fix' 'second-fix' ) do: [ :name | self git: 'branch -f ' , name , ' HEAD' ]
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
IndependentFixTest >> git: aString [

	^ LibC resultOfCommand: 'git -C "' , folder fullName , '" ' , aString , ' 2>&1'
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
IndependentFixTest >> prepareTwoCommits [
	"The second commit changes a method of the first one and adds another."

	firstFix show.
	self mock
		compile: 'first ^ 1';
		compile: 'shared ^ 1'.
	firstFix addCommit: 'Second commit'.
	self mock
		compile: 'second ^ 2';
		compile: 'shared ^ 2'.
	firstFix keepChanges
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
IndependentFixTest >> testAddACommitAfterTheOthersAreMade [

	self commitFirstFix.
	self assert: firstFix isCommitted.
	firstFix addCommit: 'Second commit'.
	self mock compile: 'second ^ 2'.
	self assert: firstFix progress equals: '2/2'.
	self deny: firstFix isCommitted.
	self commit: firstFix message.
	self assert: firstFix isCommitted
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
IndependentFixTest >> testChangeRequestStopsTheNextCommit [

	self prepareTwoCommits.
	firstFix show.
	firstFix commitToReview changeRequest: 'Rename the method'.
	self commit: firstFix message.
	self assert: firstFix state equals: 'change requested'.
	self deny: firstFix isReadyForNextCommit.
	firstFix commits first changeRequest: nil.
	self assert: firstFix isReadyForNextCommit
]

{ #category : 'tests' }
IndependentFixTest >> testCommitsAreKeptWhenAnotherFixIsShown [

	self prepareTwoCommits.
	secondFix show.
	self deny: (self mock includesSelector: #first).
	firstFix show.
	self commit: firstFix message.
	secondFix show.
	self assert: firstFix progress equals: '2/2'.
	firstFix show.
	self assert: (self valueOf: #second) equals: 2.
	self assert: (self valueOf: #first) equals: 1
]

{ #category : 'tests' }
IndependentFixTest >> testCorrectAPreparedCommit [
	"The agent corrects the first commit, and the second one follows."

	self prepareTwoCommits.
	firstFix showCommit: firstFix commits first.
	self mock compile: 'first ^ 10'.
	firstFix showCommit: firstFix commits last.
	self assert: (self valueOf: #first) equals: 10.
	self assert: (self valueOf: #second) equals: 2.
	self assertEmpty: firstFix commits last conflicts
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
IndependentFixTest >> testFilesChangedByHandStayBetweenTheCommitsOfAFix [

	self commitFileOnAllBranches.
	IndependentFix reset.
	firstFix := self newFixOnBranch: 'first-fix'.
	firstFix show.
	self writeFile: 'NOTES.md' contents: 'two'.
	self prepareTwoCommits.
	firstFix show.
	self assert: firstFix progress equals: '1/2'.
	self commit: firstFix message.
	firstFix show.
	self assert: (self valueOf: #second) equals: 2.
	self assert: (folder / 'NOTES.md') contents equals: 'two'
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
IndependentFixTest >> testNextCommitCanRemoveAMethodOfThePreviousOne [

	firstFix show.
	self mock compile: 'first ^ 1'.
	firstFix addCommit: 'Remove it'.
	self mock removeSelector: #first.
	firstFix show.
	self assert: (self mock includesSelector: #first).
	self commit: firstFix message.
	firstFix show.
	self deny: (self mock includesSelector: #first).
	self assert: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testNextCommitIsShownAfterACommit [

	self prepareTwoCommits.
	firstFix show.
	self deny: firstFix isReadyForNextCommit.
	self commit: firstFix message.
	self assert: firstFix isReadyForNextCommit.
	self deny: firstFix isCommitted.
	firstFix show.
	self assert: firstFix progress equals: '2/2'.
	self assert: firstFix title equals: 'Second commit'.
	self assert: (self valueOf: #shared) equals: 2.
	self assert: repository isModified.
	self commit: firstFix message.
	self assert: firstFix isCommitted.
	self assert: firstFix progress equals: '2/2'.
	self deny: firstFix isReadyForNextCommit
]

{ #category : 'tests' }
IndependentFixTest >> testNextCommitKeepsTheCorrectionsOfTheUser [

	self prepareTwoCommits.
	firstFix show.
	self mock compile: 'first ^ 10'.
	self commit: firstFix message.
	firstFix show.
	self assert: (self valueOf: #first) equals: 10.
	self assert: (self valueOf: #second) equals: 2.
	self assertEmpty: firstFix commitToReview conflicts
]

{ #category : 'tests' }
IndependentFixTest >> testNextCommitTellsWhenItOverwritesACorrection [

	self prepareTwoCommits.
	firstFix show.
	self mock compile: 'shared ^ 10'.
	self commit: firstFix message.
	firstFix show.
	self assert: (self valueOf: #shared) equals: 2.
	self assert: firstFix commitToReview conflicts size equals: 1.
	self assert: (firstFix commitToReview conflicts anyOne includesSubstring: 'shared')
]

{ #category : 'tests' }
IndependentFixTest >> testNoPullRequestBeforeTheLastCommit [

	self prepareTwoCommits.
	firstFix show.
	self commit: firstFix message.
	self deny: firstFix canOpenPullRequest.
	firstFix show.
	self commit: firstFix message.
	self assert: firstFix canOpenPullRequest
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
IndependentFixTest >> testPartialCommitStaysOnTheSameCommit [

	self prepareTwoCommits.
	firstFix show.
	self commit: firstFix message.
	self mock compile: 'forgotten ^ 1'.
	self deny: firstFix isReadyForNextCommit.
	self assert: firstFix progress equals: '1/2'.
	self commit: 'The rest'.
	self assert: firstFix isReadyForNextCommit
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
IndependentFixTest >> testPullRequestOfSeveralCommitsListsThem [

	firstFix addCommit: 'Second commit'.
	self assert: firstFix pullRequestTitle equals: 'Fix the mock'.
	self assert: firstFix pullRequestDescription equals: (String cr join: #( '- Fix the mock' '- Second commit' ))
]

{ #category : 'tests' }
IndependentFixTest >> testPullRequestTextComesFromTheCommitMessage [

	firstFix message: (String cr join: #( 'Fix the mock' '' 'It was broken.' 'It works.' )).
	self assert: firstFix pullRequestTitle equals: 'Fix the mock'.
	self assert: firstFix pullRequestDescription equals: (String cr join: #( 'It was broken.' 'It works.' ))
]

{ #category : 'tests' }
IndependentFixTest >> testSecondCommitCanAddAPackage [

	firstFix show.
	self mock compile: 'first ^ 1'.
	firstFix addCommit: 'Add a package'.
	self createClassNamed: #IndependentFixAddedMock inPackage: self addedPackageName.
	firstFix show.
	self deny: (repository workingCopy includesPackageNamed: self addedPackageName).
	self deny: (PackageOrganizer default hasPackage: self addedPackageName).
	self commit: firstFix message.
	self assert: firstFix isReadyForNextCommit.
	firstFix show.
	self assert: (self class environment includesKey: #IndependentFixAddedMock).
	self commit: firstFix message.
	self assert: firstFix isCommitted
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
IndependentFixTest >> testShowAgainAFixThatRemovesAnExtension [

	self createClassNamed: #IndependentFixAddedMock inPackage: self addedPackageName.
	self mock compile: 'extension ^ 1' classified: '*' , self addedPackageName.
	self commit: 'Add an extension'.
	self git: 'branch -f first-fix HEAD'.
	IndependentFix reset.
	firstFix := self newFixOnBranch: 'first-fix'.
	firstFix show.
	self mock removeSelector: #extension.
	firstFix hide.
	self assert: (self mock includesSelector: #extension).
	self deny: repository isModified.
	firstFix show.
	self deny: (self mock includesSelector: #extension).
	self assert: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testShowIgnoresAPackageWronglyMarkedAsModified [

	firstFix show.
	self mock compile: 'first ^ 1'.
	firstFix hide.
	(repository workingCopy packageNamed: self packageName) beDirty: true.
	firstFix show.
	self assert: (self mock includesSelector: #first)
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
IndependentFixTest >> testShowLoadsOnlyTheFirstCommitToReview [

	self prepareTwoCommits.
	firstFix show.
	self assert: firstFix progress equals: '1/2'.
	self assert: firstFix title equals: 'Fix the mock'.
	self assert: (self valueOf: #shared) equals: 1.
	self deny: (self mock includesSelector: #second)
]

{ #category : 'tests' }
IndependentFixTest >> testShowRefusesChangesThatBelongToNoFix [

	self mock compile: 'unrelated ^ 1'.
	self should: [ firstFix show ] raise: Error.
	self assert: (self mock includesSelector: #unrelated)
]

{ #category : 'tests' }
IndependentFixTest >> testShowRefusesToLoseAFileOfTheClone [

	self commitFileOnAllBranches.
	IndependentFix reset.
	firstFix := self newFixOnBranch: 'first-fix'.
	secondFix := self newFixOnBranch: 'second-fix'.
	firstFix show.
	self mock compile: 'first ^ 1'.
	self writeFile: 'NOTES.md' contents: 'two'.
	self
		should: [ secondFix show ]
		raise: IndependentFixError
		whoseDescriptionIncludes: 'NOTES.md'
		description: 'The file is not named'.
	self assert: (folder / 'NOTES.md') contents equals: 'two'.
	self assert: firstFix isShown.
	self assert: (self mock includesSelector: #first).
	self git: 'add NOTES.md'.
	self should: [ secondFix show ] raise: IndependentFixError
]

{ #category : 'tests' }
IndependentFixTest >> testShowWithAnUnknownReferenceCommit [
	"As in a new image whose clone did not have the commit of its code."

	| unknownCommit |
	unknownCommit := IceUnknownCommit new
		                 repository: repository;
		                 id: repository headCommit id;
		                 yourself.
	repository workingCopy instVarNamed: 'referenceCommit' put: unknownCommit.
	firstFix show.
	self mock compile: 'first ^ 1'.
	firstFix hide.
	self deny: repository isModified
]

{ #category : 'tests' }
IndependentFixTest >> testUpdateBaseKeepsTheCodeOfOthers [
	"The other change is in the same package, so keeping whole packages would undo it."

	| base |
	self prepareTwoCommits.
	secondFix show.
	self mock compile: 'other ^ 3'.
	self commit: 'Change of somebody else'.
	base := secondFix branch commit.
	secondFix hide.
	firstFix updateBaseTo: base.
	firstFix show.
	self assert: (self valueOf: #other) equals: 3.
	self assert: (self valueOf: #first) equals: 1.
	self deny: firstFix isCommitted.
	self assert: firstFix progress equals: '1/2'.
	self commit: firstFix message.
	firstFix show.
	self assert: (self valueOf: #second) equals: 2.
	self assert: (self valueOf: #other) equals: 3
]

{ #category : 'tests' }
IndependentFixTest >> testUpdateBaseRefusesToLoseACommit [

	self commitFirstFix.
	self should: [ firstFix updateBaseTo: secondFix branch commit ] raise: IndependentFixError
]

{ #category : 'helpers' }
IndependentFixTest >> valueOf: aSelector [

	^ self mock new perform: aSelector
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

{ #category : 'helpers' }
IndependentFixTest >> writeFile: aName contents: aString [

	(folder / aName) asFileReference
		ensureDelete;
		writeStreamDo: [ :stream | stream << aString ]
]
