"
I list the fixes of the current review, held by `IndependentFix class>>#fixes`, so that the user can review and commit them one by one, and open a pull request for each. For the selected fix, my first button checks out its branch, loads its commit to review and opens the commit window of Iceberg with the suggested message, or an `IndependentFixFilesPresenter` when the commit changes no code. When the user makes this commit, the next one of the fix opens by itself, unless the user requested a change. Once all are made, my last button opens the pull request window of Iceberg with the suggested title and description. The pictures of this description are added once the pull request is open.

Only one commit window is open at a time, because such a window commits on the branch that is checked out when the user presses its button.

Nothing is pushed until the user confirms the pull request window.

## Implementation Notes

- What needs the network and the load of a commit run in another process than the interface, so that they do not freeze the image. This process changes the interface only with `defer:`.
- While a commit loads, the buttons that need the code of the image are disabled, and another commit cannot be shown.
- The notes stay visible when they are empty, because the text widget of Morphic does not get its height back after it was hidden.
- The table has a copy of the fixes, because they can be removed while I am open. I read them again when my window gets the focus.

## Variables

### Instance variables

- **fixesTable** (`SpTablePresenter`): the fixes, with their repository, branch, progress such as 4/6, commit subject and state.
- **messageText** (`SpTextPresenter`): the message of the commit to review.
- **notesText** (`SpTextPresenter`): the notes of the fix, its change requests and the corrections that the commit overwrites.
- **showButton** (`SpButtonPresenter`): shows the selected fix.
- **filesButton** (`SpButtonPresenter`): shows the files of the commit that the window of Iceberg does not show. Only enabled when the selected fix is shown and has some.
- **changeRequestButton** (`SpButtonPresenter`): asks what to change in the commit to review.
- **pullRequestButton** (`SpButtonPresenter`): opens the pull request of the selected fix. Only enabled when all its commits are made and it has no pull request.
- **commitWindow** (`IceTipCommitBrowser` or `IndependentFixFilesPresenter`): the commit window of the last fix shown, nil once it is closed.
- **isLoading** (`Boolean`): whether I load a commit in the background.
"
Class {
	#name : 'IndependentFixesPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'fixesTable',
		'messageText',
		'notesText',
		'showButton',
		'changeRequestButton',
		'pullRequestButton',
		'commitWindow',
		'filesButton',
		'isLoading'
	],
	#category : 'PharoSettings-Scripts-FixesReview',
	#package : 'PharoSettings-Scripts',
	#tag : 'FixesReview'
}

