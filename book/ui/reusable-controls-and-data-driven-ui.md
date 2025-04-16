# Reusable Controls And Data-Driven UI

The moment a Graphaxe app grows past "a couple of buttons on one screen," the success or failure of
the UI layer stops being about widgets and starts being about habits.

This chapter is about those habits.

If you build Graphaxe UI around a few reusable controls, a small number of themes, and data-driven
selection patterns, the framework scales cleanly. If every screen manually positions and wires
everything from scratch, it gets messy fast even though the APIs themselves stay simple.

## The Real Goal

The goal is not "use every built-in control."

The goal is:

- screens stay readable
- controls own their own layout
- themes own appearance
- data providers own collections
- selection logic is not duplicated everywhere

That is the line between "we have a UI" and "we have a UI layer."

## A Good Graphaxe UI Layer Usually Has Three Levels

In practice, the most maintainable Graphaxe UI code tends to separate into:

- application or screen shells
- reusable custom controls
- themed built-in controls and renderers

Screen code should mostly compose controls and react to meaningful events. It should not be the
place where every button skin, text offset, and selection rule gets reinvented.

## `Control` Is Meant To Be Extended

`gx.ui.Control` is not a fancy base class you are supposed to tiptoe around. It is the normal place
to put custom UI behavior.

It already handles the hard parts that matter:

- focus participation
- measurement
- explicit versus measured sizing
- invalidation and validation
- theme resolution

That means your custom control can stay focused on three things:

- what state it owns
- how it measures itself
- how it lays out children in `draw()`

## The Most Important Control Habit

State changes should invalidate. `draw()` should resolve.

That sounds obvious, but it is the habit that keeps Graphaxe UI code from dissolving into random
constructor work and one-off event callbacks.

Good pattern:

- property setter updates state
- setter calls `invalidate()`
- `draw()` validates children, measures, lays out, and refreshes visuals

Less good pattern:

- constructor positions half the children
- one event handler updates width
- another event handler updates colors
- a third place tweaks text position because the first two were already hard to follow

## Measured Size Versus Explicit Size

This is one of the most useful parts of the control system.

Every control can have:

- measured size from its content
- explicit size from the parent

Use:

- `setMeasuredSize(...)` inside `draw()`
- `setSize(...)` when the parent wants to force a size
- `resetSize()` when the control should go back to content-driven measurement

And remember:

- `getActualWidth()` and `getActualHeight()` are the resolved post-validation size
- if you need current size during layout, call `validate()` first

This is what lets one control behave well both as an auto-sized label chip and as a full-width row
inside a panel.

## A Small But Real Custom Control Example

This is the kind of control worth building early in a real app: a reusable row component with
internal layout and a clear sizing model.

```haxe
import gx.text.TextFormat;
import gx.ui.Control;
import gx.ui.Label;
import gx.ui.RoundRectSkin;
import gx.utils.Align;

class MetricRow extends Control
{
	private var background:RoundRectSkin;
	private var nameLabel:Label;
	private var valueLabel:Label;

	public function new(name:String, value:String)
	{
		super();
		background = new RoundRectSkin(120.0, 32.0, 0x101A27, 1.0, 10.0);
		background.interactive = false;

		nameLabel = new Label(name);
		nameLabel.textFormat = new TextFormat("_sans", 12, 0x9CB7C9, Align.LEFT, Align.CENTER);

		valueLabel = new Label(value);
		valueLabel.textFormat = new TextFormat("_sans", 13, 0xF4FBFF, Align.RIGHT, Align.CENTER);

		addChild(background);
		addChild(nameLabel);
		addChild(valueLabel);
	}

	public function setValue(value:String):Void
	{
		valueLabel.text = value;
		invalidate();
	}

	public override function draw():Void
	{
		var paddingX = 12.0;
		var paddingY = 8.0;
		var gap = 12.0;

		nameLabel.validate();
		valueLabel.validate();

		var measuredWidth = nameLabel.width + valueLabel.width + paddingX * 2.0 + gap;
		var measuredHeight = Math.max(nameLabel.height, valueLabel.height) + paddingY * 2.0;
		setMeasuredSize(measuredWidth, measuredHeight);

		background.setSize(getActualWidth(), getActualHeight());
		nameLabel.x = paddingX;
		nameLabel.y = Math.round((getActualHeight() - nameLabel.height) * 0.5);
		valueLabel.x = getActualWidth() - paddingX - valueLabel.width;
		valueLabel.y = Math.round((getActualHeight() - valueLabel.height) * 0.5);
	}
}
```

Nothing in that example is exotic. That is the point.

If your project has ten or twenty small controls like this, screen code gets dramatically cleaner.

## Theme Scope Is A Real Design Tool

Graphaxe theme resolution is more useful when you stop thinking of it as "one global theme for the
whole app."

Controls resolve themes in this order:

- explicit `control.theme`
- nearest ancestor `Control` with a local theme
- `runtime.theme`
- `Theme.current`

That means theme scope is a genuine composition tool.

Use:

- `runtime.theme` for the app-wide default
- a local parent control theme when one panel or subtree needs a distinct look
- `Theme.current` as a broad process-wide fallback

One important nuance:

- theme inheritance is control-based, not sprite-based

If you want a subtree-wide local theme, the owner should usually be a `Control`, not a plain
`Sprite`.

## Applying Themes Early

Controls automatically resolve theme when they enter the stage.

