package gx.rendering;

import gx.math.Matrix;
import gx.utils.Color;

/**
 * Signed-distance-field material used for SDF and MSDF text rendering effects.
 */
class SDFMaterial extends Material
{
	/** Basic fill-only rendering mode. */
	public static inline var MODE_BASIC:String = "basic";
	/** Outline rendering mode. */
	public static inline var MODE_OUTLINE:String = "outline";
	/** Glow rendering mode. */
	public static inline var MODE_GLOW:String = "glow";
	/** Drop-shadow rendering mode. */
	public static inline var MODE_SHADOW:String = "shadow";

	/** Global alpha multiplier. */
	public var alpha(get, set):Float;
	/** Active SDF effect mode. */
	public var mode(get, set):String;
	/** Whether the source texture stores multi-channel distance values. */
	public var multiChannel(get, set):Bool;
	/** End alpha for outer effects such as glow falloff. */
	public var outerAlphaEnd(get, set):Float;
	/** Start alpha for outer effects such as outlines or glow. */
	public var outerAlphaStart(get, set):Float;
	/** Outer effect color. */
	public var outerColor(get, set):Int;
	/** Threshold used for outer effects. */
	public var outerThreshold(get, set):Float;
	/** Horizontal shadow offset. */
	public var shadowOffsetX(get, set):Float;
	/** Vertical shadow offset. */
	public var shadowOffsetY(get, set):Float;
	/** Edge softness. */
	public var softness(get, set):Float;
	/** Base SDF threshold. */
	public var threshold(get, set):Float;

	private var _alpha:Float = 1.0;
	private var _mode:String = MODE_BASIC;
	private var _multiChannel:Bool = false;
	private var _outerAlphaEnd:Float = 0.0;
	private var _outerAlphaStart:Float = 0.0;
	private var _outerColor:Int = Color.BLACK;
	private var _outerThreshold:Float = 0.0;
	private var _shadowOffsetX:Float = 0.0;
	private var _shadowOffsetY:Float = 0.0;
	private var _softness:Float = 0.125;
	private var _threshold:Float = 0.5;
	private static inline var MAX_OUTER_OFFSET:Float = 8.0;

	/**
	 * Creates an SDF material.
	 *
	 * @param softness Edge softness from `0.0` to `1.0`.
	 * @param threshold Base threshold from `0.0` to `1.0`.
	 */
	public function new(softness:Float = 0.125, threshold:Float = 0.5)
	{
		super();
		_softness = clamp01(softness);
		_threshold = clamp01(threshold);
	}

	/** @return Deep copy of the SDF material. */
	public override function clone():Material
	{
		var clone = new SDFMaterial(_softness, _threshold);
		clone.copyFrom(this);
		return clone;
	}

	/**
	 * Copies SDF settings from another material when it is also an SDF material.
	 *
	 * @param other Source material.
	 */
	public override function copyFrom(other:Material):Void
	{
		var dfMaterial:SDFMaterial = other != null && other.isSdfMaterial() ? cast other : null;
		if (dfMaterial != null)
		{
			_mode = dfMaterial._mode;
			_multiChannel = dfMaterial._multiChannel;
			_threshold = dfMaterial._threshold;
			_softness = dfMaterial._softness;
			_alpha = dfMaterial._alpha;
			_outerThreshold = dfMaterial._outerThreshold;
			_outerAlphaStart = dfMaterial._outerAlphaStart;
			_outerAlphaEnd = dfMaterial._outerAlphaEnd;
			_outerColor = dfMaterial._outerColor;
			_shadowOffsetX = dfMaterial._shadowOffsetX;
			_shadowOffsetY = dfMaterial._shadowOffsetY;
		}

		super.copyFrom(other);
	}

