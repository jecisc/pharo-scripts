"
I represent one commit of an `IndependentFix`, prepared by an agent and made by the user. I hold its message and its code until then.

## Implementation Notes

- I keep the code of each package before and after me, not only after. The difference between the two is my change. `IndependentFixCommit>>#rebaseOn:` merges it with the code that is really there when my turn comes: the user can have corrected the commits before me, or the branch can start from a newer commit.
- When I change a definition that was corrected before me, my code wins and the definition is added to my conflicts. Clearing `IndependentFixCommit>>#conflicts` is left to who checked them.

## Variables

### Instance variables

- **message** (`String`): the suggested commit message. Its first line is the subject.
- **previousSnapshots** (`Dictionary of String to MCSnapshot`): the code before me of the packages I change, by package name.
- **snapshots** (`Dictionary of String to MCSnapshot`): the code of the same packages with my change. Empty once I am committed.
- **conflicts** (`Set of String`): the definitions of an earlier commit that my change overwrites.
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
		'isCommitted'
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

{ #category : 'actions' }
IndependentFixCommit >> forgetChanges [

	previousSnapshots := Dictionary new.
	snapshots := Dictionary new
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

{ #category : 'accessing' }
IndependentFixCommit >> message [

	^ message
]

{ #category : 'accessing' }
IndependentFixCommit >> message: aString [

	message := aString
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
