# Check the report of Chanel

A line `FAILED` names a cleaner that raised an error. The other cleaners ran. Its changes before the error are in the image: check them, finish its work by hand, and propose the bug as an improvement of Chanel.

Every `CHECK` ends in one decision: keep the change, or put the old code back with `method_compile` in its old protocol. Give the reason of each one you put back in the report.

When you put code back, protect the method with a pragma, so that the next cleaning keeps it. Name only the cleaner of the change, because `<ignoreChanel>` stops all of them:

```smalltalk
testUnreadTemporary

	<ignoreChanelCleaners: #( ChanelUnreadTemporaryCleaner )>
	| temporary |
	temporary := 1
```

This pragma protects neither a variable (see [VARIABLES.md](VARIABLES.md)) nor the name of a test class.

| Reason in the report | What to look at |
|---|---|
| does not understand the new message | Find what the receiver can be. If it can be an instance of a class listed at the end of the report, the change breaks the code. Put it back, or add the missing method to the class if the user agrees. |
| the collection can contain nil | Put it back only when the collection can contain `nil` and the block can return true for it. |
| can receive Float nan | Put it back only when the numbers can be `Float nan`, such as the result of a computation on data. |
| the receiver was evaluated twice | Put it back when the receiver changes something, such as `stream next`. |
| the values can be something else than numbers | Find what the values can be. Put it back for strings, points, or objects that do not understand `min:` and `max:`. |
| a value was evaluated twice | Put it back when the value changes something, such as `stream next`. |
| the super call can be missing on purpose | Look for a comment or a superclass whose method must not run. |
| #initialize can be a reset, or nil can replace a value of the superclass | Look for senders of `initialize` other than `new`, and for a value set by `initialize` in the superclasses. For a reset, propose a method `reset`. |
| the temporary can be there on purpose in a test | Read the test: the flaw can be its subject. |
| the message left from the assignment can be without effect | Keep the change. Remove the message too when it only reads something, such as `self name size`. |
| the node can be a tag, or its evaluation can have an effect | A literal used as a tag becomes a pragma or `flag:`. Reading a slot or building an array with sends can have an effect. |
| the removed method has a comment | Put it back when the comment says something the superclass or the trait does not. |
| the old protocol can fit better than the one of the other project | Put it back when the project has its similar methods in the old protocol. A `defaultName` that goes from `accessing` to `defaults` is right. |
| the removed variable can be needed by another project or by saved objects | See [VARIABLES.md](VARIABLES.md). |

A renamed test class: look for its old name in strings and in the files of the repository, such as the CI.
