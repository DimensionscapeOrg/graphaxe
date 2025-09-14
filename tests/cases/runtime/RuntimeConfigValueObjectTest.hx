package cases.runtime;

import gx.GraphaxeConfig;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.FXAAQuality;
import gx.rendering.GraphicsProfile;
import gx.rendering.RenderBackend;
import gx.rendering.SMAAQuality;
import gx.runtime.FrameMetricsMode;
import gx.runtime.FullScreenMode;
import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.MainLoopSettings;
import gx.runtime.UpdatePhaseMetrics;
import gx.runtime.Viewport;
import gx.runtime.VSyncMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;
import utest.Assert;
import utest.Test;

class RuntimeConfigValueObjectTest extends Test
{
	public function testRuntimeModesExposeLabelsDescriptionsAndValidation():Void
	{
		var frameMetricsModes = FrameMetricsMode.values();
		Assert.equals(3, frameMetricsModes.length);
		Assert.equals(FrameMetricsMode.OFF, frameMetricsModes[0]);
		Assert.equals(FrameMetricsMode.RENDER, frameMetricsModes[1]);
		Assert.equals(FrameMetricsMode.FULL, frameMetricsModes[2]);
		Assert.equals("Off", FrameMetricsMode.OFF.getLabel());
		Assert.equals("Render", FrameMetricsMode.RENDER.getLabel());
		Assert.equals("Full", FrameMetricsMode.FULL.getLabel());
		Assert.isTrue(FrameMetricsMode.isValid(FrameMetricsMode.RENDER));
		Assert.isFalse(FrameMetricsMode.isValid(cast "trace"));

		Assert.isTrue(FullScreenMode.isValid(FullScreenMode.WINDOWED));
		Assert.isTrue(FullScreenMode.isValid(FullScreenMode.DESKTOP));
		Assert.isTrue(FullScreenMode.isValid(FullScreenMode.EXCLUSIVE));
		Assert.isFalse(FullScreenMode.isValid(cast "immersive"));

		var loopModes = MainLoopMode.values();
		Assert.equals(3, loopModes.length);
		Assert.equals(MainLoopMode.HOST_DRIVEN, loopModes[0]);
		Assert.equals(MainLoopMode.FIXED_STEP, loopModes[1]);
		Assert.equals(MainLoopMode.PRESENTATION_DRIVEN, loopModes[2]);
		Assert.equals("Host Driven", MainLoopMode.HOST_DRIVEN.getLabel());
		Assert.equals("Fixed Step", MainLoopMode.FIXED_STEP.getLabel());
		Assert.equals("Presentation Driven", MainLoopMode.PRESENTATION_DRIVEN.getLabel());
		Assert.equals(MainLoopMode.PRESENTATION_DRIVEN, MainLoopMode.normalize(cast "renderDriven"));
		Assert.isTrue(MainLoopMode.isPresentationDriven(cast "renderDriven"));
		Assert.isFalse(MainLoopMode.isValid(cast "sleepy"));

		var loopProfiles = MainLoopProfile.values();
		Assert.equals(4, loopProfiles.length);
		Assert.equals(MainLoopProfile.BALANCED, loopProfiles[0]);
		Assert.equals(MainLoopProfile.PRECISION, loopProfiles[1]);
		Assert.equals(MainLoopProfile.LOW_ENERGY, loopProfiles[2]);
		Assert.equals(MainLoopProfile.UNCAPPED, loopProfiles[3]);
		Assert.equals("Balanced", MainLoopProfile.BALANCED.getLabel());
		Assert.equals("Precision", MainLoopProfile.PRECISION.getLabel());
		Assert.equals("Low Energy", MainLoopProfile.LOW_ENERGY.getLabel());
		Assert.equals("Uncapped", MainLoopProfile.UNCAPPED.getLabel());
		Assert.isFalse(MainLoopProfile.isValid(cast "turbo"));

		var vsyncModes = VSyncMode.values();
		Assert.equals(4, vsyncModes.length);
		Assert.equals(VSyncMode.OFF, vsyncModes[0]);
		Assert.equals(VSyncMode.ON, vsyncModes[1]);
		Assert.equals(VSyncMode.ADAPTIVE, vsyncModes[2]);
		Assert.equals(VSyncMode.AUTO, vsyncModes[3]);
		Assert.equals("Off", VSyncMode.OFF.getLabel());
		Assert.equals("Adaptive", VSyncMode.ADAPTIVE.getLabel());
		Assert.equals("Auto", VSyncMode.AUTO.getLabel());
		Assert.isFalse(VSyncMode.isValid(cast "lateSwap"));
	}

