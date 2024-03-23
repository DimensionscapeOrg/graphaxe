package gx._internal;

import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopSettings;
import gx.runtime.GraphaxeRuntime;
import gx.utils.TimeTools;

class MainLoopDriver
{
	private static inline var EPSILON:Float = 0.0000001;
	private static inline var MAX_ACCUMULATED_SECONDS:Float = 0.25;
	private static inline var MAX_FIXED_STEPS_PER_UPDATE:Int = 8;
	private static inline var DEFAULT_FIXED_FRAME_RATE:Float = 60.0;

	private var fixedStepAccumulator:Float = 0.0;
	private var lastMode:MainLoopMode = null;
	private var presentationClockInitialized:Bool = false;
	private var lastPresentationTimestamp:Float = 0.0;

	public function new() {}

	public function reset():Void
	{
		fixedStepAccumulator = 0.0;
		lastMode = null;
		presentationClockInitialized = false;
		lastPresentationTimestamp = 0.0;
	}

	public function advanceFromHostUpdate(runtime:GraphaxeRuntime, deltaSeconds:Float):Void
	{
		if (runtime == null || runtime.faulted) return;

		var settings = resolveSettings(runtime);
		var mode = syncMode(settings.mode);
		if (MainLoopMode.isPresentationDriven(mode)) return;

		var normalizedDelta = normalizeDelta(deltaSeconds);
		if (normalizedDelta <= 0.0) return;

		switch (mode)
		{
			case MainLoopMode.FIXED_STEP:
				var fixedDelta = resolveFixedDelta(settings);
				fixedStepAccumulator += normalizedDelta;
				if (fixedStepAccumulator > fixedDelta * MAX_FIXED_STEPS_PER_UPDATE)
				{
					fixedStepAccumulator = fixedDelta * MAX_FIXED_STEPS_PER_UPDATE;
				}

				var steps = 0;
				while (fixedStepAccumulator + EPSILON >= fixedDelta && steps < MAX_FIXED_STEPS_PER_UPDATE)
				{
					runtime.advanceTime(fixedDelta);
					fixedStepAccumulator -= fixedDelta;
					steps++;
				}

			default:
				runtime.advanceTime(normalizedDelta);
		}
	}

	@:deprecated("Use advanceFromHostUpdate instead.")
	public inline function advance(runtime:GraphaxeRuntime, deltaSeconds:Float):Void
	{
		advanceFromHostUpdate(runtime, deltaSeconds);
	}

	public function advanceFromPresentation(runtime:GraphaxeRuntime, timestampSeconds:Float):Void
	{
		if (runtime == null || runtime.faulted) return;

		var settings = resolveSettings(runtime);
		var mode = syncMode(settings.mode);
		if (!MainLoopMode.isPresentationDriven(mode) || !(timestampSeconds >= 0.0)) return;

		if (!presentationClockInitialized)
		{
			presentationClockInitialized = true;
			lastPresentationTimestamp = timestampSeconds;
			return;
		}

		var deltaSeconds = normalizeDelta(timestampSeconds - lastPresentationTimestamp);
		lastPresentationTimestamp = timestampSeconds;
		if (deltaSeconds > 0.0) runtime.advanceTime(deltaSeconds);
	}

	public inline function advanceFromPresentationTick(runtime:GraphaxeRuntime):Void
	{
		advanceFromPresentation(runtime, TimeTools.nowSeconds());
	}

	@:deprecated("Use advanceFromPresentationTick instead.")
	public inline function prepareRender(runtime:GraphaxeRuntime):Void
	{
		advanceFromPresentationTick(runtime);
	}

	private function syncMode(mode:MainLoopMode):MainLoopMode
	{
		var resolved = MainLoopMode.normalize(mode);
		if (lastMode != resolved)
		{
			lastMode = resolved;
			fixedStepAccumulator = 0.0;
			presentationClockInitialized = false;
			lastPresentationTimestamp = 0.0;
		}
		return resolved;
	}

	private static inline function resolveSettings(runtime:GraphaxeRuntime):MainLoopSettings
	{
		return runtime != null && runtime.config != null && runtime.config.mainLoop != null ? runtime.config.mainLoop : new MainLoopSettings();
	}

	private static inline function resolveFixedDelta(settings:MainLoopSettings):Float
	{
		var targetFrameRate = settings != null ? settings.targetFrameRate : DEFAULT_FIXED_FRAME_RATE;
		return targetFrameRate > 0.0 ? 1.0 / targetFrameRate : 1.0 / DEFAULT_FIXED_FRAME_RATE;
	}

	private static inline function normalizeDelta(value:Float):Float
	{
		if (!(value > 0.0)) return 0.0;
		return value > MAX_ACCUMULATED_SECONDS ? MAX_ACCUMULATED_SECONDS : value;
	}
}
