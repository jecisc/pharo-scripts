"value: the names of test packages, value: a file for the result. Run the tests in the background, and answer at once.
The first line of the file counts the tests, then each failure has its line."
[ :packageNames :resultPath |
	| file |
	file := resultPath asFileReference.
	file ensureDelete.
	[
		| report |
		report := String streamContents: [ :stream |
			          [
				          | suite result |
				          suite := TestSuite new.
				          packageNames do: [ :name |
					          (PackageOrganizer default packageNamed: name) definedClasses do: [ :testClass |
						          (testClass isTestCase and: [ testClass isAbstract not ]) ifTrue: [ suite addTests: testClass buildSuite tests ] ] ].
				          result := suite run.
				          stream nextPutAll: result printString; lf.
				          result failures , result errors do: [ :test | stream nextPutAll: test printString; lf ] ]
					          on: Error
					          do: [ :error | stream nextPutAll: 'STOPPED '; nextPutAll: error class name; space; nextPutAll: error messageText asString; lf ] ].
		file writeStreamDo: [ :stream | stream nextPutAll: report ] ] forkAt: Processor userBackgroundPriority named: 'Tests in the background'.
	#started ]
