"
I am a code editor to do quick checks, with the commands of a playground: do it, print it, inspect it, debug it, browse, senders, implementors and references, and their shortcuts.

Unlike the playground, I save nothing: my code is not in the history of the playground, and it is lost when the utilities bar is recreated. The variables of my code are kept between evaluations, as in a playground.
"
Class {
	#name : 'PharoPlaygroundPresenter',
	#superclass : 'StPresenter',
	#instVars : [
		'code'
	],
	#category : 'PharoSettings-Utilities',
	#package : 'PharoSettings-Utilities'
}

{ #category : 'accessing' }
PharoPlaygroundPresenter >> code [

	^ code
]

{ #category : 'layout' }
PharoPlaygroundPresenter >> defaultLayout [

	^ SpBoxLayout newTopToBottom
		  add: code;
		  yourself
]

{ #category : 'initialization' }
PharoPlaygroundPresenter >> initializePresenters [

	code := self newCode
		        beForScripting;
		        withoutLineNumbers;
		        placeholder: 'Quick checks, not saved in the history of the playground.';
		        yourself
]
