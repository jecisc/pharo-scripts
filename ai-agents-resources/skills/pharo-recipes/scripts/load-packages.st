"value: a source folder with Tonel packages. Load all its packages, without the network and without the dependencies.
Answer the number of packages, then the ones that still differ from the files: this list must be empty."
[ :sourcePath |
	| sources names different attempts |
	sources := sourcePath asFileReference.
	names := ((sources directories select: [ :folder | (folder / 'package.st') exists ]) collect: [ :folder | folder basename ]) asSortedCollection asArray.
	attempts := 0.
	"A class that moved to another package is removed by the first load, so a second one can be needed."
	[
		| loader |
		loader := MCPackageLoader new.
		names do: [ :name | loader updatePackage: (MCPackage named: name) withSnapshot: (TonelReader on: sources fileName: name) snapshot ].
		attempts := attempts + 1.
		[ loader load ] on: Error do: [ :error | attempts = 1 ifFalse: [ error pass ] ].
		different := names reject: [ :name | (MCPackage named: name) snapshot definitions asSet = (TonelReader on: sources fileName: name) snapshot definitions asSet ].
		different isNotEmpty and: [ attempts < 2 ] ] whileTrue.
	{ names size. different } ]
