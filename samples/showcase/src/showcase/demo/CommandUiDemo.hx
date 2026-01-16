package showcase.demo;

import gx.display.Canvas;
import gx.display.Image;
import gx.events.Event;
import gx.events.MouseEvent;
import gx.runtime.GraphaxeRuntime;
import gx.system.Clipboard;
import gx.math.Point;
import gx.text.AntiAliasType;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFieldType;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.ui.Control;
import gx.ui.DataProvider;
import gx.ui.DefaultTheme;
import gx.ui.DropDown;
import gx.ui.List;
import gx.ui.ProgressBar;
import gx.ui.Slider;
import gx.ui.TabBar;
import gx.utils.Align;
import showcase.assets.Assets;
import showcase.assets.Bundles;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseCapabilities;
import showcase.core.ShowcaseTelemetry;

class CommandUiDemo extends BaseShowcaseDemo
{
	private static final TABS:Array<String> = ["Overview", "Input", "Runtime", "Whiteboard"];
	private static inline final WHITEBOARD_WIDTH:Float = 640.0;
	private static inline final WHITEBOARD_HEIGHT:Float = 304.0;

	private var bundleList:List<String>;
	private var capabilities:ShowcaseCapabilities;
	private var chargeBar:ProgressBar;
	private var chargeSlider:Slider;
	private var modeDropDown:DropDown<String>;
	private var notesField:RichTextField;
	private var overviewField:RichTextField;
	private var runtimeField:RichTextField;
	private var signalBar:ProgressBar;
	private var signalSlider:Slider;
	private var statusField:TextField;
	private var tabBar:TabBar<String>;
	private var textField:RichTextField;
	private var uiTheme:DefaultTheme;
	private var copyButton:Button;
	private var whiteboardCanvas:Canvas;
	private var whiteboardClearButton:Button;
	private var whiteboardHelpField:RichTextField;
	private var whiteboardIsDrawing:Bool = false;
	private var whiteboardLastX:Float = 0.0;
	private var whiteboardLastY:Float = 0.0;
	private var whiteboardPoint:Point = new Point();
	private var whiteboardStrokeCount:Int = 0;
	private var whiteboardPointCount:Int = 0;

	public function new(runtime:GraphaxeRuntime, capabilities:ShowcaseCapabilities)
	{
		super(runtime, "ui", "Command UI", Bundles.ui);
		this.capabilities = capabilities;
		this.uiTheme = new DefaultTheme();
	}

