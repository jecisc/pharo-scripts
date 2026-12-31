# Unused variables

The group `deadCode` removes the instance, shared and class-instance variables that no method of the image uses. Do these with its report:

- **Variables removed**: search the name of each one in the image and in the files of the repository. Ask the user, in one question for all of them, whether saved objects (STON, Fuel) or a project that is not loaded need some of them.
- **Variables not removed because a literal has their name**: read the methods with this literal. Protect the variable if it is used by name, such as with `instVarNamed:` or a Famix pragma. Otherwise remove it.

When a variable is needed, a test fixture included, put it back in the class and protect it with a pragma, so that the next cleaning keeps it. The critiques of Pharo use the same pragmas:

```smalltalk
initialize

	<ignoreUnusedVariables: #( instanceVariable )>
	<ignoreUnusedClassVariables: #( SharedVariable )>
	super initialize
```

For a class-instance variable, put `ignoreUnusedVariables:` in a method of the class side.

Chanel does not remove a variable that only its own accessors use, but `ChanelManualChecks` lists the ones whose accessors have no sender. Propose to remove the variable with its accessors. Keep it when the accessors are public API.
