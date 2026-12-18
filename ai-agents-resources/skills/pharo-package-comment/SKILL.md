---
name: pharo-package-comment
description: Write, revise or review the comment of a Pharo package (kept in its manifest class), including test packages and baselines. Use when the user asks to write, rewrite, improve or check a package comment, to document a package or how packages depend on each other, or when another skill needs package comments.
---

# Pharo package comments

A package comment says what the package is for and how it fits with the other packages of the project. It is written in Microdown, in the first person, as the package speaking ("I hold…"). The class comments describe the classes: the package comment does not repeat them.

## Where Pharo keeps it

- Pharo keeps the comment of a package in its manifest: the class `Manifest<PackageName>` (the name without dashes), a subclass of `PackageManifest`, in the tag `Manifest` of the package.
- The manifest is a class of the package, so Tonel exports it with the package as a class file. Nothing is written in `package.st`.
- `aPackage packageComment` answers the comment, an empty string when there is no manifest.
- `aPackage packageComment: aString` sets it, and creates the manifest when it is missing.
- When the manifest already holds rules or exclusions (methods such as `ruleXxxRuleV1FalsePositive`), only set its comment and keep the rest.

Find the packages without a comment, replacing `MyProject` by the prefix of the packages:

```smalltalk
(PackageOrganizer default packages select: [ :package | (package name beginsWith: 'MyProject') and: [ package packageComment isEmpty ] ]) collect: [ :package | package name ]
```

## Before writing

- List the classes of the package by tag, and read the class comments of the main ones.
- Find the real dependencies: the baseline (`requires:`), and the classes of other packages that the package references. Find who uses the package with the reference search of the `pharo` tools.
- Check every class, method and package you name in the comment. Do not name anything you have not seen in the image.

## Format

- Microdown. Use `## ` headings for sections.
- Class, package and method names go in backticks: `` `MyClass` ``, `` `MyProject-Core` ``, `` `MyClass>>#method` ``.
- Line endings follow the rule of pharo-class-comment: LF from Pharo 15, CR before. When the project already uses one, keep it. Check the result with `includes: Character lf` or `includes: Character cr`.
- Never hard-wrap inside a sentence.

## Voice and content

- Start with "I hold…", in one or two sentences: what the package is for, in the words of the domain, not a list of its classes.
- Name the two or three classes a reader starts from, not every class.
- Use plain sentences. Avoid filler: "various", "comprehensive", "utilities", "robust".

## Sections

The first paragraph is always there. Each section below is included only when it says something that the code and the class comments do not. Keep them in this order. A small package often needs only the first paragraph and the interactions.

- **Entry points**: the classes and messages to start from, such as `MyParser parse: aString`. Use a code block only for something a reader runs.
- **Interactions with other packages**:
  - *Depends on*: the packages of the project and the external projects I use, and for what.
  - *Used by*: the packages that use me, and for what.
  - *Must not depend on*: the dependencies kept out on purpose, and why, such as a model that must load without the UI.
  - Name packages, not every class that crosses the boundary.
- **Extension points**: the classes or hooks other packages subclass or plug into, such as an abstract class with its subclasses in another package, or a registry.
- **Platform and loading**: the Pharo versions, backends, groups of the baseline or external resources the package needs, when they are not the same as those of the project.
- **Design Rationale**: why the code is split this way, such as a package kept small so that it loads in a smaller image, or a tag structure that matters.

## Test packages

- One sentence: "I hold the tests of `MyProject-Core`."
- Add what a reader must know before running them, such as a window that opens on the screen, files on disk, a network access or a long run.
- Name the test helpers that other test packages use, such as a fake or a fixture class.
- No other section.

## Baselines

- One sentence: "I hold the baseline that loads MyProject with Metacello."
- Add the groups or the platforms that load different packages, when there are some.

## Checks before writing

- Does the first paragraph say what the package is for, not what classes it holds?
- Are the interactions right: does every package named really depend on, or get used by, this one?
- Is every class, method and package named in the image?
- Is every section still worth its place?
- Are the line endings right?