{ #category : 'instance creation' }
IndependentFixesPresenter class >> open [

	<script>
	^ self new open
]

{ #category : 'private' }
IndependentFixesPresenter >> addPicturesToPullRequestOf: aFix [

	[ aFix addPicturesToPullRequest ]
		on: Error
		do: [ :error | self defer: [ self informFailure: error messageText titled: 'The pull request is open without its pictures' ] ]
]

{ #category : 'accessing' }
IndependentFixesPresenter >> changeRequestButton [

	^ changeRequestButton
]

{ #category : 'private' }
IndependentFixesPresenter >> closeCommitWindow [
	"The variable is emptied first, because closing the window after a commit shows the next commit."

	| presenter |
	presenter := commitWindow.
	commitWindow := nil.
	presenter ifNotNil: [ presenter withWindowDo: [ :window | window close ] ]
]

{ #category : 'private' }
IndependentFixesPresenter >> commitWindowClosedOn: aFix [
	"The window closes when nothing is left to commit, before Iceberg pushes or saves the image as the user can ask. The next commit waits for the end of this."

	commitWindow := nil.
	self refreshFixes.
	aFix isReadyForNextCommit ifTrue: [ self application defer: [ self showFix: aFix ] ]
]

{ #category : 'layout' }
IndependentFixesPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  spacing: 5;
		  add: (SpPanedLayout newTopToBottom
			   positionOfSlider: 55 percent;
			   add: fixesTable;
			   add: messageText;
			   yourself);
		  add: notesText withConstraints: [ :constraints | constraints height: 90 ];
		  add: showButton expand: false;
		  add: filesButton expand: false;
		  add: changeRequestButton expand: false;
		  add: pullRequestButton expand: false;
		  yourself
]

{ #category : 'accessing' }
IndependentFixesPresenter >> filesButton [

	^ filesButton
]

{ #category : 'accessing' }
IndependentFixesPresenter >> fixesTable [

	^ fixesTable
]

{ #category : 'private' }
IndependentFixesPresenter >> inBackground: aBlock describedBy: aString of: aFix ifFailed: aTitle [
	"Run what is slow out of the process of the interface, with a lower priority, so that the image does not freeze. The table shows the description as the state of the fix until the end.
	The useful part of an error of GitHub is in its body, for example that the branch already has a pull request."

	| inform |
	inform := [ :message | self defer: [ self informFailure: message titled: aTitle ] ].
	aFix backgroundTask: aString.
	self refreshFixes.
	[
		[
			[
				aBlock
					on: IceGitHubError
					do: [ :error | inform value: error messageText , String cr , error messageBody ] ]
				on: IceError , NetworkError , IndependentFixError
				do: [ :error | inform value: error description ] ] ensure: [
				aFix backgroundTask: nil.
				self defer: [ self refreshFixes ] ] ] forkAt: Processor userBackgroundPriority named: 'Independent fixes: ' , aString
]

{ #category : 'private' }
IndependentFixesPresenter >> informFailure: aString titled: aTitle [

	self application newInform
		title: aTitle;
		message: aString;
		openModal
]

{ #category : 'initialization' }
IndependentFixesPresenter >> initialize [
	"The state of the buttons depends on this variable, so it is set before they are created."

	isLoading := false.
	super initialize
]

{ #category : 'initialization' }
IndependentFixesPresenter >> initializePresenters [

	fixesTable := self newTable
		              addColumn: ((SpStringTableColumn title: 'Project' evaluated: [ :fix | fix repository name ])
			               width: 90;
			               yourself);
		              addColumn: ((SpStringTableColumn title: 'Branch' evaluated: #branchName)
			               width: 180;
			               yourself);
		              addColumn: ((SpStringTableColumn title: 'Commit' evaluated: #progress)
			               width: 60;
			               yourself);
		              addColumn: (SpStringTableColumn title: 'Commit subject' evaluated: #title);
		              addColumn: ((SpStringTableColumn title: 'State' evaluated: #state)
			               width: 120;
			               yourself);
		              yourself.
	messageText := self newText
		               beNotEditable;
		               yourself.
	notesText := self newText
		             beNotEditable;
		             placeholder: 'No note on this fix';
		             yourself.
	showButton := self newButton
		              label: 'Check out the branch and open the commit window';
		              action: [ self showSelectedFix ];
		              yourself.
	filesButton := self newButton
		               label: 'See the files of the commit';
		               help: 'The commit window of Iceberg shows only the code of the loaded packages. The other files go in the same commit.';
		               action: [ self openFilesOfSelectedFix ];
		               yourself.
	changeRequestButton := self newButton
		                       label: 'Request a change';
		                       help: 'Write what to change in this commit. The next commit is not shown until the request is handled. An empty text removes the request.';
		                       action: [ self writeChangeRequest ];
		                       yourself.
	pullRequestButton := self newButton
		                     label: 'Write and open the pull request';
		                     help: 'Commit all the commits of the fix first. You can correct the title and the description before anything is pushed.';
		                     action: [ self writePullRequestOfSelectedFix ];
		                     yourself.
	fixesTable whenSelectedItemChangedDo: [ :fix | self selectedFixChangedTo: fix ].
	self refreshFixes
]

{ #category : 'initialization' }
IndependentFixesPresenter >> initializeWindow: aWindowPresenter [
	"The fixes can be changed from outside while the window is open, so they are read again when the user comes back to it."

	super initializeWindow: aWindowPresenter.
	aWindowPresenter
		title: 'Fixes to review';
		initialExtent: 650 @ 560;
		initialPosition: 15 @ 60;
		whenFocusReceivedDo: [ self refreshFixes ]
]

{ #category : 'accessing' }
IndependentFixesPresenter >> messageText [

	^ messageText
]

{ #category : 'private' }
IndependentFixesPresenter >> newPullRequestPresenterFor: aFix [
	"The window of Iceberg proposes the branch checked out and its last commit, which can be those of another fix."

	| presenter |
	presenter := IndependentFixPullRequestPresenter
		             newApplication: self application
		             repository: aFix repository
		             credentials: IceGitHubAPI ensureCredentials
		             headRemote: aFix remote.
	presenter headBranchList selectItem: aFix branchName.
	presenter selectBaseBranchOf: aFix.
	presenter titlePanel text: aFix pullRequestTitle.
	presenter bodyPanel text: aFix pullRequestDescription.
	presenter onAccept: [ :pullRequest | self openPullRequest: pullRequest of: aFix ].
	^ presenter
]

{ #category : 'private' }
IndependentFixesPresenter >> notesOf: aFix [
	"All that the user must know before acting on the fix."

	| commit |
	commit := aFix commitToReview.
	^ String cr join: (Array streamContents: [ :stream |
		   aFix notes ifNotEmpty: [ :notes | stream nextPut: notes ].
		   (aFix commits select: [ :aCommit | aCommit hasChangeRequest ]) do: [ :aCommit | stream nextPut: 'Change requested in "' , aCommit title , '": ' , aCommit changeRequest ].
		   commit fileNames ifNotEmpty: [ :names | stream nextPut: 'This commit also changes files that the window of Iceberg does not show: ' , (', ' join: names) ].
		   commit conflicts ifNotEmpty: [ :conflicts | stream nextPut: 'This commit overwrites what was corrected before it. Check: ' , (', ' join: conflicts sorted) ] ])
]

{ #category : 'accessing' }
IndependentFixesPresenter >> notesText [

	^ notesText
]

{ #category : 'private' }
IndependentFixesPresenter >> openCommitWindow: aPresenter of: aFix [

	commitWindow := aPresenter.
	aPresenter asWindow
		initialExtent: 1300 @ 850;
		initialPosition: 680 @ 60;
		whenClosedDo: [ commitWindow == aPresenter ifTrue: [ self commitWindowClosedOn: aFix ] ];
		open
]

{ #category : 'private' }
IndependentFixesPresenter >> openCommitWindowOn: aFix [
	"Iceberg makes no commit when only files are changed."

	aFix hasOnlyFilesToCommit
		ifTrue: [ self openCommitWindow: (IndependentFixFilesPresenter on: aFix) of: aFix ]
		ifFalse: [
			| browser |
			browser := IceTipCommitBrowser onRepository: aFix repository.
			browser commentPanel commentText text: aFix message.
			self openCommitWindow: browser of: aFix ]
]

{ #category : 'actions' }
IndependentFixesPresenter >> openFilesOfSelectedFix [
	"The commit window of Iceberg stays open, because it makes the commit when some code changes too."

	(IndependentFixFilesPresenter on: fixesTable selectedItem) open
]

{ #category : 'actions' }
IndependentFixesPresenter >> openPullRequest: aPullRequestDefinition of: aFix [

	self
		inBackground: [
				aFix openPullRequest: aPullRequestDefinition.
				self addPicturesToPullRequestOf: aFix.
				WebBrowser openOn: aFix pullRequestUrl ]
		describedBy: 'opening the pull request'
		of: aFix
		ifFailed: 'The pull request is not open'
]

{ #category : 'accessing' }
IndependentFixesPresenter >> pullRequestButton [

	^ pullRequestButton
]

{ #category : 'actions' }
IndependentFixesPresenter >> refreshFixes [
	"The table has its own list, because the fixes of the review can be removed while it is open. The first fix not committed is selected when the selected one is gone."

	| selectedFix |
	selectedFix := fixesTable selectedItem.
	fixesTable items: IndependentFix fixes copy.
	(fixesTable items includes: selectedFix) ifFalse: [
			selectedFix := fixesTable items
				               detect: [ :fix | fix isCommitted not ]
				               ifNone: [
						               fixesTable items
							               ifEmpty: [ nil ]
							               ifNotEmpty: #first ] ].
	selectedFix ifNotNil: [ fixesTable selectItem: selectedFix ].
	self selectedFixChangedTo: selectedFix
]

{ #category : 'actions' }
IndependentFixesPresenter >> requestChange: aString [
	"An empty text removes the request."

	| request |
	request := aString trim.
	fixesTable selectedItem commitToReview changeRequest: (request ifEmpty: [ nil ]).
	self refreshFixes
]

{ #category : 'private' }
IndependentFixesPresenter >> selectedFixChangedTo: aFix [
	"While a commit loads, only the pull request of another fix can be opened."

	messageText text: (aFix
			 ifNil: [ '' ]
			 ifNotNil: [ aFix message ]).
	notesText text: (aFix
			 ifNil: [ '' ]
			 ifNotNil: [ self notesOf: aFix ]).
	showButton enabled: (aFix isNotNil and: [ isLoading not ]).
	filesButton enabled: (aFix isNotNil and: [ isLoading not and: [ aFix hasFilesToShow ] ]).
	changeRequestButton enabled: (aFix isNotNil and: [ isLoading not ]).
	pullRequestButton enabled: (aFix isNotNil and: [ aFix canOpenPullRequest ])
]

{ #category : 'accessing' }
IndependentFixesPresenter >> showButton [

	^ showButton
]

{ #category : 'private' }
IndependentFixesPresenter >> showFix: aFix [
	"Close the previous commit window first, because it would commit on the branch that is checked out now. Loading the commit can take minutes in a big project. Nothing happens if another commit is loading."

	isLoading ifTrue: [ ^ self ].
	self closeCommitWindow.
	isLoading := true.
	self
		inBackground: [
				[ aFix show ] ensure: [ isLoading := false ].
				self defer: [
						fixesTable selectItem: aFix.
						self openCommitWindowOn: aFix ] ]
		describedBy: 'loading'
		of: aFix
		ifFailed: 'The fix cannot be shown'
]

{ #category : 'actions' }
IndependentFixesPresenter >> showSelectedFix [

	self showFix: fixesTable selectedItem
]

{ #category : 'actions' }
IndependentFixesPresenter >> writeChangeRequest [

	| commit answer |
	commit := fixesTable selectedItem commitToReview.
	answer := self application newRequestText
		          title: 'Request a change';
		          message: 'What to change in "' , commit title , '"';
		          text: (commit changeRequest ifNil: [ '' ]);
		          openModal.
	answer ifNotNil: [ self requestChange: answer asString ]
]

{ #category : 'actions' }
IndependentFixesPresenter >> writePullRequestOfSelectedFix [
	"Nothing is pushed until the user confirms the window. The window asks GitHub for the branches when it is created."

	| fix |
	fix := fixesTable selectedItem.
	self
		inBackground: [
				| presenter |
				presenter := self newPullRequestPresenterFor: fix.
				self defer: [
						presenter asModalWindow
							initialExtent: 900 @ 700;
							centeredRelativeTo: self window;
							open ] ]
		describedBy: 'asking GitHub for the branches'
		of: fix
		ifFailed: 'The pull request is not open'
]
