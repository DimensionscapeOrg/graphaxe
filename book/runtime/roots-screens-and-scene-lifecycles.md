# Roots, Screens, And Scene Lifecycles

This is the chapter that turns "Graphaxe is running" into "our app is structured well."

The framework gives you a runtime, a stage, a root display object, asset loading, a juggler, and a
window. That is enough to build almost anything, but it does not force one app architecture on you.

That flexibility is great, but it also means teams need a few deliberate habits early.

## Start With One Honest Root

`GraphaxeRuntime` creates your root display object from the root factory as it starts. The window then
adds it to the stage, once `stage`, `runtime` and `stage.window` are all valid.

That means your root is not just a convenience object. It is the composition root of the running
app.

In most projects, a good root should:

- set up the main scene layers
- coordinate app-level services and scene switching
- start asset preparation
- own app-wide panels, overlays, and debug surfaces

It should not be:

- one giant class containing every scene's rendering logic
- a dumping ground for every leaf behavior in the app

Think of the root as the shell of the application, not the application in one file.

## Keep Constructors Light

Because the runtime creates the root before anything is on screen, constructor work should stay lightweight.

A very practical rule is:

- constructors create stable objects and wire basic listeners
- `ADDED_TO_STAGE` is where stage-aware bootstrapping begins

That is a strong Graphaxe habit because a lot of useful things only exist once the object is live:

- `stage`
- `runtime`
- final theme fallback
- resolved viewport and stage size

Heavy work like asset preparation, long scene construction, or renderer capability checks is usually
better started from `ADDED_TO_STAGE` or a later boot method.

## A Root Usually Wants Layers

One of the easiest ways to keep a Graphaxe app understandable is to create explicit top-level
layers.

A very normal layout looks like this:

- background layer
- scene or content layer
- HUD layer
- modal or popup layer
- debug or telemetry layer

```haxe
class AppRoot extends Sprite
{
	private var backgroundLayer:Sprite;
	private var sceneLayer:Sprite;
	private var hudLayer:Sprite;
	private var modalLayer:Sprite;

	public function new()
	{
		super();

		backgroundLayer = new Sprite();
		sceneLayer = new Sprite();
		hudLayer = new Sprite();
		modalLayer = new Sprite();

		addChild(backgroundLayer);
		addChild(sceneLayer);
		addChild(hudLayer);
		addChild(modalLayer);

		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	private function onAddedToStage(_):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		runtime.primeGraphicsCapabilities();
		bootInitialScreen();
	}
}
```

This is not flashy architecture. It is useful architecture.

When layers are explicit, scene switching, popups, overlays, and debug surfaces stop fighting for
ownership.

## Scene Switching Works Best Inside A Stable Shell

A lot of Graphaxe apps feel better when the root shell stays alive and the active scene changes
inside it.

That approach has real benefits:

- shared HUD and shell chrome stay mounted
- app-wide services stay easy to reach
- scene teardown becomes predictable
- transitions are easier to control

The showcase app is a good practical example of this. It keeps a stable shell and swaps demos into a
managed viewport instead of rebuilding the whole app every time the active scene changes.

## Use A Real Screen Lifecycle

You do not need a huge framework for this. A small lifecycle contract goes a long way.

The most useful states are usually:

- `prepare`
- `activate`
- `deactivate`
- `dispose`

That split maps surprisingly well to real app needs.

### `prepare`

Use `prepare` for:

- async asset bundle preparation
- one-time scene construction
- expensive setup you only want once

### `activate`

Use `activate` for:

- making the scene visible
- attaching stage listeners
- adding `IAdvanceable` objects to the juggler
- starting emitters, playback, or animation that should only run while active

### `deactivate`

Use `deactivate` for:

- hiding the scene
- removing stage listeners
- removing advanceables from the juggler
- stopping long-running effects that should not keep simulating

### `dispose`

Use `dispose` for:

- permanent cleanup
- disposing render textures, custom atlases, or owned resources
- removing the scene from memory entirely

That distinction matters a lot. Many bugs come from treating "temporarily inactive" and
"permanently destroyed" as the same thing.

A very good practical habit is to let `dispose()` begin by behaving like a final `deactivate()`.

In other words:

- remove stage listeners first
- stop scene-local motion and playback
- then dispose owned resources

That keeps teardown boring, which is exactly what you want.

Call `deactivate()` before the screen leaves the tree, or keep the `stage` and `runtime` it used in fields of your own.
Both are `null` once the screen is removed.

## A Small Screen Contract Example

```haxe
interface Screen
{
	var root(default, null):Sprite;
	function prepare(onReady:Void->Void):Void;
	function activate():Void;
	function deactivate():Void;
	function dispose():Void;
}
```

