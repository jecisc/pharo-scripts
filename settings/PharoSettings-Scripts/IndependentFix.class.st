"
I represent a proposed change that the user reviews, commits and sends as a pull request alone, on its own branch of a local clone. Several fixes can touch the same packages of the same repository, so only one of them is loaded at a time per repository: `IndependentFix>>#show` checks out my branch and loads my code, and keeps the uncommitted code of the fix shown before.

My class side holds the fixes of the current review. `IndependentFixesPresenter` displays them.

## Life cycle

1. `IndependentFix class>>#inRepositoryNamed:branch:message:` creates me and adds me to the review. My branch exists already and has no commit of its own.
2. `IndependentFix>>#show` makes the image ready to write or correct my code.
3. The user commits from `IndependentFixesPresenter`, and my state becomes `committed`.
4. The user opens my pull request from `IndependentFixesPresenter`, which pushes my branch and adds my pictures, and my state becomes `pull request open`.
5. `IndependentFix class>>#reset` ends the review.

## Implementation Notes

- My uncommitted code lives in the image only. It is lost if the image is not saved, and if the branch is changed with Iceberg instead of `IndependentFix>>#show`.
- I keep the packages that my change modifies or adds. A change that removes a whole package is not kept.
- `gh`, the command line tool of GitHub, sends my pictures. It must be installed and logged in.

## Variables

### Instance variables

- **repository** (`IceRepository`): the local clone to commit to.
- **branchName** (`String`): the name of my branch in this clone.
- **message** (`String`): the suggested commit message. Its first line is the subject.
- **pullRequestTitle** (`String`): the suggested title of my pull request. Nil when it is the subject of the commit.
- **pullRequestDescription** (`String`): the suggested description of my pull request. Nil when it is the rest of the commit message.
- **pictures** (`Collection of FileReference`): the pictures that my description shows, all in the same directory. The description names them with a line such as `![After](./after.png)`. Empty when it shows none.
- **pullRequestUrl** (`String`): the address of my pull request. Nil until it is opened from the review.
- **startCommit** (`IceGitCommit`): the commit of my branch when the review started. My branch has been committed to when it left it.
- **keptSnapshots** (`Dictionary of String to MCSnapshot`): the code of my modified packages, by package name, as it was when I was last shown or hidden.
- **isLoaded** (`Boolean`): whether `IndependentFix>>#show` loaded my code, as long as the branch did not change since.

### Class instance variables

- **fixes** (`OrderedCollection of IndependentFix`): the fixes of the current review.
"
Class {
	#name : 'IndependentFix',
	#superclass : 'Object',
	#instVars : [
		'repository',
		'branchName',
		'message',
		'startCommit',
		'keptSnapshots',
		'isLoaded',
		'pullRequestTitle',
		'pullRequestDescription',
		'pullRequestUrl',
		'pictures'
	],
	#classInstVars : [
		'fixes'
	],
	#category : 'PharoSettings-Scripts-FixesReview',
	#package : 'PharoSettings-Scripts',
	#tag : 'FixesReview'
}

