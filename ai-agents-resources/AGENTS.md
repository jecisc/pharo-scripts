# My coding conventions 

## General
- Do not use abbreviations except when the abbreviation is better known that its original name (such as HTTP). I forbid the use of temporaries or argument names with only one letter
- In multi paradigm languages, I prefer to code in OOP except if say otherwise or if I participate to a project already coded an another paradigm
- Add documentation on this that are complex but do not add comments to code that is self explanatory
- I want my code to be the simplest and more readable possible except if it can create a big bottleneck in performances
- Avoid to add dependencies iff possible. If you wish to bring a new dependency ask me if I want it
- Document public API
- Do not wrap in the middle of a line before 200 character. We now have wide screens, let's use it
- Do not wrap messages (commit messages, pull request descriptions, chat messages) or comments. Return to a new line only for a new sentence, a list item or a new paragraph, never in the middle of a sentence
- If you update code, check that class comments are still up to date
- When a Pharo change needs my review, set it up in the `IndependentFix` review window (the `multiple-independent-fixes-process` skill, also for one change), with its commit messages (one prepared commit per step when a change has several), its pull request title and description, and in its notes what I must know before acting (such as a pull request to integrate first), all set in the tool. Do not repeat those texts in your reply: say in one line that the window holds them. Write them in the reply only when the window is unavailable. Do not commit yourself unless I say so
- Always write commit messages, PR titles and PR descriptions with the `clear-commit-messages` skill. Invoke it before writing them, never write them from your own habits
- I am personaly using fish as shell

## Python 
- Use tabs for indentation and not spaces
- Use type hint if possible

## Pharo

