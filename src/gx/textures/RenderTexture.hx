package gx.textures;
import gx.display.DisplayObject;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.RenderTarget;
import gx.rendering.SamplerState;
import gx.runtime.GraphaxeRuntime;

/**
 * Texture backed by an offscreen render target.
 */
class RenderTexture extends Texture
{
	/** Native render target associated with this texture. */
	public var renderTarget(default, null):RenderTarget;
	/** Runtime that owns the render target and render commands. */
	public var runtime(default, null):GraphaxeRuntime;

	/**
	 * Creates a renderable offscreen texture.
	 *
	 * @param runtime Runtime that owns the render target.
	 * @param width Logical texture width.
	 * @param height Logical texture height.
	 * @param premultipliedAlpha Whether the target should use premultiplied alpha.
	 * @param useDepthStencil Whether the target should allocate a depth-stencil buffer.
	 * @param scale Optional explicit content scale. When omitted, the runtime content scale is used.
	 * @param sampleCount Requested multisample count. Values below `2` keep the single-sample path.
	 */
	public function new(runtime:GraphaxeRuntime, width:Float, height:Float, premultipliedAlpha:Bool = true, useDepthStencil:Bool = true, scale:Float = -1.0,
			sampleCount:Int = 1)
	{
		var resolvedScale = scale > 0.0 ? scale : resolveRuntimeScale(runtime);
		var nativeWidth = nativeExtent(width, resolvedScale);
		var nativeHeight = nativeExtent(height, resolvedScale);
		var data = new TextureData(nativeWidth, nativeHeight, null, premultipliedAlpha, null,
			new TextureOptions(resolvedScale, false, premultipliedAlpha, false, false, true));
		super(data, new Rectangle(0.0, 0.0, width, height));
		this.runtime = runtime;
		renderTarget = new RenderTarget(nativeWidth, nativeHeight, this, useDepthStencil, sampleCount);
		data.__setRenderTarget(renderTarget);
	}

	private static function nativeExtent(extent:Float, scale:Float):Int
	{
		var pixels = extent * scale;
		var rounded = Math.fround(pixels);
		// Logical dimensions that came from an integer pixel grid can round-trip just above that integer.
		return Std.int(Math.max(1, Math.abs(pixels - rounded) < 1e-8 ? rounded : Math.ceil(pixels)));
	}

	/**
	 * Draws a display object into the render texture.
	 *
	 * @param object Display object to draw.
	 * @param transform Optional transform applied during the offscreen draw.
	 * @param alpha Additional alpha multiplier.
	 * @param clear Whether the target should be cleared before drawing.
	 * @param clearColor RGB clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha from `0.0` to `1.0`.
	 */
	public function draw(object:DisplayObject, ?transform:Matrix, alpha:Float = 1.0, clear:Bool = true, clearColor:Int = 0x000000, clearAlpha:Float = 0.0):Void
	{
		if (runtime.isRenderTextureBundleActive(this))
		{
			runtime.drawToRenderTextureBundle(this, object, transform, alpha);
		}
		else
		{
			runtime.renderToTextureInline(this, object, transform, alpha, clear, clearColor, clearAlpha);
		}
	}

	/**
	 * Draws a texture into this render texture, using a direct textured-quad path when possible.
	 *
	 * Trimmed and rotated source textures automatically fall back to the display-object path so
	 * region geometry stays correct.
	 *
	 * @param texture Source texture to sample.
	 * @param x Destination x-position in logical render-texture coordinates.
	 * @param y Destination y-position in logical render-texture coordinates.
	 * @param samplerState Optional sampler override used for the copy draw.
	 */
	public function drawTexture(texture:Texture, x:Float = 0.0, y:Float = 0.0, ?samplerState:SamplerState):Void
	{
		runtime.drawTextureToRenderTextureInline(this, texture, x, y, samplerState);
	}

	/**
	 * Clears the render texture to a solid color.
	 *
	 * @param clearColor RGB clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha from `0.0` to `1.0`.
	 */
	public function clear(clearColor:Int = 0x000000, clearAlpha:Float = 0.0):Void
	{
		runtime.clearRenderTextureInline(this, clearColor, clearAlpha);
	}

	/**
	 * Executes multiple draw calls against this render texture as a single bundle.
	 *
	 * @param drawingBlock Callback that performs the bundled draw calls.
	 * @param clear Whether the target should be cleared before the bundle starts.
	 * @param clearColor RGB clear color in `0xRRGGBB` form.
	 * @param clearAlpha Clear alpha from `0.0` to `1.0`.
	 * @throws Dynamic Rethrows any error raised by `drawingBlock` after ending the bundle safely.
	 */
	public function drawBundled(drawingBlock:Void->Void, clear:Bool = true, clearColor:Int = 0x000000, clearAlpha:Float = 0.0):Void
	{
		runtime.beginRenderTextureBundle(this, clear, clearColor, clearAlpha);
		try
		{
			drawingBlock();
		}
		catch (error:Dynamic)
		{
			runtime.endRenderTextureBundle(this);
			throw error;
		}

		runtime.endRenderTextureBundle(this);
	}

	/** Disposes the render target and detaches any active bundle bookkeeping.
	 * GL backing referenced by existing draw scopes is retired when those scopes close;
	 * the disposed texture itself cannot be rebound or captured again.
	 */
	public override function dispose():Void
	{
		if (data == null) return;

		if (runtime != null)
		{
			runtime.__detachRenderTextureBundle(this);
		}

		super.dispose();
		renderTarget = null;
		runtime = null;
	}

	private static inline function resolveRuntimeScale(runtime:GraphaxeRuntime):Float
	{
		if (runtime != null && runtime.config != null && runtime.config.contentScaleFactor > 0.0)
		{
			return runtime.config.contentScaleFactor;
		}

		return 1.0;
	}
}
