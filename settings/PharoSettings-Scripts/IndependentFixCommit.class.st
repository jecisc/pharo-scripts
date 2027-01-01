"
I represent one commit of an `IndependentFix`, prepared by an agent and made by the user. I hold its message, its code and its other files until then.

## Implementation Notes

- I keep the code of each package before and after me, not only after. The difference between the two is my change. `IndependentFixCommit>>#rebaseOn:` merges it with the code that is really there when my turn comes: the user can have corrected the commits before me, or the branch can start from a newer commit.
- I do the same for the files, whose lines are merged by git. Only their contents are kept: a new file loses its permission to be executed.
- When I change a definition that was corrected before me, my code wins and the definition is added to my conflicts. Clearing `IndependentFixCommit>>#conflicts` is left to who checked them.

## Variables

### Instance variables

- **message** (`String`): the suggested commit message. Its first line is the subject.
- **previousSnapshots** (`Dictionary of String to MCSnapshot`): the code before me of the packages I change, by package name.
- **snapshots** (`Dictionary of String to MCSnapshot`): the code of the same packages with my change. Empty once I am committed.
- **previousFiles** (`Dictionary of String to ByteArray`): the contents before me of the files I change that are not in a loaded package, by path in the clone. The contents are `nil` when I add the file.
- **files** (`Dictionary of String to ByteArray`): the contents of the same files with my change. They are `nil` when I remove the file. Empty once I am committed.
- **conflicts** (`Set of String`): the definitions and the files of an earlier commit that my change overwrites.
- **changeRequest** (`String`): what the user asked to change in me. Nil without a request.
- **isCommitted** (`Boolean`): whether the user made me.
"
Class {
	#name : 'IndependentFixCommit',
	#superclass : 'Object',
	#instVars : [
		'message',
		'previousSnapshots',
		'snapshots',
		'conflicts',
		'changeRequest',
		'isCommitted',
		'previousFiles',
		'files'
	],
	#category : 'PharoSettings-Scripts-FixesReview',
	#package : 'PharoSettings-Scripts',
	#tag : 'FixesReview'
}

