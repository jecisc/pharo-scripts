"
I represent a proposed change that the user reviews, commits and sends as a pull request alone, on its own branch of a local clone. I am made of one or several `IndependentFixCommit`, reviewed one after the other. Several fixes can touch the same packages of the same repository, so only one of them is loaded at a time per repository: `IndependentFix>>#show` checks out my branch and loads the code of my commit to review, and keeps the uncommitted code of the fix shown before.

My class side holds the fixes of the current review. `IndependentFixesPresenter` displays them.

## Life cycle

1. `IndependentFix class>>#inRepositoryNamed:branch:message:` creates me with my first commit and adds me to the review. My branch exists already and has no commit of its own.
2. `IndependentFix>>#show` makes the image ready to write the first commit, and `IndependentFix>>#addCommit:` to write each of the next ones.
3. `IndependentFix>>#show` comes back to the first commit that is not made. The user commits from `IndependentFixesPresenter`, which shows the next one, until my state becomes `committed`.
4. The user opens my pull request from `IndependentFixesPresenter`, which pushes my branch and adds my pictures, and my state becomes `pull request open`.
5. `IndependentFix class>>#reset` ends the review.

## Implementation Notes

- My uncommitted code lives in the image only. It is lost if the image is not saved, and if the branch is changed with Iceberg instead of `IndependentFix>>#show`.
- The checkout of Iceberg overwrites the files of the clone that are changed outside of the image, so I refuse it when there are some.
- Iceberg does not tell which commit the user made. The commits shown are made when my branch moved and nothing is left to commit. After a commit of a part of the changes, the same commit stays to review.
- I keep the packages that my change modifies or adds. A change that removes a whole package is not kept.
- `gh`, the command line tool of GitHub, sends my pictures. It must be installed and logged in. `git` must be installed too.

## Variables

### Instance variables

- **repository** (`IceRepository`): the local clone to commit to.
- **branchName** (`String`): the name of my branch in this clone.
- **commits** (`OrderedCollection of IndependentFixCommit`): my commits, in the order to make them.
- **shownCommits** (`Collection of IndependentFixCommit`): the commits whose code was loaded together the last time I was shown. The uncommitted code of the image belongs to the last one.
- **startCommit** (`IceGitCommit`): the commit that my branch starts from.
- **baseCommit** (`IceGitCommit`): the commit that my branch must leave for the shown commits to be made.
- **isLoaded** (`Boolean`): whether my code was loaded, as long as the branch did not change since.
- **notes** (`String`): what the user must know before acting on me, such as a pull request to integrate first. Empty when there is nothing to say.
- **pullRequestTitle** (`String`): the suggested title of my pull request. Nil when it is the subject of my first commit.
- **pullRequestDescription** (`String`): the suggested description of my pull request. Nil when it comes from the messages of my commits.
- **pullRequestUrl** (`String`): the address of my pull request. Nil until it is opened from the review.
- **pictures** (`Collection of FileReference`): the pictures that my description shows, all in the same directory. The description names them with a line such as `![After](./after.png)`. Empty when it shows none.

### Class instance variables

- **fixes** (`OrderedCollection of IndependentFix`): the fixes of the current review.
"
Class {
	#name : 'IndependentFix',
	#superclass : 'Object',
	#instVars : [
		'repository',
		'branchName',
		'commits',
		'shownCommits',
		'startCommit',
		'baseCommit',
		'isLoaded',
		'notes',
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
	"Add a fix with one commit to the review. The branch must exist in the clone and have no commit of its own yet. It also tells apart the repositories that have the same name."

	| repository fix |
	repository := IceRepository registry
		              detect: [ :aRepository | aRepository name = aRepositoryName and: [ aRepository isValid and: [ aRepository hasLocalBranchNamed: aBranchName ] ] ]
		              ifNone: [ IndependentFixError signal: 'No repository named ' , aRepositoryName , ' has a branch ' , aBranchName ].
	fix := self new
		       repository: repository;
		       branchName: aBranchName;
		       yourself.
	fix
		startCommit: fix branch commit;
		prepareCommit: aString.
	self fixes add: fix.
	^ fix
]

