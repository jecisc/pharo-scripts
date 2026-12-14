"
I list the fixes of the current review, held by `IndependentFix class>>#fixes`, so that the user can review and commit them one by one. For the selected fix, my button checks out its branch, loads its code and opens the commit window of Iceberg with the suggested message.

Only one commit window is open at a time, because such a window commits on the branch that is checked out when the user presses its button.

## Variables

### Instance variables

- **fixesTable** (`SpTablePresenter`): the fixes, with their repository, branch, commit subject and state.
- **messageText** (`SpTextPresenter`): the commit message of the selected fix.
- **showButton** (`SpButtonPresenter`): shows the selected fix.
- **commitBrowser** (`IceTipCommitBrowser`): the commit window of the last fix shown, nil once it is closed.
"
Class {
	#name : 'IndependentFixesPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'fixesTable',
		'messageText',
		'showButton',
		'commitBrowser'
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
		  add: fixesTable;
		  add: messageText height: 130;
		  add: showButton expand: false;
		  yourself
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
			               width: 110;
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
IndependentFixesPresenter >> selectedFixChangedTo: aFix [

	messageText text: (aFix ifNil: [ '' ] ifNotNil: [ aFix message ]).
	showButton enabled: aFix isNotNil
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
	fixesTable refresh.
	commitBrowser := IceTipCommitBrowser onRepository: fix repository.
	commitBrowser commentPanel commentText text: fix message.
	commitBrowser asWindow
		initialExtent: 1300 @ 850;
		initialPosition: 620 @ 60;
		whenClosedDo: [
			commitBrowser := nil.
			fixesTable refresh ];
		open
]
