"value: the folder of a clone, value: its source folder, such as 'src'.
Forget the repositories that hold the same project (the same baseline), then register this clone. The files on the disk do not change."
[ :clonePath :sourceFolder |
	| clone projectName creator repository |
	clone := clonePath asFileReference.
	projectName := ((clone / sourceFolder) directories collect: [ :folder | folder basename ]) detect: [ :name | name beginsWith: 'BaselineOf' ] ifNone: [ nil ].
	IceRepository registry copy do: [ :known |
		(known location isNotNil and: [ known location = clone or: [
				 projectName isNotNil and: [ { known location. known location / 'src'. known location / 'source'. known location / 'repository' } anySatisfy: [ :folder | (folder / projectName) exists ] ] ] ]) ifTrue: [ known forget ] ].
	creator := IceRepositoryCreator new location: clone; subdirectory: sourceFolder; yourself.
	"The check of #createRepository refuses a git worktree up to Pharo 14, because its .git is a file."
	repository := (clone / '.git') isFile ifTrue: [ creator addLocalRepository ] ifFalse: [ creator createRepository ].
	repository register.
	(IceRepository registry select: [ :known | known location isNotNil ]) collect: [ :known | known location fullName ] as: Array ]