{ #category : 'class initialization' }
IndependentFix class >> reset [
	"Forget the fixes. Hide the shown ones first to get the start code of their repositories back."

	fixes := nil
]

{ #category : 'actions' }
IndependentFix >> addCommit: aMessage [
	"Prepare one more commit after the others and answer it. The image keeps their code, and what is written from now on belongs to the new commit."

	| isLastShown commit |
	self isShown ifTrue: [ self keepChanges ].
	isLastShown := self isShown and: [ shownCommits last = commits last ].
	commit := self prepareCommit: aMessage.
	isLastShown
		ifTrue: [ self beShowing: self pendingCommits ]
		ifFalse: [ self showCommit: commit ].
	^ commit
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

{ #category : 'private' }
IndependentFix >> beShowing: someCommits [
	"A fix with nothing left to commit compares its branch with its first commit, to stay committed."

	shownCommits := someCommits.
	baseCommit := (someCommits allSatisfy: [ :commit | commit isCommitted ])
		              ifTrue: [ startCommit ]
		              ifFalse: [ self branch commit ]
]

{ #category : 'accessing' }
IndependentFix >> branch [

	^ repository branchNamed: branchName
]

{ #category : 'accessing' }
IndependentFix >> branchName [

	^ branchName
]

{ #category : 'initialization' }
IndependentFix >> branchName: aString [

	branchName := aString
]

{ #category : 'testing' }
IndependentFix >> canOpenPullRequest [

	^ self hasPullRequest not and: [ self isCommitted ]
]

{ #category : 'private' }
IndependentFix >> checkNoCodeWouldBeLost [
	"Iceberg can mark a package as modified when its code is the one of the commit, so the packages are compared again first."

	self ensureKnownReferenceCommit.
	repository workingCopy refreshDirtyPackages.
	repository isModified ifTrue: [ IndependentFixError signal: repository name , ' has changes that belong to no fix. Commit or discard them first.' ]
]

{ #category : 'private' }
IndependentFix >> checkNoFileWouldBeLost [
	"The checkout of Iceberg overwrites the files of the clone, staged or not. The files of the packages of the image can be written again, the others not."

	| sourcePrefix packageDirectories files |
	sourcePrefix := repository subdirectory
		                ifEmpty: [ '' ]
		                ifNotEmpty: [ :directory | directory , '/' ].
	packageDirectories := repository workingCopy packageNames collect: [ :name | sourcePrefix , name , '/' ].
	files := (self git: '-c core.quotePath=false status --porcelain --untracked-files=no') lines
		         collect: [ :line | line allButFirst: 3 ]
		         thenReject: [ :file | packageDirectories anySatisfy: [ :directory | file beginsWith: directory ] ].
	files ifNotEmpty: [
		IndependentFixError signal: (String cr join: { ('The checkout would lose changes made outside of the image in ' , repository name , '. Commit or stash these files first:') } , files) ]
]

{ #category : 'private' }
IndependentFix >> checkout: aCommitish [
	"Iceberg updates only the packages that are already loaded, so the packages that a fix adds are loaded and removed here."

	| commitPackageNames |
	commitPackageNames := aCommitish packageNames.
	aCommitish checkout.
	self removePackagesMissingFrom: commitPackageNames.
	repository workingCopy
		loadPackagesNamed: (commitPackageNames copyWithoutAll: startCommit packageNames) fromCommit: aCommitish commit;
		refreshDirtyPackages
]

{ #category : 'accessing' }
IndependentFix >> commitToReview [
	"The first commit that waits for the user, or the last one when all are committed."

	self noticeCommits.
	^ commits
		  detect: [ :commit | commit isCommitted not ]
		  ifNone: [ commits last ]
]

{ #category : 'accessing' }
IndependentFix >> commits [

	^ commits
]

{ #category : 'private' }
IndependentFix >> committedSnapshotOf: aPackageName [

	^ self branch commit snapshotFor: (IcePackage named: aPackageName repository: repository)
]

{ #category : 'private' }
IndependentFix >> ensureKnownReferenceCommit [
	"In a new image, Iceberg can refer to a commit that the clone did not have, and keeps it when the clone gets it. Nothing can be compared with such a commit. Its setter ignores a commit with the same id, so the variable is set directly."

	| workingCopy |
	workingCopy := repository workingCopy.
	workingCopy referenceCommit isUnknownCommit ifFalse: [ ^ self ].
	workingCopy
		instVarNamed: 'referenceCommit' put: repository headCommit;
		refreshProjectFromRepository;
		forceCalculateDirtyPackages
]

{ #category : 'private' }
IndependentFix >> git: aString [
	"Answer what git writes, errors included. Iceberg cannot tell which files are modified, nor move a branch when no branch is checked out."

	^ LibC resultOfCommand: 'git -C "' , repository location fullName , '" ' , aString , ' 2>&1'
]

{ #category : 'testing' }
IndependentFix >> hasChangeRequest [

	^ commits anySatisfy: [ :commit | commit hasChangeRequest ]
]

{ #category : 'testing' }
IndependentFix >> hasPullRequest [

	^ pullRequestUrl isNotNil
]

{ #category : 'actions' }
IndependentFix >> hide [
	"Keep my uncommitted changes, then load the code the repository had without me."

	self checkNoFileWouldBeLost.
	self isShown ifTrue: [ self keepChanges ].
	repository discardChanges.
	self checkout: startCommit.
	isLoaded := false
]

{ #category : 'initialization' }
IndependentFix >> initialize [

	super initialize.
	isLoaded := false.
	commits := OrderedCollection new.
	shownCommits := #(  ).
	notes := ''.
	pictures := #(  )
]

{ #category : 'private' }
IndependentFix >> installSnapshots: aDictionary [
	"One loader for all the packages, because a class can have its superclass in another package of the fix."

	| workingCopy loader |
	workingCopy := repository workingCopy.
	loader := MCPackageLoader new.
	aDictionary keysAndValuesDo: [ :name :snapshot |
			PackageOrganizer default ensurePackage: name.
			(workingCopy includesPackageNamed: name) ifFalse: [ workingCopy addPackageNamed: name ].
			loader updatePackage: (MCPackage named: name) withSnapshot: snapshot ].
	loader load.
	aDictionary keysDo: [ :name | workingCopy forceCalculateOneDirtyPackage: (workingCopy packageNamed: name) ]
]

{ #category : 'testing' }
IndependentFix >> isCheckedOut [
	"Without a checkout, the files changed by hand in the clone are not touched."

	^ repository headDescription = branchName and: [ repository workingCopy referenceCommit id = self branch commit id ]
]

{ #category : 'testing' }
IndependentFix >> isCommitted [
	"A commit corrected after it was made is to review again."

	self noticeCommits.
	^ commits allSatisfy: [ :commit | commit isCommitted ]
]

{ #category : 'testing' }
IndependentFix >> isReadyForNextCommit [
	"The commit that was shown is made, another one waits and the user asked for no change."

	^ self isShown and: [ self isCommitted not and: [ shownCommits last isCommitted and: [ self hasChangeRequest not ] ] ]
]

{ #category : 'testing' }
IndependentFix >> isShown [
	"The branch is checked because it can be changed with Iceberg, which loads another code."

	^ isLoaded and: [ repository headDescription = branchName ]
]

{ #category : 'actions' }
IndependentFix >> keepChanges [
	"Keep the uncommitted code of the image in the last commit shown."

	| commit before |
	self noticeCommits.
	commit := shownCommits last.
	commit isCommitted ifTrue: [ ^ self ].
	before := self snapshotsOf: shownCommits allButLast.
	commit forgetChanges.
	((repository modifiedPackages collect: [ :package | package name ] as: Set)
		 addAll: before keys;
		 yourself) do: [ :name | commit changePackageNamed: name from: (before at: name ifAbsent: [ self committedSnapshotOf: name ]) to: (MCPackage named: name) snapshot ]
]

{ #category : 'private' }
IndependentFix >> loadShownCommits [
	"Each commit is merged with the code that comes before it now, because the user can have corrected this code."

	| snapshots |
	snapshots := Dictionary new.
	shownCommits do: [ :commit |
			commit rebaseOn: [ :name | snapshots at: name ifAbsent: [ self committedSnapshotOf: name ] ].
			snapshots addAll: commit snapshots ].
	self installSnapshots: snapshots
]

{ #category : 'accessing' }
IndependentFix >> message [

	^ self commitToReview message
]

{ #category : 'accessing' }
IndependentFix >> message: aString [
	"Correct the message of the commit to review. Send #message: to one of my commits to correct another one."

	self commitToReview message: aString
]

{ #category : 'accessing' }
IndependentFix >> notes [

	^ notes
]

{ #category : 'accessing' }
IndependentFix >> notes: aString [
	"What the user must know before acting on me, such as a pull request to integrate first. The review window shows it."

	notes := aString
]

{ #category : 'private' }
IndependentFix >> noticeCommits [
	"Iceberg does not tell which commit the user made. The commits shown are made when the branch moved and nothing is left to commit."

	self isShown ifFalse: [ ^ self ].
	repository isModified ifTrue: [ ^ shownCommits do: [ :commit | commit bePending ] ].
	self branch commit id = baseCommit id ifTrue: [ ^ self ].
	shownCommits do: [ :commit | commit beCommitted ].
	shownCommits := { shownCommits last }
]

{ #category : 'actions' }
IndependentFix >> openPullRequest: aPullRequestDefinition [
	"Push my branch, then open the pull request on GitHub. Its text can have been corrected by the user, so I keep it first to propose it again if something fails."

	pullRequestTitle := aPullRequestDefinition title.
	pullRequestDescription := aPullRequestDefinition body.
	self branch pushTo: aPullRequestDefinition headRemote.
	pullRequestUrl := aPullRequestDefinition send at: 'html_url'
]

{ #category : 'private' }
IndependentFix >> pendingCommits [

	^ commits reject: [ :commit | commit isCommitted ]
]

{ #category : 'private' }
IndependentFix >> pendingCommitsUpTo: aCommit [

	^ aCommit isCommitted
		  ifTrue: [ { aCommit } ]
		  ifFalse: [ self pendingCommits copyUpThrough: aCommit ]
]

{ #category : 'accessing' }
IndependentFix >> pictures [

	^ pictures
]

{ #category : 'accessing' }
IndependentFix >> pictures: aCollection [

	pictures := aCollection
]

{ #category : 'private' }
IndependentFix >> prepareCommit: aMessage [

	^ commits add: (IndependentFixCommit message: aMessage)
]

{ #category : 'accessing' }
IndependentFix >> progress [
	"The position of the commit to review among my commits, such as 4/6."

	^ (commits indexOf: self commitToReview) asString , '/' , commits size asString
]

{ #category : 'accessing' }
IndependentFix >> pullRequestDescription [
	"Without a description, a single commit gives its body and several commits give their subjects."

	^ pullRequestDescription ifNil: [
			  commits size = 1
				  ifTrue: [ commits first body ]
				  ifFalse: [ String cr join: (commits collect: [ :commit | '- ' , commit title ]) ] ]
]

{ #category : 'accessing' }
IndependentFix >> pullRequestDescription: aString [

	pullRequestDescription := aString
]

{ #category : 'accessing' }
IndependentFix >> pullRequestTitle [

	^ pullRequestTitle ifNil: [ commits first title ]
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

{ #category : 'private' }
IndependentFix >> removePackagesMissingFrom: packageNames [

	| workingCopy |
	workingCopy := repository workingCopy.
	(workingCopy packageNames copyWithoutAll: packageNames) do: [ :name |
			workingCopy basicRemovePackage: (workingCopy packageNamed: name).
			PackageOrganizer default packageNamed: name ifPresent: [ :package | package removeFromSystem ] ]
]

{ #category : 'accessing' }
IndependentFix >> repository [

	^ repository
]

{ #category : 'initialization' }
IndependentFix >> repository: aRepository [

	repository := aRepository
]

{ #category : 'actions' }
IndependentFix >> show [
	"Check out my branch and load the code of the commit to review. The code of the fix shown until now in the same repository is kept for later."

	self isShown ifTrue: [
			self keepChanges.
			shownCommits last = self commitToReview ifTrue: [ ^ self ] ].
	self showCommit: self commitToReview
]

{ #category : 'actions' }
IndependentFix >> showCommit: aCommit [
	"Load the code of one of my commits, over the ones before it that are not committed yet, to write or correct it."

	self isShown
		ifTrue: [
				self keepChanges.
				repository isModified ifTrue: [ self unloadChanges ] ]
		ifFalse: [
				self class fixes do: [ :fix | (fix repository = repository and: [ fix isShown ]) ifTrue: [ fix hide ] ].
				self checkNoCodeWouldBeLost.
				self isCheckedOut ifFalse: [
						self checkNoFileWouldBeLost.
						self checkout: self branch ] ].
	self beShowing: (self pendingCommitsUpTo: aCommit).
	self loadShownCommits.
	isLoaded := true
]

{ #category : 'private' }
IndependentFix >> snapshotsOf: someCommits [

	| snapshots |
	snapshots := Dictionary new.
	someCommits do: [ :commit | snapshots addAll: commit snapshots ].
	^ snapshots
]

{ #category : 'initialization' }
IndependentFix >> startCommit: aCommit [

	startCommit := aCommit
]

{ #category : 'accessing' }
IndependentFix >> state [

	self hasPullRequest ifTrue: [ ^ 'pull request open' ].
	self hasChangeRequest ifTrue: [ ^ 'change requested' ].
	self isCommitted ifTrue: [ ^ 'committed' ].
	^ (self isShown and: [ shownCommits last = self commitToReview ])
		  ifTrue: [ 'checked out' ]
		  ifFalse: [ 'to review' ]
]

{ #category : 'accessing' }
IndependentFix >> title [

	^ self commitToReview title
]

{ #category : 'private' }
IndependentFix >> unloadChanges [
	"Come back to the last commit of my branch without a checkout."

	repository discardChanges.
	self removePackagesMissingFrom: self branch commit packageNames
]

{ #category : 'actions' }
IndependentFix >> updateBaseTo: aCommitish [
	"Start again from a newer commit of the base branch. My changes are merged with it the next time I am shown. A commit made already would be lost, so it is refused."

	| result |
	self noticeCommits.
	self branch commit id = startCommit id ifFalse: [ IndependentFixError signal: branchName , ' has commits already. Rebase it with git.' ].
	self isShown ifTrue: [ self hide ].
	result := self git: 'branch -f "' , branchName , '" ' , aCommitish commit id.
	result ifNotEmpty: [ IndependentFixError signal: result ].
	startCommit := aCommitish commit
]