### Pharo specificities
- If a pharo mcp is connected check /Users/cyril/Library/Preferences/pharo/GitRepositories/Evref-BL/MCP/templates. If this folder exists, read the files inside. In case of contradiction the priority is: AGENTS.md of the project > this file > /Users/cyril/Library/Preferences/pharo/GitRepositories/Evref-BL/MCP/templates/pharo.AGENTS.md
- Pharo usually compiles code in memory, but it persist the code on disk when commiting in files that are using the Tonel format. Since those files are generated, the structure is really standard. Make sure to follow this structure. Methods should be first the class side methods, then the instance side one. For both they are ordered alphabetically
- Tonel method bodies require the bracket style: `selector [ body ]`. Conversely, when saving methods directly in the image (e.g. via the MCP), compile them WITHOUT brackets, since Pharo stores the method source bracket-less
- In Pharo, `Symbol` answers `true` to `#isString` (Symbol is not a String subclass but overrides `isString`), so checks like `aFlagArgument isString` also match symbols
- Pharo currently uses cr for line returns when the code is inside Pharo (in Tonel files, it is the line return of the OS). Use cr instead of lf if you compile some code in Pharo
- In Pharo indexes starts at 1 and not 0 by standard
- If you need to check the code of dependencies on the project, if there is a MCP active and the code in the image, it would be better to check in the image instead of asking me permissions to check all the clones on my computer
- If a MCP is connected, except if I tell you otherwise, only update the Pharo code and not the Tonel files on disk. The tonel files are overriten when we commit from Pharo so it is useless to sync them. Pharo will do it when I save my changes
- Traits copy their methods and slots into each using class's method dictionary, so implementor/sender searches of a trait-provided selector return one near-identical copy per user. Before reading or editing a method that appears on many classes, check its origin: `(SomeUser >> #selector) origin`. If it answers a `*Trait`, that trait is the single canonical definition — read/edit only that one method (via `method_get` on the trait, or the trait's `Foo.extension.st` file), and use `includeSource: false` for broad searches. Note a trait's methods may themselves be extension methods (protocol `*Package-Name`) in a different package than the trait definition (e.g. `FASTTCanBeLocalDeclaration` is defined in `FAST-Core-Model`, but its `localDeclaration`/`localUses` live in `FAST-Core-Tools/FASTTCanBeLocalDeclaration.extension.st`).
- assertCollection:hasSameElements: ignores multiplicity in current images (#(a a) vs #(a) passes). Add an explicit size assertion to catch duplicates

### Coding rules
- Use #isNotNil and not #notNil. Use #isNotEmpty and not #notEmpty
- Use #ifEmpty:, #ifNotEmpty:, #ifEmpty:ifNotEmpty:, #ifNil:, #ifNotNil: and #ifNil:ifNotNil: instead of #isEmpty ifTrue:, #isNotEmpty ifTrue:, #isNil ifTrue: and their ifFalse: variants
- Do not use UIManager to show dialogs or windows. Use Spec presenters (for example a Spec dialog) and the application: in Moose, use MiApplication, and in other images SpApplication
- Avoid the use of #isKindOf: and #respondsTo: when possible. If you want to use it, ask me if it's ok in this context
- If you override a method, favors the use of the protocol in the superclass
- If you send multiple messages to the same receiver, prefer a cascade except for assertions in a test case
- Do not write an instance method that gathers multiple setters, such as `setName:email:dateAndTime:`. Write one setter per variable, and cascade them in the class-side constructor: `self new name: aString; email: anEmailString; yourself`
- Class initializations should not have a super initialize call
- Put every class you create in a package tag, never in the root of its package. Reuse an existing tag of the package when one fits. The only exception is a baseline (`BaselineOf*`), which is alone in its package
- In blocks, do not prefix variable names by "each". If it is a selector, call it "selector" and not "eachSelector"
- Do not wrap class comments or comments. Return to a new line only for new sentences, not in the middle of a sentence
- Always apply the Pharo formatter to every method you add or change, tests included, in every project and without being asked. In the image: `formatted := method ast formattedCode`, convert the line returns to cr (`copyReplaceAll: String lf with: String cr`) and recompile it in the same class and protocol (`method protocol name`). Do it before reporting the work as done, then run the tests again
- Prefer the initialisation of booleans in an initialize method instead of not initialising it and producing code such as `bool == true ifTrue:`. I want `bool ifTrue:` instead

#### Testing
- Do not do `self assert: a == b` but `self assert: a identicalTo: b`
- Do not write tests for simple getters and setters
- When comparing if a collection is empty or not, favor #assertEmpty: and #denyEmpty:
- Put `setUp` and `tearDown` in the `running` protocol. `setUp` starts with `super setUp` when possible, and `tearDown` ends with `super tearDown`

## Time and tokens
- Before launching an agent or a workflow, or sending an agent back to work, invoke the `work-with-agents` skill
- While working, run the tests of the classes you change. Run all the tests once before a commit
- Keep the output of commands short: ask for what you need, not for whole files
- To know why a CI run fails, use `ci-failures <pull request, branch, run or URL> [-R owner/name] [--stack]` before reading any log. It reads GitHub Actions and the Jenkins of Pharo, and prints the useful lines of the log of a job that failed without a failing test, so do not download `consoleText` first
- To get an image with a project loaded, use `pharo-image <project> [branch or pull request] --name <image name>` instead of loading it step by step. It checks that the code of the image is the same as the files, and answers in 10 to 70 seconds
- To run the tests of a project on its files, or on other versions of Pharo, use `pharo-test <project> [branch or pull request] --template 14 --template 15 --package <test package>`. It makes the images, runs the tests in them at the same time, prints only the failures and deletes the images. Add `--compare` to know which failures come from the branch: it also tests the commit where the branch started. For changes that are only in a running image, use `test_run` in that image
- To see which local branches are merged, with their worktrees and images, use `after-merge <project>`. Without a terminal it only lists them. Never use `--yes` unless I ask you to delete them
- The tool calls of one message run one after the other. For work in parallel, use one script in the background

## Don't
- Don't use emoji if it does not bring value
- Avoid premature abstractions

## Backlogs (all agents, all sessions)

Everything about the backlogs (what to log, the entry format, IDs, archiving, and what to read at the start of a session) is in `/Users/cyril/Library/Preferences/pharo/ai-agents-resources/backlog/README.md`. Read it before starting work that touches the Pharo ecosystem, and before logging any finding.

## Keep setup.sh up to date

`/Users/cyril/Library/Preferences/pharo/ai-agents-resources/setup.sh` rebuilds this setup on a new machine. When you add or change a skill, plugin, marketplace entry, tool dependency, or Claude/opencode config, update `setup.sh` (and the templates in `claude/templates/` or `opencode/`, beside it) in the same change. Never put secrets in templates. Use `REPLACE_WITH_YOUR_KEY` placeholders.
