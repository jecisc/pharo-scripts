"
I test PharoPlaygroundPresenter.
"
Class {
	#name : 'PharoPlaygroundPresenterTest',
	#superclass : 'TestCase',
	#instVars : [
		'presenter'
	],
	#category : 'PharoSettings-Utilities-Tests',
	#package : 'PharoSettings-Utilities-Tests'
}

{ #category : 'helpers' }
PharoPlaygroundPresenterTest >> evaluate: aString [

	^ presenter code
		  evaluate: aString
		  onCompileError: [ self fail: 'Compilation error' ]
		  onError: [ :error | self fail: error messageText ]
]

{ #category : 'running' }
PharoPlaygroundPresenterTest >> setUp [

	super setUp.
	presenter := PharoPlaygroundPresenter new
]

{ #category : 'tests' }
PharoPlaygroundPresenterTest >> testKeepsTheVariablesBetweenEvaluations [

	self evaluate: 'answer := 41'.
	self assert: (self evaluate: 'answer + 1') equals: 42
]

{ #category : 'tests' }
PharoPlaygroundPresenterTest >> testOffersTheCommandsOfAPlayground [

	| commandNames |
	commandNames := presenter code rootCommandsGroup allCommands collect: [ :command | command name ].
	self assertCollection: commandNames includesAll: #( 'Do it' 'Print it' 'Inspect it' 'Debug it' 'Browse full class' 'Senders of it' 'Implementors of it' 'References to it' )
]

{ #category : 'tests' }
PharoPlaygroundPresenterTest >> testUsesThePharoApplication [
	"The browsers opened by the commands, such as senders and implementors, need the application of the Pharo tools."

	self assert: presenter application equals: StPharoApplication current
]
