package gx._internal.lime;

import lime.app.Application;
import lime.ui.Window as LimeWindow;
import gx.runtime.FrameMetricsMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.MainLoopSettings;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.VSyncMode;
import gx.rendering.RenderDevice;

class MainLoopBridge
{
	public static function apply(application:Application, nativeWindow:LimeWindow, settings:MainLoopSettings):Void
	{
		var resolved = settings != null ? settings : new MainLoopSettings();
		var hasExplicitFrameRate = resolved.targetFrameRate > 0.0;
		var frameProfile = toLimeFrameProfileName(resolved.profile);
		var frameOptions = toLimeFrameOptions(resolved.profile);
		var vsyncMode = toLimeVSyncModeName(resolved.vsyncMode);
		if (application != null)
		{
			var applicationDynamic:Dynamic = application;
			if (!tryInvokeConfigureFrameTiming(applicationDynamic, frameProfile, frameOptions, vsyncMode))
			{
				trySetProperty(applicationDynamic, "frameOptions", frameOptions);
				trySetProperty(applicationDynamic, "frameProfile", frameProfile);
				trySetProperty(applicationDynamic, "vsyncMode", vsyncMode);
			}
		}

		if (nativeWindow != null)
		{
			var windowDynamic:Dynamic = nativeWindow;
			trySetProperty(windowDynamic, "vsyncMode", vsyncMode);
			if (hasExplicitFrameRate) nativeWindow.frameRate = resolved.targetFrameRate;
		}
	}

	public static function applyMetrics(device:RenderDevice, runtime:GraphaxeRuntime, settings:MainLoopSettings):Void
	{
		var resolved = settings != null ? settings : new MainLoopSettings();
		if (runtime != null)
		{
			runtime.updateMetricsEnabled = resolved.frameMetricsMode == FrameMetricsMode.FULL;
		}

		if (device != null)
		{
			device.setProfilingEnabled(resolved.frameMetricsMode != FrameMetricsMode.OFF);
		}
	}

	private static inline function toLimeFrameProfileName(value:MainLoopProfile):String
	{
		return switch (value)
		{
			case MainLoopProfile.PRECISION: "precision";
			case MainLoopProfile.LOW_ENERGY: "lowEnergy";
			case MainLoopProfile.UNCAPPED: "uncapped";
			default: "balanced";
		};
	}

	private static inline function toLimeFrameOptions(profile:MainLoopProfile):Dynamic
	{
		return switch (profile)
		{
			case MainLoopProfile.PRECISION: {
					timePrecision: "highResolution",
					busyWait: "on",
					uncapMode: "off"
				};
			case MainLoopProfile.LOW_ENERGY: {
					timePrecision: "millisecond",
					busyWait: "off",
					uncapMode: "off"
				};
			case MainLoopProfile.UNCAPPED: {
					timePrecision: "highResolution",
					busyWait: "on",
					uncapMode: "hard"
				};
			default: {
					timePrecision: "auto",
					busyWait: "auto",
					uncapMode: "off"
				};
		};
	}

	private static inline function toLimeVSyncModeName(value:VSyncMode):String
	{
		return switch (value)
		{
			case VSyncMode.ON: "on";
			case VSyncMode.ADAPTIVE: "adaptive";
			case VSyncMode.AUTO: "auto";
			default: "off";
		};
	}

	private static function trySetProperty(target:Dynamic, name:String, value:Dynamic):Bool
	{
		if (target == null) return false;
		try
		{
			Reflect.setProperty(target, name, value);
			return true;
		}
		catch (_:Dynamic) {}
		return false;
	}

	private static function tryInvokeConfigureFrameTiming(target:Dynamic, profile:String, options:Dynamic, vsyncMode:String):Bool
	{
		if (target == null) return false;
		var method = Reflect.field(target, "configureFrameTiming");
		if (method == null) return false;

		try
		{
			Reflect.callMethod(target, method, [profile, options, vsyncMode]);
			return true;
		}
		catch (_:Dynamic) {}
		return false;
	}
}
