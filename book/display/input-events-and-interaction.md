# Input, Events, And Interaction

Graphaxe does not bolt interaction on top of the renderer. The display tree is the interaction
model.

That is a very good thing once you lean into it. The same objects you position, mask, cache, and
animate are also the objects that receive clicks, touches, hover states, keyboard focus, and custom
events. You do not need one mental model for rendering and another for UI or gameplay input.

## The First Rule: Input Follows The Tree

Every `DisplayObject` is also an `EventDispatcher`.

That means a scene node can:

- receive input directly
- dispatch its own custom events
- bubble those events up to parents
- stop propagation when it wants to own an interaction

The practical consequence is simple:

- child order affects hit testing
- `visible`, `interactive`, masks, and `clipRect` affect interaction
- containers can behave like one surface or many, depending on `interactiveChildren`

If something is not receiving input, the first things to check are usually not "did I wire the
input system wrong?" but:

- is it visible?
- is `interactive` still `true`?
- is a parent clipping or masking it?
- is another child in front of it?

## The Everyday Event API

Graphaxe's events are [Emitter](https://github.com/Dimensionscape/Emitter)'s: `EventDispatcher` extends
`emitter.Emitter` and `Event` extends `emitter.Event`, adding a `data` payload. A listener added twice for the same
type runs once. Listeners run by `priority`, the third argument, higher first, and in the order they were added
within one. Emitter's own words (`on`, `once` and `off` with subscriptions, typed signals with `emit`) are on every
dispatcher's `events`. At the lowest level, the API is intentionally small:

- `addEventListener(...)`
- `removeEventListener(...)`
- `dispatchEvent(...)`
- `dispatch(...)`
- `dispatchEventWith(...)`

And on display objects specifically:

- `dispatchBubble(...)`
- `dispatchBubbleEvent(...)`

Use the plain dispatcher helpers for local events that do not need parent awareness. Use bubble
dispatch when the parent scene or owning screen should be able to react without tight coupling.

`dispatch(...)` and `dispatchBubble(...)` make a plain `Event`, so they take the names that go with one, such as
`Event.CHANGE`. To send a `MouseEvent.CLICK` or a `TouchEvent.TOUCH` of your own, make the `MouseEvent` or `TouchEvent`
and pass it to `dispatchEvent(...)` or `dispatchBubbleEvent(...)`.

```haxe
card.addEventListener(Event.TRIGGERED, function(event)
{
	trace("card triggered: " + event.data);
});

card.dispatchBubble(Event.TRIGGERED, "inventory.loadout");
```

That small pattern ends up carrying a lot of Graphaxe code. Buttons use it. Lists use it. Custom
components should too.

## Bubbling Is The Default Language Of Screens

Graphaxe bubble events behave the way you would expect from Flash or Starling:

- the original target stays in `event.target`
- each parent in the chain becomes `event.currentTarget`
- `stopPropagation()` stops the walk after the current dispatcher finishes
- `stopImmediatePropagation()` also prevents remaining listeners on the current dispatcher

This makes parent-owned screens easy to write. A child can stay focused on its own visuals while
the parent stays in charge of navigation, analytics, scene transitions, or tool state.

Use bubbling when:

- a reusable child should report something meaningful upward
- a screen shell should react to deep child interactions
- you want low-friction communication inside one display subtree

Do not use it as a substitute for every form of architecture. Bubble events are great inside a
scene. They are not a replacement for broader app state or data flow.

## Which Input Event Should You Start With?

Graphaxe gives you four main families:

- `MouseEvent`
- `TouchEvent`
- `PointerEvent`
- `KeyboardEvent`

The best way to think about them is:

- start with `PointerEvent` when you want one cross-device interaction path
- use `MouseEvent` when desktop semantics matter
- use `TouchEvent` when touch-specific behavior matters
- use `KeyboardEvent` for focused controls and scene shortcuts

### Gamepads And Dropped Files

Gamepads, joysticks, dropped files and sensors speak to the window:

```haxe
runtime.window.addEventListener(GamepadEvent.BUTTON_DOWN, event -> if (event.button == GamepadButton.A) jump());
runtime.window.addEventListener(GamepadEvent.AXIS_MOVE, event -> steer(event.gamepadId, event.axis, event.value));
runtime.window.addEventListener(DragDropEvent.DROP, event -> if (event.hasFiles) open(event.paths));
```

