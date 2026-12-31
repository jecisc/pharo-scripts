Class {
	#name : 'BackgroundCommandTest',
	#superclass : 'TestCase',
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'tests' }
BackgroundCommandTest >> testAnswersTheOutput [

	self assert: (BackgroundCommand line: 'echo first; echo second >&2') run equals: (String lf join: #( 'first' 'second' ))
]

{ #category : 'tests' }
BackgroundCommandTest >> testFailureTellsTheOutput [

	self
		should: [ (BackgroundCommand line: 'echo "No route to host" >&2; exit 3') run ]
		raise: IndependentFixError
		whoseDescriptionIncludes: 'No route to host'
		description: 'The error should say why the command fails'
]

{ #category : 'tests' }
BackgroundCommandTest >> testGivesUpAfterTheTimeLimit [

	| duration |
	duration := [
		            self
			            should: [
					            (BackgroundCommand line: 'sleep 5')
						            timeLimit: 300 milliSeconds;
						            run ]
			            raise: IndependentFixError ] timeToRun.
	self assert: duration < 3 seconds
]

{ #category : 'tests' }
BackgroundCommandTest >> testOtherProcessesRunMeanwhile [

	| count process |
	count := 0.
	process := [
		           [
			           count := count + 1.
			           20 milliSeconds wait ] repeat ] fork.
	[ (BackgroundCommand line: 'sleep 1') run ] ensure: [ process terminate ].
	self assert: count > 10
]
