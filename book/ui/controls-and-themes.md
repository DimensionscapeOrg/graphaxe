# Controls And Themes

Graphaxe UI feels best when you think of it as "display objects with measurement and styling" rather
than "a separate widget toolkit."

That framing explains almost everything:

- controls are display objects
- controls participate in focus and input like other scene objects
- controls measure and redraw lazily
- themes style controls by creating ordinary display content

## Mental Model

Graphaxe controls add three ideas on top of ordinary display behavior:

- they measure themselves
- they redraw through invalidation and validation
- they get their look from a `Theme`

If you already understand the display tree, UI should feel like a natural extension of that world,
not a new mental model.

## Control

`gx.ui.Control` is the base class.

It combines:

- `Sprite`
- `IFocusable`
- explicit versus measured sizing
- invalidation and validation
- theme resolution

The methods you will use most are:

- `invalidate()`
- `validate()`
- `draw()`
- `setMeasuredSize(...)`
- `setSize(...)`
- `resetSize()`

## Validation Model

The key habit in Graphaxe UI is: state changes invalidate, and `draw()` resolves the result.

That keeps:

- measurement
- child layout
- skin updates
- visual state refresh

in one predictable place.

This is much easier to maintain than scattering layout logic across constructors, event handlers,
and property setters.

## Built-In Controls

The built-in set already covers a lot of practical UI:

- `Button`, `CheckBox`, `RadioButton`
- `Label`
- `ProgressBar`, `Slider`
- `ScrollBar`, `ScrollContainer`
- `List`, `ListItemRenderer`, `DropDown`
- `TabBar`
- `TextInput`, `TextArea`
- [`DocumentView`](./document-view.md), for long rich text such as a chat
- `VirtualDPad`, `VirtualStick`, `VirtualButton`, for games on a phone

That is enough to build tool panels, settings screens, launcher UIs, and in-game menus without
inventing a base widget set from scratch.

## On-Screen Game Controls

`VirtualDPad`, `VirtualStick` and `VirtualButton` are for thumbs on a phone. Each follows its own
finger, so they work together, and a mouse or a pen works too.

```haxe
var pad = new VirtualDPad();
pad.diagonals = true; // four directions otherwise
pad.addEventListener(Event.CHANGE, _ -> player.steer(pad.direction.getX(), pad.direction.getY()));
addChild(pad);

var stick = new VirtualStick();
stick.floating = true; // its centre moves to where the thumb lands
stick.addEventListener(Event.CHANGE, _ -> player.move(stick.axisX, stick.axisY)); // -1 to 1
addChild(stick);

var attack = new VirtualButton();
attack.icon = new Image(swordTexture);
attack.addEventListener(Event.CHANGE, _ -> if (attack.isDown) player.attack());
addChild(attack);
```

A `VirtualButton` acts on press and stays down if the finger slides off it. `new VirtualButton(false)`
without a skin is an invisible area to tap.

A theme styles them through `styleVirtualDPad(...)`, `styleVirtualStick(...)` and
`styleVirtualButton(...)`. For pictures of your own, set `skinFactory`, or `baseSkinFactory` and
`knobSkinFactory` on the stick.

Graphaxe Engine connects them to its input with `InputManager.connectButton`, `connectDPad` and
`connectStick`.

## TextInput

`TextInput` is one line of text to type in. Give it a `prompt` to say what goes there:

```haxe
var find = new TextInput();
find.prompt = "Find by name...";
find.addEventListener(Event.CHANGE, _ -> showOnly(find.text));
```

The prompt shows only while the input is empty, and is never part of its `text`. `promptAlpha` sets how faint it is.

## Button

`Button` is the best control to study first because it exercises most of the system:

- focus
- press behavior
- label layout
- icon layout
- per-state skins
- toggle behavior
- keyboard activation

The important point is not just the API surface. It is that the button still feels like a display
object you can reason about, not like a special host widget.

## Theme

`gx.ui.Theme` is the styling dispatcher.

It styles by control type through hooks such as:

- `styleButton(...)`
- `styleCheckBox(...)`
- `styleRadioButton(...)`
- `styleSlider(...)`
- `styleList(...)`, and `styleListItem(...)` for its rows
- `styleDropDown(...)`
- `styleLabel(...)`

Theme resolution follows this order:

- explicit `control.theme`
- nearest ancestor control with a local theme
- `runtime.theme`
- `Theme.current`

That gives you both local and global control without making theme changes feel brittle.

`control.styleName = "danger"` asks the theme for a variant: it calls `styleVariant(control, styleName)`
after the control's own style.

## Theme Output Is Still Display Content

This is the part people often underestimate.

Theme skins are still ordinary display objects. Labels are still text fields. Icons are still normal
display content.

That means a custom theme does not need:

- a new renderer
- a new scene graph
- a separate asset system

It also means theme-generated visuals can still benefit from Graphaxe batching features.

## A Real Theme Example

The showcase app has a good production-style theme in
`samples/showcase/src/showcase/core/ShowcaseTheme.hx`.

A few useful details from that file:

- it subclasses `DefaultTheme`
- it switches to `ThemeTextureMode.ATLAS`
- it packs generated skin art through `buildTextureSkinSources()`
- it styles buttons, checkboxes, radio buttons, sliders, lists, dropdowns, and tabs consistently

That is a strong reference for how to build a theme that feels deliberate without throwing away the
engine's batching model.

## Writing A Custom Control

If a widget needs its own layout behavior, subclass `Control` and keep `draw()` as the place where
measurement and layout happen.

```haxe
import gx.ui.Control;
import gx.ui.Label;
import gx.ui.RoundRectSkin;

class StatusPill extends Control
{
	private var background:RoundRectSkin;
	private var label:Label;

	public function new(text:String)
	{
		super();
		background = new RoundRectSkin(80.0, 28.0, 0x17314C, 1.0, 14.0);
		label = new Label(text, false);
		addChild(background);
		addChild(label);
	}

	public override function draw():Void
	{
		var paddingX = 12.0;
		var paddingY = 6.0;

		label.validate();
		setMeasuredSize(label.width + paddingX * 2.0, label.height + paddingY * 2.0);

		background.setSize(getActualWidth(), getActualHeight());
		label.x = paddingX;
		label.y = Math.round((getActualHeight() - label.height) * 0.5);
	}
}
```

The exact visuals do not matter as much as the pattern:

- measure first
- set measured size
- lay out children using the resolved actual size

## Authoring A Theme

The clean theme workflow is:

1. subclass `Theme`
2. override the style hooks you care about
3. assign text formats, paddings, and skin factories
4. install it through `Theme.current`, `runtime.theme`, or a local `control.theme`

Use the scope that matches the change:

- `Theme.current` for a process-wide default
- `runtime.theme` for one running Graphaxe view
- `control.theme` for a local subtree override

## Tips

- Put measurement and child layout in `draw()`, not in random event handlers.
- Use a custom theme before building a custom control if the behavior is already right and only the
  look needs to change.
- Use a custom control when the layout or interaction model is truly different.
- Study `DefaultTheme` and `ShowcaseTheme` before inventing your own theme conventions.

If you want the next layer up from this chapter, read
[Reusable Controls And Data-Driven UI](./reusable-controls-and-data-driven-ui.md). That is where the
book moves from "what controls are" to "how to organize a real UI layer around them."
