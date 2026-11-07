package gx.core;

import gx.display.Quad;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.system.System;
import gx.utils.Align;
import gx.utils.TimeTools;

/**
 * Small on-screen runtime statistics overlay.
 */
class StatsDisplay extends Sprite
{
	private static inline var UPDATE_INTERVAL:Float = 0.5;
	private static inline var BYTES_TO_MB:Float = 1.0 / (1024.0 * 1024.0);
	private static inline var COMPACT_HEIGHT:Float = 24.0;
	private var background:Quad;
	private var labels:TextField;
	private var values:TextField;
	private var accumulatedTime:Float = 0.0;
	private var frameCount:Int = 0;
	private var currentDrawCount:Int = 0;
	private var currentFps:Float = 0.0;
	#if stats_wall_clock_fps
	private var fpsClockInitialized:Bool = false;
	private var lastFrameTimestamp:Float = 0.0;
	#end
	private var currentMemory:Float = -1.0;
	private var currentArrayBatchCount:Int = 0;
	private var currentMultiBatchCount:Int = 0;
	private var currentSingleBatchCount:Int = 0;
	private var currentVram:Float = -1.0;
	private var lastValuesText:String = null;
	private var providers:Array<IStatsProvider> = [];
	private var providersActive:Bool = false;
	private var lastLabelsText:String = null;
	#if advanced_stats
	private var currentAdvancedBlendPassCount:Int = 0;
	private var currentAdvancedBlendBackdropCopyCount:Int = 0;
	private var currentAdvancedBlendMs:Float = 0.0;
	#end

	public var drawCount(get, never):Int;
	public var fps(get, never):Float;
	public var memory(get, never):Float;
	public var gpuMemory(get, never):Float;
	/** Shows only the FPS and memory rows: no draw calls, GPU or provider rows, and none of their queries. */
	public var compact(default, set):Bool = false;
	/** Opacity of the panel's background, `0` to `1`. */
	public var backgroundAlpha(get, set):Float;

	/** Creates the stats overlay. */
	public function new()
	{
		super();

		var width = #if advanced_stats 132.0 #else 112.0 #end;
		var height = #if advanced_stats 74.0 #else 34.0 #end;
		var fontName = BitmapFont.MINI;
		var fontSize = 10.0;

		interactive = false;

		background = new Quad(width, height, 0x000000);
		background.alpha = 0.78;
		background.interactive = false;
		addChild(background);

		labels = new TextField(width - 8.0, height - 4.0, createLabelsText(), new TextFormat(fontName, fontSize, 0xFFFFFF, Align.LEFT, Align.TOP));
		labels.x = 4.0;
		labels.y = 2.0;
		labels.interactive = false;
		addChild(labels);

		values = new TextField(width - 8.0, height - 4.0, "", new TextFormat(fontName, fontSize, 0xFFFFFF, Align.RIGHT, Align.TOP));
		values.x = 4.0;
		values.y = 2.0;
		values.interactive = false;
		addChild(values);

		#if stats_wall_clock_fps
		addEventListener(Event.RENDER, onRenderFrame);
		#else
		addEventListener(Event.ENTER_FRAME, onRenderFrame);
		#end
		addEventListener(Event.ADDED_TO_STAGE, onStageChange);
		addEventListener(Event.REMOVED_FROM_STAGE, onStageChange);
		update();
	}

	/** Adds extension rows without replacing the built-in FPS/memory/batch panel. */
	public function addProvider(provider:IStatsProvider):Void {
		if (provider == null || providers.indexOf(provider) >= 0) return;
		providers.push(provider);
		provider.setActive(providersActive);
		update();
	}

	/** Removes rows and releases this panel's collection lease. Providers remain caller-owned. */
	public function removeProvider(provider:IStatsProvider):Void {
		if (!providers.remove(provider)) return;
		provider.setActive(false);
		update();
	}

	private function onStageChange(event:Event):Void {
		if (event.type == Event.REMOVED_FROM_STAGE) {
			providersActive = false;
			for (provider in providers) provider.setActive(false);
		} else syncProviderActivity();
	}

