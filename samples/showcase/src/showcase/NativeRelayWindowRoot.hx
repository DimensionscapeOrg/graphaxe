package showcase;

import gx.core.StatsDisplay;
import gx.display.Sprite;
import gx.events.Event;
import gx.runtime.FullScreenMode;
import gx.system.Clipboard;
import gx.text.AntiAliasType;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.utils.Align;
import gx.utils.ScaleMode;
import showcase.core.ShowcaseAssetTools;

/** Secondary native window used by the showcase's Native Relay demo. */
class NativeRelayWindowRoot extends Sprite
{
	private var borderlessButton:Button;
	private var copyButton:Button;
	private var focusButton:Button;
	private var fullscreenButton:Button;
	private var fullscreenModeButton:Button;
	private var logField:RichTextField;
	private var scaleModeButton:Button;
	private var snapshotField:RichTextField;

	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		ConsoleBus.unsubscribe(refreshLog);
		super.dispose();
	}

	private function onAddedToStage(_):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		build();
		ConsoleBus.subscribe(refreshLog);
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
		refreshLog();
		refreshSnapshot();
		ConsoleBus.log("Native relay window ready.");
	}

	private function build():Void
	{
		var background = ShowcaseAssetTools.solid(520.0, 700.0, 0x08111A, 1.0, runtime);
		addChild(background);

		var title = new TextField(360.0, 34.0, "Native Relay", new TextFormat("_sans", 24, 0xF7FBFF, Align.LEFT, Align.CENTER));
		title.x = 24.0;
		title.y = 20.0;
		addChild(title);

		var subtitle = new TextField(430.0, 40.0,
			"A focused second-window control panel for the native showcase path.",
			new TextFormat("_sans", 13, 0xA9C7DD, Align.LEFT, Align.TOP));
		subtitle.x = 24.0;
		subtitle.y = 54.0;
		subtitle.wordWrap = true;
		addChild(subtitle);

		fullscreenButton = createActionButton("Toggle Fullscreen", 24.0, 112.0, toggleFullscreen);
		fullscreenModeButton = createActionButton("Cycle FS Mode", 270.0, 112.0, cycleFullscreenMode);
		scaleModeButton = createActionButton("Cycle Scale Mode", 24.0, 158.0, cycleScaleMode);
		borderlessButton = createActionButton("Toggle Borderless", 270.0, 158.0, toggleBorderless);
		copyButton = createActionButton("Copy Snapshot", 24.0, 204.0, copySnapshot);
		focusButton = createActionButton("Focus Window", 270.0, 204.0, focusWindow);

		snapshotField = createRichPanel(24.0, 264.0, 472.0, 188.0);
		logField = createRichPanel(24.0, 470.0, 472.0, 158.0);

		var stats = new StatsDisplay();
		stats.x = 520.0 - stats.width - 16.0;
		stats.y = 700.0 - stats.height - 16.0;
		addChild(stats);
	}

	private function createActionButton(label:String, x:Float, y:Float, handler:Void->Void):Button
	{
		var button = new Button(label);
		if (runtime != null && runtime.theme != null)
		{
			button.theme = runtime.theme;
			button.applyCurrentTheme();
		}
		button.setSize(226.0, 34.0);
		button.x = x;
		button.y = y;
		button.addEventListener(Event.TRIGGERED, function(_)
		{
			handler();
		});
		addChild(button);
		return button;
	}

	private function createRichPanel(x:Float, y:Float, width:Float, height:Float):RichTextField
	{
		var field = new RichTextField();
		field.antiAliasType = AntiAliasType.SUBPIXEL;
		field.x = x;
		field.y = y;
		field.width = width;
		field.height = height;
		field.background = true;
		field.backgroundColor = 0x0F1C29;
		field.border = true;
		field.borderColor = 0x224760;
		field.multiline = true;
		field.wordWrap = true;
		field.selectable = true;
		var format = new RichTextFormat("_sans", 14, 0xE9F7FF);
		format.leading = 4;
		field.defaultTextFormat = format;
		addChild(field);
		return field;
	}

	private function focusWindow():Void
	{
		if (runtime != null && runtime.window != null)
		{
			runtime.window.focus();
			ConsoleBus.log("Focused the relay window.");
		}
	}

	private function toggleFullscreen():Void
	{
		if (runtime == null || runtime.window == null) return;
		runtime.window.fullscreen = !runtime.window.fullscreen;
		ConsoleBus.log("Relay window fullscreen -> " + runtime.window.fullscreen + ".");
		refreshSnapshot();
	}

	private function toggleBorderless():Void
	{
		if (runtime == null || runtime.window == null) return;
		runtime.window.borderless = !runtime.window.borderless;
		ConsoleBus.log("Relay window borderless -> " + runtime.window.borderless + ".");
		refreshSnapshot();
	}

	private function cycleFullscreenMode():Void
	{
		if (runtime == null || runtime.window == null) return;
		runtime.window.fullscreenMode = switch (runtime.window.fullscreenMode)
		{
			case DESKTOP: EXCLUSIVE;
			case EXCLUSIVE: DESKTOP;
			default: DESKTOP;
		}
		ConsoleBus.log("Relay window fullscreen mode -> " + runtime.window.fullscreenMode + ".");
		refreshSnapshot();
	}

	private function cycleScaleMode():Void
	{
		if (runtime == null || runtime.window == null) return;
		runtime.window.scaleMode = switch (runtime.window.scaleMode)
		{
			case ScaleMode.SHOW_ALL: ScaleMode.NO_BORDER;
			case ScaleMode.NO_BORDER: ScaleMode.EXACT_FIT;
			case ScaleMode.EXACT_FIT: ScaleMode.NO_SCALE;
			default: ScaleMode.SHOW_ALL;
		}
		ConsoleBus.log("Relay window scale mode -> " + runtime.window.scaleMode + ".");
		refreshSnapshot();
	}

	private function copySnapshot():Void
	{
		Clipboard.text = buildSnapshotText();
		ConsoleBus.log("Copied relay window snapshot.");
	}

	private function refreshLog():Void
	{
		if (logField == null) return;
		logField.text = ConsoleBus.snapshot;
		logField.scrollV = logField.maxScrollV;
	}

	private function refreshSnapshot():Void
	{
		if (snapshotField == null || runtime == null || runtime.window == null) return;
		var window = runtime.window;
		snapshotField.htmlText =
			"<font color='#70F0E1'><b>Relay window</b></font><br/>"
			+ "size: <font color='#F7FBFF'>" + window.width + "x" + window.height + "</font><br/>"
			+ "native: <font color='#F7FBFF'>" + window.nativeWidth + "x" + window.nativeHeight + "</font><br/>"
			+ "fullscreen: <font color='#F7FBFF'>" + window.fullscreen + "</font><br/>"
			+ "fullscreen mode: <font color='#F7FBFF'>" + window.fullscreenMode + "</font><br/>"
			+ "scale mode: <font color='#F7FBFF'>" + window.scaleMode + "</font><br/>"
			+ "borderless: <font color='#F7FBFF'>" + window.borderless + "</font><br/>"
			+ "main loop mode: <font color='#F7FBFF'>" + window.mainLoopMode.getLabel() + "</font><br/>"
			+ "main loop profile: <font color='#F7FBFF'>" + window.mainLoopProfile.getLabel() + "</font><br/>"
			+ "vsync: <font color='#F7FBFF'>" + window.vsyncMode.getLabel() + "</font><br/>"
			+ "frame metrics: <font color='#F7FBFF'>" + window.frameMetricsMode.getLabel() + "</font><br/>"
			+ "visible: <font color='#F7FBFF'>" + window.visible + "</font><br/>"
			+ "opacity: <font color='#F7FBFF'>" + formatFixed(window.opacity, 2) + "</font>";
	}

	private function buildSnapshotText():String
	{
		if (runtime == null || runtime.window == null) return "Relay window unavailable.";
		var window = runtime.window;
		return "Native Relay\n"
			+ "size: " + window.width + "x" + window.height + "\n"
			+ "native: " + window.nativeWidth + "x" + window.nativeHeight + "\n"
			+ "fullscreen: " + window.fullscreen + "\n"
			+ "fullscreenMode: " + window.fullscreenMode + "\n"
			+ "scaleMode: " + window.scaleMode + "\n"
			+ "borderless: " + window.borderless + "\n"
			+ "mainLoopMode: " + window.mainLoopMode.getLabel() + "\n"
			+ "mainLoopProfile: " + window.mainLoopProfile.getLabel() + "\n"
			+ "vsync: " + window.vsyncMode.getLabel() + "\n"
			+ "frameMetrics: " + window.frameMetricsMode.getLabel() + "\n"
			+ "visible: " + window.visible + "\n"
			+ "opacity: " + formatFixed(window.opacity, 2);
	}

	private function onEnterFrame(_):Void
	{
		refreshSnapshot();
	}

	private static function formatFixed(value:Float, digits:Int):String
	{
		var factor = Math.pow(10.0, digits);
		var rounded = Math.round(value * factor) / factor;
		var text = Std.string(rounded);
		var dot = text.indexOf(".");
		if (digits <= 0) return dot >= 0 ? text.substr(0, dot) : text;
		if (dot < 0) return text + "." + StringTools.lpad("", "0", digits);
		var decimals = text.length - dot - 1;
		if (decimals < digits) text += StringTools.lpad("", "0", digits - decimals);
		return text;
	}
}
