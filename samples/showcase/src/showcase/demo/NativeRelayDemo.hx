package showcase.demo;

import gx.events.Event;
import gx.runtime.FrameMetricsMode;
import gx.runtime.FullScreenMode;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.VSyncMode;
import gx.runtime.Window;
import gx.text.AntiAliasType;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.utils.Align;
import gx.utils.ScaleMode;
import showcase.ConsoleBus;
import showcase.NativeRelayWindowRoot;
import showcase.core.ShowcaseCapabilities;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseTelemetry;

class NativeRelayDemo extends BaseShowcaseDemo
{
	private var capabilities:ShowcaseCapabilities;
	private var relayWindow:Window;
	private var statusField:RichTextField;

	public function new(runtime:GraphaxeRuntime, capabilities:ShowcaseCapabilities)
	{
		super(runtime, "native", "Native Relay", cast -1);
		this.capabilities = capabilities;
	}

	public override function buildOnce():Void
	{
		resetLayers();
		setSceneBounds(930.0, 690.0);

		var backing = ShowcaseAssetTools.solid(930.0, 690.0, 0x08111A, 1.0, runtime);
		backing.alpha = 0.8;
		sceneRoot.addChild(backing);

		var title = new TextField(0.0, 36.0, "Native Relay", new TextFormat("_sans", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.autoSize = TextFieldAutoSize.LEFT;
		title.x = 20.0;
		title.y = 16.0;
		hudRoot.addChild(title);

		var subtitle = new TextField(780.0, 46.0,
			"Native window controls stay visible here. On web, the limits are explicit.",
			new TextFormat("_sans", 13, 0xA8C4D8, Align.LEFT, Align.TOP));
		subtitle.x = 20.0;
		subtitle.y = 54.0;
		subtitle.wordWrap = true;
		hudRoot.addChild(subtitle);

		var openButton = createActionButton("Open Relay", 20.0, 128.0, openRelay);
		var focusButton = createActionButton("Focus Relay", 170.0, 128.0, function()
		{
			if (relayWindow != null) relayWindow.focus();
		});
		var closeButton = createActionButton("Close Relay", 320.0, 128.0, function()
		{
			if (relayWindow != null)
			{
				relayWindow.close();
				relayWindow = null;
			}
		});
		createActionButton("Loop Mode", 470.0, 128.0, cycleLoopMode);
		createActionButton("Loop Profile", 620.0, 128.0, cycleLoopProfile);
		createActionButton("VSync", 770.0, 128.0, cycleVSync);
		createActionButton("Metrics", 20.0, 176.0, cycleMetrics);
		createActionButton("Scale Mode", 170.0, 176.0, cycleScaleMode);
		createActionButton("Fullscreen", 320.0, 176.0, toggleFullscreen);
		createActionButton("Borderless", 470.0, 176.0, toggleBorderless);
		createActionButton("FS Mode", 620.0, 176.0, cycleFullScreenMode);

		#if !multiwindow
		openButton.enabled = false;
		focusButton.enabled = false;
		closeButton.enabled = false;
		#end

		statusField = new RichTextField();
		statusField.antiAliasType = AntiAliasType.SUBPIXEL;
		statusField.x = 20.0;
		statusField.y = 240.0;
		statusField.width = 890.0;
		statusField.height = 388.0;
		statusField.background = true;
		statusField.backgroundColor = 0x101A27;
		statusField.border = true;
		statusField.borderColor = 0x274764;
		statusField.multiline = true;
		statusField.wordWrap = true;
		statusField.selectable = true;
		var format = new RichTextFormat("_sans", 14, 0xEBF7FF);
		format.leading = 4;
		statusField.defaultTextFormat = format;
		hudRoot.addChild(statusField);

		var hint = new TextField(890.0, 32.0, "", new TextFormat("_sans", 13, 0xEAF6FF, Align.LEFT, Align.TOP));
		hint.x = 20.0;
		hint.y = 644.0;
		hint.wordWrap = true;
		hint.text = capabilities.multiwindow
			? "Native builds can open and close a relay window while the main app keeps running."
			: "Web builds show this panel, but opening a second window is available only on native targets.";
		hudRoot.addChild(hint);

	}

	public override function dispose():Void
	{
		if (relayWindow != null)
		{
			relayWindow.close();
			relayWindow = null;
		}
		super.dispose();
	}

	public override function update(dt:Float):Void
	{
		var window = runtime.window;
		statusField.htmlText =
			"<font color='#70F0E1'><b>Host window</b></font><br/>"
			+ "size: <font color='#F4FBFF'>" + window.width + "x" + window.height + "</font><br/>"
			+ "native: <font color='#F4FBFF'>" + window.nativeWidth + "x" + window.nativeHeight + "</font><br/>"
			+ "fullscreen: <font color='#F4FBFF'>" + window.fullscreen + "</font><br/>"
			+ "fullscreen mode: <font color='#F4FBFF'>" + window.fullscreenMode + "</font><br/>"
			+ "borderless: <font color='#F4FBFF'>" + window.borderless + "</font><br/>"
			+ "scale mode: <font color='#F4FBFF'>" + window.scaleMode + "</font><br/>"
			+ "main loop mode: <font color='#F4FBFF'>" + window.mainLoopMode.getLabel() + "</font><br/>"
			+ "main loop profile: <font color='#F4FBFF'>" + window.mainLoopProfile.getLabel() + "</font><br/>"
			+ "vsync: <font color='#F4FBFF'>" + window.vsyncMode.getLabel() + "</font><br/>"
			+ "frame metrics: <font color='#F4FBFF'>" + window.frameMetricsMode.getLabel() + "</font><br/>"
			+ "relay window: <font color='#F4FBFF'>" + (relayWindow != null ? "open" : "closed") + "</font><br/><br/>"
			+ "<font color='#FFB55D'><b>Log tail</b></font><br/>"
			+ StringTools.replace(ConsoleBus.snapshot, "\n", "<br/>");

		telemetry = new ShowcaseTelemetry(
			"Window relay.",
			relayWindow != null ? "relay open" : "relay closed",
			capabilities.multiwindow
				? "This panel can open a second window and change loop policy live."
				: "This panel stays visible here, but multiwindow support is available only on native targets.",
			[
				"multiwindow: " + capabilities.multiwindow,
				"main loop mode: " + window.mainLoopMode.getLabel(),
				"vsync: " + window.vsyncMode.getLabel(),
				"metrics: " + window.frameMetricsMode.getLabel(),
			]
		);
	}

	private function createActionButton(label:String, x:Float, y:Float, handler:Void->Void):Button
	{
		var button = applyShowcaseTheme(new Button(label));
		button.setSize(130.0, 34.0);
		button.x = x;
		button.y = y;
		button.addEventListener(Event.TRIGGERED, function(_)
		{
			handler();
		});
		hudRoot.addChild(button);
		return button;
	}

	private function openRelay():Void
	{
		#if multiwindow
		if (relayWindow != null)
		{
			relayWindow.focus();
			ConsoleBus.log("Focused the existing relay window.");
			return;
		}

		relayWindow = new Window(new NativeRelayWindowRoot(),
			{
				title: "Graphaxe Native Relay",
				width: 520,
				height: 700,
				resizable: true,
				allowHighDPI: true,
				frameRate: 60
			});
		relayWindow.addEventListener(Event.CLOSE, function(_)
		{
			relayWindow = null;
			ConsoleBus.log("Relay window closed.");
		});
		relayWindow.focus();
		ConsoleBus.log("Opened the native relay window.");
		#else
		ConsoleBus.log("Relay window requested, but this target does not support multiwindow.");
		#end
	}

	private function cycleLoopMode():Void
	{
		runtime.window.mainLoopMode = switch (runtime.window.mainLoopMode)
		{
			case MainLoopMode.HOST_DRIVEN: MainLoopMode.FIXED_STEP;
			case MainLoopMode.FIXED_STEP: MainLoopMode.PRESENTATION_DRIVEN;
			default: MainLoopMode.HOST_DRIVEN;
		};
		ConsoleBus.log("Main loop mode -> " + runtime.window.mainLoopMode.getLabel());
	}

	private function cycleLoopProfile():Void
	{
		runtime.window.mainLoopProfile = switch (runtime.window.mainLoopProfile)
		{
			case MainLoopProfile.BALANCED: MainLoopProfile.PRECISION;
			case MainLoopProfile.PRECISION: MainLoopProfile.UNCAPPED;
			case MainLoopProfile.UNCAPPED: MainLoopProfile.LOW_ENERGY;
			default: MainLoopProfile.BALANCED;
		};
		ConsoleBus.log("Main loop profile -> " + runtime.window.mainLoopProfile.getLabel());
	}

	private function cycleVSync():Void
	{
		runtime.window.vsyncMode = switch (runtime.window.vsyncMode)
		{
			case VSyncMode.OFF: VSyncMode.ON;
			case VSyncMode.ON: VSyncMode.ADAPTIVE;
			case VSyncMode.ADAPTIVE: VSyncMode.AUTO;
			default: VSyncMode.OFF;
		};
		ConsoleBus.log("VSync mode -> " + runtime.window.vsyncMode.getLabel());
	}

	private function cycleMetrics():Void
	{
		runtime.window.frameMetricsMode = switch (runtime.window.frameMetricsMode)
		{
			case FrameMetricsMode.OFF: FrameMetricsMode.RENDER;
			case FrameMetricsMode.RENDER: FrameMetricsMode.FULL;
			default: FrameMetricsMode.OFF;
		};
		ConsoleBus.log("Frame metrics mode -> " + runtime.window.frameMetricsMode.getLabel());
	}

	private function cycleScaleMode():Void
	{
		runtime.window.scaleMode = switch (runtime.window.scaleMode)
		{
			case ScaleMode.NO_SCALE: ScaleMode.SHOW_ALL;
			case ScaleMode.SHOW_ALL: ScaleMode.NO_BORDER;
			case ScaleMode.NO_BORDER: ScaleMode.EXACT_FIT;
			default: ScaleMode.NO_SCALE;
		};
		ConsoleBus.log("Scale mode -> " + runtime.window.scaleMode);
	}

	private function toggleFullscreen():Void
	{
		runtime.window.fullscreen = !runtime.window.fullscreen;
		ConsoleBus.log("Fullscreen -> " + runtime.window.fullscreen);
	}

	private function toggleBorderless():Void
	{
		runtime.window.borderless = !runtime.window.borderless;
		ConsoleBus.log("Borderless -> " + runtime.window.borderless);
	}

	private function cycleFullScreenMode():Void
	{
		runtime.window.fullscreenMode = switch (runtime.window.fullscreenMode)
		{
			case FullScreenMode.DESKTOP: FullScreenMode.EXCLUSIVE;
			default: FullScreenMode.DESKTOP;
		};
		ConsoleBus.log("Fullscreen mode -> " + runtime.window.fullscreenMode);
	}
}
