"value: the folder of a clone, value: its source folder, such as 'src', value: the name of its baseline, such as 'Chanel', value: the groups of the baseline to load, or an empty collection.
Load the project from the files of the clone, which is registered first in place of the other clones of the project.
If the image already has packages of the project, only those are updated, without the network and without the dependencies. Else, or if groups are given, the baseline is loaded first with its dependencies.
Answer a dictionary: if the baseline was loaded, the number of packages of the project in the image, those that are not in the image, and those that differ from the files. This last list must be empty."
[ :clonePath :sourceFolder :baselineName :groups |
	| sources names present fileSnapshot differs repository loadsBaseline |
	sources := clonePath asFileReference resolve: sourceFolder.
	names := ((sources directories select: [ :folder | (folder / 'package.st') exists ]) collect: [ :folder | folder basename ]) asSortedCollection asArray.
	present := [ names select: [ :name | PackageOrganizer default hasPackage: name ] ].
	fileSnapshot := [ :name | (TonelReader on: sources fileName: name) snapshot ].
	"Not with sets of definitions: two equal class definitions have different hashes when the order of their variables differs."
	differs := [ :name | ((fileSnapshot value: name) patchRelativeToBase: (MCPackage named: name) snapshot) isEmpty not ].
	(OpalCompiler new source: (FileLocator home / 'Library/Preferences/pharo/ai-agents-resources/skills/pharo-recipes/scripts/use-clone.st') contents withInternalLineEndings; evaluate) value: clonePath value: sourceFolder.
	loadsBaseline := groups isNotEmpty or: [ present value allSatisfy: [ :name | name beginsWith: 'BaselineOf' ] ].
	loadsBaseline ifTrue: [
		Metacello new
			baseline: baselineName;
			repository: 'tonel://' , sources fullName;
			silently;
			onConflictUseIncoming;
			onWarningLog;
			get;
			load: (groups ifEmpty: [ #( 'default' ) ]) ].
	"A class that moved to another package is removed by the first load, so a second one can be needed."
	#( 1 2 ) do: [ :attempt |
		(present value select: differs) ifNotEmpty: [ :different |
			| loader |
			loader := MCPackageLoader new.
			different do: [ :name | loader updatePackage: (MCPackage named: name) withSnapshot: (fileSnapshot value: name) ].
			[ loader load ] on: Error do: [ :error | attempt = 1 ifFalse: [ error pass ] ] ] ].
	"Without this, Iceberg shows as modified the packages that were just loaded."
	repository := IceRepository registry detect: [ :known | known location = clonePath asFileReference ].
	repository workingCopy refreshDirtyPackages.
	"The download of a font by Alexandrie turns this log on. Up to Pharo 14 an image saved with it stops when it starts again."
	ZnLogEvent stopLoggingToTranscript.
	Dictionary new
		at: 'loadedBaseline' put: loadsBaseline;
		at: 'numberOfPackages' put: present value size;
		at: 'absent' put: (names difference: present value) asArray;
		at: 'different' put: (present value select: differs) asArray;
		yourself ]
