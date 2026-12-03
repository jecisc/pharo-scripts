"
I am a utility of the utilities bar to do quick checks in a code editor whose code is not saved in the history of the playground (see PharoPlaygroundPresenter).
"
Class {
	#name : 'PharoPlaygroundUtility',
	#superclass : 'UtilitiesBarUtility',
	#category : 'PharoSettings-Utilities',
	#package : 'PharoSettings-Utilities'
}

{ #category : 'building' }
PharoPlaygroundUtility >> newPresenter [

	^ PharoPlaygroundPresenter new
]

{ #category : 'accessing' }
PharoPlaygroundUtility >> priority [

	^ 60
]

{ #category : 'accessing' }
PharoPlaygroundUtility >> title [

	^ 'Playground'
]
