Extension { #name : 'PackageOrganizer' }

{ #category : '*PharoSettings12' }
PackageOrganizer class >> includingSubstring: aString [
	^ self default packages select: [ :p | p name includesSubstring: aString ]
]

{ #category : '*PharoSettings12' }
PackageOrganizer class >> startingWith: aString [
	^ self default packages select: [ :p | p name beginsWith: aString ]
]
