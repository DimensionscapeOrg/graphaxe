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

Add Graphaxe to the OpenFL project:

```xml
<haxelib name="graphaxe" />
```

The constructor shape is intentionally small:

```haxe
var view = new gx.compat.openfl.GraphaxeView(function()
{
	return new Main();
});

addChild(view);
```

Without a config, the stage takes the size your root has when the factory returns, or 320x480 when it is
still empty. Pass a `GraphaxeConfig` if your root builds itself later, in `ADDED_TO_STAGE`:

```haxe
var view = new gx.compat.openfl.GraphaxeView(function()
{
	return new Main();
}, new gx.GraphaxeConfig(640, 360));
```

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
- loss of the graphics context, after which textures and buffers are uploaded again

That covers the core interaction and lifecycle seams you would expect from a serious host view.

A few things differ from an app of its own:

- Taking the view off the stage only pauses it. Call `view.dispose()` when you are done with it, which disposes its
  runtime too.
- `view.stop()` and `view.start()` pause and resume it. While it is stopped, you can drive it by hand with
  `advanceTime(...)` and `renderNow(...)`.
- It draws through OpenFL's OpenGL renderer, so OpenFL has to be running on that.
- `scaleMode` and `stageAlign` have no effect. Place and scale the view itself.
- There is no `gx.runtime.Window`, so don't use `runtime.window`. The factory runs before the runtime exists; use
  `runtime` from `ADDED_TO_STAGE` on.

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
