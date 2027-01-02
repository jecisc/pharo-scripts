---
name: pharo-recipes
description: Ready scripts and traps for work in a live Pharo image through the MCP. Use before writing Pharo code that points an image at another clone, loads Tonel packages, compiles several methods with the formatter, runs tests in the background or in several images at once, or draws a Spec window without a screen, and when an evaluation fails on a message that does not exist.
---

# Pharo recipes

Use these scripts instead of writing the same code again. They are in `~/Library/Preferences/pharo/ai-agents-resources/skills/pharo-recipes/scripts`, tried in Pharo 15. Prefer a tool of the MCP when it does the same thing (`repository_reload`, `repository_export`, `test_run`, `method_compile`).

Each `.st` file gives a block. Load it, then send its arguments:

```smalltalk
| recipe |
recipe := [ :name | OpalCompiler new source: (FileLocator home / 'Library/Preferences/pharo/ai-agents-resources/skills/pharo-recipes/scripts' / (name , '.st')) contents withInternalLineEndings; evaluate ].
(recipe value: 'load-packages') value: '/path/of/the/clone/src'
```

| Script | Arguments | What it does |
|---|---|---|
| `use-clone` | clone, source folder | Forgets the repositories of the same project, which can be the clone of the user, and registers this clone. Do it first in each image that you create or copy |
| `load-project` | clone, source folder, baseline name, groups | Registers the clone and loads the project with its dependencies, or updates only its packages if the image already has them. Answers the packages that differ from the files: the list must be empty. The command `pharo-image` makes a new image with it |
| `load-packages` | source folder | Loads, without the network, its packages that the image has and that differ from the files. Answers the number loaded, the packages that still differ (the list must be empty) and the ones the image does not have, which are not loaded |
| `compile-formatted` | file | Compiles many methods at once, with the formatter. The format of the file is at the top of the script |
| `run-tests` | test packages, result file | Runs tests in the background and answers at once |
| `draw-presenter` | presenter class, extent, PNG file | Opens a Spec window with Toplo without a screen, and draws it. Then look at the picture |
| `run-in-copy.sh` | image, virtual machine, script, new folder | A shell script: runs Smalltalk code in a copy of an image. Launch several with `&`, then `wait` |

## Work in parallel

The tool calls of one message run one after the other, also for different images. To run at the same time:
- several images: `run-in-copy.sh`, about six at once;
- one image: `run-tests`, then one shell command that waits for the result file.

## Traps

- Send no test call in the same message as a load: if the load fails, each test answers an error.
- An evaluation of more than 50 seconds can lose its answer. Fork it, and write a file.
- Tests of windows belong to the tool `test_run`. In the background, some fail for no reason, and an error in a layout stops an image without a screen.
- Save the image after each success. A process that you forked can stop an image without a screen when it fails.
- Change a window of Bloc, and draw it, in its own loop: `space enqueueTask: (BlTaskAction new action: [ ... ])`, then `space requestPulse`. From another process, words are missing in the picture and errors come at random. Your actions on the window are concerned, not only the picture.
- In Pharo 14, send `ZnLogEvent stopLoggingToTranscript` after the last load and before you save an image for `run-in-copy.sh`. Otherwise its copies stop when they start, because they log the connections that were open during the save.
- `openModal` and `alert:` wait until somebody closes the window. Open them in another process.
- Compile with cr, never with lf: `withInternalLineEndings`.
- `Error` does not catch `UnrecognizedImageFormatError`. Add it when you read a picture.

## Messages that do not exist

These fail the most. The second column was checked in Pharo 15.

| Not this | This |
|---|---|
| `occurrencesOfString:` | `(string allRangesOfSubstring: 'text') size` |
| `and:and:`, `or:or:` | nested `and: [ ... and: [ ... ] ]` |
| `beginsWith:or:`, `includesSubstring:or:` | `#( 'one' 'two' ) anySatisfy: [ :text \| string includesSubstring: text ]` |
| `asMilliseconds` | `asMilliSeconds` |
| `asMicroSeconds` | `asMicroseconds`: the case differs from `asMilliSeconds` |
| `#Name asClass` | `Smalltalk globals at: #Name ifAbsent: [ nil ]` |
| `MCWorkingCopy allManagers` | `MCWorkingCopy allWorkingCopies` |
| `value:value:value:value:value:` | `block valueWithArguments: #( 1 2 3 4 5 )` |
| `aClass instanceVariableNames` | `aClass instVarNames` |
| `aClass >> #name ifAbsent:` | `aClass compiledMethodAt: #name ifAbsent: [ nil ]` |
| `aClass subclass:instanceVariableNames:...` | `(Object << #Name slots: { #first }; tag: 'Tag'; package: 'Package') install` |
| `aPackage classTags` | `aPackage tags`, which is a set: no `first` |
| `RPackageOrganizer` | `PackageOrganizer`, since Pharo 12 |
| `Smalltalk removeKey:` | `Smalltalk globals removeKey: #Name ifAbsent: [  ]` |
| `detectSum:` | `sum:` |
| `displayNl`, `traceCr` | `traceNewLine` |
| `string first: 80` when it is shorter | `string truncateTo: 80` |
| `element allChildrenBreadthFirst` | `allChildrenBreadthFirstDo:` |
| `BlParallelUniverse all` | `BlSpace allInstances select: [ :space \| space isOpened ]` |

`lookupSelector:` answers nil when the method does not exist. Check it before you send `sourceCode`: this is the most frequent error on nil.

When a message is not in this table, look for it with the search tools before you send it.
