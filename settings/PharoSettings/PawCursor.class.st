"
A cursor looking like a paw.
"
Class {
	#name : 'PawCursor',
	#superclass : 'Cursor',
	#category : 'PharoSettings',
	#package : 'PharoSettings'
}

{ #category : 'query' }
PawCursor class >> beCurrent [
	self initNormalWithMask
]

{ #category : 'initialization - private' }
PawCursor class >> initNormal [
	"A paw seen from above, leaning to the top left. Its inner left toe sits a bit further from the pad and is a bit longer than the others: its tip is the click point.
	Each row is 24 pixels wide and is shifted to the left of a 32 bit word as Form expects."

	NormalCursor := Cursor
		extent: 24 @ 24
		depth: 1
		fromArray: (#(
			2r000000000000000000000000
			2r000000000110000000000000
			2r001100001111000000000000
			2r011110001111000000000000
			2r011111001111001110000000
			2r001111000110011110000000
			2r000111000000011110000000
			2r000000000000011110000000
			2r000000000000000000000000
			2r000100000111100000000000
			2r011111001111110000000000
			2r011111001111111000000000
			2r001111001111111000000000
			2r000000001111111000000000
			2r000000001111111000000000
			2r000000000111100000000000
			2r000000000000000000000000
			2r000000000000000000000000
			2r000000000000000000000000
			2r000000000000000000000000
			2r000000000000000000000000
			2r000000000000000000000000
			2r000000000000000000000000
			2r000000000000000000000000) collect: [ :row | row bitShift: 8 ])
		offset: -2 @ -2
]

{ #category : 'initialization - private' }
PawCursor class >> initNormalWithMask [
	"Cursor initNormalWithMask.  Cursor normal show"

	"Next two lines work simply for any cursor..."

	self initNormal.
	NormalCursor := CursorWithMask derivedFrom: NormalCursor
]