	public override function buildOnce():Void
	{
		resetLayers();

		var title = new TextField(0.0, 36.0, "Command UI", new TextFormat("_sans", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.autoSize = gx.text.TextFieldAutoSize.LEFT;
		title.x = 20.0;
		title.y = 16.0;
		hudRoot.addChild(title);

		var subtitle = new TextField(780.0, 46.0,
			"Text input, clipboard, tabs, lists, and runtime controls sharing one polished Graphaxe UI surface.",
			new TextFormat("_sans", 13, 0xA8C4D8, Align.LEFT, Align.TOP));
		subtitle.x = 20.0;
		subtitle.y = 54.0;
		subtitle.wordWrap = true;
		hudRoot.addChild(subtitle);

		tabBar = applyDemoTheme(new TabBar<String>(new DataProvider(TABS.copy())));
		tabBar.x = 20.0;
		tabBar.y = 116.0;
		tabBar.selectedIndex = 0;
		tabBar.addEventListener(Event.CHANGE, function(_)
		{
			refreshVisibleTab();
		});
		hudRoot.addChild(tabBar);

		overviewField = createRichField(20.0, 166.0, 420.0, 304.0);
		overviewField.htmlText =
			"<font color='#70F0E1'><b>Shared runtime</b></font><br/>"
			+ "Navigation, panels, and controls are built from the same display system as the rest of the app.<br/><br/>"
			+ "<font color='#7CCBFF'><b>Typed assets</b></font><br/>"
			+ "Bundles use generated references instead of loose string lookups.<br/><br/>"
			+ "<font color='#7CCBFF'><b>One surface</b></font><br/>"
			+ "Text, clipboard, windows, frame metrics, tilemaps, particles, video, render textures, and shaders all run in one runtime.";
		hudRoot.addChild(overviewField);

		bundleList = applyDemoTheme(new List<String>(new DataProvider([
			"core -> backdrop, chrome, UI clicks",
			"swarm -> orbital defense scene and batching strategy compare",
			"world -> tilemap, skyline, props",
			"fx -> reactor layers and post effects",
			"media -> sintel trailer, music tracks, licenses",
			"ui -> insignia and control styling",
		])));
		bundleList.x = 462.0;
		bundleList.y = 166.0;
		bundleList.setSize(448.0, 188.0);
		bundleList.selectedIndex = 0;
		hudRoot.addChild(bundleList);

		copyButton = applyDemoTheme(new Button("Copy Snapshot"));
		copyButton.setSize(150.0, 38.0);
		copyButton.x = 760.0;
		copyButton.y = 504.0;
		copyButton.addEventListener(Event.TRIGGERED, function(_)
		{
			Clipboard.text = buildSnapshot();
		});
		hudRoot.addChild(copyButton);

		whiteboardClearButton = applyDemoTheme(new Button("Clear Board"));
		whiteboardClearButton.setSize(132.0, 38.0);
		whiteboardClearButton.x = 618.0;
		whiteboardClearButton.y = 504.0;
		whiteboardClearButton.visible = false;
		whiteboardClearButton.addEventListener(Event.TRIGGERED, function(_)
		{
			resetWhiteboardCanvas();
		});
		hudRoot.addChild(whiteboardClearButton);

		modeDropDown = applyDemoTheme(new DropDown<String>(new DataProvider([
			"Balanced Loop",
			"Precision Loop",
			"Uncapped Profile",
			"Low Energy Profile",
		])));
		modeDropDown.setSize(210.0, 38.0);
		modeDropDown.x = 634.0;
		modeDropDown.y = 372.0;
		modeDropDown.selectedIndex = 0;
		modeDropDown.addEventListener(Event.CHANGE, function(_)
		{
			switch (modeDropDown.selectedIndex)
			{
				case 1:
					runtime.window.mainLoopProfile = gx.runtime.MainLoopProfile.PRECISION;
				case 2:
					runtime.window.mainLoopProfile = gx.runtime.MainLoopProfile.UNCAPPED;
				case 3:
					runtime.window.mainLoopProfile = gx.runtime.MainLoopProfile.LOW_ENERGY;
				default:
					runtime.window.mainLoopProfile = gx.runtime.MainLoopProfile.BALANCED;
			}
			refreshRuntimeCopy();
		});
		hudRoot.addChild(modeDropDown);

		textField = createRichField(20.0, 166.0, 420.0, 304.0);
		textField.visible = false;
		textField.type = TextFieldType.INPUT;
		textField.text =
			"Type here, select text, and try the sliders.\n\nThe horizontal and vertical controls below use the same UI system as the rest of the app.";
		hudRoot.addChild(textField);

		chargeBar = applyDemoTheme(new ProgressBar(gx.ui.Orientation.HORIZONTAL));
		chargeBar.x = 20.0;
		chargeBar.y = 422.0;
		chargeBar.setSize(420.0, 18.0);
		chargeBar.minimum = 0.0;
		chargeBar.maximum = 100.0;
		chargeBar.value = 72.0;
		chargeBar.visible = false;
		hudRoot.addChild(chargeBar);

		chargeSlider = applyDemoTheme(new Slider(gx.ui.Orientation.HORIZONTAL));
		chargeSlider.x = 20.0;
		chargeSlider.y = 452.0;
		chargeSlider.setSize(420.0, 24.0);
		chargeSlider.minimum = 0.0;
		chargeSlider.maximum = 100.0;
		chargeSlider.value = 72.0;
		chargeSlider.stepSize = 1.0;
		chargeSlider.visible = false;
		chargeSlider.addEventListener(Event.CHANGE, function(_)
		{
			chargeBar.value = chargeSlider.value;
		});
		hudRoot.addChild(chargeSlider);

		signalBar = applyDemoTheme(new ProgressBar(gx.ui.Orientation.VERTICAL));
		signalBar.x = 462.0;
		signalBar.y = 166.0;
		signalBar.setSize(18.0, 304.0);
		signalBar.minimum = 0.0;
		signalBar.maximum = 100.0;
		signalBar.value = 58.0;
		signalBar.visible = false;
		hudRoot.addChild(signalBar);

		signalSlider = applyDemoTheme(new Slider(gx.ui.Orientation.VERTICAL));
		signalSlider.x = 490.0;
		signalSlider.y = 166.0;
		signalSlider.setSize(24.0, 304.0);
		signalSlider.minimum = 0.0;
		signalSlider.maximum = 100.0;
		signalSlider.value = 58.0;
		signalSlider.stepSize = 1.0;
		signalSlider.visible = false;
		signalSlider.addEventListener(Event.CHANGE, function(_)
		{
			signalBar.value = signalSlider.value;
		});
		hudRoot.addChild(signalSlider);

		notesField = createRichField(530.0, 166.0, 380.0, 304.0);
		notesField.defaultTextFormat = new RichTextFormat("_sans", 15, 0xEAF6FF);
		notesField.x = 530.0;
		notesField.y = 166.0;
		notesField.type = TextFieldType.INPUT;
		notesField.text = "Operator notes. Editable, selectable, and styled to match the rest of the interface.";
		notesField.visible = false;
		hudRoot.addChild(notesField);

		runtimeField = createRichField(20.0, 166.0, 890.0, 304.0);
		runtimeField.visible = false;
		hudRoot.addChild(runtimeField);

		whiteboardCanvas = new Canvas();
		whiteboardCanvas.x = 20.0;
		whiteboardCanvas.y = 166.0;
		whiteboardCanvas.visible = false;
		whiteboardCanvas.addEventListener(MouseEvent.MOUSE_DOWN, onWhiteboardMouseDown);
		hudRoot.addChild(whiteboardCanvas);
		resetWhiteboardCanvas();

		whiteboardHelpField = createRichField(682.0, 166.0, 228.0, 304.0);
		whiteboardHelpField.visible = false;
		whiteboardHelpField.htmlText =
			"<font color='#70F0E1'><b>Sketch Pad</b></font><br/>"
			+ "Drag to draw a simple live vector stroke.<br/><br/>"
			+ "<font color='#7CCBFF'><b>Why it matters</b></font><br/>"
			+ "This is the same retained display tree and event flow used by the rest of the demos.<br/><br/>"
			+ "<font color='#7CCBFF'><b>Use it for</b></font><br/>"
			+ "Notes, quick markup, layout blocking, or proving out immediate-mode canvas work inside Graphaxe.";
		hudRoot.addChild(whiteboardHelpField);

		statusField = new TextField(584.0, 96.0, "", new TextFormat("_sans", 13, 0xEAF6FF, Align.LEFT, Align.TOP));
		statusField.x = 20.0;
		statusField.y = 500.0;
		statusField.wordWrap = true;
		hudRoot.addChild(statusField);

		var emblem = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.ui.signalEmblem));
		emblem.x = 820.0;
		emblem.y = 16.0;
		emblem.width = 82.0;
		emblem.height = 82.0;
		emblem.alpha = 0.7;
		hudRoot.addChild(emblem);

		refreshRuntimeCopy();
		refreshVisibleTab();
	}