{ #category : 'accessing' }
IndependentFix class >> fixes [

	^ fixes ifNil: [ fixes := OrderedCollection new ]
]

{ #category : 'instance creation' }
IndependentFix class >> inRepositoryNamed: aRepositoryName branch: aBranchName message: aString [
	"Add a fix to the review. The branch must exist in the clone and have no commit of its own yet."

	| repository fix |
	repository := IceRepository registry detect: [ :aRepository | aRepository name = aRepositoryName ].
	fix := self new
		       setRepository: repository branchName: aBranchName message: aString;
		       yourself.
	self fixes add: fix.
	^ fix
]

{ #category : 'class initialization' }
IndependentFix class >> reset [
	"Forget the fixes. Hide the shown ones first to get the start code of their repositories back."

	fixes := nil
]

{ #category : 'actions' }
IndependentFix >> addPicturesToPullRequest [
	"GitHub takes a picture only for a pull request that exists, and only from its command line tool. This tool writes the address of each picture in place of its name in the description. The user can have removed some from the description."

	| shownPictures directory descriptionFile command result |
	shownPictures := pictures select: [ :picture | pullRequestDescription includesSubstring: picture basename ].
	shownPictures ifEmpty: [ ^ self ].
	directory := shownPictures first parent.
	descriptionFile := directory / 'pull-request-description.md'.
	command := String streamContents: [ :stream |
		           stream << 'cd "' << directory fullName << '" && gh pr edit ' << pullRequestUrl << ' --body-file ' << descriptionFile basename.
		           shownPictures do: [ :picture | stream << ' --attach "./' << picture basename << '"' ].
		           stream << ' 2>&1 && echo sent' ].
	descriptionFile
		ensureDelete;
		writeStreamDo: [ :stream | stream << pullRequestDescription withUnixLineEndings ].
	result := [ LibC resultOfCommand: command ] ensure: [ descriptionFile ensureDelete ].
	(result trimRight endsWith: 'sent') ifFalse: [ self error: result ]
]

{ #category : 'accessing' }
IndependentFix >> branch [

	^ repository branchNamed: branchName
]

{ #category : 'accessing' }
IndependentFix >> branchName [

	^ branchName
]

{ #category : 'testing' }
IndependentFix >> canOpenPullRequest [

	^ self hasPullRequest not and: [ self isCommitted ]
]

{ #category : 'private' }
IndependentFix >> checkout: aCommitish [
	"Iceberg updates only the packages that are already loaded, so the packages that a fix adds are loaded and removed here."

	| workingCopy commitPackageNames |
	workingCopy := repository workingCopy.
	commitPackageNames := aCommitish packageNames.
	aCommitish checkout.
	(workingCopy packageNames copyWithoutAll: commitPackageNames) do: [ :name |
		workingCopy basicRemovePackage: (workingCopy packageNamed: name).
		PackageOrganizer default packageNamed: name ifPresent: [ :package | package removeFromSystem ] ].
	workingCopy loadPackagesNamed: (commitPackageNames copyWithoutAll: startCommit packageNames) fromCommit: aCommitish commit
]

{ #category : 'testing' }
IndependentFix >> hasPullRequest [

	^ pullRequestUrl isNotNil
]

{ #category : 'actions' }
IndependentFix >> hide [
	"Keep my uncommitted changes, then load the code the repository had without me."

	self keepChanges.
	repository discardChanges.
	self checkout: startCommit.
	isLoaded := false
]

{ #category : 'initialization' }
IndependentFix >> initialize [

	super initialize.
	isLoaded := false.
	keptSnapshots := Dictionary new.
	pictures := #(  )
]

{ #category : 'private' }
IndependentFix >> installKeptSnapshots [
	"One loader for all the packages, because a class can have its superclass in another package of the fix."

	| workingCopy loader |
	workingCopy := repository workingCopy.
	loader := MCPackageLoader new.
	keptSnapshots keysAndValuesDo: [ :name :snapshot |
		PackageOrganizer default ensurePackage: name.
		(workingCopy includesPackageNamed: name) ifFalse: [ workingCopy addPackageNamed: name ].
		loader updatePackage: (MCPackage named: name) withSnapshot: snapshot ].
	loader load.
	keptSnapshots keysDo: [ :name | workingCopy forceCalculateOneDirtyPackage: (workingCopy packageNamed: name) ]
]

{ #category : 'testing' }
IndependentFix >> isCommitted [
	"A fix corrected after its commit is to review again."

	self branch commit id = startCommit id ifTrue: [ ^ false ].
	^ self isShown ifTrue: [ repository isModified not ] ifFalse: [ keptSnapshots isEmpty ]
]

{ #category : 'testing' }
IndependentFix >> isShown [
	"The branch is checked because it can be changed with Iceberg, which loads another code."

	^ isLoaded and: [ repository headDescription = branchName ]
]

{ #category : 'private' }
IndependentFix >> keepChanges [

	keptSnapshots := Dictionary new.
	repository modifiedPackages do: [ :package | keptSnapshots at: package name put: (MCPackage named: package name) snapshot ]
]

{ #category : 'accessing' }
IndependentFix >> message [

	^ message
]

{ #category : 'accessing' }
IndependentFix >> message: aString [

	message := aString
]

{ #category : 'actions' }
IndependentFix >> openPullRequest: aPullRequestDefinition [
	"Push my branch, then open the pull request on GitHub. Its text can have been corrected by the user, so I keep it first to propose it again if something fails."

	pullRequestTitle := aPullRequestDefinition title.
	pullRequestDescription := aPullRequestDefinition body.
	self branch pushTo: aPullRequestDefinition headRemote.
	pullRequestUrl := aPullRequestDefinition send at: 'html_url'
]

{ #category : 'accessing' }
IndependentFix >> pictures [

	^ pictures
]

{ #category : 'accessing' }
IndependentFix >> pictures: aCollection [

	pictures := aCollection
]

{ #category : 'accessing' }
IndependentFix >> pullRequestDescription [

	^ pullRequestDescription ifNil: [ (String cr join: message lines allButFirst) trim ]
]

{ #category : 'accessing' }
IndependentFix >> pullRequestDescription: aString [

	pullRequestDescription := aString
]

{ #category : 'accessing' }
IndependentFix >> pullRequestTitle [

	^ pullRequestTitle ifNil: [ self title ]
]

{ #category : 'accessing' }
IndependentFix >> pullRequestTitle: aString [

	pullRequestTitle := aString
]

{ #category : 'accessing' }
IndependentFix >> pullRequestUrl [

	^ pullRequestUrl
]

{ #category : 'accessing' }
IndependentFix >> remote [
	"The remote to push my branch to, unless the user chooses another one."

	^ self branch hasUpstream ifTrue: [ self branch upstream remote ] ifFalse: [ repository origin ]
]

{ #category : 'accessing' }
IndependentFix >> repository [

	^ repository
]

{ #category : 'initialization' }
IndependentFix >> setRepository: aRepository branchName: aBranchName message: aString [

	repository := aRepository.
	branchName := aBranchName.
	message := aString.
	startCommit := self branch commit
]

{ #category : 'actions' }
IndependentFix >> show [
	"Check out my branch and load my code. The code of the fix shown until now in the same repository is kept for later."

	self isShown ifTrue: [ ^ self keepChanges ].
	self class fixes do: [ :fix | (fix repository = repository and: [ fix isShown ]) ifTrue: [ fix hide ] ].
	repository isModified ifTrue: [ self error: repository name , ' has changes that belong to no fix. Commit or discard them first.' ].
	self checkout: self branch.
	self installKeptSnapshots.
	isLoaded := true
]

{ #category : 'accessing' }
IndependentFix >> state [

	self hasPullRequest ifTrue: [ ^ 'pull request open' ].
	self isCommitted ifTrue: [ ^ 'committed' ].
	^ self isShown ifTrue: [ 'checked out' ] ifFalse: [ 'to review' ]
]

{ #category : 'accessing' }
IndependentFix >> title [
	"The first line of my message is the subject of the commit."

	^ message lines first
]
