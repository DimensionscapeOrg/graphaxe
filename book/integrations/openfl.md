# OpenFL

Graphaxe is not built on OpenFL, but the repo does include a real OpenFL host integration:

- `gx.compat.openfl.GraphaxeView`

This is the path to use when an OpenFL app already exists and you want to embed a Graphaxe runtime
inside it.

## What GraphaxeView Owns

`GraphaxeView` is an OpenFL `Sprite` that creates and manages:

- a `GraphaxeRuntime`
- a `GLRenderDevice`
- a root Graphaxe display object from your factory
- host input bridging from OpenFL events into Graphaxe events

That means the integration is deep enough to be genuinely useful. It is not just painting a texture
into an OpenFL display object and hoping for the best.

## Construction

The constructor shape is intentionally small:

```haxe
var view = new gx.compat.openfl.GraphaxeView(function()
{
	return new Main();
});

addChild(view);
```

You can also pass an explicit `GraphaxeConfig` when the host app needs tighter control over stage
size or runtime defaults.

## Runtime Behavior

`GraphaxeView` bridges:

- resize
- enter-frame updates
- render events
- mouse input
- wheel input
- touch input
- keyboard input
- deactivate and mouse-leave edge cases

That covers the core interaction and lifecycle seams you would expect from a serious host view.

## When To Use It

Use `GraphaxeView` when:

- an OpenFL app already exists
- one screen or subsystem should be powered by Graphaxe
- you want Graphaxe display, text, UI, or asset features without rewriting the whole host

Do not use it when a pure Graphaxe app would clearly be simpler. Integration is valuable, but it is
still an extra seam to maintain.

## Tips

- Keep the Graphaxe portion of the app as self-contained as possible.
- Use the same discipline around `GraphaxeConfig` and runtime ownership that you would in a pure
  Graphaxe app.
- Treat the host boundary as an explicit integration layer, not as something to leak through
  casually.
