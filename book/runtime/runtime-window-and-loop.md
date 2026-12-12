# Runtime, Window, And Main Loop

There are four runtime-side types worth learning early:

- `gx.GraphaxeConfig`
- `gx.runtime.GraphaxeRuntime`
- `gx.runtime.Window`
- `gx.runtime.MainLoopSettings`

If `Graphaxe.hx` is the build-time control room, these are the live objects that run the app.

## GraphaxeConfig

`GraphaxeConfig` is the boot-time configuration object for one runtime.

It answers questions like:

- how big is the logical stage?
- how should the stage fit inside the host view?
- what rendering profile should Graphaxe ask for?
- how should the main loop pace frames?

The fields that matter most in practice are:

- `stageWidth`
- `stageHeight`
- `clearColor` and `clearAlpha`
- `contentScaleFactor`
- `autoClear`
- `scaleMode`
- `stageAlign`
- `graphicsProfile`
- `allowGraphicsProfileFallback`
- `renderBackend`
- `antialiasing` and `antialiasMode`
- `mainLoop`

Most projects set these in `Graphaxe.hx` and then leave them alone unless the app offers runtime
display settings.

## GraphaxeRuntime

`GraphaxeRuntime` is the heart of a running Graphaxe view.

It creates and owns:

- the `Stage`
- the `Painter`
- the `AssetManager`
- the `AudioEngine`
- the shared `Juggler`
- the scheduler and time domains
- pointer and touch processors
- your root display object

If you ever wonder "where does this service live?", `runtime` is the first place to check.

The properties you will reach for most often are:

- `stage`
- `root`
- `assets`
- `audio`
- `juggler`
- `scheduler`
- `theme`
- `window`

And the methods that matter most in real projects are:

- `resize(...)`
- `applyViewLayout(...)`
- `advanceTime(...)`
- `render(...)`
- `createRenderTexture(...)`
- `capture()`, which returns the stage as `BitmapData`
- `primeGraphicsCapabilities()`

## A Useful Rule Of Thumb

Talk to `runtime` when you want engine services.

Examples:

- `runtime.assets.prepare(...)`
- `runtime.audio.playEffect(...)`
- `runtime.createRenderTexture(...)`
- `runtime.primeGraphicsCapabilities()`

Talk to `runtime.window` when you want host-window behavior.

Examples:

- `runtime.window.fullscreen = true`
- `runtime.window.mainLoopMode = MainLoopMode.FIXED_STEP`
- `runtime.window.scaleMode = ScaleMode.SHOW_ALL`
- `runtime.window.borderless = true`

That distinction keeps app code much easier to read.

## Window

`gx.runtime.Window` is the host-facing object around a runtime.

It wraps the underlying Lime window and adds the Graphaxe ideas that matter at window level:

- view fitting
- native viewport policy
- cursor and fullscreen behavior
- host input bridging
- multiwindow support

The window API exposes a lot of state, but the most useful pieces are:

- `width`, `height`
- `nativeWidth`, `nativeHeight`
- `pixelRatio`
- `fullscreen`
- `fullscreenMode`
- `borderless`
- `title`
- `scaleMode`
- `stageAlign`
- `mainLoopMode`
- `mainLoopProfile`
- `vsyncMode`
- `frameMetricsMode`

The native relay sample in `samples/showcase/src/showcase/demo/NativeRelayDemo.hx` is a good
reference because it changes loop mode, VSync, fullscreen, borderless state, and scale mode live
through `runtime.window`.

## More Than One Window

On a desktop, a project with `.define(Define.multiwindow(BuildCondition.unless(BuildToken.HTML5)))` can open more
windows with `new Window(root, attributes)`. Each has a runtime and a stage of its own.

You can move display objects from one window's stage to another's. Controls, text, and pictures made from pixels go with
them. A `RenderTexture` doesn't: it belongs to the window it was made in, so draw it again after the move, when
`ADDED_TO_STAGE` is dispatched.

A window that closes disposes of what's in it, so take out anything you want to keep when it dispatches `Event.CLOSE`,
which comes first. A window with `parkOnClose` set is only hidden.

## View Layout

Graphaxe keeps three sizes separate on purpose:

- logical stage size
- host view size
- native viewport size in physical pixels

