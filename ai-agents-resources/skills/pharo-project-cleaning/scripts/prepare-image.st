"value: the clone of the project, value: its source folder, such as 'src'.
Load Chanel, then the project from the clone, point Iceberg to the clone, then list the manual checks. It changes no code of the project. Send it before the first fix.
Answer the packages that differ from the clone (there must be none), the packages of the clone that are not loaded, and the manual checks."
[ :clonePath :sourceFolder |
	| loadChanel source folderNames baselineName useClone repository packageNames |
	source := clonePath asFileReference / sourceFolder.
	folderNames := (source directories collect: #basename) reject: [ :name | name beginsWith: '.' ].
	baselineName := folderNames detect: [ :name | name beginsWith: 'BaselineOf' ].
	loadChanel := [ :version |
		Metacello new
			githubUser: 'jecisc' project: 'Chanel' commitish: version path: 'src';
			baseline: 'Chanel';
			onConflictUseIncoming;
			onWarningLog;
			silently;
			load: 'Tooling' ].
	loadChanel value: 'v3.x.x'.
	"Iceberg can keep an old v3.x.x tag. This method is new in the oldest version that the skill needs."
	((Smalltalk globals at: #ChanelReport) includesSelector: #minimalPharoVersion) ifFalse: [ loadChanel value: 'v3.9.1' ].
	"The project comes last, because Chanel loads TinyLogger, which can be the project to clean. The message get replaces its baseline too."
	Metacello new
		baseline: (baselineName withoutPrefix: 'BaselineOf');
		repository: 'tonel://' , source fullName;
		onConflictUseIncoming;
		onWarningLog;
		silently;
		get;
		load.
	ZnLogEvent stopLoggingToTranscript.
	useClone := OpalCompiler new source: (FileLocator home / 'Library/Preferences/pharo/ai-agents-resources/skills/pharo-recipes/scripts/use-clone.st') contents withInternalLineEndings; evaluate.
	useClone value: clonePath value: sourceFolder.
	repository := IceRepository registry detect: [ :known | known location = clonePath asFileReference ].
	packageNames := folderNames select: [ :name | PackageOrganizer default hasPackage: name ].
	String streamContents: [ :stream |
		stream << 'Different from the clone: ' << (', ' join: (repository modifiedPackages collect: #name)); lf.
		stream << 'Not loaded: ' << (', ' join: (folderNames difference: packageNames) sorted); lf.
		stream << ((Smalltalk globals at: #ChanelManualChecks) on: (packageNames collect: [ :name | PackageOrganizer default packageNamed: name ])) contents ] ]
