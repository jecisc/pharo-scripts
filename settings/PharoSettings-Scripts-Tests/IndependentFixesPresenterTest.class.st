Class {
	#name : 'IndependentFixesPresenterTest',
	#superclass : 'IndependentFixTest',
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'helpers' }
IndependentFixesPresenterTest >> linesOf: aText coloredWith: aColor [
	"The lines whose first character has this color."

	| position |
	position := 1.
	^ Array streamContents: [ :stream |
			  aText asString linesDo: [ :line |
					  (line isNotEmpty and: [ (aText attributesAt: position) includes: (TextColor color: aColor) ]) ifTrue: [ stream nextPut: line ].
					  position := position + line size + 1 ] ]
]

{ #category : 'helpers' }
IndependentFixesPresenterTest >> rowsOf: aPresenter [
	"What the user reads in the table."

	^ aPresenter fixesTable items collect: [ :fix | aPresenter fixesTable columns collect: [ :column | column evaluation value: fix ] ]
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testChangeRequestIsShown [

	| presenter |
	presenter := IndependentFixesPresenter new.
	presenter requestChange: 'Rename the method'.
	self assert: firstFix commitToReview changeRequest equals: 'Rename the method'.
	self assert: (presenter notesText text asString includesSubstring: 'Rename the method').
	presenter requestChange: ' '.
	self deny: firstFix hasChangeRequest.
	self assertEmpty: presenter notesText text
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFilesOfTheCommitAreNamed [

	| presenter |
	self prepareTwoCommitsOfFiles.
	firstFix show.
	presenter := IndependentFixesPresenter new.
	self assert: (presenter notesText text asString includesSubstring: 'NOTES.md').
	self assert: presenter filesButton isEnabled.
	presenter fixesTable selectItem: secondFix.
	self assertEmpty: presenter notesText text.
	self deny: presenter filesButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFilesWindowColorsTheChanges [
	"A deleted line that starts with two dashes looks like the header of a file."

	| presenter theme deleted added |
	self commitFileOnAllBranches.
	self writeFile: 'NOTES.md' contents: (String lf join: #( 'same' '-- old' )).
	self git: 'commit -am "Change notes"'.
	#( 'first-fix' 'second-fix' ) do: [ :name | self git: 'branch -f ' , name , ' HEAD' ].
	self recreateFixes.
	firstFix show.
	self stageFile: 'NOTES.md' contents: (String lf join: #( 'same' '++ new' )).
	firstFix keepChanges.
	presenter := IndependentFixFilesPresenter on: firstFix.
	theme := presenter theme.
	deleted := self linesOf: presenter diffText text coloredWith: theme dangerTextColor.
	added := self linesOf: presenter diffText text coloredWith: theme successTextColor.
	self assert: deleted equals: #( '--- old' ).
	self assert: added equals: #( '+++ new' )
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFilesWindowCommitsTheFiles [

	| presenter |
	self prepareTwoCommitsOfFiles.
	firstFix show.
	presenter := IndependentFixFilesPresenter on: firstFix.
	self assert: (presenter diffText text asString includesSubstring: '+first').
	self deny: presenter commitButton isEnabled.
	self commit: firstFix message.
	firstFix show.
	presenter := IndependentFixFilesPresenter on: firstFix.
	self assert: (presenter diffText text asString includesSubstring: 'New file.md').
	self assert: presenter messageText text asString equals: 'Second commit'.
	self assert: presenter commitButton isEnabled.
	presenter messageText text: 'Corrected'.
	presenter commit.
	self assert: firstFix isCommitted.
	self assert: repository headCommit comment trimBoth equals: 'Corrected'
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFirstFixIsSelected [

	| presenter |
	firstFix message: 'Fix the first mock'.
	presenter := IndependentFixesPresenter new.
	self assert: presenter messageText text asString equals: 'Fix the first mock'.
	self assert: presenter showButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testFirstFixNotCommittedIsSelected [

	self commitFirstFix.
	secondFix message: 'Fix the second mock'.
	self assert: IndependentFixesPresenter new messageText text asString equals: 'Fix the second mock'
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testNotesAreShown [

	| presenter |
	firstFix notes: 'Do not open the pull request before another is integrated.'.
	presenter := IndependentFixesPresenter new.
	self assert: (presenter notesText text asString includesSubstring: 'before another is integrated').
	presenter fixesTable selectItem: secondFix.
	self assertEmpty: presenter notesText text
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testNothingToShowWithoutFix [

	| presenter |
	IndependentFix reset.
	presenter := IndependentFixesPresenter new.
	self deny: presenter showButton isEnabled.
	self deny: presenter pullRequestButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testProgressOfTheCommitsIsShown [

	| presenter |
	self prepareTwoCommits.
	firstFix show.
	self commit: firstFix message.
	presenter := IndependentFixesPresenter new.
	self assert: ((self rowsOf: presenter) first includes: '2/2').
	self assert: ((self rowsOf: presenter) second includes: '1/1').
	self assert: presenter messageText text asString equals: 'Second commit'
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testPullRequestCanBeOpenedAgainAfterAnError [

	| presenter |
	self addRemote.
	self commitFirstFix.
	presenter := IndependentFixesPresenterMock new.
	presenter inBackground: [ ConnectionTimedOut signal: 'GitHub does not answer' ] describedBy: 'opening the pull request' of: firstFix.

	self waitForNetworkTaskOf: firstFix.
	self assert: firstFix canOpenPullRequest.
	self assert: (presenter failure includesSubstring: 'GitHub does not answer')
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testPullRequestIsOpenedInTheBackground [

	| presenter answer |
	self addRemote.
	self commitFirstFix.
	presenter := IndependentFixesPresenter new.
	answer := Semaphore new.
	presenter
		inBackground: [
				firstFix openPullRequest: (self newPullRequestThatDoes: [
							 answer wait.
							 { ('html_url' -> 'https://example.com/pull/1') } asDictionary ]) ]
		describedBy: 'opening the pull request'
		of: firstFix.

	self assert: firstFix state equals: 'opening the pull request'.
	self deny: firstFix canOpenPullRequest.
	answer signal.
	self waitForNetworkTaskOf: firstFix.
	self assert: firstFix state equals: 'pull request open'
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testPullRequestNeedsACommit [

	| presenter |
	presenter := IndependentFixesPresenter new.
	self deny: presenter pullRequestButton isEnabled.
	self commitFirstFix.
	presenter refreshFixes.
	self assert: presenter pullRequestButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testRefreshAfterTheSelectedFixIsRemoved [

	| presenter |
	presenter := IndependentFixesPresenter new.
	presenter fixesTable selectItem: secondFix.
	IndependentFix fixes remove: secondFix.
	presenter refreshFixes.
	self assert: presenter fixesTable items size equals: 1.
	self assert: presenter fixesTable selectedItem equals: firstFix.
	IndependentFix fixes removeAll.
	presenter refreshFixes.
	self deny: presenter showButton isEnabled
]

{ #category : 'tests' }
IndependentFixesPresenterTest >> testRefreshKeepsTheSelectedFix [

	| presenter |
	presenter := IndependentFixesPresenter new.
	presenter fixesTable selectItem: secondFix.
	IndependentFix fixes remove: firstFix.
	presenter refreshFixes.
	self assert: presenter fixesTable selectedItem equals: secondFix
]

{ #category : 'helpers' }
IndependentFixesPresenterTest >> waitForNetworkTaskOf: aFix [

	| deadline |
	deadline := DateAndTime now + 10 seconds.
	[ aFix networkTask isNotNil and: [ DateAndTime now < deadline ] ] whileTrue: [ 20 milliSeconds wait ].
	self assert: aFix networkTask isNil
]