	public override function update(dt:Float):Void
	{
		refreshRuntimeCopy();
		statusField.text = "Clipboard: " + (Clipboard.text != null && Clipboard.text.length > 0 ? "ready with a copied snapshot" : "empty")
			+ " | bundle: " + (bundleList != null && bundleList.selectedItem != null ? bundleList.selectedItem : "core")
			+ "\n" + getActiveStatusLine();

		telemetry = new ShowcaseTelemetry(
			"Command surfaces.",
			(tabBar != null && tabBar.selectedItem != null ? tabBar.selectedItem : TABS[0]) + " tab active",
			"Typed bundles, text input, lists, clipboard, and runtime controls all live in one runtime.",
			[
				"clipboard: " + (Clipboard.text != null && Clipboard.text.length > 0 ? "set" : "empty"),
				"texture arrays: " + capabilities.textureArrays,
				"particle instancing: " + capabilities.particleInstancing,
				"graphics profile: " + capabilities.graphicsProfileLabel,
			]
		);
	}

	private function refreshRuntimeCopy():Void
	{
		if (runtimeField == null) return;
		runtimeField.htmlText =
			"<font color='#70F0E1'><b>Runtime surfaces</b></font><br/>"
			+ "draw calls: <font color='#F4FBFF'>" + runtime.getDrawCallCount() + "</font><br/>"
			+ "batches s/m/a: <font color='#F4FBFF'>" + runtime.getSingleTextureBatchDrawCallCount() + "/"
			+ runtime.getMultiTextureBatchDrawCallCount() + "/" + runtime.getArrayTextureBatchDrawCallCount() + "</font><br/>"
			+ "priority splits: <font color='#F4FBFF'>" + runtime.getMultiBatchPrioritySplitCount() + "</font><br/>"
			+ "mesh batches: <font color='#F4FBFF'>" + runtime.getMeshBatchDrawCallCount() + "</font><br/>"
			+ "offscreen passes: <font color='#F4FBFF'>" + runtime.lastUpdateMetrics.offscreenPassCount + "</font><br/>"
			+ "offscreen draws: <font color='#F4FBFF'>" + runtime.lastUpdateMetrics.offscreenDrawCallCount + "</font><br/>"
			+ "video memory: <font color='#F4FBFF'>" + ShowcaseAssetTools.formatBytes(runtime.getVideoMemoryBytes()) + "</font><br/>"
			+ "graphics profile: <font color='#F4FBFF'>" + capabilities.graphicsProfileLabel + "</font><br/>"
			+ "texture arrays: <font color='#F4FBFF'>" + capabilities.textureArrays + "</font><br/>"
			+ "particle instancing: <font color='#F4FBFF'>" + capabilities.particleInstancing + "</font><br/>"
			+ "packed bc7: <font color='#F4FBFF'>" + capabilities.packedBc7 + "</font><br/>"
			+ "gpu view: <font color='#F4FBFF'>" + capabilities.gpuView + "</font><br/>"
			+ "video path: <font color='#F4FBFF'>" + capabilities.video + "</font><br/>"
			+ "multiwindow: <font color='#F4FBFF'>" + capabilities.multiwindow + "</font><br/>"
			+ "main loop: <font color='#F4FBFF'>" + runtime.window.mainLoopProfile.getLabel() + "</font>";
	}

