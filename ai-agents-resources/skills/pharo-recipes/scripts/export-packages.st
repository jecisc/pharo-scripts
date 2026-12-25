"value: the names of packages, value: a source folder. Write these packages in the folder in the Tonel format, without Iceberg.
Read `git diff` after it."
[ :packageNames :sourcePath |
	packageNames do: [ :name |
		| package |
		package := MCPackage named: name.
		TonelWriter
			fileOut: (MCVersion new
					 setPackage: package
					 info: MCVersionInfo new
					 snapshot: package snapshot
					 dependencies: #(  ))
			on: sourcePath asFileReference ].
	packageNames size ]