	public function testMainLoopSettingsNormalizeCloneAndDescribe():Void
	{
		var settings = new MainLoopSettings(cast "renderDriven", cast "unknown", -5.0, cast "bad", cast "trace");

		Assert.equals(MainLoopMode.PRESENTATION_DRIVEN, settings.mode);
		Assert.equals(MainLoopProfile.BALANCED, settings.profile);
		Assert.floatEquals(MainLoopSettings.INHERIT_TARGET_FRAME_RATE, settings.targetFrameRate);
		Assert.equals(VSyncMode.OFF, settings.vsyncMode);
		Assert.equals(FrameMetricsMode.RENDER, settings.frameMetricsMode);
		Assert.equals("Presentation Driven - Balanced - host fps - VSync Off - Render Metrics", settings.describe());

		var source = new MainLoopSettings(MainLoopMode.FIXED_STEP, MainLoopProfile.PRECISION, 59.94, VSyncMode.ADAPTIVE, FrameMetricsMode.FULL);
		settings.copyFrom(source);

		Assert.equals(MainLoopMode.FIXED_STEP, settings.mode);
		Assert.equals(MainLoopProfile.PRECISION, settings.profile);
		Assert.floatEquals(59.94, settings.targetFrameRate);
		Assert.equals(VSyncMode.ADAPTIVE, settings.vsyncMode);
		Assert.equals(FrameMetricsMode.FULL, settings.frameMetricsMode);
		Assert.equals("Fixed Step - Precision - 59.94 fps - VSync Adaptive - Full Metrics", settings.describe());

		var clone = settings.clone();
		Assert.isTrue(clone != settings);
		clone.mode = MainLoopMode.HOST_DRIVEN;
		Assert.equals(MainLoopMode.FIXED_STEP, settings.mode);

		var defaults = MainLoopSettings.defaults();
		Assert.equals(MainLoopMode.HOST_DRIVEN, defaults.mode);
		Assert.equals(MainLoopProfile.BALANCED, defaults.profile);
		Assert.floatEquals(MainLoopSettings.INHERIT_TARGET_FRAME_RATE, defaults.targetFrameRate);
		Assert.equals(VSyncMode.OFF, defaults.vsyncMode);
		Assert.equals(FrameMetricsMode.RENDER, defaults.frameMetricsMode);
	}

	public function testViewportAndUpdateMetricsSupportCopyResetAndClone():Void
	{
		var viewport = new Viewport(10, 20, 300, 400, 1.5);
		var clone = viewport.clone();
		Assert.isTrue(clone != viewport);
		Assert.equals(10, clone.x);
		Assert.equals(20, clone.y);
		Assert.equals(300, clone.width);
		Assert.equals(400, clone.height);
		Assert.floatEquals(1.5, clone.pixelRatio);

		var reused = new Viewport();
		Assert.isTrue(viewport.clone(reused) == reused);
		Assert.equals(10, reused.x);
		Assert.equals(20, reused.y);
		Assert.equals(300, reused.width);
		Assert.equals(400, reused.height);
		Assert.floatEquals(1.5, reused.pixelRatio);

		Assert.isTrue(reused.copyFrom(null) == reused);
		Assert.equals(0, reused.x);
		Assert.equals(0, reused.y);
		Assert.equals(0, reused.width);
		Assert.equals(0, reused.height);
		Assert.floatEquals(1.0, reused.pixelRatio);

		var source = new UpdatePhaseMetrics();
		source.totalUs = 123.0;
		source.jugglerUs = 12.0;
		source.enterFrameUs = 23.0;
		source.movieClipUs = 34.0;
		source.enterFrameListenerCount = 4;
		source.movieClipCount = 5;
		source.offscreenPassCount = 6;
		source.offscreenDrawCallCount = 7;

		var copy = new UpdatePhaseMetrics();
		copy.copyFrom(source);
		Assert.floatEquals(123.0, copy.totalUs);
		Assert.floatEquals(12.0, copy.jugglerUs);
		Assert.floatEquals(23.0, copy.enterFrameUs);
		Assert.floatEquals(34.0, copy.movieClipUs);
		Assert.equals(4, copy.enterFrameListenerCount);
		Assert.equals(5, copy.movieClipCount);
		Assert.equals(6, copy.offscreenPassCount);
		Assert.equals(7, copy.offscreenDrawCallCount);

		copy.reset();
		Assert.floatEquals(0.0, copy.totalUs);
		Assert.floatEquals(0.0, copy.jugglerUs);
		Assert.floatEquals(0.0, copy.enterFrameUs);
		Assert.floatEquals(0.0, copy.movieClipUs);
		Assert.equals(0, copy.enterFrameListenerCount);
		Assert.equals(0, copy.movieClipCount);
		Assert.equals(0, copy.offscreenPassCount);
		Assert.equals(0, copy.offscreenDrawCallCount);
	}

