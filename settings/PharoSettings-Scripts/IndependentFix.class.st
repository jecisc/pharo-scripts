"
I represent a proposed change that the user reviews, commits and sends as a pull request alone, on its own branch of a local clone. I am made of one or several `IndependentFixCommit`, reviewed one after the other. Several fixes can touch the same packages of the same repository, so only one of them is loaded at a time per repository: `IndependentFix>>#show` checks out my branch and loads the code and the files of my commit to review, and keeps the uncommitted ones of the fix shown before.

My class side holds the fixes of the current review. `IndependentFixesPresenter` displays them.

## Life cycle

1. `IndependentFix class>>#inRepositoryNamed:branch:message:` creates me with my first commit and adds me to the review. My branch exists already and has no commit of its own.
2. `IndependentFix>>#show` makes the image ready to write the first commit, and `IndependentFix>>#addCommit:` to write each of the next ones. `IndependentFix>>#removeCommit:` forgets one that is not useful.
3. `IndependentFix>>#show` comes back to the first commit that is not made. The user commits from `IndependentFixesPresenter`, which shows the next one, until my state becomes `committed`.
4. The user opens my pull request from `IndependentFixesPresenter`, which pushes my branch and adds my pictures, and my state becomes `pull request open`.
5. `IndependentFix class>>#reset` ends the review.

## Implementation Notes

- My uncommitted code lives in the image only. It is lost if the image is not saved, and if the branch is changed with Iceberg instead of `IndependentFix>>#show`.
- When all the code of the commit shown is discarded in the image, such as with Iceberg, this commit keeps the code it had and `IndependentFix>>#show` loads it again. `IndependentFix>>#removeCommit:` is the way to forget it.
- The files that the image cannot write, such as the documentation or the packages for another version of Pharo, belong to the last commit shown when they are staged in the clone. I show them staged too, so that the commit of Iceberg takes them.
- Iceberg makes no commit when no code is changed. `IndependentFix>>#commitFilesWithMessage:` commits the files with git in this case.
- The checkout of Iceberg overwrites the files of the clone that are changed outside of the image, so I refuse it when some are not staged, or are staged when no fix is shown.
- Iceberg does not tell which commit the user made. The commits shown are made when my branch moved and nothing is left to commit. After a commit of a part of the changes, the same commit stays to review.
- Only one process at a time loads or keeps code, with `IndependentFix class>>#whileLoading:`. Another one gets an `IndependentFixError`, and notices no commit made, because the code of the image is between two commits.
- I keep the packages that my change modifies or adds. A change that removes a whole package is not kept.
- `gh`, the command line tool of GitHub, sends my pictures. It must be installed and logged in. `git` must be installed too.

## Variables

### Instance variables

- **repository** (`IceRepository`): the local clone to commit to.
- **branchName** (`String`): the name of my branch in this clone.
- **commits** (`OrderedCollection of IndependentFixCommit`): my commits, in the order to make them.
- **shownCommits** (`Collection of IndependentFixCommit`): the commits whose code was loaded together the last time I was shown. The uncommitted code of the image and the staged files belong to the last one.
- **startCommit** (`IceGitCommit`): the commit that my branch starts from.
- **baseCommit** (`IceGitCommit`): the commit that my branch must leave for the shown commits to be made.
- **isLoaded** (`Boolean`): whether my code was loaded, as long as the branch did not change since.
- **notes** (`String`): what the user must know before acting on me, such as a pull request to integrate first. Empty when there is nothing to say.
- **pullRequestTitle** (`String`): the suggested title of my pull request. Nil when it is the subject of my first commit.
- **pullRequestDescription** (`String`): the suggested description of my pull request. Nil when it comes from the messages of my commits.
- **pullRequestUrl** (`String`): the address of my pull request. Nil until it is opened from the review.
- **backgroundTask** (`String`): what `IndependentFixesPresenter` does for me in the background, such as loading my commit, shown as my state. Nil when it does nothing.
- **pictures** (`Collection of FileReference`): the pictures that my description shows, all in the same directory. The description names them with a line such as `![After](./after.png)`. Empty when it shows none.

### Class instance variables

