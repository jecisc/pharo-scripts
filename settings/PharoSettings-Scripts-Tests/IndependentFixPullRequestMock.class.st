"
I am a pull request that is never sent to GitHub. My block gives the answer of GitHub instead.

## Variables

### Instance variables

- **sendBlock** (`BlockClosure`): evaluated instead of sending the pull request. It answers the data of the pull request or signals an error.
"
Class {
	#name : 'IndependentFixPullRequestMock',
	#superclass : 'IceGitHubPullRequestDefinition',
	#instVars : [
		'sendBlock'
	],
	#category : 'PharoSettings-Scripts-Tests-FixesReview',
	#package : 'PharoSettings-Scripts-Tests',
	#tag : 'FixesReview'
}

{ #category : 'actions' }
IndependentFixPullRequestMock >> send [

	^ sendBlock value
]

{ #category : 'accessing' }
IndependentFixPullRequestMock >> sendBlock: aBlock [

	sendBlock := aBlock
]