That is enough most of the time. But if you assign a specific theme before stage attachment and need
correct measurement immediately, it is reasonable to call:

- `control.applyCurrentTheme()`
- `control.validate()`

This is exactly the kind of thing a screen shell may do while assembling a complex panel before it
is shown.

## `DataProvider` Is The Collection Boundary

Graphaxe list-style controls are deliberately simple here.

`DataProvider<T>` is an observable array-backed collection used by:

- `List`
- `DropDown`
- `TabBar`

Its job is not to be a full state-management system. Its job is to give controls a stable collection
object that emits `Event.CHANGE` when the collection changes.

That is enough for a lot of production UI.

```haxe
var modes = new DataProvider([
	"Balanced",
	"Precision",
	"Uncapped"
]);

var tabs = new TabBar<String>(modes);
tabs.addEventListener(Event.CHANGE, function(_)
{
	trace("selected tab: " + tabs.selectedItem);
});

modes.addItem("Low Energy");
```

Because the provider dispatches changes, the control can rebuild itself without your screen code
manually re-binding everything.

### A Practical Data Tip

`DataProvider` observes collection operations, not arbitrary mutation inside an item.

If the item is an object and you mutate one of its fields in place, the provider does not magically
know. In those cases, call `setItemAt(...)`, `replaceAll(...)`, or otherwise trigger the update path
you actually want.

## Selection Logic Belongs In Selection Helpers

One of the easiest ways to create brittle UI is to duplicate toggle and selection rules in every
screen.

Graphaxe already gives you good building blocks:

- `Button.toggle`
- `ComponentGroup<T>`
- `RadioButton.group`
- `selectedIndex`
- `selectedItem`

`ComponentGroup` is especially useful because it moves "exactly one item is active" logic into one
place instead of spreading it across several event handlers.

```haxe
var group = new ComponentGroup<Button>();
group.requireSelection = true;
group.allowDeselect = false;

for (label in ["Day", "Week", "Month"])
{
	var button = new Button(label, false);
	group.addItem(button);
	addChild(button);
}

group.addEventListener(Event.CHANGE, function(_)
{
	trace("active index: " + group.selectedIndex);
});
```

That is the same general pattern Graphaxe uses internally for things like `TabBar`.

## Built-In Controls Already Compose Well

A lot of the framework's UI value comes from how the built-in controls fit together:

- `List` uses `DataProvider`, selection state, keyboard navigation, and renderer factories
- `DropDown` owns a `Button` plus a themed popup `List`
- `TabBar` uses `DataProvider` and a `ComponentGroup<Button>`
- `RadioButton` is a `CheckBox` with group behavior

That means you can get surprisingly far by composing a few controls plus a couple of custom panels,
instead of building a whole widget library from scratch.

## Renderer Factories Are A Great Customization Point

Not every UI problem needs a new top-level control.

Sometimes the right move is:

- `List.itemRendererFactory`
- `TabBar.buttonFactory`
- `DropDown.itemRendererFactory`

That lets you change the presentation and behavior of repeated child components without rewriting the
parent container.

### A Very Important Renderer Tip

List renderers are reused.

That is good for performance, but it means your renderer must behave like a renderer, not like a
one-time view object with permanent ownership of one row.

Good renderer behavior:

- update visuals whenever `data` changes
- reset row-specific state during refresh
- assume the same instance may represent different items over time

`ListItemRenderer<T>` models this well: it updates label content from `data` and `owner` instead of
assuming it belongs to one item forever.

## Focus And Keyboard Support Are Not Optional Extras

Graphaxe controls are part of the normal focus system.

That matters because keyboard behavior is often where "looks fine" turns into "actually usable."

Built-in controls already do useful work here:

- buttons activate on keyboard
- lists support navigation and activation
- dropdowns hand focus to the popup list while open
- tab bars react to directional keys

If you build a custom control that behaves like a control, give some thought to:

- should it be focusable?
- what should happen on `KeyboardEvent.KEY_DOWN`?
- what visual state should change when `isFocused` becomes true?

That extra effort usually pays back immediately.

## A Good Screen Usually Owns Meaning, Not Widget Plumbing

This is one of the best practical tests for your UI architecture:

if a screen method mostly reads like product behavior, you are in good shape.

Good screen code:

- reacts to `Event.CHANGE`
- reacts to `Event.TRIGGERED`
- swaps data providers
- updates app state
- shows or hides panels

Less good screen code:

- hand-measures every label
- manually pushes hover colors into every child
- reimplements toggle rules one button at a time
- reaches into child internals constantly because the child never owned its own layout

## Practical Patterns Worth Repeating

- Build small custom controls for recurring layouts instead of rebuilding those layouts in every
  screen.
- Keep all measurement and child positioning inside `draw()`.
- Call `validate()` before reading a control's size during parent layout work.
- Set local themes on `Control` owners, not plain `Sprite` wrappers.
- Treat `DataProvider` as the collection boundary for list-style UI.
- Use `ComponentGroup` whenever selection should stay mutually exclusive.
- Customize renderer factories before inventing a whole new parent control.

## The Main Thing To Remember

Graphaxe UI is strongest when you let each layer do its job.

Let controls measure and draw themselves. Let themes own appearance. Let data providers own
collections. Let selection helpers own exclusivity. When those responsibilities stay separated, the
whole UI stack becomes much easier to grow without turning every screen into a one-off project.
