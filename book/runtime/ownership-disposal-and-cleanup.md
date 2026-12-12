# Ownership, Disposal, And Cleanup

This chapter is about one of the most practical Graphaxe skills: knowing which things are merely
offstage, which things are still alive, and which things are truly gone.

Graphaxe gives you a lot of explicit lifetime control. That is a strength. It lets small projects
stay simple and larger projects stay honest. It also means teams do better when they adopt a few
clear ownership rules early.

## Start With One Brutally Useful Distinction

Removing something from the display tree is not the same as disposing it.

That sounds obvious, but a lot of real bugs come from mixing those ideas together.

In Graphaxe:

- removal changes scene structure
- disposal ends ownership and performs cleanup

That leads to four very practical calls:

- `removeFromParent()`
- `removeFromParent(true)`
- `removeChild(child, true)`
- `removeChildren(0, -1, true)`

If a thing is only leaving the screen for now, remove it or deactivate it.

If a thing is actually finished and its resources should go away, dispose it.

## The Display Tree Gives You Good Shortcuts

Graphaxe makes the common cases straightforward.

`DisplayObject.removeFromParent(true)` is the one-line version of "take this object out and dispose
it", and it also works on an object that has no parent.

`DisplayObjectContainer.dispose()` is also intentionally strong. The container disposes its source
cache, removes its children, and disposes those children too.

That means a container can often be treated as a real ownership boundary:

- if the container owns the subtree, disposing the container is the right cleanup move
- if the container is only borrowing or temporarily hiding a subtree, do not dispose it casually

This is why `removeChildren(0, -1, true)` is such a useful Graphaxe reset pattern for screen
layers, demo viewports, scratch content layers, and modal hosts.

## Hiding Something Is Not Cleanup

Setting `visible = false` is a rendering decision, not a lifetime decision.

A hidden object may still:

- keep stage listeners alive
- stay in `runtime.juggler`
- hold a render texture
- keep an asset reference reachable
- own a live filter instance
- keep audio or video activity going

Hiding a scene is a great `deactivate()` move. It is a bad substitute for cleanup.

## Disposing An Object Cleans Up Its Own Side, Not Everyone Else's

`DisplayObject.dispose()` does several useful things for you:

- removes listeners attached to that object
- detaches enter-frame and render hooks from the stage
- releases flattened snapshot state
- detaches the current filter and backdrop filter
- detaches the current mask

That is a solid base contract.

It does not remove the object from its parent. Use `removeFromParent(true)`, or the parent goes on
drawing a disposed object.

But it is still only the object's own contract.

If your code attached listeners to some other dispatcher, you still own those subscriptions.

Common examples:

- `stage.addEventListener(...)`
- `stage.window.addEventListener(...)`
- `runtime.addEventListener(...)`
- a shared service bus or game model

Disposing a child object does not magically unregister listeners it added to some outside owner.

That is why Graphaxe code so often pairs:

- `ADDED_TO_STAGE` with `REMOVED_FROM_STAGE`
- `activate()` with `deactivate()`
- creation with explicit `dispose()`

## Stage Hooks Should Mirror Stage Presence

A very healthy Graphaxe habit is:

- attach stage-aware behavior when the object becomes live
- detach it when the object leaves the stage or the screen deactivates

You can see this pattern all over the framework itself:

- `Control` wires stage and focus lifecycle listeners
- `Canvas` schedules redraw work only while stage-backed
- `RenderView` schedules sync work when on stage and unschedules when removed
- `TileMap` and `TileMapView` both mirror stage presence with listener setup and teardown

That is the right mental model for app code too.

If a drag gesture needs stage-level mouse-up tracking, attach it for the drag and remove it when
the drag ends.

If a screen needs global shortcuts only while active, attach them in `activate()` and remove them in
`deactivate()`.

## Filters, Masks, Flattening, And Source Caches Do Not Share One Ownership Rule

These features all feel related because they affect rendering, but their lifetimes are not
identical.

### Filters

Filters are attached helpers, not child ownership.

If a display object is disposed, the filter is detached, but the filter instance is not disposed for
you.

That is deliberate. It lets you:

- reuse a filter
- keep filter ownership at a higher layer
- decide explicitly when expensive effect helpers die

If your screen created a filter just for one object and will never reuse it, dispose the filter
yourself when the screen dies.

### Masks

Masks are also detached rather than disposed automatically.

That is helpful when one mask object has a life of its own, but it also means you should be honest
about ownership. If the owner created the mask purely as an internal helper, the owner should
dispose it explicitly.

### Flattening

Flattened snapshots are owned by the display object.

That means:

- `flatten()` creates or refreshes the snapshot
- `unflatten()` releases it
- `dispose()` also releases it

This is one of the cleaner lifetime stories in the framework. If you use flattening, the object
that asked for the snapshot owns the snapshot.

### Source Caching

Source caching belongs to the container that enabled `cacheMode = CacheMode.SOURCE`.

The cached texture is rebuilt when needed and disposed when the container changes modes or is
disposed.

That makes source caching a safer first optimization than rolling your own offscreen cache too
early.

