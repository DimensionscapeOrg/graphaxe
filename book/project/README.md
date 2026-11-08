# Project Definition

Graphaxe project setup lives in `gx.build`, and it is one of the framework's biggest quality-of-
life features.

Instead of spreading configuration across XML, shell scripts, and handwritten generated code,
Graphaxe keeps the main build contract in Haxe. That makes it easier to refactor, easier to keep
target rules honest, and much easier to understand in code review.

## Questions This Section Answers

- How does Graphaxe resolve a project from `Graphaxe.hx`?
- Which settings belong to the host window versus the Graphaxe runtime?
- How should target-specific overrides be expressed?
- How do asset rules and typed accessors fit into the build?
- How are release builds optimised at link time and from a profile?

## Chapters

- [Project Structure And DSL](./project-structure-and-dsl.md)
- [Assets And Typed Accessors](./assets-and-typed-accessors.md)
- [Optimised Release Builds](./optimised-release-builds.md)

## Read Next

- [Runtime, Window, And Main Loop](../runtime/runtime-window-and-loop.md)
- [Asset Manager](../assets/asset-manager.md)
