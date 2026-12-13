# Animation, Motion, And Timelines

Graphaxe gives you three different animation layers, and each one solves a different kind of
problem:

- `Animation` swaps textures over time
- `MovieClip` and `Timeline` rebuild display content frame by frame
- `Juggler`, `Tween`, and the scheduler animate general state over time

That split is one of the most important things to learn early. Once you stop expecting one system
to do every kind of animation, the API becomes much easier to use well.

## 1. Texture Animation

`gx.display.Animation` is the lightweight frame-sequence player.

Use it when the visual change is "show these textures in order" and nothing more complicated than
that.

Typical good fits:

- character run cycles
- pickups that shimmer or pulse
- ambient props like torches or signs
- flipbook-style FX

Important things to know:

- it extends `Image`
- it implements `IAdvanceable`
- it supports per-frame durations, sounds, and actions
- it is not auto-advanced just because it exists in the tree

That last point is the one people miss most often. `Animation` needs to be advanced manually or
added to a `Juggler`.

## Shared Frame Data

`AnimationFrames` is the reusable frame container behind several `Animation` instances.

Use it when many actors share the same frame sequence but each instance needs its own playback
state.

That is a great pattern for enemies, pickups, or UI flourishes that all use the same art but start
on different frames or run at different times.

## 2. Timeline Playback

`MovieClip` and `Timeline` are for authored frame content, not just texture swaps.

Use them when the animated thing is a changing display-list structure:

- labeled timeline states
- scene-based playback
- frame scripts
- button state labels

`MovieClip` exposes the familiar navigation methods:

- `gotoAndPlay(...)`
- `gotoAndStop(...)`
- `play()`
- `stop()`
- `nextFrame()`
- `prevFrame()`

And `Timeline` is the lower-level object that knows how to rebuild a given frame.

## MovieClips Advance Automatically

This is the big behavioral difference between `MovieClip` and `Animation`.

`MovieClip` playback is advanced automatically when the clip is on stage. `Animation` is not.

That makes movie clips feel very natural for authored timeline assets, because they stay part of
the normal scene lifecycle instead of asking app code to schedule them manually.

## Static Timeline Initialization

Not every timeline-authored asset needs to stay alive as a playing `MovieClip`.

`Sprite.fromTimeline(timeline)` lets you initialize a regular sprite from a timeline's current
frame. That is useful when a timeline is really an authoring convenience, not something that should
keep playing forever.

## Button Timelines

Graphaxe supports timeline-driven button states too.

When `MovieClip.buttonMode` is enabled, the engine can use labels such as:

- `_up`
- `_over`
- `_down`
- `_disabled`

That gives artists and UI authors a very usable state-authoring path without inventing a separate
button animation system.

## 3. Juggler, Tweens, Delayed Calls, And Scheduler Domains

The runtime creates a shared `juggler` for one-off motion tasks and general time-based work.

This is the right place for:

- tweens
- delayed calls
- repeating callbacks
- manually-driven `IAdvanceable` objects such as `Animation`

Above that, Graphaxe also gives you:

- `runtime.scheduler`
- `runtime.timeDomains`

Those are especially useful when a project grows past "a few tweens here and there" and starts
needing independent clocks, pause domains, or structured gameplay sequences.

## Tween Features

`Tween` is the direct property animation tool. A tween moves a `Tweenable`'s properties, named by
`TweenProperty` id, and eases them by an `Ease`:

```haxe
var juggler = runtime.juggler;
var fade = juggler.tween(card, 0.5, Ease.QUAD_OUT)
	.animate(ALPHA, 1)
	.moveTo(200, 80)
	.onComplete(showText)
	.handle;
```

Every display object is `Tweenable`: `X`, `Y`, `ALPHA`, `SCALE`, `SCALE_X`, `SCALE_Y`, `ROTATION`,
the pivots and skews, `WIDTH`, `HEIGHT`, a `Quad`'s `COLOR` (blended per channel) and a `Sprite`'s
3D properties; so is a sound's `AudioVoice` (`VOLUME`, `PITCH`, `PAN`). Anything else becomes one by
marking its fields `@:tween`:

```haxe
class Camera implements Tweenable
{
	@:tween public var zoom:Float = 1;
	@:tween(color) public var tint:Int = 0xFFFFFFFF;
}

juggler.tween(camera, 0.5, Ease.QUAD_OUT).animate(Camera.ZOOM, 1.2);
```