## Offscreen Surfaces Need A Real Owner

Graphaxe has both managed and explicit offscreen rendering tools.

That distinction matters a lot for cleanup.

Managed tools:

- flattened snapshots
- source caches
- `RenderView`'s internal texture
- `Canvas` surfaces

Explicit tools:

- `RenderTexture` instances you create yourself
- custom `BitmapData`
- custom texture books or atlases you build at runtime

The rule is simple:

- if Graphaxe created and owns the helper internally, disposal usually follows the owning object
- if your code created the resource directly, your code should dispose it directly

`RenderView` is a good example of the managed side. It owns its backing render texture and disposes it
when the view is disposed or when the backing surface must be recreated.

`RenderTexture` is the opposite. If your screen calls `runtime.createRenderTexture(...)`, that
texture is your screen's responsibility.

## A Small Cleanup Example

```haxe
class WorldScreen extends Sprite
{
	private var glow:BlurFilter;
	private var listeningStage:Stage;
	private var minimapTexture:RenderTexture;

	public function activate():Void
	{
		if (stage == null || listeningStage != null) return;
		listeningStage = stage;
		listeningStage.addEventListener(MouseEvent.MOUSE_UP, stage_onMouseUp);
	}

	public function deactivate():Void
	{
		if (listeningStage == null) return;
		listeningStage.removeEventListener(MouseEvent.MOUSE_UP, stage_onMouseUp);
		listeningStage = null;
	}

	public override function dispose():Void
	{
		deactivate();

		if (minimapTexture != null)
		{
			minimapTexture.dispose();
			minimapTexture = null;
		}

		if (glow != null)
		{
			glow.dispose();
			glow = null;
		}

		super.dispose();
	}

	private function stage_onMouseUp(event:MouseEvent):Void {}
}
```

The screen keeps the stage it listens to, because `removeFromParent(true)` takes it off the stage
before it calls `dispose()`.

The important part is not the exact code. The important part is the ownership story:

- stage listener belongs to active lifetime
- render texture belongs to this screen
- filter belongs to this screen
- display-list cleanup still flows through `super.dispose()`

## Assets Live On A Different Lifetime Than Display Objects

This is one of the easiest places to get confused in a content-heavy app.

A display object can disappear while the asset it used remains correctly resident in
`runtime.assets`.

For example:

- removing an `Image` does not evict its texture from the asset manager
- disposing a screen root does not automatically `release(...)` a bundle
- releasing a bundle does not remove display objects that still reference already-fetched assets

That is why asset lifetime usually belongs to:

- app boot
- screen preparation
- screen teardown
- streaming policy

not to one leaf display object.

If an asset came from `runtime.assets`, prefer asset-manager ownership rules:

- `prepare(...)`
- `pin(...)`
- `release(...)`
- `evict(...)`

`release(...)` frees only assets marked `TRANSIENT`. See
[Bundles, Residency, And Loading Strategy](../assets/bundles-residency-and-loading-strategy.md).

Use manual `texture.dispose()` only for textures your code truly created and owns itself.

## Text And UI Components Already Own A Lot Of Internal Machinery

This matters because Graphaxe text and UI controls are not just dumb rectangles.

`TextField`, `RichTextField`, and `Control` objects may own:

- internal child renderers
- focus behavior
- stage or window interaction hooks
- caret and selection helpers
- theme and validation state

The good news is that the built-in components generally clean up their internal machinery when
disposed.

The practical takeaway is simple:

- if a control or text field is permanently gone, really dispose it
- if a screen is only sleeping, usually deactivate or hide it instead

That gives the framework a clean chance to do the cleanup it already knows how to do.

## A Good Screen Teardown Order

When a real scene is dying, this order works well:

1. Stop the active behavior.
2. Remove outside listeners.
3. Remove juggler, scheduler, audio, or video activity.
4. Dispose owned offscreen resources and effect helpers.
5. Release or downgrade asset residency if this screen owned that lifetime.
6. Take the screen out and dispose it with `removeFromParent(true)`, or clear its layer with
   `removeChildren(0, -1, true)`.

That sounds like a lot on paper, but in practice it becomes a short ritual.

It also makes bugs easier to debug because ownership stays visible instead of being spread across
random callbacks.

## Practical Patterns Worth Repeating

- Treat containers as ownership boundaries only when they really own their subtrees.
- Pair every outside subscription with a clear unsubscribe moment.
- Use `removeFromParent(true)` when one object is truly dead and you want one honest line of code.
- Use `removeChildren(0, -1, true)` when resetting a whole owned layer.
- Call `deactivate()`-style cleanup before permanent disposal when a scene may still be active.
- Let `AssetManager` own catalog-backed asset residency, not random display objects.
- Dispose runtime-created render textures, bitmap data, and one-off filters explicitly.

## The Main Thing To Remember

Graphaxe is happiest when ownership is obvious.

The tree tells you what is visible. Your lifecycle tells you what is active. Your cleanup code tells
you what is truly owned. Once those three stories match, Graphaxe projects become much easier to
grow without leaks, stale listeners, or mysterious background behavior.
