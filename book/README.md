# Graphaxe Book

This book is the practical guide to Graphaxe.

It is not meant to replace the API docs. Think of it as the handbook you read when you want to
understand how the framework fits together, which path to take for a feature, and where teams
usually get the biggest wins.

Graphaxe has a lot of power in a relatively small surface area: a project DSL, a display tree,
runtime-owned services, a serious asset pipeline, and rendering features that scale from simple 2D
apps to more demanding scene work. The easiest way to learn it is to follow the same mental model
the engine uses: project setup first, then runtime, then the systems that hang off the runtime.

## How To Use This Book

- Read this book when you want concepts, tradeoffs, and recommended workflows.
- Use the [API docs](../index.html), on the published site, when you need exact signatures.
- Keep the samples open while you read. `samples/minimal` shows the smallest clean project, and
  `samples/showcase` shows how the pieces scale up in a real app.

## Suggested Paths

- First app:
  [Getting Started](./getting-started/README.md) ->
  [Project Definition](./project/README.md) ->
  [Runtime](./runtime/README.md) ->
  [Display](./display/README.md)
- Asset-heavy 2D game:
  [Project Definition](./project/README.md) ->
  [Assets](./assets/README.md) ->
  [Display](./display/README.md) ->
  [Rendering](./rendering/README.md)
- Tooling or launcher UI:
  [Text](./text/README.md) ->
  [UI](./ui/README.md) ->
  [Runtime](./runtime/README.md)
- Existing host app:
  [Integrations](./integrations/README.md) first, then the system chapters you need.

## Chapters

- [Getting Started](./getting-started/README.md)
- [Project Definition](./project/README.md)
- [Runtime](./runtime/README.md)
- [Display](./display/README.md)
- [Assets](./assets/README.md)
- [Text](./text/README.md)
- [UI](./ui/README.md)
- [Rendering](./rendering/README.md)
- [Media](./media/README.md)
- [Integrations](./integrations/README.md)