That is why `applyViewLayout(...)` exists. The framework needs a clear way to express "the stage is
still 1600x960, but the host view and physical viewport changed."

This separation pays off when you care about:

- high-DPI displays
- letterboxing and cropping
- render-texture sizing
- filter scratch textures
- split-view or embedded-host layouts

## Fitting The Stage

`scaleMode` says how the stage fits a window of another shape:

- `NO_SCALE`: the stage takes the window's size, and nothing is scaled
- `SHOW_ALL`: the whole stage fits, with bars where the shape differs
- `NO_BORDER`: the stage fills the window, and what doesn't fit is cropped
- `EXACT_FIT`: the stage is stretched to the window's shape
- `EXPAND`: scales as `SHOW_ALL` does, then grows the stage along the longer side instead of leaving bars

With `NO_SCALE` and `EXPAND` the size of the stage changes with the window, so lay your screen out from
`stage.stageWidth` and `stage.stageHeight`.

## Rendering Less

On a slow GPU, draw fewer pixels: `runtime.renderScale`, from 0.25 to 1, draws the stage smaller and stretches it to the
window. Set `nativeResolution = true` on a layer of text or interface to keep that layer sharp. It is then drawn over
everything else in the stage, so set it on a whole layer such as a HUD.

An app that is mostly still, such as a tool, can stop drawing when nothing changes:

```haxe
runtime.skipUnchangedFrames = true;
runtime.idleFrameRate = 10;
```

The second line also lowers the frame rate while there is no input and nothing moves. See
[Performance And Capabilities](../rendering/performance-and-capabilities.md).

## Gamepads

Gamepad, joystick, sensor and file-drop events are dispatched by the window:

```haxe
import gx.events.GamepadEvent;

runtime.window.addEventListener(GamepadEvent.BUTTON_DOWN, function(event)
{
	trace(event.gamepadName + ": " + event.button);
});
```

## Main Loop Modes

`MainLoopMode` exposes three public pacing models:

- `HOST_DRIVEN`
- `FIXED_STEP`
- `PRESENTATION_DRIVEN`

Good defaults:

- start with `HOST_DRIVEN` for most apps and tools
- use `FIXED_STEP` when deterministic simulation really matters
- use `PRESENTATION_DRIVEN` when you want the render path and pacing to stay tightly aligned

`FIXED_STEP` steps at `targetFrameRate`, or 60 times a second when none is set. It takes at most 8 steps for one update of
the host, so a long stall isn't made up for in full.

The showcase sample uses `PRESENTATION_DRIVEN` because it is deliberately render-heavy and wants
smooth presentation behavior.

## Main Loop Profiles

`MainLoopProfile` describes the pacing intent:

- `BALANCED`
- `PRECISION`
- `LOW_ENERGY`
- `UNCAPPED`

Think of these as policy hints, not a second timing system. They tell Graphaxe how aggressive or
conservative it should be when the host loop has choices.

## Thread Priority On Windows

A C++ build for Windows runs the thread that draws the frames at `ThreadPriority.HIGHEST`, so frames come on time while
another program keeps every processor busy. Define `graphaxe_normal_priority` to leave it normal, or call
`System.setThreadPriority(...)`. Both types are in `gx.system`.

## VSync And Metrics

`VSyncMode` has:

- `OFF`
- `ON`
- `ADAPTIVE`
- `AUTO`

And `FrameMetricsMode` exposes:

- `OFF`
- `RENDER`
- `FULL`

If you are just getting started, leave metrics at `RENDER` or `FULL` during development. The extra
visibility is worth it. You can always turn it down later if you want a cleaner shipping default.

## Tips

- Put stable defaults in `Graphaxe.hx`, then change them through `runtime.window` only when the app
  genuinely offers runtime display controls.
- Call `runtime.primeGraphicsCapabilities()` early in renderer-heavy apps so feature detection is
  settled before you branch on it.
- Use `runtime.window` for fullscreen, borderless, and multiwindow behavior; do not bury that logic
  in random scene classes.
- Keep stage size and window size conceptually separate. It will save you pain later.

For the next question after this chapter, read
[Roots, Screens, And Scene Lifecycles](./roots-screens-and-scene-lifecycles.md). That is where the
book turns runtime objects into a practical app structure.
