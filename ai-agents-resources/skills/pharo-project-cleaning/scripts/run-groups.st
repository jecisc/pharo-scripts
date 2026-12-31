"value: the names of the packages, value: groups of Chanel in their order, value: the oldest version of Pharo to support.
Run the groups on the commit shown, and stop after the first one that changes something, because each group is one commit. Answer the reports, then the groups that did not run."
[ :packageNames :groups :minimalVersion |
	| packages remaining |
	packages := packageNames collect: [ :name | PackageOrganizer default packageNamed: name ].
	remaining := groups asOrderedCollection.
	String streamContents: [ :stream |
		| hasChanges |
		hasChanges := false.
		[ hasChanges or: [ remaining isEmpty ] ] whileFalse: [
			| group report |
			group := remaining removeFirst.
			report := (Smalltalk globals at: #Chanel) perfume: packages group: group forPharo: minimalVersion.
			hasChanges := (report contents beginsWith: 'Nothing to change') not.
			stream << '## ' << group; lf; << report contents; lf ].
		stream << 'Groups left: ' << (remaining ifEmpty: [ 'none' ] ifNotEmpty: [ ' ' join: remaining ]) ] ]
