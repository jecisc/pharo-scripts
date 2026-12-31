"
I run a shell command in the background and wait for its end without stopping the other processes of the image. `LibC` runs a command in the only thread of the image, so a command that waits for the network freezes all of it.

My command writes its output and its exit status in a temporary folder, where I read them.

## Variables

### Instance variables

- **line** (`String`): the command. It can have several lines.
- **timeLimit** (`Duration`): how long I wait for the end of the command.
- **folder** (`FileReference`): the temporary folder of the command. Nil until I run.
"
Class {
	#name : 'BackgroundCommand',
	#superclass : 'Object',
	#instVars : [
		'line',
		'timeLimit',
		'folder'
	],
	#category : 'PharoSettings-Scripts-FixesReview',
	#package : 'PharoSettings-Scripts',
	#tag : 'FixesReview'
}

{ #category : 'instance creation' }
BackgroundCommand class >> line: aString [

	^ self new
		  line: aString;
		  yourself
]

{ #category : 'initialization' }
BackgroundCommand >> initialize [

	super initialize.
	timeLimit := 5 minutes
]

{ #category : 'accessing' }
BackgroundCommand >> line: aString [

	line := aString
]

{ #category : 'private' }
BackgroundCommand >> readOutput [

	| output status |
	output := (folder / 'output') contents trimRight.
	status := (folder / 'status') contents trimBoth.
	folder ensureDeleteAll.
	status = '0' ifFalse: [ IndependentFixError signal: output ].
	^ output
]

{ #category : 'running' }
BackgroundCommand >> run [
	"Answer what the command writes, errors included. Signal an error with it when the command fails."

	folder := (FileLocator temp / UUID new asString36) asFileReference ensureCreateDirectory.
	self start.
	self waitForTheEnd.
	^ self readOutput
]

{ #category : 'private' }
BackgroundCommand >> start [
	"The status is moved in place once it is written, so that I never read an empty one."

	folder / 'command.sh' writeStreamDo: [ :stream |
			stream
				<< line;
				lf ].
	LibC runCommand: 'cd "' , folder fullName , '" && (sh command.sh > output 2>&1 < /dev/null; echo $? > ending; mv ending status) > /dev/null 2>&1 &'
]

{ #category : 'accessing' }
BackgroundCommand >> timeLimit: aDuration [
	"How long to wait for the end of the command. I do not kill the command after it."

	timeLimit := aDuration
]

{ #category : 'private' }
BackgroundCommand >> waitForTheEnd [
	"Waiting with a delay leaves the other processes of the image run, unlike waiting in a call to a library."

	| deadline |
	deadline := DateAndTime now + timeLimit.
	[ (folder / 'status') exists ] whileFalse: [
			DateAndTime now > deadline ifTrue: [ IndependentFixError signal: 'No answer after ' , timeLimit humanReadablePrintString , '. The command can still end later: ' , line ].
			100 milliSeconds wait ]
]
