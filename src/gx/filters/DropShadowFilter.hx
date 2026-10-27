package gx.filters;

import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;

/**
 * Drop shadow filter built from blur and composite stages.
 */
class DropShadowFilter extends FragmentFilter
{
	private var blurFilter:BlurFilter;
	private var compositeFilter:CompositeFilter;
	private var _alpha:Float;
	private var _angle:Float;
	private var _blur:Float;
	private var _color:Int;
	private var _distance:Float;
	private var _inner:Bool;
	private var _knockout:Bool;
	private var _quality:Float;

	/**
	 * Creates a new drop shadow filter.
	 */
	public function new(distance:Float = 4.0, angle:Float = 0.785, color:Int = 0x0, alpha:Float = 0.5, blur:Float = 1.0, quality:Float = 0.5, inner:Bool = false,
			knockout:Bool = false)
	{
		super();

		blurFilter = new BlurFilter(blur, blur);
		compositeFilter = new CompositeFilter(2);

		_distance = distance;
		_angle = angle;
		_color = color;
		_alpha = alpha;
		_blur = blur;
		_quality = quality;
		_inner = inner;
		_knockout = knockout;

		syncInternalFilters(false);
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		blurFilter.dispose();
		compositeFilter.dispose();
		super.dispose();
	}

	/** @inheritDoc */
	public override function getShaderVariants():Array<gx.rendering.UiShaderVariant>
	{
		syncInternalFilters(false);
		var result = _blur > 0.0 ? blurFilter.getShaderVariants() : [];
		// process() sets only layer 1; layer 0 is supplied as the ordinary input.
		result.push(compositeFilter.shaderVariantForLayers(2));
		return result;
	}

	/** @inheritDoc */
	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		syncInternalFilters(false);

		var shadowTexture:Texture = input;
		if (_blur > 0.0)
		{
			shadowTexture = blurFilter.processWithMode(context, runtime, input, width, height, FilterSettings.useMultiPass);
		}

		compositeFilter.setTextureAt(1, shadowTexture, false);
		var result = compositeFilter.process(context, runtime, input, width, height);
		compositeFilter.setTextureAt(1, null, false);

		if (shadowTexture != input)
		{
			blurFilter.releaseCacheTexture(shadowTexture);
		}

		return result;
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
		compositeFilter.releaseCacheTexture(texture);
	}

	/** @inheritDoc */
	public override function getPaddingLeft():Float
	{
		return getPaddingLeftForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingLeftForScale(scaleFactor:Float):Float
	{
		var padding = blurFilter.getPaddingLeftForScale(scaleFactor);
		var offset = getOffsetX();
		if (offset < 0.0) padding += -offset;
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingRight():Float
	{
		return getPaddingRightForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingRightForScale(scaleFactor:Float):Float
	{
		var padding = blurFilter.getPaddingRightForScale(scaleFactor);
		var offset = getOffsetX();
		if (offset > 0.0) padding += offset;
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingTop():Float
	{
		return getPaddingTopForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingTopForScale(scaleFactor:Float):Float
	{
		var padding = blurFilter.getPaddingTopForScale(scaleFactor);
		var offset = getOffsetY();
		if (offset < 0.0) padding += -offset;
		return padding;
	}

	/** @inheritDoc */
	public override function getPaddingBottom():Float
	{
		return getPaddingBottomForScale(1.0);
	}

	/** @inheritDoc */
	public override function getPaddingBottomForScale(scaleFactor:Float):Float
	{
		var padding = blurFilter.getPaddingBottomForScale(scaleFactor);
		var offset = getOffsetY();
		if (offset > 0.0) padding += offset;
		return padding;
	}

	/** Shadow color. */
	public var color(get, set):Int;
	/** Shadow alpha multiplier. */
	public var alpha(get, set):Float;
	/** Shadow offset distance in pixels. */
	public var distance(get, set):Float;
	/** Shadow angle in radians. */
	public var angle(get, set):Float;
	/** Blur radius applied to the shadow. */
	public var blur(get, set):Float;
	/** Quality divisor passed to the blur stage. */
	public var quality(get, set):Float;
	/** Whether the shadow is rendered inside the source alpha. */
	public var inner(get, set):Bool;
	/** Whether the source content is knocked out by the shadow composite mode. */
	public var knockout(get, set):Bool;

	private function get_color():Int
	{
		return _color;
	}

	private function set_color(value:Int):Int
	{
		if (_color == value) return value;
		_color = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_alpha():Float
	{
		return _alpha;
	}

	private function set_alpha(value:Float):Float
	{
		if (_alpha == value) return value;
		_alpha = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_distance():Float
	{
		return _distance;
	}

	private function set_distance(value:Float):Float
	{
		if (_distance == value) return value;
		_distance = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_angle():Float
	{
		return _angle;
	}

	private function set_angle(value:Float):Float
	{
		if (_angle == value) return value;
		_angle = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_blur():Float
	{
		return _blur;
	}

	private function set_blur(value:Float):Float
	{
		if (_blur == value) return value;
		_blur = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_quality():Float
	{
		return _quality;
	}

	private function set_quality(value:Float):Float
	{
		if (_quality == value) return value;
		_quality = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_inner():Bool
	{
		return _inner;
	}

	private function set_inner(value:Bool):Bool
	{
		if (_inner == value) return value;
		_inner = value;
		syncInternalFilters(true);
		return value;
	}

	private function get_knockout():Bool
	{
		return _knockout;
	}

	private function set_knockout(value:Bool):Bool
	{
		if (_knockout == value) return value;
		_knockout = value;
		syncInternalFilters(true);
		return value;
	}

	private function syncInternalFilters(invalidate:Bool):Void
	{
		blurFilter.blurX = _blur;
		blurFilter.blurY = _blur;
		blurFilter.quality = _quality;

		compositeFilter.setColorAt(1, _color, true, false);
		compositeFilter.setAlphaAt(1, _alpha, false);
		compositeFilter.setOffsetAt(1, getOffsetX(), getOffsetY(), false);
		compositeFilter.setModeAt(1, getCompositeMode(), false);
		compositeFilter.setInvertAlphaAt(1, _inner, false);

		if (invalidate) setRequiresRedraw();
	}

	private function getOffsetX():Float
	{
		return Math.cos(_angle) * _distance;
	}

	private function getOffsetY():Float
	{
		return Math.sin(_angle) * _distance;
	}

	private function getCompositeMode():String
	{
		return _knockout
			? (_inner ? CompositeMode.INSIDE_KNOCKOUT : CompositeMode.OUTSIDE_KNOCKOUT)
			: (_inner ? CompositeMode.INSIDE : CompositeMode.OUTSIDE);
	}
}
