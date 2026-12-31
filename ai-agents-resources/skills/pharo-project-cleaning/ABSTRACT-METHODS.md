# Abstract methods

Three checks on `subclassResponsibility`, on the instance side and the class side:

- **Not marked abstract**: a class has abstract methods, its own or inherited, and has subclasses or defines one of these methods itself, but `isAbstract` answers false. This is the default answer, even for a class that defines abstract methods.
- **Not implemented**: a class without subclasses inherits an abstract method, and is not marked abstract. Sending the method raises an error.
- **Not declared**: all the direct subclasses (two or more) implement a method that their superclass does not understand.

`ChanelManualChecks` lists them. Do not use `ReSubclassResponsibilityNotDefinedRule` and `ReMissingSubclassResponsibilityRule` for that: they only look at direct subclasses and ignore `isAbstract`.

Fixing a class that is not marked abstract:

- Check first that nothing creates instances of the class itself. If something does, the class is concrete and lacks implementations: treat it as "not implemented".
- Define `isAbstract` on the class side, in the protocol `testing`, as `^ self == MyClass`. Never `^ true`: the subclasses would inherit it and be abstract too. Compare the class, not its name, so that a rename keeps the method right. Correct in the same way the methods listed as always false: on the class side, `self class` is a metaclass.

Fixing a method that is not implemented:

- Decide first whether the class is concrete. If nothing creates instances of it, such as a class made for the users of a framework to subclass, it is abstract: mark it as above and implement nothing.
- Otherwise read the senders and the sibling implementations, then implement the method with a real answer. Never add `^ nil` or an empty method only to silence the check.
- In a stub or a mock, a simple neutral value of the right type is a real answer.
- If the method makes no sense for the class, use `shouldNotImplement` when nothing can send it to an instance. If something can, the method may be declared too high in the hierarchy: ask the user.
- If most subclasses would give the same answer, a default in the superclass may be better than an abstract method: ask the user.

Fixing a method that is not declared:

- Declare it in the superclass with `self subclassResponsibility`, in the protocol of the implementations, with a comment saying what it answers. If all the implementations have the same code, move that code to the superclass and remove them instead.
- Declare it in the package of the implementations: when they are extension methods, the declaration is an extension of the same package, so that the superclass's package gets no new dependency.
- Leave it when the subclasses share the name by coincidence and nobody sends it without knowing the exact class.

Declaring a method can reveal a class that does not implement it or that is not marked abstract: run `ChanelManualChecks` again after the fixes.