	private function refreshVisibleTab():Void
	{
		var index = tabBar != null ? tabBar.selectedIndex : 0;
		overviewField.visible = index == 0;
		bundleList.visible = index == 0;
		modeDropDown.visible = index == 0;

		textField.visible = index == 1;
		chargeBar.visible = index == 1;
		chargeSlider.visible = index == 1;
		notesField.visible = index == 1;
		signalBar.visible = index == 1;
		signalSlider.visible = index == 1;

		runtimeField.visible = index == 2;
		whiteboardCanvas.visible = index == 3;
		whiteboardHelpField.visible = index == 3;
		whiteboardClearButton.visible = index == 3;
		if (copyButton != null)
		{
			copyButton.text = switch (index)
			{
				case 1: "Copy Input Snapshot";
				case 3: "Copy Whiteboard Snapshot";
				default: "Copy Snapshot";
			};
		}
	}

	private function buildSnapshot():String
	{
		return "Graphaxe Command UI Snapshot\n"
			+ "Selected tab: " + (tabBar != null && tabBar.selectedItem != null ? tabBar.selectedItem : TABS[0]) + "\n"
			+ "Graphics profile: " + capabilities.graphicsProfileLabel + "\n"
			+ "Texture arrays: " + capabilities.textureArrays + "\n"
			+ "Particle instancing: " + capabilities.particleInstancing + "\n"
			+ "Draw calls: " + runtime.getDrawCallCount() + "\n"
			+ "Batches s/m/a: " + runtime.getSingleTextureBatchDrawCallCount() + "/" + runtime.getMultiTextureBatchDrawCallCount() + "/"
			+ runtime.getArrayTextureBatchDrawCallCount() + "\n"
			+ "Video memory: " + ShowcaseAssetTools.formatBytes(runtime.getVideoMemoryBytes()) + "\n"
			+ "Whiteboard strokes: " + whiteboardStrokeCount + "\n"
			+ "Operator notes: " + (notesField != null ? notesField.text : "");
	}

	private inline function applyDemoTheme<T:Control>(control:T):T
	{
		control.theme = uiTheme;
		return control;
	}

	private function createRichField(x:Float, y:Float, width:Float, height:Float):RichTextField
	{
		var field = new RichTextField();
		field.antiAliasType = AntiAliasType.SUBPIXEL;
		field.x = x;
		field.y = y;
		field.width = width;
		field.height = height;
		field.background = true;
		field.backgroundColor = 0x101A27;
		field.border = true;
		field.borderColor = 0x274764;
		field.multiline = true;
		field.wordWrap = true;
		field.selectable = true;
		var format = new RichTextFormat("_sans", 14, 0xEBF7FF);
		format.leading = 4;
		field.defaultTextFormat = format;
		return field;
	}

	private function resetWhiteboardCanvas():Void
	{
		if (whiteboardCanvas == null) return;
		whiteboardCanvas.graphics.beginUpdate();
		whiteboardCanvas.graphics.clear();
		whiteboardCanvas.graphics.lineStyle(2.0, 0x325979, 1.0);
		whiteboardCanvas.graphics.beginFill(0xF8FCFF, 1.0);
		whiteboardCanvas.graphics.drawRoundRect(0.0, 0.0, WHITEBOARD_WIDTH, WHITEBOARD_HEIGHT, 16.0, 16.0);
		whiteboardCanvas.graphics.endFill();
		whiteboardCanvas.graphics.endUpdate();
		whiteboardStrokeCount = 0;
		whiteboardPointCount = 0;
		whiteboardIsDrawing = false;
	}

