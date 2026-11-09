package gx.filters;

import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Frosted glass for `DisplayObject.backdropFilter`: what lies behind the object, blurred, tinted and resaturated,
 * drawn under it with rounded corners if asked. Like CSS `backdrop-filter: blur(<blur>px) saturate(<saturation>)` over
 * a tinted background.
 *
 * The blur runs at `resolution` of the target's size (half by default), which glass hides and which is four times
 * cheaper; tint, saturation and corners cost nothing extra, as they are applied as the result is drawn. The textures
 * it uses are kept and reused from frame to frame. It is meant for `backdropFilter`; for an object's own content, use
 * `BlurFilter`.
 */
class BackdropBlurFilter extends FragmentFilter
{
	/** Standard deviation of the blur, in pixels of the target, as CSS `blur()` takes it. */
	public var blur(default, set):Float;
	/** Colour laid over the blurred backdrop, as `0xRRGGBB`. */
	public var tint(default, set):Int;
	/** How much of `tint` covers the backdrop: 0 none, 1 all. */
	public var tintAlpha(default, set):Float;
	/** The backdrop's saturation: 1 unchanged, 0 grey, above 1 more vivid. */
	public var saturation(default, set):Float;
	/** Radius of the corners the glass is drawn with, in the object's own pixels; 0 for square corners. */
	public var cornerRadius(default, set):Float;
	/** Share of the target's resolution the blur runs at, from 0.125 to 1. */
	public var resolution(default, set):Float;

	private var blurFilter:BlurFilter;

	/**
	 * Creates a backdrop blur.
	 *
	 * @param blur Standard deviation of the blur in pixels.
	 * @param tint Colour laid over the blurred backdrop.
	 * @param tintAlpha How much of the tint covers it.
	 * @param saturation The backdrop's saturation.
	 * @param cornerRadius Radius of the glass's corners.
	 */
	public function new(blur:Float = 16.0, tint:Int = 0xFFFFFF, tintAlpha:Float = 0.0, saturation:Float = 1.0, cornerRadius:Float = 0.0)
	{
		super();
		blurFilter = new BlurFilter(0.0, 0.0);
		this.resolution = 0.5;
		this.blur = blur;
		this.tint = tint;
		this.tintAlpha = tintAlpha;
		this.saturation = saturation;
		this.cornerRadius = cornerRadius;
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		blurFilter.dispose();
		super.dispose();
	}

	/** @inheritDoc */
	public override function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		updateBlur();
		return blurFilter.getShaderVariants();
	}

	/** Blurs `input`, which is the backdrop at `resolution` of the target's size. */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		updateBlur();
		return blurFilter.process(context, runtime, input, width, height);
	}

	/** @inheritDoc */
	public override function getDirectPass(runtime:GraphaxeRuntime, width:Int, height:Int):FragmentFilter
	{
		return null;
	}

	/** @inheritDoc */
	public override function releaseCacheTexture(?texture:Texture):Void
	{
		super.releaseCacheTexture(texture);
		blurFilter.releaseCacheTexture(texture);
	}

	private function updateBlur():Void
	{
		// The blur runs on the backdrop scaled down to `resolution`, so its spread is scaled down with it
		var amount = BlurFilter.blurForSigma(blur * resolution);
		blurFilter.blurX = amount;
		blurFilter.blurY = amount;
	}

	private function set_blur(value:Float):Float
	{
		blur = value > 0.0 ? value : 0.0;
		setRequiresRedraw();
		return blur;
	}

	private function set_tint(value:Int):Int
	{
		tint = value & 0xFFFFFF;
		setRequiresRedraw();
		return tint;
	}

	private function set_tintAlpha(value:Float):Float
	{
		tintAlpha = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		setRequiresRedraw();
		return tintAlpha;
	}

	private function set_saturation(value:Float):Float
	{
		saturation = value > 0.0 ? value : 0.0;
		setRequiresRedraw();
		return saturation;
	}

	private function set_cornerRadius(value:Float):Float
	{
		cornerRadius = value > 0.0 ? value : 0.0;
		setRequiresRedraw();
		return cornerRadius;
	}

	private function set_resolution(value:Float):Float
	{
		resolution = value < 0.125 ? 0.125 : (value > 1.0 ? 1.0 : value);
		setRequiresRedraw();
		return resolution;
	}
}