	private function syncProviderActivity():Void {
		if (providers.length == 0) { providersActive = false; return; }
		var active = stage != null && !compact;
		var node:gx.display.DisplayObject = this;
		while (active && node != null) { active = node.visible; node = node.parent; }
		if (active == providersActive) return;
		providersActive = active;
		for (provider in providers) provider.setActive(active);
	}

	/** Refreshes the displayed metrics immediately. */
	public function update():Void
	{
		syncProviderActivity();
		var activeRuntime = runtime;
		var drawCalls = activeRuntime != null ? activeRuntime.getDrawCallCount() : 0;
		currentDrawCount = drawCalls;

		currentSingleBatchCount = activeRuntime != null ? activeRuntime.getSingleTextureBatchDrawCallCount() : 0;
		currentMultiBatchCount = activeRuntime != null ? activeRuntime.getMultiTextureBatchDrawCallCount() : 0;
		currentArrayBatchCount = activeRuntime != null ? activeRuntime.getArrayTextureBatchDrawCallCount() : 0;
		var systemMemoryBytes = System.getMemoryBytes();
		currentMemory = systemMemoryBytes >= 0.0 ? systemMemoryBytes * BYTES_TO_MB : -1.0;
		if (compact)
		{
			background.height = COMPACT_HEIGHT;
			labels.height = values.height = COMPACT_HEIGHT - 4;
			var compactLabels = createLabelsText();
			if (compactLabels != lastLabelsText) { labels.text = compactLabels; lastLabelsText = compactLabels; }
			setValuesText(formatRate(currentFps) + "
" + formatMegabytes(currentMemory));
			return;
		}
		#if advanced_stats
		var videoMemoryBytes = System.getVramBytes(activeRuntime);
		currentAdvancedBlendPassCount = activeRuntime != null ? activeRuntime.getAdvancedBlendPassCount() : 0;
		currentAdvancedBlendBackdropCopyCount = activeRuntime != null ? activeRuntime.getAdvancedBlendBackdropCopyCount() : 0;
		currentAdvancedBlendMs = activeRuntime != null ? TimeTools.microsecondsToMilliseconds(activeRuntime.getAdvancedBlendCompositeUs()) : 0.0;
		currentVram = videoMemoryBytes >= 0.0 ? videoMemoryBytes * BYTES_TO_MB : -1.0;
		var valueText = buildAdvancedValuesText();
		#else
		currentVram = -1.0;
		var valueText = buildBasicValuesText();
		#end
		var labelText = createLabelsText();
		var extraCount = 0;
		for (provider in providers) for (row in provider.getRows()) {
			if (row == null) continue;
			if (row.label == null || row.value == null || row.label.indexOf("\n") >= 0 || row.label.indexOf("\r") >= 0
				|| row.value.indexOf("\n") >= 0 || row.value.indexOf("\r") >= 0)
				throw "Stats provider rows must contain single-line labels and values";
			labelText += "\n" + row.label;
			valueText += "\n" + row.value;
			extraCount++;
		}
		var panelHeight = (#if advanced_stats 74.0 #else 34.0 #end) + extraCount * 10;
		background.height = panelHeight;
		labels.height = values.height = panelHeight - 4;
		if (labelText != lastLabelsText) { labels.text = labelText; lastLabelsText = labelText; }
		setValuesText(valueText);
	}

	/** Removes listeners and disposes the overlay. */
	public override function dispose():Void
	{
		for (provider in providers) provider.setActive(false);
		providers.resize(0);
		providersActive = false;
		removeEventListener(Event.ADDED_TO_STAGE, onStageChange);
		removeEventListener(Event.REMOVED_FROM_STAGE, onStageChange);
		#if stats_wall_clock_fps
		removeEventListener(Event.RENDER, onRenderFrame);
		#else
		removeEventListener(Event.ENTER_FRAME, onRenderFrame);
		#end
		super.dispose();
	}

	private function onRenderFrame(event:Event):Void
	{
		syncProviderActivity();
		var deltaTime = resolveFpsDeltaTime(event);
		if (deltaTime <= 0.0) return;
		accumulatedTime += deltaTime;
		frameCount++;

		if (accumulatedTime >= UPDATE_INTERVAL)
		{
			currentFps = accumulatedTime > 0.0 ? frameCount / accumulatedTime : 0.0;
			accumulatedTime = 0.0;
			frameCount = 0;
			update();
		}
	}

	private inline function resolveFpsDeltaTime(event:Event):Float
	{
		#if stats_wall_clock_fps
		var now = TimeTools.nowSeconds();
		if (!fpsClockInitialized)
		{
			fpsClockInitialized = true;
			lastFrameTimestamp = now;
			return 0.0;
		}

		var delta = TimeTools.elapsedSeconds(lastFrameTimestamp, now);
		lastFrameTimestamp = now;
		return delta > 0.0 ? delta : 0.0;
		#else
		var enterFrameEvent:EnterFrameEvent = cast event;
		return enterFrameEvent.passedTime;
		#end
	}

	private inline function formatRate(value:Float):String
	{
		if (value < 100.0) return formatFixed(value, 1);
		return formatFixed(value, 0);
	}

	private inline function formatMegabytes(value:Float):String
	{
		if (value < 0.0) return "n/a";
		if (value < 100.0) return formatFixed(value, 1);
		return formatFixed(value, 0);
	}

	private inline function formatMillis(value:Float):String
	{
		if (value < 10.0) return formatFixed(value, 2);
		if (value < 100.0) return formatFixed(value, 1);
		return formatFixed(value, 0);
	}

	private inline function createLabelsText():String
	{
		if (compact) return "fps:
mem:";
		#if advanced_stats
		return "fps:\nmem:\nvram:\n2D calls:\ns/m/a:\nadv:\nadvms:";
		#else
		return "fps:\nmem:\n2D calls:";
		#end
	}

	private inline function setValuesText(value:String):Void
	{
		if (lastValuesText == value) return;
		lastValuesText = value;
		values.text = value;
	}

	private function buildBasicValuesText():String
	{
		var buffer = new StringBuf();
		buffer.add(formatRate(currentFps));
		buffer.add("\n");
		buffer.add(formatMegabytes(currentMemory));
		buffer.add("\n");
		buffer.add(Std.string(currentDrawCount));
		return buffer.toString();
	}

	private function buildAdvancedValuesText():String
	{
		var buffer = new StringBuf();
		buffer.add(formatRate(currentFps));
		buffer.add("\n");
		buffer.add(formatMegabytes(currentMemory));
		buffer.add("\n");
		buffer.add(formatMegabytes(currentVram));
		buffer.add("\n");
		buffer.add(Std.string(currentDrawCount));
		buffer.add("\n");
		buffer.add(currentSingleBatchCount);
		buffer.add("/");
		buffer.add(currentMultiBatchCount);
		buffer.add("/");
		buffer.add(currentArrayBatchCount);
		#if advanced_stats
		buffer.add("\n");
		buffer.add(currentAdvancedBlendPassCount);
		buffer.add("/");
		buffer.add(currentAdvancedBlendBackdropCopyCount);
		buffer.add("\n");
		buffer.add(formatMillis(currentAdvancedBlendMs));
		#end
		return buffer.toString();
	}

	private inline function formatFixed(value:Float, precision:Int):String
	{
		var multiplier = Math.pow(10.0, precision);
		var rounded = Math.round(value * multiplier) / multiplier;
		var text = Std.string(rounded);
		if (precision <= 0) return text;
		var dotIndex = text.indexOf(".");
		if (dotIndex < 0)
		{
			text += ".";
			dotIndex = text.length - 1;
		}
		while (text.length - dotIndex - 1 < precision)
		{
			text += "0";
		}
		return text;
	}

	private inline function get_drawCount():Int
	{
		return currentDrawCount;
	}

	private inline function get_fps():Float
	{
		return currentFps;
	}

	private inline function get_memory():Float
	{
		return currentMemory;
	}

	private inline function get_gpuMemory():Float
	{
		return currentVram;
	}

	private function set_compact(value:Bool):Bool
	{
		if (value == compact) return value;
		compact = value;
		update();
		return value;
	}

	private inline function get_backgroundAlpha():Float
	{
		return background.alpha;
	}

	private function set_backgroundAlpha(value:Float):Float
	{
		background.alpha = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		return background.alpha;
	}
}