- **fixes** (`OrderedCollection of IndependentFix`): the fixes of the current review.
- **loadingProcess** (`Process`): the process that loads or keeps the code of a commit. Nil when there is none.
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
		'pictures',
		'backgroundTask'
	],
	#classInstVars : [
		'fixes',
		'loadingProcess'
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

{ #category : 'testing' }
IndependentFix class >> isLoadedByAnotherProcess [

	^ loadingProcess isNotNil and: [ loadingProcess ~~ Processor activeProcess ]
]

{ #category : 'class initialization' }
IndependentFix class >> reset [
	"Forget the fixes. Hide the shown ones first to get the start code of their repositories back."

	fixes := nil
]

{ #category : 'private' }
IndependentFix class >> whileLoading: aBlock [
	"The code of the image is between two commits while the block runs, so only one process at a time can do it. The block can send me again."

	| previousProcess |
	self isLoadedByAnotherProcess ifTrue: [ IndependentFixError signal: 'Another commit is loading. Try again when it is loaded.' ].
	previousProcess := loadingProcess.
	loadingProcess := Processor activeProcess.
	^ aBlock ensure: [ loadingProcess := previousProcess ]
]

{ #category : 'actions' }
IndependentFix >> addCommit: aMessage [
	"Prepare one more commit after the others and answer it. The image keeps their code, and what is written from now on belongs to the new commit."

	| isLastShown commit |
	self isShown ifTrue: [ self keepChanges ].
	isLastShown := self isShown and: [ shownCommits last = commits last and: [ self isCodeDiscarded not ] ].
	commit := self prepareCommit: aMessage.
	isLastShown
		ifTrue: [ self beShowing: self pendingCommits ]
		ifFalse: [ self showCommit: commit ].
	^ commit
]

{ #category : 'actions' }
IndependentFix >> addPicturesToPullRequest [
	"GitHub takes a picture only for a pull request that exists, and only from its command line tool. This tool writes the address of each picture in place of its name in the description. The user can have removed some from the description."

	| shownPictures directory descriptionFile command |
	shownPictures := pictures select: [ :picture | pullRequestDescription includesSubstring: picture basename ].
	shownPictures ifEmpty: [ ^ self ].
	directory := shownPictures first parent.
	descriptionFile := directory / 'pull-request-description.md'.
	command := String streamContents: [ :stream |
			           stream << 'cd "' << directory fullName << '" && gh pr edit ' << pullRequestUrl << ' --body-file ' << descriptionFile basename.
			           shownPictures do: [ :picture | stream << ' --attach "./' << picture basename << '"' ] ].
	descriptionFile
		ensureDelete;
		writeStreamDo: [ :stream | stream << pullRequestDescription withUnixLineEndings ].
	[ (BackgroundCommand line: command) run ] ensure: [ descriptionFile ensureDelete ]
]

{ #category : 'accessing' }
IndependentFix >> backgroundTask [

	^ backgroundTask
]

{ #category : 'accessing' }
IndependentFix >> backgroundTask: aString [

	backgroundTask := aString
]

{ #category : 'accessing' }
IndependentFix >> baseBranchNamesOf: aRemote [
	"The branches of the remote that are on the commit I start from."

	^ (self git: 'for-each-ref --points-at ' , startCommit id , ' --format="%(refname:strip=3)" "refs/remotes/' , aRemote name , '"') lines reject: [ :name | name = 'HEAD' ]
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

	^ self hasPullRequest not and: [ self isCommitted and: [ backgroundTask isNil ] ]
]

{ #category : 'private' }
IndependentFix >> changedFiles [
	"Answer the two letters that git gives to each changed file, by file name: the first one is for what is staged. The files of the loaded packages are left out, because the image writes them. Git separates the names with a null character to give them without quotes."

	| sourcePrefix packageDirectories lines |
	sourcePrefix := repository subdirectory
		                ifEmpty: [ '' ]
		                ifNotEmpty: [ :directory | directory , '/' ].
	packageDirectories := (repository workingCopy packages select: #isLoaded) collect: [ :package | sourcePrefix , package name , '/' ].
	lines := (self git: 'status --porcelain --no-renames --untracked-files=no -z | tr "\0" "\n"') lines reject: #isEmpty.
	^ (lines
		   collect: [ :line | (line allButFirst: 3) -> (line first: 2) ]
		   thenReject: [ :file | packageDirectories anySatisfy: [ :directory | file key beginsWith: directory ] ]) asDictionary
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
	"The checkout of Iceberg overwrites the files of the clone, staged or not. The files of the loaded packages can be written again, and the ones of the commits shown are kept, the others not."

	| names |
	names := self changedFiles keys asSet.
	self isShown ifTrue: [ names := names difference: self shownFileNames ].
	self refuseToLose: names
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

{ #category : 'actions' }
IndependentFix >> commitFilesWithMessage: aString [
	"Commit the files with git, when no code is changed. Iceberg learns the commit after."

	| messageFile previousId result |
	self hasOnlyFilesToCommit ifFalse: [ IndependentFixError signal: branchName , ' has no file to commit, or has also code to commit from Iceberg.' ].
	self keepChanges.
	self stageCorrectedFiles.
	previousId := self branch commit id.
	messageFile := (FileLocator temp / UUID new asString36) asFileReference.
	messageFile writeStreamDo: [ :stream | stream << aString withUnixLineEndings ].
	result := [ self git: 'commit --quiet --file="' , messageFile fullName , '"' ] ensure: [ messageFile ensureDelete ].
	self branch commit id = previousId ifTrue: [ IndependentFixError signal: result ].
	repository workingCopy
		adoptCommit: self branch commit;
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
IndependentFix >> committedContentsOf: aFileName [
	"Answer nil when the last commit of my branch does not have the file."

	^ self readFile: (self branch commit fileSystem resolve: aFileName)
]

{ #category : 'private' }
IndependentFix >> committedSnapshotOf: aPackageName [

	^ self branch commit snapshotFor: (IcePackage named: aPackageName repository: repository)
]

{ #category : 'private' }
IndependentFix >> contentsOf: aFileName [

	^ self readFile: (repository location resolve: aFileName)
]

{ #category : 'accessing' }
IndependentFix >> diffOfFiles [
	"What the commit window of Iceberg does not show."

	self isShown ifTrue: [ self keepChanges ].
	^ String cr join: (self shownFileNames asArray sorted collect: [ :name | (self git: '-c core.quotePath=false diff --no-ext-diff --no-color HEAD -- ' , (self quote: name)) withInternalLineEndings ])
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
IndependentFix >> filesOf: someCommits [

	| files |
	files := Dictionary new.
	someCommits do: [ :commit | files addAll: commit files ].
	^ files
]

{ #category : 'private' }
IndependentFix >> git: aString [
	"Answer what git writes, errors included. Iceberg cannot tell which files are modified, nor move a branch when no branch is checked out. The bytes stay as they are when they are not UTF-8, such as in the diff of an old file."

	| result |
	result := LibC resultOfCommand: 'git -C "' , repository location fullName , '" ' , aString , ' 2>&1'.
	^ [ result asByteArray utf8Decoded ]
		  on: ZnCharacterEncodingError
		  do: [ result ]
]

{ #category : 'private' }
IndependentFix >> gitOnFiles: aCollectionOfNames do: aString [

	aCollectionOfNames ifEmpty: [ ^ self ].
	(self git: aString , ' -- ' , (' ' join: (aCollectionOfNames collect: [ :name | self quote: name ] as: Array))) ifNotEmpty: [ :result | IndependentFixError signal: result ]
]

{ #category : 'testing' }
IndependentFix >> hasChangeRequest [

	^ commits anySatisfy: [ :commit | commit hasChangeRequest ]
]

{ #category : 'private' }
IndependentFix >> hasFilesToCommit [
	"A file of a commit that is changed again counts, even if it is not staged."

	| names |
	names := self shownFileNames.
	^ self changedFiles associations anySatisfy: [ :file | file value first ~= Character space or: [ names includes: file key ] ]
]

{ #category : 'testing' }
IndependentFix >> hasFilesToShow [

	^ self isShown and: [ self shownFileNames isNotEmpty ]
]

{ #category : 'testing' }
IndependentFix >> hasOnlyFilesToCommit [
	"Iceberg makes no commit without a change of code, so my files are committed with #commitFilesWithMessage: in this case."

	^ self isShown and: [ repository isModified not and: [ self hasFilesToCommit ] ]
]

{ #category : 'testing' }
IndependentFix >> hasPullRequest [

	^ pullRequestUrl isNotNil
]

{ #category : 'actions' }
IndependentFix >> hide [
	"Keep my uncommitted changes, then load the code and the files the repository had without me."

	self class whileLoading: [
		self isShown ifTrue: [ self keepChanges ].
		self checkNoFileWouldBeLost.
		self isShown
			ifTrue: [
				self
					unloadFiles;
					unloadChanges ]
			ifFalse: [ repository discardChanges ].
		self checkout: startCommit.
		isLoaded := false ]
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
IndependentFix >> installFiles: aDictionary [
	"The files are staged, so that the next commit takes them, made from Iceberg or not."

	aDictionary keysAndValuesDo: [ :name :contents |
		| file |
		file := repository location resolve: name.
		contents
			ifNil: [ file ensureDelete ]
			ifNotNil: [
				file parent ensureCreateDirectory.
				file binaryWriteStreamDo: [ :stream |
					stream
						truncate;
						nextPutAll: contents ] ] ].
	self stageFiles: aDictionary keys
]

{ #category : 'private' }
IndependentFix >> installSnapshots: aDictionary [
	"One loader for all the packages, because a class can have its superclass in another package of the fix.
	Before Pharo 15, the loader adds a class that moves to another package, then removes it with its old package. The second load brings it back, and does nothing when the code is already the right one.
	The loader removes a package that becomes empty. It is added again, because Iceberg does not see the changes of a package missing from the image."

	| workingCopy |
	workingCopy := repository workingCopy.
	aDictionary keysDo: [ :name |
		PackageOrganizer default ensurePackage: name.
		(workingCopy includesPackageNamed: name) ifFalse: [ workingCopy addPackageNamed: name ] ].
	2 timesRepeat: [
		| loader |
		loader := MCPackageLoader new.
		aDictionary keysAndValuesDo: [ :name :snapshot | loader updatePackage: (MCPackage named: name) withSnapshot: snapshot ].
		loader load ].
	aDictionary keysDo: [ :name |
		PackageOrganizer default ensurePackage: name.
		workingCopy forceCalculateOneDirtyPackage: (workingCopy packageNamed: name) ]
]

{ #category : 'testing' }
IndependentFix >> isCheckedOut [
	"Without a checkout, the files changed by hand in the clone are not touched."

	^ repository headDescription = branchName and: [ repository workingCopy referenceCommit id = self branch commit id ]
]

{ #category : 'testing' }
IndependentFix >> isCodeDiscarded [
	"My commit shown has code, but the image holds the code of my branch. It was discarded outside of me, such as with Iceberg."

	^ self isShown and: [ shownCommits last snapshots isNotEmpty and: [ repository isModified not ] ]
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
	"Keep the uncommitted code of the image and the staged files of the clone in the last commit shown. When the code was discarded, the commit keeps the code it had."

	self class whileLoading: [
			| commit fileNames |
			self noticeCommits.
			commit := shownCommits last.
			commit isCommitted ifFalse: [
					fileNames := self shownFileNames
						             addAll: self stagedFileNames;
						             yourself.
					self isCodeDiscarded ifFalse: [
							commit forgetCode.
							self keepCodeIn: commit ].
					commit forgetFiles.
					self keepFiles: fileNames in: commit ] ]
]

{ #category : 'private' }
IndependentFix >> keepCodeIn: aCommit [

	| before |
	before := self snapshotsOf: shownCommits allButLast.
	((repository modifiedPackages collect: [ :package | package name ] as: Set)
		 addAll: before keys;
		 yourself) do: [ :name | aCommit changePackageNamed: name from: (before at: name ifAbsent: [ self committedSnapshotOf: name ]) to: (MCPackage named: name) snapshot ]
]

{ #category : 'private' }
IndependentFix >> keepFiles: aCollectionOfNames in: aCommit [

	| before |
	before := self filesOf: shownCommits allButLast.
	aCollectionOfNames do: [ :name | aCommit changeFileNamed: name from: (before at: name ifAbsent: [ self committedContentsOf: name ]) to: (self contentsOf: name) ]
]

{ #category : 'private' }
IndependentFix >> loadShownCommits [
	"Each commit is merged with the code and the files that come before it now, because the user can have corrected them."

	| snapshots files |
	snapshots := Dictionary new.
	files := Dictionary new.
	shownCommits do: [ :commit |
		commit
			rebaseOn: [ :name | snapshots at: name ifAbsent: [ self committedSnapshotOf: name ] ];
			rebaseFilesOn: [ :name | files at: name ifAbsent: [ self committedContentsOf: name ] ].
		snapshots addAll: commit snapshots.
		files addAll: commit files ].
	self
		installSnapshots: snapshots;
		installFiles: files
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

{ #category : 'private' }
IndependentFix >> neighborOf: aCommit [
	"The commit before, because its code is loaded already, or the one after for the first commit."

	| index |
	index := commits indexOf: aCommit.
	^ commits at: (index = 1
		   ifTrue: [ 2 ]
		   ifFalse: [ index - 1 ])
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
	"Iceberg does not tell which commit the user made. The commits shown are made when the branch moved and nothing is left to commit.
	While another process loads a commit, the code of the image says nothing about the commits made."

	self class isLoadedByAnotherProcess ifTrue: [ ^ self ].
	self isShown ifFalse: [ ^ self ].
	repository isModified ifTrue: [ ^ shownCommits do: [ :commit | commit bePending ] ].
	self branch commit id = baseCommit id ifTrue: [ ^ self ].
	self hasFilesToCommit ifTrue: [ ^ shownCommits do: [ :commit | commit bePending ] ].
	shownCommits do: [ :commit | commit beCommitted ].
	shownCommits := { shownCommits last }
]

{ #category : 'actions' }
IndependentFix >> openPullRequest: aPullRequestDefinition [
	"Push my branch, then open the pull request on GitHub. Its text can have been corrected by the user, so I keep it first to propose it again if something fails."

	pullRequestTitle := aPullRequestDefinition title.
	pullRequestDescription := aPullRequestDefinition body.
	self pushTo: aPullRequestDefinition headRemote.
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

{ #category : 'private' }
IndependentFix >> pushTo: aRemote [
	"Iceberg pushes in the only thread of the image, and without a time limit: with a slow network, the whole image is frozen. Here, git runs in the background, and gives up when the server does not answer for 30 seconds."

	(BackgroundCommand line: (String lf join: {
				  'export GIT_TERMINAL_PROMPT=0 GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME=30'.
				  'export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=30 -o ServerAliveInterval=10 -o ServerAliveCountMax=3"'.
				  ('git -C ' , (self quote: repository location fullName) , ' push --set-upstream ' , (self quote: aRemote name) , ' ' , (self quote: branchName)) })) run
]

{ #category : 'private' }
IndependentFix >> quote: aFileName [
	"Between simple quotes, the shell reads all the characters as they are, except the simple quote."

	^ '''' , (aFileName copyReplaceAll: '''' with: '''\''''') , ''''
]

{ #category : 'private' }
IndependentFix >> readFile: aFile [

	^ aFile exists
		  ifTrue: [ aFile binaryReadStreamDo: [ :stream | stream upToEnd ] ]
		  ifFalse: [ nil ]
]

{ #category : 'private' }
IndependentFix >> refuseToLose: aCollectionOfFileNames [

	aCollectionOfFileNames ifEmpty: [ ^ self ].
	IndependentFixError signal:
		(String cr join: { ('This would lose changes made outside of the image in ' , repository name , '. Commit or stash these files first, or stage them if they belong to the fix that is shown:') }
			 , aCollectionOfFileNames asArray sorted)
]

{ #category : 'accessing' }
IndependentFix >> remote [
	"The remote to push my branch to, unless the user chooses another one."

	^ self branch hasUpstream ifTrue: [ self branch upstream remote ] ifFalse: [ repository origin ]
]

{ #category : 'actions' }
IndependentFix >> removeCommit: aCommit [
	"Forget a prepared commit and its code, such as the one of a cleaning that changed nothing. The commits after it stay, without its code."

	| commitToShow |
	(commits includes: aCommit) ifFalse: [ IndependentFixError signal: 'This commit is not in ' , branchName ].
	self noticeCommits.
	aCommit isCommitted ifTrue: [ IndependentFixError signal: '"' , aCommit title , '" is made already. Remove it with git.' ].
	commits size = 1 ifTrue: [ IndependentFixError signal: branchName , ' needs at least one commit. Hide the fix and remove it from the fixes instead.' ].
	self isShown ifFalse: [ ^ commits remove: aCommit ].
	self keepChanges.
	commitToShow := shownCommits last = aCommit
		                ifTrue: [ self neighborOf: aCommit ]
		                ifFalse: [ shownCommits last ].
	commits remove: aCommit.
	self showCommit: commitToShow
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

	self class whileLoading: [
			self isShown ifTrue: [ self keepChanges ].
			(self isShown and: [ shownCommits last = self commitToReview and: [ self isCodeDiscarded not ] ]) ifFalse: [ self showCommit: self commitToReview ] ]
]

{ #category : 'actions' }
IndependentFix >> showCommit: aCommit [
	"Load the code and the files of one of my commits, over the ones before it that are not committed yet, to write or correct it."

	self class whileLoading: [
			self isShown
				ifTrue: [
						self keepChanges.
						repository isModified ifTrue: [ self unloadChanges ].
						self unloadFiles ]
				ifFalse: [
						self class fixes do: [ :fix | (fix repository = repository and: [ fix isShown ]) ifTrue: [ fix hide ] ].
						self checkNoCodeWouldBeLost.
						self isCheckedOut
							ifTrue: [ self refuseToLose: (self changedFiles keys asSet intersection: (self filesOf: self pendingCommits) keys) ]
							ifFalse: [
									self checkNoFileWouldBeLost.
									self checkout: self branch ] ].
			self beShowing: (self pendingCommitsUpTo: aCommit).
			self loadShownCommits.
			isLoaded := true ]
]

{ #category : 'private' }
IndependentFix >> shownFileNames [
	"The files of the commits that are shown and not made yet."

	^ shownCommits flatCollect: [ :commit | commit fileNames ] as: Set
]

{ #category : 'private' }
IndependentFix >> snapshotsOf: someCommits [

	| snapshots |
	snapshots := Dictionary new.
	someCommits do: [ :commit | snapshots addAll: commit snapshots ].
	^ snapshots
]

{ #category : 'private' }
IndependentFix >> stageCorrectedFiles [
	"The user can correct a file without staging it. The second letter of git is for what is not staged."

	self stageFiles: ((self changedFiles associations select: [ :file | self shownFileNames includes: file key ])
		 reject: [ :file | file value last = Character space ]
		 thenCollect: #key)
]

{ #category : 'private' }
IndependentFix >> stageFiles: aCollectionOfNames [
	"Some of them can be ignored by git."

	self gitOnFiles: aCollectionOfNames do: 'add --all --force'
]

{ #category : 'private' }
IndependentFix >> stagedFileNames [

	^ (self changedFiles associations select: [ :file | file value first ~= Character space ]) collect: #key
]

{ #category : 'initialization' }
IndependentFix >> startCommit: aCommit [

	startCommit := aCommit
]

{ #category : 'accessing' }
IndependentFix >> state [

	backgroundTask ifNotNil: [ ^ backgroundTask ].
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
	"Come back to the last commit of my branch without a checkout. Iceberg leaves the definition of a class (its tag, slots or comment) when its class side is discarded too, and it removes a class that moved to another package but says that the packages are not modified. So all the packages that were modified get the code of the commit."

	| committedNames modifiedNames snapshots |
	modifiedNames := repository modifiedPackages collect: [ :package | package name ] as: Set.
	repository discardChanges.
	committedNames := self branch commit packageNames.
	self removePackagesMissingFrom: committedNames.
	modifiedNames addAll: (repository modifiedPackages collect: [ :package | package name ]).
	snapshots := Dictionary new.
	modifiedNames do: [ :name | (committedNames includes: name) ifTrue: [ snapshots at: name put: (self committedSnapshotOf: name) ] ].
	self installSnapshots: snapshots
]

{ #category : 'private' }
IndependentFix >> unloadFiles [
	"Come back to the files of the last commit of my branch. They must be kept before."

	| names addedNames |
	names := self shownFileNames.
	addedNames := names select: [ :name | (self committedContentsOf: name) isNil ].
	self gitOnFiles: addedNames do: 'rm --cached --force --quiet --ignore-unmatch'.
	addedNames do: [ :name | (repository location resolve: name) ensureDelete ].
	self gitOnFiles: (names copyWithoutAll: addedNames) do: 'checkout --quiet HEAD'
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
