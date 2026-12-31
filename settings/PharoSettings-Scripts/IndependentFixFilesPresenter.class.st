"
I show the changes of the files that belong to the commit to review of an `IndependentFix`, and that the commit window of Iceberg does not show: the documentation, or the packages that the image cannot load.

I also commit them when the commit changes no code, because Iceberg refuses such a commit. Otherwise, the commit made from Iceberg takes them. `IndependentFixesPresenter` opens me.

## Variables

### Instance variables

- **fix** (`IndependentFix`): the fix, which must be shown.
- **diffText** (`SpTextPresenter`): the changes, as git writes them, with the deleted lines in red and the added ones in green.
- **messageText** (`SpTextPresenter`): the message of the commit, that the user can correct.
- **commitButton** (`SpButtonPresenter`): commits the files. Only enabled when the commit changes no code.
"
Class {
	#name : 'IndependentFixFilesPresenter',
	#superclass : 'SpPresenter',
	#instVars : [
		'fix',
		'diffText',
		'messageText',
		'commitButton'
	],
	#category : 'PharoSettings-Scripts-FixesReview',
	#package : 'PharoSettings-Scripts',
	#tag : 'FixesReview'
}

{ #category : 'instance creation' }
IndependentFixFilesPresenter class >> on: aFix [

	^ (self basicNew setModelBeforeInitialization: aFix) initialize
]

{ #category : 'private' }
IndependentFixFilesPresenter >> attributesOfChange: aLine [

	(aLine beginsWith: '-') ifTrue: [ ^ { (TextColor color: self theme dangerTextColor) } ].
	(aLine beginsWith: '+') ifTrue: [ ^ { (TextColor color: self theme successTextColor) } ].
	^ #(  )
]

{ #category : 'private' }
IndependentFixFilesPresenter >> colorDiff: aString [
	"Only the lines after a @@ are changes. Before it, the names of the files start with --- and +++ too.
	The attributes are given all at once, because adding them line by line to a text takes seconds on a long diff."

	| lines isInChanges attributes contents |
	lines := aString lines.
	isInChanges := false.
	attributes := lines collect: [ :line |
			              (line beginsWith: 'diff --git ') ifTrue: [ isInChanges := false ].
			              (line beginsWith: '@@') ifTrue: [ isInChanges := true ].
			              isInChanges
				              ifTrue: [ self attributesOfChange: line ]
				              ifFalse: [ #(  ) ] ].
	contents := String streamContents: [ :stream |
			            lines do: [ :line |
					            stream
						            nextPutAll: line;
						            cr ] ].
	^ Text string: contents runs: (RunArray runs: (lines collect: [ :line | line size + 1 ]) values: attributes)
]

{ #category : 'actions' }
IndependentFixFilesPresenter >> commit [

	[ fix commitFilesWithMessage: messageText text asString ]
		on: IndependentFixError
		do: [ :error |
			^ self application newInform
				  title: 'The files are not committed';
				  message: error messageText;
				  openModal ].
	self withWindowDo: [ :window | window close ]
]

{ #category : 'accessing' }
IndependentFixFilesPresenter >> commitButton [

	^ commitButton
]

{ #category : 'layout' }
IndependentFixFilesPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  spacing: 5;
		  add: (SpPanedLayout newTopToBottom
			   positionOfSlider: 75 percent;
			   add: diffText;
			   add: messageText;
			   yourself);
		  add: commitButton expand: false;
		  yourself
]

{ #category : 'accessing' }
IndependentFixFilesPresenter >> diffText [

	^ diffText
]

{ #category : 'initialization' }
IndependentFixFilesPresenter >> initializePresenters [

	diffText := self newText
		            beNotEditable;
		            text: (self colorDiff: fix diffOfFiles);
		            yourself.
	messageText := self newText
		               text: fix message;
		               yourself.
	commitButton := self newButton
		                label: 'Commit';
		                help: 'Commits the files when the commit changes no code. Otherwise, commit from the window of Iceberg: these files go in the same commit.';
		                enabled: fix hasOnlyFilesToCommit;
		                action: [ self commit ];
		                yourself
]

{ #category : 'initialization' }
IndependentFixFilesPresenter >> initializeWindow: aWindowPresenter [

	super initializeWindow: aWindowPresenter.
	aWindowPresenter
		title: 'Files of ' , fix repository name , ' branch ' , fix branchName;
		initialExtent: 1300 @ 850;
		initialPosition: 680 @ 60
]

{ #category : 'accessing' }
IndependentFixFilesPresenter >> messageText [

	^ messageText
]

{ #category : 'initialization' }
IndependentFixFilesPresenter >> setModelBeforeInitialization: aFix [

	fix := aFix
]