`GamepadButton` is Lime's (`lime.ui.GamepadButton`). See also `JoystickEvent` and `SensorEvent.UPDATE`. For thumbs on a
phone, use the [on-screen game controls](../ui/controls-and-themes.md#on-screen-game-controls).

## `PointerEvent`: The Best General-Purpose Choice

`PointerEvent.POINTER` is the unified input layer. It carries one or more pointer snapshots and can
represent mouse, touch, or pen input.

That makes it the best starting point for:

- draggable panels
- paint tools
- knobs, sliders, and dials
- multitouch surfaces
- controls that should work the same on desktop and mobile

The API is intentionally practical:

- `event.getPointer(target, ?phase, id, ?deviceType)`
- `event.getPointers(target, ?phase, ?out, ?deviceType)`
- `event.interactsWith(target)`

And each `Pointer` tracks the information you normally end up needing:

- `globalX`, `globalY`
- `previousGlobalX`, `previousGlobalY`
- `startGlobalX`, `startGlobalY`
- `phase`
- `button`
- `deviceType`
- `pressure`, `tiltX`, and `tiltY` for pen input

When a host supplies pen tilt to `GraphaxeRuntime.enqueuePointer`, each axis
records the signed angle in degrees from upright. A missing axis is `null`,
so a reported zero stays distinguishable from an unavailable reading. The
values are available on the event's pointer and its detached `clone()`.

```haxe
surface.addEventListener(PointerEvent.POINTER, onSurfacePointer);

function onSurfacePointer(event:PointerEvent):Void
{
	var pointer = event.getPointer(surface);
	if (pointer == null) return;

	switch (pointer.phase)
	{
		case PointerPhase.BEGAN:
			beginScrub(pointer.globalX);
		case PointerPhase.MOVED:
			updateScrub(pointer.globalX);
		case PointerPhase.ENDED, PointerPhase.CANCELLED:
			endScrub();
		default:
	}
}
```

That one listener already works better across desktop, touchscreen, and pen devices than wiring
three separate event types too early.

## `MouseEvent`: When Desktop Semantics Matter

`MouseEvent` is the compatibility layer Graphaxe builds from pointer input for classic desktop-style
behavior.

It is still exactly the right tool when you care about things like:

- `CLICK` and `DOUBLE_CLICK`
- `MOUSE_OVER` and `MOUSE_OUT`
- `ROLL_OVER` and `ROLL_OUT`
- `MOUSE_WHEEL`
- button-aware logic through `event.button`

It also gives you `globalX` and `globalY` directly, which keeps code short.

Each button has press, release and click events of its own: `MOUSE_DOWN`, `MOUSE_UP` and `CLICK` are the left
button's only, the right has `RIGHT_MOUSE_DOWN`, `RIGHT_MOUSE_UP` and `RIGHT_CLICK`, and the middle has
`MIDDLE_MOUSE_DOWN`, `MIDDLE_MOUSE_UP` and `MIDDLE_CLICK`. Buttons past those have none; look for their
`pointer.button` in a `PointerEvent`.

This is a good fit for desktop-heavy interfaces, inspectors, editors, and menu surfaces.

```haxe
card.addEventListener(MouseEvent.MOUSE_OVER, function(_)
{
	cardGlow.alpha = 1.0;
});

card.addEventListener(MouseEvent.MOUSE_OUT, function(_)
{
	cardGlow.alpha = 0.0;
});

card.addEventListener(MouseEvent.CLICK, function(_)
{
	openCard(cardID);
});
```

That is roughly the same pattern used in the showcase root for interactive demo cards: one event
for state, one event for activation, no extra input subsystem required.

## `TouchEvent`: Good For Touch-Specific Logic

`TouchEvent.TOUCH` is the touch compatibility layer built from touch-device pointers.

Use it when the interaction really is touch-centric:

- pinch or two-finger gestures
- a mobile-only surface
- code that wants `TouchPhase`
- compatibility with older touch-style scene logic

The useful helpers mirror the pointer API:

- `getTouch(target, ?phase, id)`
- `getTouches(target, ?phase, ?out)`
- `interactsWith(target)`

If you are starting from scratch and do not need touch-only behavior, `PointerEvent` is usually the
better foundation.

## Focus And Keyboard Flow

Keyboard routing in Graphaxe is more structured than many people expect.

When a key event arrives:

- Graphaxe sends it to `stage.focus` if there is one
- the event then bubbles through that object's ancestors
- if nothing is focused, the event bubbles from `root`
- if there is no root, the stage itself receives it

This is why root-level shortcuts and focused-control behavior can coexist cleanly.

It also means you should be deliberate about focus.

### What The Runtime Does For You

The runtime already helps here:

- primary press or touch on a focusable control moves focus to it
- clicking outside focusable controls clears stale focus
- `Tab` and `Shift+Tab` move through focusable targets

Many built-in controls already participate in this by setting `focusable = true`.

### What You Still Control

You can always assign focus directly:

```haxe
if (stage != null)
{
	stage.focus = searchField;
}
```

And you can listen for `FocusEvent.FOCUS_IN` and `FocusEvent.FOCUS_OUT` when your component needs to
show a caret, draw an outline, or change behavior while focused.

### A Useful Shortcut Tip

Global shortcuts are often best attached high in the scene tree, but guard them when text editing is
active. Otherwise a root-level shortcut can fire while a text field is trying to behave like a text
field.

## The Stage-Level Drag Pattern

One of the most important Graphaxe interaction patterns is:

1. Start the interaction on the object itself.
2. Promote tracking to the stage while the drag is active.
3. Remove the stage listeners as soon as the gesture ends.

This is the pattern used in the showcase whiteboard and the media deck drag controls. It keeps the
gesture alive even if the pointer leaves the original object bounds.

```haxe
private var dragPoint = new Point();
private var grabX = 0.0;
private var grabY = 0.0;

private function onPanelDown(event:MouseEvent):Void // panel.addEventListener(MouseEvent.MOUSE_DOWN, onPanelDown)
{
	panel.parent.globalToLocal(event.globalX, event.globalY, dragPoint);
	grabX = dragPoint.x - panel.x;
	grabY = dragPoint.y - panel.y;
	stage.addEventListener(MouseEvent.MOUSE_MOVE, onStageMove);
	stage.addEventListener(MouseEvent.MOUSE_UP, onStageUp);
	event.stopPropagation();
}

private function onStageMove(event:MouseEvent):Void
{
	panel.parent.globalToLocal(event.globalX, event.globalY, dragPoint);
	panel.x = dragPoint.x - grabX;
	panel.y = dragPoint.y - grabY;
}

private function onStageUp(_:MouseEvent):Void
{
	stage.removeEventListener(MouseEvent.MOUSE_MOVE, onStageMove);
	stage.removeEventListener(MouseEvent.MOUSE_UP, onStageUp);
}
```

The pointer is measured in the space of the panel's parent, which is where the panel's `x` and `y` are, so this holds
however the parent is moved, scaled or turned.

Two practical notes:

- use `globalToLocal(...)` or `localToGlobal(...)` instead of hand-rolled coordinate math
- always clean up stage listeners on release and in `dispose()`

## `interactive` And `interactiveChildren` Matter A Lot

These two flags solve a surprising amount of day-to-day friction.

Use `interactive = false` when an object is visual decoration only:

- glows
- particles
- frames
- labels that should never steal hits

Use `interactiveChildren = false` when a container should behave like one big surface even though it
has many visuals inside.

That is a great fit for:

- composite cards
- whole-window drag handles
- button skins made of several layered images
- decorative containers with one parent-level click target

## Custom Controls Should Emit Meaning, Not Raw Gestures

A good Graphaxe component usually consumes low-level input and emits higher-level intent.

For example:

- a button should usually emit `Event.TRIGGERED`
- a picker should usually emit `Event.CHANGE`
- a drawing surface may emit a domain-specific event when a stroke is committed

That keeps the parent scene from caring whether the input started as a mouse click, a touch tap, or
a pen press.

Built-in controls follow this approach already. It is one of the reasons Graphaxe UI feels coherent
with the rest of the framework instead of bolted on.

## Small Tricks That Pay Off

- Set `cursor` on interactive objects so desktop users get better affordances for free.
- For a mouse cursor of your own, set `Mouse.cursor = MouseCursor.CUSTOM(picture, x, y)`: a `BitmapData` of up to
  32 by 32 pixels, and the point in it that clicks. `Mouse.reset()` goes back to what each object asks for.
- Use `MouseEvent.MOUSE_WHEEL` for zoom or scrub behavior instead of inventing a separate desktop
  path.
- Prefer `PointerEvent` over separate mouse and touch listeners when building something new.
- Use `stopPropagation()` sparingly. It is for owning a gesture, not for hiding messy architecture.
- Remember that keyboard events bubble from the focused object. Parent containers can use that to
  centralize shortcuts and still let focused children own text entry.
- For editor-style tools, `gx.system.Clipboard` is available and fits naturally alongside focused
  text fields, inspectors, and command surfaces.

## Choosing The Right Level

Listen for high-level control events when:

- you are wiring screens together
- built-in UI already expresses the intent you care about
- you want interaction code that reads like product behavior

Listen for low-level pointer or mouse events when:

- you are building the control itself
- dragging or custom hit behavior matters
- device details like wheel delta, button index, or multitouch state matter

That is the main Graphaxe interaction habit worth building early: stay high-level by default, and
drop lower only when the behavior actually needs it.
