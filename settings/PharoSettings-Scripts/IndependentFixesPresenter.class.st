"
I list the fixes of the current review, held by `IndependentFix class>>#fixes`, so that the user can review and commit them one by one, and open a pull request for each. For the selected fix, my first button checks out its branch, loads its code and opens the commit window of Iceberg with the suggested message. Once it is committed, my second button opens the pull request window of Iceberg with the suggested title and description. The pictures of this description are added once the pull request is open.

Only one commit window is open at a time, because such a window commits on the branch that is checked out when the user presses its button.

Nothing is pushed until the user confirms the pull request window.

## Variables

### Instance variables

- **fixesTable** (`SpTablePresenter`): the fixes, with their repository, branch, commit subject and state.
- **messageText** (`SpTextPresenter`): the commit message of the selected fix.
- **showButton** (`SpButtonPresenter`): shows the selected fix.
- **pullRequestButton** (`SpButtonPresenter`): opens the pull request of the selected fix. Only enabled when the fix is committed and has no pull request.
- **commitBrowser** (`IceTipCommitBrowser`): the commit window of the last fix shown, nil once it is closed.
"
Class {
	#name : 'IndependentFixesPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'fixesTable',
		'messageText',
		'showButton',
		'commitBrowser',
		'pullRequestButton'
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

{ #category : 'layout' }
IndependentFixesPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  spacing: 5;
		  add: (SpPanedLayout newTopToBottom
				   positionOfSlider: 65 percent;
				   add: fixesTable;
				   add: messageText;
				   yourself);
		  add: showButton expand: false;
		  add: pullRequestButton expand: false;
		  yourself
]

{ #category : 'private' }
IndependentFixesPresenter >> informFailure: aString titled: aTitle [

	self application newInform
		title: aTitle;
		message: aString;
		openModal
]

{ #category : 'private' }
IndependentFixesPresenter >> informPullRequestFailure: aString [

	self informFailure: aString titled: 'The pull request is not open'
]

{ #category : 'initialization' }
IndependentFixesPresenter >> initializePresenters [

	fixesTable := self newTable
		              addColumn: ((SpStringTableColumn title: 'Project' evaluated: [ :fix | fix repository name ])
			               width: 90;
			               yourself);
		              addColumn: ((SpStringTableColumn title: 'Branch' evaluated: #branchName)
			               width: 210;
			               yourself);
		              addColumn: (SpStringTableColumn title: 'Commit subject' evaluated: #title);
		              addColumn: ((SpStringTableColumn title: 'State' evaluated: #state)
			               width: 120;
			               yourself);
		              items: IndependentFix fixes;
		              yourself.
	messageText := self newText
		               beNotEditable;
		               yourself.
	showButton := self newButton
		              label: 'Check out the branch and open the commit window';
		              action: [ self showSelectedFix ];
		              enabled: false;
		              yourself.
	pullRequestButton := self newButton
		                     label: 'Write and open the pull request';
		                     help: 'Commit the fix first. You can correct the title and the description before anything is pushed.';
		                     action: [ self writePullRequestOfSelectedFix ];
		                     enabled: false;
		                     yourself.
	fixesTable
		whenSelectedItemChangedDo: [ :fix | self selectedFixChangedTo: fix ];
		selectIndex: 1
]

{ #category : 'initialization' }
IndependentFixesPresenter >> initializeWindow: aWindowPresenter [

	super initializeWindow: aWindowPresenter.
	aWindowPresenter
		title: 'Fixes to review';
		initialExtent: 590 @ 450;
		initialPosition: 15 @ 60
]

{ #category : 'accessing' }
IndependentFixesPresenter >> messageText [

	^ messageText
]

{ #category : 'private' }
IndependentFixesPresenter >> newPullRequestPresenterFor: aFix [
	"The window of Iceberg proposes the branch checked out and its last commit, which can be those of another fix."

	| presenter |
	presenter := IceGitHubCreatePullRequestPresenter
		             newApplication: self application
		             repository: aFix repository
		             credentials: IceGitHubAPI ensureCredentials
		             headRemote: aFix remote.
	presenter headBranchList selectItem: aFix branchName.
	presenter titlePanel text: aFix pullRequestTitle.
	presenter bodyPanel text: aFix pullRequestDescription.
	presenter onAccept: [ :pullRequest | self openPullRequest: pullRequest of: aFix ].
	^ presenter
]

{ #category : 'actions' }
IndependentFixesPresenter >> openPullRequest: aPullRequestDefinition of: aFix [
	"The useful part of an error of GitHub is in its body, for example that the branch already has a pull request."

	[ [ aFix openPullRequest: aPullRequestDefinition ] on: IceGitHubError do: [ :error | ^ self informPullRequestFailure: error messageText , String cr , error messageBody ] ]
		on: IceError
		do: [ :error | ^ self informPullRequestFailure: error description ].
	self refreshStates.
	[ aFix addPicturesToPullRequest ] on: Error do: [ :error | self informFailure: error messageText titled: 'The pull request is open without its pictures' ].
	WebBrowser openOn: aFix pullRequestUrl
]

{ #category : 'accessing' }
IndependentFixesPresenter >> pullRequestButton [

	^ pullRequestButton
]

{ #category : 'private' }
IndependentFixesPresenter >> refreshStates [

	fixesTable refresh.
	self updatePullRequestButton
]

{ #category : 'private' }
IndependentFixesPresenter >> selectedFixChangedTo: aFix [

	messageText text: (aFix ifNil: [ '' ] ifNotNil: [ aFix message ]).
	showButton enabled: aFix isNotNil.
	self updatePullRequestButton
]

{ #category : 'accessing' }
IndependentFixesPresenter >> showButton [

	^ showButton
]

{ #category : 'actions' }
IndependentFixesPresenter >> showSelectedFix [
	"Close the previous commit window first, because it would commit on the branch that is checked out now."

	| fix |
	commitBrowser ifNotNil: [ :browser | browser withWindowDo: [ :window | window close ] ].
	fix := fixesTable selectedItem.
	fix show.
	self refreshStates.
	commitBrowser := IceTipCommitBrowser onRepository: fix repository.
	commitBrowser commentPanel commentText text: fix message.
	commitBrowser asWindow
		initialExtent: 1300 @ 850;
		initialPosition: 620 @ 60;
		whenClosedDo: [
			commitBrowser := nil.
			self refreshStates ];
		open
]

{ #category : 'private' }
IndependentFixesPresenter >> updatePullRequestButton [

	| fix |
	fix := fixesTable selectedItem.
	pullRequestButton enabled: (fix isNotNil and: [ fix canOpenPullRequest ])
]

{ #category : 'actions' }
IndependentFixesPresenter >> writePullRequestOfSelectedFix [
	"Nothing is pushed until the user confirms the window."

	(self newPullRequestPresenterFor: fixesTable selectedItem) asModalWindow
		initialExtent: 900 @ 700;
		centeredRelativeTo: self window;
		open
]