The macro writes each field's id (`Camera.ZOOM`), the reads and writes, and the two methods an
editor uses: `findTweenProperty("zoom")` and `listTweenProperties`. A timeline saved by Beat Fusion
Studio names properties, never numbers, and binds them once when it loads. A subclass's ids count on
from its parent's, so they never collide; a field with a setter is written through it.

Nothing here reflects or boxes: a frame writes each property through one virtual call, a built-in
`Ease` is one switch, and callbacks take no arguments, except `onUpdate`,
which is given the tween. A tween with no target moves nothing and gives its eased `progress` (or
`value(from, to)`) to `onUpdate`, for code that places things itself.

Other things worth knowing:

- `from`, `fromTo`, `toColor`, `toAngle` and `toAngleDegrees` (the short way round)
- `delay`, `repeat`, `repeatDelay`, `reflect`, `snapping`, `overwrite`
- `followedBy(target, duration, ease)` chains a tween that starts when this one ends
- a built-in curve lands exactly on the end value, whatever its formula
- `Transitions.getEase("quadOut")` turns a curve's name from data into an `Ease`, Starling's
  names and Flixel's alike; `curve(f)` eases by a function where no `Ease` fits

## Handles

The juggler pools the tweens and calls it makes, so once one finishes the object may be running
someone else's. Keep its `handle` instead: `juggler.stop(handle)` stops it while it runs and does
nothing once it has gone, and returns `MotionHandle.NONE` to clear the field it was kept in.

```haxe
fade = juggler.stop(fade);
```

`removeTweens(target)` stops everything moving one object. A tween made with `new` is never pooled.

## Ownership

A juggler is itself advanceable, so a part of a screen (a list row, a menu, a card) owns a juggler of its
own, added to the screen's. Everything the part starts goes there: `purge()` stops all of it and
nothing of anyone else's, `timeScale` pauses or slows just that part, and removing the part's juggler
from the screen's takes its tasks with it. Groups are structure, not numbers to keep apart.

```haxe
var rowMotion = screenMotion.child();
rowMotion.tween(row, 0.2, Ease.QUAD_OUT).animate(X, 90);
// The row leaves the list:
rowMotion.purge();
```

## Timelines From A File

A `MotionDocument` is a JSON file of named timelines, each of them tracks of keys for the properties of
named things. A `TimelinePlayer` plays one of them on yours:

```haxe
var document = MotionDocument.parse(json, "menu.timeline.json");
var arrive = new TimelinePlayer(document.get("arrive"), id -> parts.get(id)); // name to Tweenable
arrive.onEvent = name -> if (name == "cameraSettled") startInput();
runtime.juggler.add(arrive);
arrive.play(); // or play("settle"), from a label
```

It also has `stop()`, `seek(seconds)`, `time`, `duration`, `timeScale`, `loop` and `onComplete`. Both are in
`gx.motion.timeline`, and the documentation of `MotionDocument` describes the JSON.

## Scheduler Sequences

Once you need more structure, use the scheduler.

It adds:

- named domains
- fixed or variable stepping
- pause and scale control
- sequences and parallel branches

This is a good example of the level Graphaxe is aiming for: small apps can stay on the juggler,
larger apps can move into stronger orchestration without throwing the old path away.

```haxe
var game = runtime.scheduler.domain("game").fixed(1 / 60);
var ui = runtime.scheduler.domain("ui");

ui.after(0.2, showTooltip);

runtime.scheduler.sequence("game")
	.tween(player, 0.25, Ease.EASE_OUT, t -> t.animate(X, 400))
	.waitUntil(() -> player.grounded)
	.call(spawnDust);
```

## Choosing The Right Tool

Use `Animation` when:

- the animation is just a texture sequence
- you want per-frame durations, sounds, or actions
- manual or juggler-driven playback is fine

Use `MovieClip` and `Timeline` when:

- the animation is really an authored display-list timeline
- labels, scenes, or frame scripts matter
- automatic on-stage playback is the right behavior

Use `Tween` or scheduler sequences when:

- you are animating properties, not frames
- timing and orchestration matter
- the target might not even be a display object

## Tips

- Add `Animation` instances to `runtime.juggler` if you want them to behave like time-based scene
  objects.
- Use `AnimationFrames` when many instances share one sequence.
- Do not use a `MovieClip` just because something has multiple frames. Use it when timeline
  structure actually matters.
- Reach for scheduler domains once gameplay, UI, and FX need different pause or time-scale rules.
