"value: the clone of the project, value: its source folder, such as 'src'.
Load the project from the clone, with Chanel, point Iceberg to the clone, then list the manual checks. It changes no code of the project. Send it before the first fix.
Answer the packages that differ from the clone (there must be none), the packages of the clone that are not loaded, and the manual checks."
[ :clonePath :sourceFolder |
	| source folderNames baselineName useClone repository packageNames |
	source := clonePath asFileReference / sourceFolder.
	folderNames := (source directories collect: #basename) reject: [ :name | name beginsWith: '.' ].
	baselineName := folderNames detect: [ :name | name beginsWith: 'BaselineOf' ].
	Metacello new
		baseline: (baselineName withoutPrefix: 'BaselineOf');
		repository: 'tonel://' , source fullName;
		onConflictUseIncoming;
		load.
	Metacello new
		githubUser: 'jecisc' project: 'Chanel' commitish: 'v3.x.x' path: 'src';
		baseline: 'Chanel';
		onConflictUseLoaded;
		load: 'Tooling'.
	ZnLogEvent stopLoggingToTranscript.
	useClone := OpalCompiler new source: (FileLocator home / 'Library/Preferences/pharo/ai-agents-resources/skills/pharo-recipes/scripts/use-clone.st') contents withInternalLineEndings; evaluate.
	useClone value: clonePath value: sourceFolder.
	repository := IceRepository registry detect: [ :known | known location = clonePath asFileReference ].
	packageNames := folderNames select: [ :name | PackageOrganizer default hasPackage: name ].
	String streamContents: [ :stream |
		stream << 'Different from the clone: ' << (', ' join: (repository modifiedPackages collect: #name)); lf.
		stream << 'Not loaded: ' << (', ' join: (folderNames difference: packageNames) sorted); lf.
		stream << ((Smalltalk globals at: #ChanelManualChecks) on: (packageNames collect: [ :name | PackageOrganizer default packageNamed: name ])) contents ] ]
