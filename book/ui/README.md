# UI

Graphaxe UI is built on the same display tree as the rest of the framework.

That is the most important thing to understand up front. Controls are not a separate retained UI
technology bolted on top of the scene. They are Graphaxe display objects with measurement,
validation, and theme support.

## Questions This Section Answers

- How are controls different from ordinary display objects?
- Where should measurement, layout, and redraw logic live?
- How does theming work without a second rendering model?
- When should you build a custom control versus a custom theme?
- How should lists, tabs, dropdowns, and toggle groups stay data-driven?
- What patterns make a Graphaxe UI layer stay maintainable as the project grows?

## Chapters

- [Controls And Themes](./controls-and-themes.md)
- [Reusable Controls And Data-Driven UI](./reusable-controls-and-data-driven-ui.md)
- [Virtualized Rich Documents](./document-view.md)
- [Context Menus](./context-menus.md)

## Read Next

- [Text Fields](../text/text-fields.md)
- [Runtime, Window, And Main Loop](../runtime/runtime-window-and-loop.md)