	/** @return `true` when two SDF materials can share the same batch state. */
	public override function canShareBatchMaterialWith(other:Material):Bool
	{
		var dfMaterial:SDFMaterial = other != null && other.isSdfMaterial() ? cast other : null;
		return dfMaterial != null
			&& super.canShareBatchMaterialWith(other)
			&& dfMaterial._mode == _mode
			&& dfMaterial._multiChannel == _multiChannel
			&& areEquivalent(dfMaterial._threshold, _threshold)
			&& areEquivalent(dfMaterial._softness, _softness)
			&& areEquivalent(dfMaterial._alpha, _alpha)
			&& areEquivalent(dfMaterial._outerThreshold, _outerThreshold)
			&& areEquivalent(dfMaterial._outerAlphaStart, _outerAlphaStart)
			&& areEquivalent(dfMaterial._outerAlphaEnd, _outerAlphaEnd)
			&& dfMaterial._outerColor == _outerColor
			&& areEquivalent(dfMaterial._shadowOffsetX, _shadowOffsetX)
			&& areEquivalent(dfMaterial._shadowOffsetY, _shadowOffsetY);
	}

	/** @return `true`, because compatible SDF materials can batch together. */
	public override function supportsAutomaticTextureBatching():Bool
	{
		return true;
	}

	public override function supportsDirectQuadWriting():Bool
	{
		return hasExactMaterialClass(SDFMaterial) && getVertexFormat().isStandard();
	}

	/** @return `true` for SDF materials. */
	public override function isSdfMaterial():Bool
	{
		return true;
	}

	/** @return `true`, because SDF batching depends on matching render scale. */
	public override function requiresMatchingBatchRenderScale():Bool
	{
		return true;
	}

	/**
	 * Returns the effective render scale used when comparing SDF batch compatibility.
	 *
	 * @param transform Local-to-parent transform.
	 * @param projection Optional 3D projection.
	 * @return Effective horizontal render scale.
	 */
	public override function getBatchRenderScale(transform:Matrix, ?projection:Projection3D):Float
	{
		if (projection != null || transform == null) return 1.0;
		return Math.sqrt(transform.a * transform.a + transform.c * transform.c);
	}

	/** Resets the material to simple fill-only rendering. */
	public function setupBasic():Void
	{
		mode = MODE_BASIC;
	}

	/**
	 * Configures outline rendering.
	 *
	 * @param width Outline width relative to the SDF threshold.
	 * @param color Outline color.
	 * @param alpha Outline alpha.
	 */
	public function setupOutline(width:Float = 0.25, color:Int = Color.BLACK, alpha:Float = 1.0):Void
	{
		_mode = MODE_OUTLINE;
		_outerThreshold = clamp(_threshold - width, 0.0, _threshold);
		_outerColor = color;
		_outerAlphaStart = clamp01(alpha);
		_outerAlphaEnd = _outerAlphaStart;
		_shadowOffsetX = 0.0;
		_shadowOffsetY = 0.0;
		invalidateOwnerMaterial();
	}

	/**
	 * Configures glow rendering.
	 *
	 * @param blur Glow width relative to the SDF threshold.
	 * @param color Glow color.
	 * @param alpha Starting glow alpha.
	 */
	public function setupGlow(blur:Float = 0.2, color:Int = Color.YELLOW, alpha:Float = 0.5):Void
	{
		_mode = MODE_GLOW;
		_outerThreshold = clamp(_threshold - blur, 0.0, _threshold);
		_outerColor = color;
		_outerAlphaStart = clamp01(alpha);
		_outerAlphaEnd = 0.0;
		_shadowOffsetX = 0.0;
		_shadowOffsetY = 0.0;
		invalidateOwnerMaterial();
	}

	/**
	 * Configures drop-shadow rendering.
	 *
	 * @param blur Shadow blur width relative to the SDF threshold.
	 * @param offsetX Horizontal shadow offset.
	 * @param offsetY Vertical shadow offset.
	 * @param color Shadow color.
	 * @param alpha Starting shadow alpha.
	 */
	public function setupDropShadow(blur:Float = 0.2, offsetX:Float = 2.0, offsetY:Float = 2.0, color:Int = Color.BLACK, alpha:Float = 0.5):Void
	{
		var maxOffset = MAX_OUTER_OFFSET;
		_mode = MODE_SHADOW;
		_outerThreshold = clamp(_threshold - blur, 0.0, _threshold);
		_outerColor = color;
		_outerAlphaStart = clamp01(alpha);
		_outerAlphaEnd = 0.0;
		_shadowOffsetX = clamp(offsetX, -maxOffset, maxOffset);
		_shadowOffsetY = clamp(offsetY, -maxOffset, maxOffset);
		invalidateOwnerMaterial();
	}

