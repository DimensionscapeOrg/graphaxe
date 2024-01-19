package gx;

import gx.runtime.MainLoopSettings;
import gx.rendering.AntialiasMode;
import gx.rendering.AntialiasModeTools;
import gx.rendering.GraphicsProfile;
import gx.rendering.RenderBackend;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

/**
 * Boot-time configuration for a Graphaxe runtime.
 */
class GraphaxeConfig
{
	/** Logical stage width in Graphaxe points. */
	public var stageWidth:Int;

	/** Logical stage height in Graphaxe points. */
	public var stageHeight:Int;

	/** Default clear color for the back buffer. */
	public var clearColor:Int;

	/** Default clear alpha for the back buffer. */
	public var clearAlpha:Float;

	/** Logical-to-native content scale factor used for render textures and filters. */
	public var contentScaleFactor:Float;

	/** If true, Graphaxe clears the back buffer automatically before each main render. */
	public var autoClear:Bool;

	/** Requested back-buffer multisample antialiasing level. */
	public var antialiasing:Int;

	/** Optional Graphaxe-owned antialiasing mode applied as a final presentation pass. */
	public var antialiasMode:AntialiasMode;

	/** Controls how Graphaxe fits the logical stage into the host window. */
	public var scaleMode:ScaleMode;

	/** Controls where the fitted stage sits inside the host window when spare space or cropping exists. */
	public var stageAlign:StageAlign;

	/** Graphaxe-owned main-loop and frame pacing settings. */
	public var mainLoop:MainLoopSettings;

	/**
	 * Requested Graphaxe graphics profile policy.
	 *
	 * `AUTO` lets Graphaxe inspect the live GL surface family, validate important rendering features,
	 * and choose the strongest supported public hardware contract automatically. Specific profiles let
	 * applications deliberately target a narrower or stricter feature contract.
	 */
	public var graphicsProfile:GraphicsProfile;

	/**
	 * Controls whether Graphaxe may fall back from an incompatible requested graphics profile to the
	 * detected runtime hardware profile.
	 *
	 * When `false`, incompatible profile requests fail fast during renderer initialization.
	 */
	public var allowGraphicsProfileFallback:Bool;

	/**
	 * Preferred renderer backend requested for runtime boot.
	 *
	 * `AUTO` preserves the existing Graphaxe OpenGL renderer path.
	 */
	public var renderBackend:RenderBackend = RenderBackend.AUTO;

	/**
	 * Creates a runtime configuration object.
	 *
	 * @param stageWidth Logical stage width in Graphaxe points.
	 * @param stageHeight Logical stage height in Graphaxe points.
	 * @param clearColor Default back-buffer clear color in `0xRRGGBB` form.
	 * @param clearAlpha Default back-buffer clear alpha.
	 * @param contentScaleFactor Logical-to-native scale used for render textures and filters until a window layout overrides it.
	 * @param autoClear If `true`, Graphaxe clears the back buffer automatically before the main stage render.
	 * @param antialiasing Requested back-buffer multisample antialiasing level.
	 * @param graphicsProfile Requested graphics profile policy.
	 * @param allowGraphicsProfileFallback If `true`, Graphaxe may fall back to a compatible detected profile when the requested profile is unavailable.
	 * @param scaleMode Default stage-to-window fitting policy.
	 * @param stageAlign Default stage alignment within the fitted viewport.
	 * @param mainLoop Optional main-loop settings. When omitted, Graphaxe clones the default runtime loop settings.
	 * @param antialiasMode Optional Graphaxe-owned antialiasing mode for final scene presentation.
	 */
	public function new(stageWidth:Int = 320, stageHeight:Int = 480, clearColor:Int = 0x101820, clearAlpha:Float = 1.0, contentScaleFactor:Float = 1.0,
			autoClear:Bool = true, antialiasing:Int = 0, graphicsProfile:GraphicsProfile = GraphicsProfile.AUTO, allowGraphicsProfileFallback:Bool = true,
			scaleMode:ScaleMode = ScaleMode.NO_SCALE, stageAlign:StageAlign = StageAlign.TOP_LEFT, ?mainLoop:MainLoopSettings,
			antialiasMode:AntialiasMode = AntialiasMode.OFF)
	{
		this.stageWidth = stageWidth;
		this.stageHeight = stageHeight;
		this.clearColor = clearColor;
		this.clearAlpha = clearAlpha;
		this.contentScaleFactor = contentScaleFactor;
		this.autoClear = autoClear;
		this.antialiasing = antialiasing > 0 ? antialiasing : 0;
		this.antialiasMode = AntialiasModeTools.sanitize(antialiasMode);
		this.graphicsProfile = graphicsProfile;
		this.allowGraphicsProfileFallback = allowGraphicsProfileFallback;
		this.renderBackend = RenderBackend.AUTO;
		this.scaleMode = ScaleMode.isValid(scaleMode) ? scaleMode : ScaleMode.NO_SCALE;
		this.stageAlign = StageAlign.isValid(stageAlign) ? stageAlign : StageAlign.TOP_LEFT;
		this.mainLoop = mainLoop != null ? mainLoop.clone() : new MainLoopSettings();
	}
}