That may look almost too small, but it is already enough to keep scene ownership honest.

## Visibility Is Not The Whole Lifecycle

Setting `visible = false` is useful, but it is not the whole story.

When a scene goes inactive, ask:

- does it still have stage listeners attached?
- is it still in `runtime.juggler`?
- are particle systems still emitting?
- are videos or audio still playing?
- are timers or scheduler sequences still alive?

Visibility only affects rendering and hit testing. It does not automatically shut down every moving
part inside the scene.

## Put Stage Listeners On A Lifecycle, Not On Hope

This is one of the most common structural mistakes in scene code.

If a scene needs stage-level listeners for:

- dragging
- fullscreen shortcuts
- pointer capture patterns
- resize handling

then those listeners should attach in a deliberate lifecycle moment and detach just as deliberately.

The showcase demos do this well. They add stage listeners when a scene becomes active or when a
gesture begins, and they remove those listeners when the scene deactivates or the gesture ends.

That keeps behavior local and prevents stale scenes from still reacting in the background.

## Add And Remove Advanceables Intentionally

Graphaxe makes it easy to add things to `runtime.juggler`.

That convenience is excellent, but it also means teams should be intentional about ownership.

A good question to ask for every `IAdvanceable` object is:

- should this advance for the entire lifetime of the app, or only while this scene is active?

For many scene-local objects, the right answer is "only while active."

That is why the showcase particle-heavy scenes add and remove their `ParticleEmitter` instances from
the juggler during activation changes instead of leaving them running forever.

## Separate Scene Bounds From The Whole Stage

Not every scene needs the full stage.

Graphaxe's `clipRect` makes it easy to create viewport-style subregions:

- scene previews inside a shell
- editor panels
- embedded mini-scenes
- dashboards with a constrained content region

That is often cleaner than forcing every scene to think it owns the full stage all the time.

The showcase shell uses exactly this kind of idea for its demo viewport.

## Let Roots And Screens Own Engine Services

Graphaxe makes `runtime` easy to reach from any display object once it is on stage. That is useful,
but it does not mean every leaf object should talk directly to every service.

A practical rule:

- leaf objects should own local display behavior
- screens should usually own scene-level service use
- the app root should usually own app-level coordination

Examples:

- a custom button skin should not prepare bundles
- a screen can reasonably call `runtime.assets.prepare(...)`
- the root can reasonably own scene routing, theme setup, and app-wide overlays

This keeps your code readable because service usage stays close to the level where the decision
actually matters.

## Asset Preparation Should Follow Screen Boundaries

The clean mental model is:

- shared shell assets load at app boot
- screen-specific assets load at screen preparation time
- active screens use what they prepared

That keeps memory and startup behavior easier to reason about than one giant "load absolutely
everything first" pass in every project.

You do not need to overcomplicate this. Even a simple screen interface with a `prepare(...)` method
already creates a clean place for asset work to live.

For the asset-system side of that workflow, read
[Bundles, Residency, And Loading Strategy](../assets/bundles-residency-and-loading-strategy.md).

## Themes Usually Belong Near The Root

For most apps, the default theme should be installed at runtime or window level:

- `runtime.theme`
- `window.theme`
- `Theme.current`

Then local exceptions can live deeper in the tree on specific control owners.

This works well because the root or shell is usually the place where "what does this app look like?"
is a real application question, not a leaf-widget question.

## Multiwindow Changes The Boundary, Not The Pattern

If your app uses multiple windows, each window still follows the same basic structure:

- one runtime
- one stage
- one root
- one theme fallback chain

The architectural pattern does not really change. You are just repeating it per window instead of
once for the whole process.

## Practical Patterns Worth Repeating

- Keep one stable root shell and swap scenes inside it.
- Use `ADDED_TO_STAGE` to begin stage-aware boot work.
- Give scenes a real lifecycle instead of only toggling `visible`.
- Attach and detach stage listeners intentionally.
- Add and remove scene-local advanceables from the juggler based on activation.
- Use explicit top-level layers so HUD, content, modals, and debug surfaces do not fight each other.
- Let scene boundaries define where asset preparation and disposal happen.

For the finer-grained ownership side of that work, read
[Ownership, Disposal, And Cleanup](./ownership-disposal-and-cleanup.md).

## The Main Thing To Remember

Graphaxe does not force you into a giant framework, which is one of its strengths.

But that freedom works best when your project still adopts a few clear ownership rules: one honest
root, stable shell layers, real screen lifecycles, and deliberate activation boundaries. Once those
are in place, the rest of the framework becomes much easier to use well.