	private inline function get_mode():String
	{
		return _mode;
	}

	private function set_mode(value:String):String
	{
		var resolved = isValidMode(value) ? value : MODE_BASIC;
		if (_mode == resolved) return resolved;
		_mode = resolved;
		invalidateOwnerMaterial();
		return resolved;
	}

	private inline function get_multiChannel():Bool
	{
		return _multiChannel;
	}

	private function set_multiChannel(value:Bool):Bool
	{
		if (_multiChannel == value) return value;
		_multiChannel = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_threshold():Float
	{
		return _threshold;
	}

	private function set_threshold(value:Float):Float
	{
		value = clamp01(value);
		if (areEquivalent(_threshold, value)) return value;
		_threshold = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_softness():Float
	{
		return _softness;
	}

	private function set_softness(value:Float):Float
	{
		value = clamp01(value);
		if (areEquivalent(_softness, value)) return value;
		_softness = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_alpha():Float
	{
		return _alpha;
	}

	private function set_alpha(value:Float):Float
	{
		value = clamp01(value);
		if (areEquivalent(_alpha, value)) return value;
		_alpha = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_outerThreshold():Float
	{
		return _outerThreshold;
	}

	private function set_outerThreshold(value:Float):Float
	{
		value = clamp01(value);
		if (areEquivalent(_outerThreshold, value)) return value;
		_outerThreshold = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_outerAlphaStart():Float
	{
		return _outerAlphaStart;
	}

	private function set_outerAlphaStart(value:Float):Float
	{
		value = clamp01(value);
		if (areEquivalent(_outerAlphaStart, value)) return value;
		_outerAlphaStart = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_outerAlphaEnd():Float
	{
		return _outerAlphaEnd;
	}

	private function set_outerAlphaEnd(value:Float):Float
	{
		value = clamp01(value);
		if (areEquivalent(_outerAlphaEnd, value)) return value;
		_outerAlphaEnd = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_outerColor():Int
	{
		return _outerColor;
	}

	private function set_outerColor(value:Int):Int
	{
		if (_outerColor == value) return value;
		_outerColor = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_shadowOffsetX():Float
	{
		return _shadowOffsetX;
	}

	private function set_shadowOffsetX(value:Float):Float
	{
		value = clamp(value, -MAX_OUTER_OFFSET, MAX_OUTER_OFFSET);
		if (areEquivalent(_shadowOffsetX, value)) return value;
		_shadowOffsetX = value;
		invalidateOwnerMaterial();
		return value;
	}

	private inline function get_shadowOffsetY():Float
	{
		return _shadowOffsetY;
	}

	private function set_shadowOffsetY(value:Float):Float
	{
		value = clamp(value, -MAX_OUTER_OFFSET, MAX_OUTER_OFFSET);
		if (areEquivalent(_shadowOffsetY, value)) return value;
		_shadowOffsetY = value;
		invalidateOwnerMaterial();
		return value;
	}

	private static inline function isValidMode(value:String):Bool
	{
		return value == MODE_BASIC || value == MODE_OUTLINE || value == MODE_GLOW || value == MODE_SHADOW;
	}

	private static inline function clamp(value:Float, min:Float, max:Float):Float
	{
		return value < min ? min : (value > max ? max : value);
	}

	private static inline function clamp01(value:Float):Float
	{
		return clamp(value, 0.0, 1.0);
	}

	private static inline function areEquivalent(left:Float, right:Float):Bool
	{
		return Math.abs(left - right) <= 0.0001;
	}
}