{ #category : 'instance creation' }
IndependentFixCommit class >> message: aString [

	^ self new
		  message: aString;
		  yourself
]

{ #category : 'actions' }
IndependentFixCommit >> beCommitted [
	"The branch holds my code now, so I do not need to keep it."

	isCommitted := true.
	conflicts := Set new.
	self forgetChanges
]

{ #category : 'actions' }
IndependentFixCommit >> bePending [

	isCommitted := false
]

{ #category : 'accessing' }
IndependentFixCommit >> body [

	^ (String cr join: message lines allButFirst) trim
]

{ #category : 'actions' }
IndependentFixCommit >> changeFileNamed: aName from: someBytes to: otherBytes [
	"Keep the contents of a file before and after me, unless I do not change it. The contents are nil when the file does not exist."

	someBytes = otherBytes ifTrue: [
		previousFiles removeKey: aName ifAbsent: [ ].
		files removeKey: aName ifAbsent: [ ].
		^ self ].
	previousFiles at: aName put: someBytes.
	files at: aName put: otherBytes
]

{ #category : 'actions' }
IndependentFixCommit >> changePackageNamed: aName from: aSnapshot to: anotherSnapshot [
	"Keep the code of a package before and after me, unless I do not change it."

	(anotherSnapshot patchRelativeToBase: aSnapshot) isEmpty ifTrue: [
			previousSnapshots removeKey: aName ifAbsent: [ ].
			snapshots removeKey: aName ifAbsent: [ ].
			^ self ].
	previousSnapshots at: aName put: aSnapshot.
	snapshots at: aName put: anotherSnapshot
]

{ #category : 'accessing' }
IndependentFixCommit >> changeRequest [

	^ changeRequest
]

{ #category : 'accessing' }
IndependentFixCommit >> changeRequest: aStringOrNil [

	changeRequest := aStringOrNil
]

{ #category : 'accessing' }
IndependentFixCommit >> conflicts [

	^ conflicts
]

{ #category : 'accessing' }
IndependentFixCommit >> fileNames [

	^ files keys asArray sorted
]

{ #category : 'accessing' }
IndependentFixCommit >> files [

	^ files
]

{ #category : 'actions' }
IndependentFixCommit >> forgetChanges [

	self
		forgetCode;
		forgetFiles
]

{ #category : 'actions' }
IndependentFixCommit >> forgetCode [

	previousSnapshots := Dictionary new.
	snapshots := Dictionary new
]

{ #category : 'actions' }
IndependentFixCommit >> forgetFiles [

	previousFiles := Dictionary new.
	files := Dictionary new
]

{ #category : 'testing' }
IndependentFixCommit >> hasChangeRequest [

	^ changeRequest isNotNil
]

{ #category : 'initialization' }
IndependentFixCommit >> initialize [

	super initialize.
	isCommitted := false.
	conflicts := Set new.
	self forgetChanges
]

{ #category : 'testing' }
IndependentFixCommit >> isCommitted [

	^ isCommitted
]

{ #category : 'private' }
IndependentFixCommit >> merge: someBytes in: aFolder option: aString [
	"Answer nil when git cannot merge."

	| file result |
	file := aFolder / 'mine'.
	file
		ensureDelete;
		binaryWriteStreamDo: [ :stream | stream nextPutAll: someBytes ].
	result := LibC resultOfCommand: 'cd "' , aFolder fullName , '" && git merge-file -q ' , aString , ' mine previous base 2>&1 && echo merged'.
	^ (result trimRight endsWith: 'merged')
		  ifTrue: [ file binaryReadStreamDo: [ :stream | stream upToEnd ] ]
		  ifFalse: [ nil ]
]

{ #category : 'private' }
IndependentFixCommit >> mergeFileNamed: aName on: baseContents [
	"Git merges the lines. My lines win when both changed the same ones, and my whole file when it cannot be merged, such as a picture or a file that was removed."

	| mine previous folder |
	mine := files at: aName.
	previous := previousFiles at: aName.
	mine = baseContents ifTrue: [ ^ mine ].
	({
		 mine.
		 previous.
		 baseContents } includes: nil) ifTrue: [
			conflicts add: aName.
			^ mine ].
	folder := (FileLocator temp / UUID new asString36) asFileReference ensureCreateDirectory.
	^ [
		  {
			  ('previous' -> previous).
			  ('base' -> baseContents) } do: [ :file | folder / file key binaryWriteStreamDo: [ :stream | stream nextPutAll: file value ] ].
		  (self merge: mine in: folder option: '') ifNil: [
			  conflicts add: aName.
			  (self merge: mine in: folder option: '--ours') ifNil: [ mine ] ] ] ensure: [ folder ensureDeleteAll ]
]

{ #category : 'accessing' }
IndependentFixCommit >> message [

	^ message
]

{ #category : 'accessing' }
IndependentFixCommit >> message: aString [

	message := aString
]

{ #category : 'actions' }
IndependentFixCommit >> rebaseFilesOn: aBlock [
	"Do for my files what #rebaseOn: does for my packages. The block gives the contents that come before me now for a file name."

	files copy keysAndValuesDo: [ :name :contents |
		| base |
		base := aBlock value: name.
		self changeFileNamed: name from: base to: (base = (previousFiles at: name)
			 ifTrue: [ contents ]
			 ifFalse: [ self mergeFileNamed: name on: base ]) ]
]

{ #category : 'actions' }
IndependentFixCommit >> rebaseOn: aBlock [
	"Merge my changes with the code that comes before me now, which the block gives for a package name. What was corrected since I was written is kept, except when I change the same definition: mine wins, and it is added to my conflicts to be checked."

	snapshots copy keysAndValuesDo: [ :name :snapshot |
			| base merger |
			base := aBlock value: name.
			merger := MCThreeWayMerger new
				          addBaseSnapshot: base;
				          applyPatch: (snapshot patchRelativeToBase: (previousSnapshots at: name));
				          yourself.
			merger conflicts do: [ :operation |
					operation definition isOrganizationDefinition ifFalse: [ conflicts add: operation definition summary ].
					operation chooseRemote ].
			self changePackageNamed: name from: base to: merger mergedSnapshot ]
]

{ #category : 'accessing' }
IndependentFixCommit >> snapshots [

	^ snapshots
]

{ #category : 'accessing' }
IndependentFixCommit >> title [
	"The first line of my message is the subject of the commit."

	^ message lines first
]
