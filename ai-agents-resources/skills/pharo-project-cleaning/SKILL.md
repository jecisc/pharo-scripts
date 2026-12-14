---
name: pharo-project-cleaning
description: Clean a Pharo project against a fixed checklist (class comments, protocols, package tags, tests, nil and emptiness checks, code rules), then propose the commits. Use when the user asks to clean, tidy, polish or check the code quality of a whole project or package set, not one branch's changes.
---

# Pharo project cleaning

## Choosing the commits

Count the violations of each check after you find them.

- **Few violations** (up to about 20 in the task): propose one commit for the whole check.
- **Many violations** (more than about 20): propose one commit per package, or per group of related classes, so each commit can be reviewed alone.
- **Class comments** are one commit for the whole project, however many classes they cover: each one only adds a comment, so they are reviewed together.

Plan the list of commits, then apply them one batch at a time (see Rules for working): after each batch, give its commit message, and wait for the user's OK before the next batch. Do not commit before that OK.

## Rules for working

- Work in the running image through the Pharo MCP. Edit with `method_compile` and `class_update`, not by hand in the Tonel files (see the project's AGENTS.md and pharo-image-sync).
- Never commit or open a PR without the user's explicit OK, in that message.
- Write every class comment with the pharo-class-comment skill, and every commit message with the clear-commit-messages skill.
- Format each method you change with the Pharo formatter (`ast formattedCode`, line endings converted as the project's AGENTS.md says). Do not reformat a method whose code did not update. A change of whitespace or of the final period alone is a reformat, not a code update: never recompile a method only for that. Moving a method to another protocol does not update its code either.
- Work in batches, one commit at a time. Apply the changes of one commit only in the image, and propose its commit message. Wait for the user to validate it before you start the next batch. Never apply several big checks, or several commits of one check, before the user has validated the previous one.

## Checklist

Work through these in order. Each one points to a section below.

1. Class comments: write the missing ones with pharo-class-comment.
2. Protocols: see [Protocols](#protocols).
3. Package tags: see [Package tags](#package-tags).
4. Tests: see [Tests](#tests).
5. Nil and emptiness: see [Nil and emptiness](#nil-and-emptiness).
6. Code rules: see [Code rules](#code-rules).

## Protocols

- `initialize` goes in `initialization`, `setUp` and `tearDown` in `running`.
- Test methods (names starting with `test` or `should`) go in a protocol starting with `tests`.
- Methods in `as yet unclassified` get a protocol, chosen by the system categorizer.
- Old names are updated, for example `initialize-release` becomes `initialization`.
- Extension methods keep their `*Package` protocol.
- An override takes the protocol of the method it overrides, so a subclass's `printOn:` goes in the same protocol as the superclass's `printOn:`.
- Class side #reset method should be in 'class initialization' protocol.
- Exceptions, where the override keeps its own protocol:
  - the method is a `test` or `setUp`/`tearDown` override in a test class;
  - the superclass method is in `initialization` but the override only adds a setting of its own, not a call to `super initialize`;
  - the superclass method is in a protocol of another package, such as `*Other`, and the override belongs to this package;
  - the superclass is outside the project, and the project already has a protocol that fits the override better.

## Package tags

- Every class belongs to a tag of its package, never to the package root.
- Reuse an existing tag when one fits. Baselines are alone in their package and are exempt.

## Tests

- `assert: a = b` becomes `assert: a equals: b`, and `deny: a = b` becomes `deny: a equals:`.
- `assert: a == b` becomes `assert: a identicalTo: b`, and the `deny:` form likewise.
- `assert:` or `deny:` with `true` or `false` as the comparison becomes a plain `assert:` or `deny:`.
- `assert: (y closeTo: z)` becomes `assert: y closeTo: z`, and the same for `deny:`. Needs Pharo 7 or later.
- `assert: x isEmpty` becomes `assertEmpty: x`, `deny: x isEmpty` becomes `denyEmpty: x`, `assert: x isNotEmpty` becomes `denyEmpty: x`, and `deny: x isNotEmpty` becomes `assertEmpty: x`. Needs Pharo 8 or later: check the project's minimum version first.
- A test class whose name ends in `Tests` is renamed to end in `Test`, when no class with the singular name exists.
- `setUp` starts with `super setUp`, and `tearDown` ends with `super tearDown`. Check first that no super call was left out on purpose.

## Nil and emptiness

- `x = nil` and `x == nil` become `x isNil`. `x ~= nil` and `x ~~ nil` become `x isNotNil`.
- `notNil` becomes `isNotNil`, and `notEmpty` becomes `isNotEmpty`.
- `ifNotNilDo:` and its `ifNil:` variants become their `ifNotNil:` forms. Risky if the project defines these selectors with different behaviour.
- `isNil` or `isNotNil` combined with `ifTrue:` or `ifFalse:` becomes `ifNil:`, `ifNotNil:` or `ifNil:ifNotNil:`, with branches swapped where needed. The same for `isEmpty` and `isNotEmpty`, giving the `ifEmpty:` forms.
- A conditional whose branches are only `true` and `false` becomes `isEmpty` or `isNotEmpty`.
- Guard: never rewrite a method such as `isNil` so that it calls itself.
- Warning: these break projects that support several dialects, and user classes that define `isEmpty` or `isNotEmpty` differently.

## Code rules

### Conditionals

- Remove redundant branches: `ifNil: [ nil ]` becomes nothing, `ifTrue: [ true ] ifFalse: [ false ]` becomes the condition, its inverse becomes `not`, and `ifNotNil: [ :e | e ]` becomes the receiver. Warning: risky for multi-dialect projects, or for objects that implement part of the common API differently.
- If every branch of `ifTrue:ifFalse:`, `ifFalse:ifTrue:`, `ifNil:ifNotNil:`, `ifNotNil:ifNil:`, `ifEmpty:ifNotEmpty:`, `ifNotEmpty:ifEmpty:` or `ifExists:ifAbsent:` ends with a return, move the return after the conditional. The same applies when every branch assigns the same variable, which then becomes the last statement.
- Conditions: the conditional is a message that is not in a cascade and is the last statement of its parent, all arguments are blocks, and each block ends in a return or the assignment.

### Aliases

- `includesAnyOf:` becomes `includesAny:`, and `includesAllOf:` becomes `includesAll:`.

### Methods

- Remove a method whose only statement is a super call to the same selector. Keep methods with pragmas. Warning: this can remove a method that only attaches a comment in a subclass.
- Remove an override whose code equals the overridden superclass method. Only for classes, not traits, and only when the superclass is not nil.
- Remove a method that duplicates a trait method with the same name and code, in a class or trait that uses the trait.
- `initialize` on the instance side sends `super initialize`. Warning: check first that no super call was left out on purpose.
- Remove assignments of `nil` in `initialize`. Warning: this breaks code that calls `initialize` to reset an instance. A `reset` method is better in that case.

### Negations

- `true not` becomes `false`, `false not` becomes `true`, and `x not not` becomes `x`.
- `x not ifTrue:` becomes `x ifFalse:`, and the reverse. Two-branch forms swap their branches.
- `isEmpty not`, `isNotEmpty not`, `isNil not` and `isNotNil not` become the opposite predicate.
- `(x <= y) not` becomes `x > y`. The other comparison operators invert the same way.
- `select:` and `reject:` with a negated block swap. `whileTrue:` and `whileFalse:` with a negated receiver swap.
- `assert: x not` becomes `deny: x`, and the reverse.
- Guard: never turn `>=` defined as `^ (self < arg) not` into a method that calls itself.
- Warning: dangerous for classes that define `isEmpty` without `isNotEmpty`.

### Cleanup

- Remove a temporary that is declared and never read. Warning: this can remove a variable kept on purpose, for example in a test.
- Remove an assignment that assigns a variable to itself.
- Remove AST nodes that do nothing: a literal, block, global, temporary, instance variable, argument, or literal or dynamic array. Keep a node when an ancestor is a return, message, pragma, dynamic array, literal array or assignment. Warning: a literal may be used as a tag, where a pragma is better, and reading an instance variable can change behaviour when the slot has a read-time action.
- Remove trailing spaces at line ends and the final period, only in methods whose code another check of the same batch updates. Never recompile a method for this alone. Warning: this can also strip spaces inside a string literal.


## Report

For each check, say how many violations were found and fixed, what was left on purpose (with the reason), and which checks had no violations. Say what was not verified, such as the tests of a package that could not run.