	public function testGraphaxeConfigSanitizesValuesAndClonesMainLoop():Void
	{
		var originalLoop = new MainLoopSettings(MainLoopMode.FIXED_STEP, MainLoopProfile.PRECISION, -10.0, cast "bad", FrameMetricsMode.FULL);
		var config = new GraphaxeConfig(640, 360, 0x123456, 0.5, 2.0, false, -4, GraphicsProfile.STANDARD_EXTENDED, false, cast "stretchy", cast "middle",
			originalLoop, AntialiasMode.FXAA(cast null));

		Assert.equals(640, config.stageWidth);
		Assert.equals(360, config.stageHeight);
		Assert.equals(0x123456, config.clearColor);
		Assert.floatEquals(0.5, config.clearAlpha);
		Assert.floatEquals(2.0, config.contentScaleFactor);
		Assert.isFalse(config.autoClear);
		Assert.equals(0, config.antialiasing);
		Assert.equals(GraphicsProfile.STANDARD_EXTENDED, config.graphicsProfile);
		Assert.isFalse(config.allowGraphicsProfileFallback);
		Assert.equals(RenderBackend.AUTO, config.renderBackend);
		Assert.equals(ScaleMode.NO_SCALE, config.scaleMode);
		Assert.equals(StageAlign.TOP_LEFT, config.stageAlign);
		Assert.isTrue(config.mainLoop != originalLoop);
		Assert.equals(MainLoopMode.FIXED_STEP, config.mainLoop.mode);
		Assert.equals(MainLoopProfile.PRECISION, config.mainLoop.profile);
		Assert.floatEquals(MainLoopSettings.INHERIT_TARGET_FRAME_RATE, config.mainLoop.targetFrameRate);
		Assert.equals(VSyncMode.OFF, config.mainLoop.vsyncMode);
		Assert.equals(FrameMetricsMode.FULL, config.mainLoop.frameMetricsMode);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.FXAA(FXAAQuality.MEDIUM), config.antialiasMode));

		config.antialiasMode = AntialiasMode.SMAA(SMAAQuality.ULTRA);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.SMAA(SMAAQuality.ULTRA), config.antialiasMode));

		originalLoop.mode = MainLoopMode.HOST_DRIVEN;
		Assert.equals(MainLoopMode.FIXED_STEP, config.mainLoop.mode);
		config.renderBackend = RenderBackend.VULKAN;
		Assert.equals(RenderBackend.VULKAN, config.renderBackend);

		var defaults = new GraphaxeConfig();
		Assert.equals(320, defaults.stageWidth);
		Assert.equals(480, defaults.stageHeight);
		Assert.equals(0x101820, defaults.clearColor);
		Assert.floatEquals(1.0, defaults.clearAlpha);
		Assert.floatEquals(1.0, defaults.contentScaleFactor);
		Assert.isTrue(defaults.autoClear);
		Assert.equals(0, defaults.antialiasing);
		Assert.equals(GraphicsProfile.AUTO, defaults.graphicsProfile);
		Assert.isTrue(defaults.allowGraphicsProfileFallback);
		Assert.equals(RenderBackend.AUTO, defaults.renderBackend);
		Assert.equals(ScaleMode.NO_SCALE, defaults.scaleMode);
		Assert.equals(StageAlign.TOP_LEFT, defaults.stageAlign);
		Assert.equals(MainLoopMode.HOST_DRIVEN, defaults.mainLoop.mode);
		Assert.isTrue(AntialiasModeTools.equals(AntialiasMode.OFF, defaults.antialiasMode));
	}
}