	private function onWhiteboardMouseDown(event:Event):Void
	{
		var mouseEvent:MouseEvent = cast event;
		if (mouseEvent.button != 0 || whiteboardCanvas == null) return;
		whiteboardCanvas.globalToLocal(mouseEvent.globalX, mouseEvent.globalY, whiteboardPoint);
		if (!isWhiteboardPointInside(whiteboardPoint.x, whiteboardPoint.y)) return;

		whiteboardCanvas.graphics.beginUpdate();
		whiteboardCanvas.graphics.lineStyle(4.0, 0x163D63, 0.94);
		whiteboardCanvas.graphics.moveTo(whiteboardPoint.x, whiteboardPoint.y);
		whiteboardCanvas.graphics.lineTo(whiteboardPoint.x + 0.01, whiteboardPoint.y + 0.01);
		whiteboardCanvas.graphics.endUpdate();
		whiteboardLastX = whiteboardPoint.x;
		whiteboardLastY = whiteboardPoint.y;
		whiteboardIsDrawing = true;
		whiteboardStrokeCount++;
		whiteboardPointCount++;

		if (root.stage != null)
		{
			root.stage.addEventListener(MouseEvent.MOUSE_MOVE, onStageWhiteboardMouseMove);
			root.stage.addEventListener(MouseEvent.MOUSE_UP, onStageWhiteboardMouseUp);
		}
		mouseEvent.stopPropagation();
	}

	private function onStageWhiteboardMouseMove(event:Event):Void
	{
		if (!whiteboardIsDrawing || whiteboardCanvas == null) return;
		var mouseEvent:MouseEvent = cast event;
		whiteboardCanvas.globalToLocal(mouseEvent.globalX, mouseEvent.globalY, whiteboardPoint);
		var clampedX = clampFloat(whiteboardPoint.x, 2.0, WHITEBOARD_WIDTH - 2.0);
		var clampedY = clampFloat(whiteboardPoint.y, 2.0, WHITEBOARD_HEIGHT - 2.0);
		if (Math.abs(clampedX - whiteboardLastX) < 1.0 && Math.abs(clampedY - whiteboardLastY) < 1.0) return;

		whiteboardCanvas.graphics.beginUpdate();
		whiteboardCanvas.graphics.lineStyle(4.0, 0x163D63, 0.94);
		whiteboardCanvas.graphics.moveTo(whiteboardLastX, whiteboardLastY);
		whiteboardCanvas.graphics.lineTo(clampedX, clampedY);
		whiteboardCanvas.graphics.endUpdate();
		whiteboardLastX = clampedX;
		whiteboardLastY = clampedY;
		whiteboardPointCount++;
	}

	private function onStageWhiteboardMouseUp(_):Void
	{
		whiteboardIsDrawing = false;
		if (root.stage != null)
		{
			root.stage.removeEventListener(MouseEvent.MOUSE_MOVE, onStageWhiteboardMouseMove);
			root.stage.removeEventListener(MouseEvent.MOUSE_UP, onStageWhiteboardMouseUp);
		}
	}

	private inline function isWhiteboardPointInside(x:Float, y:Float):Bool
	{
		return x >= 0.0 && y >= 0.0 && x <= WHITEBOARD_WIDTH && y <= WHITEBOARD_HEIGHT;
	}

	private function getActiveStatusLine():String
	{
		var index = tabBar != null ? tabBar.selectedIndex : 0;
		return switch (index)
		{
			case 1:
				"The same UI stack handles editable text, lists, sliders, tabs, and runtime instrumentation without leaving the scene.";
			case 2:
				"Runtime counters stay live while the rest of the showcase is active, so you can inspect batching and memory without a separate tool.";
			case 3:
				"Sketch directly on the canvas with a basic vector stroke and clear it when you want a fresh board. Strokes " + whiteboardStrokeCount + ", points " + whiteboardPointCount + ".";
			default:
				"Everything here is using the same runtime, assets, and display tree as the heavier demos, so the UI is a first-class scene instead of a separate shell.";
		};
	}

	private static inline function clampFloat(value:Float, minValue:Float, maxValue:Float):Float
	{
		return value < minValue ? minValue : (value > maxValue ? maxValue : value);
	}

	public override function dispose():Void
	{
		if (whiteboardCanvas != null)
		{
			whiteboardCanvas.removeEventListener(MouseEvent.MOUSE_DOWN, onWhiteboardMouseDown);
		}
		if (root != null && root.stage != null)
		{
			root.stage.removeEventListener(MouseEvent.MOUSE_MOVE, onStageWhiteboardMouseMove);
			root.stage.removeEventListener(MouseEvent.MOUSE_UP, onStageWhiteboardMouseUp);
		}
		super.dispose();
	}
}
