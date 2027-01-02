"value: a source folder with Tonel packages. Load the packages that the image has and that differ from the files, without the network and without the dependencies.
Answer the number of packages loaded, the ones that still differ from the files (this list must be empty), then the ones that the image does not have. These are not loaded, because the baseline can leave them out: load the ones you need with the baseline."
[ :sourcePath |
	| sources names missing differs different loaded attempts |
	sources := sourcePath asFileReference.
	names := ((sources directories select: [ :folder | (folder / 'package.st') exists ]) collect: [ :folder | folder basename ]) asSortedCollection asArray.
	missing := names reject: [ :name | (MCPackage named: name) hasWorkingCopy ].
	differs := [ :name | ((TonelReader on: sources fileName: name) snapshot patchRelativeToBase: (MCPackage named: name) snapshot) isEmpty not ].
	different := (names copyWithoutAll: missing) select: differs.
	loaded := different.
	attempts := 0.
	"A class that moved to another package is removed by the first load, so a second one of all these packages can be needed."
	[ different isNotEmpty and: [ attempts < 2 ] ] whileTrue: [
		| loader |
		loader := MCPackageLoader new.
		loaded do: [ :name | loader updatePackage: (MCPackage named: name) withSnapshot: (TonelReader on: sources fileName: name) snapshot ].
		attempts := attempts + 1.
		[ loader load ] on: Error do: [ :error | attempts = 1 ifFalse: [ error pass ] ].
		different := loaded select: differs ].
	{ loaded size. different. missing } ]
