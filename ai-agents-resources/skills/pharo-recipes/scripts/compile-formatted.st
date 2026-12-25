"value: a file with methods. Compile each one with the Pharo formatter. A block of the file is `ClassName|protocol`, or `ClassName class|protocol`, then the source. A line `=====` separates two blocks.
Answer the methods that are compiled."
[ :filePath |
	| separator blocks |
	separator := String lf , '=====' , String lf.
	blocks := (filePath asFileReference contents withUnixLineEndings copyReplaceAll: separator with: (String with: Character null)) splitOn: Character null.
	blocks collect: [ :block |
		| heading className target selector |
		heading := (block copyUpTo: Character lf) splitOn: $|.
		className := heading first.
		target := Smalltalk globals at: (className copyReplaceAll: ' class' with: '') asSymbol.
		(className endsWith: ' class') ifTrue: [ target := target class ].
		selector := target compile: (block copyAfter: Character lf) trimBoth withInternalLineEndings classified: heading second.
		target compile: (target >> selector) ast formattedCode withInternalLineEndings classified: heading second.
		(target >> selector) printString ] as: Array ]
