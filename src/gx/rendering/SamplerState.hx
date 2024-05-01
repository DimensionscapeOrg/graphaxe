package gx.rendering;

import gx.textures.TextureSmoothing;

/**
 * Texture sampling configuration shared by materials and draw calls.
 */
class SamplerState
{
	/** Internal point-sampling mode. */
	public static inline var MODE_NONE:Int = 0;
	/** Internal bilinear-sampling mode. */
	public static inline var MODE_BILINEAR:Int = 1;
	/** Internal trilinear-sampling mode. */
	public static inline var MODE_TRILINEAR:Int = 2;

	/** Human-readable smoothing mode. */
	public var smoothing(get, set):TextureSmoothing;
	/** Internal numeric smoothing mode resolved from {@link smoothing}. */
	public var smoothingMode(default, null):Int;
	/** Whether UVs repeat instead of clamping. */
	public var repeat:Bool;
	private var _smoothing:TextureSmoothing;

	/**
	 * Creates sampler state.
	 *
	 * @param smoothing Texture smoothing mode.
	 * @param repeat Whether UVs repeat instead of clamping.
	 */
	public function new(?smoothing:TextureSmoothing, repeat:Bool = false)
	{
		setSmoothingInternal(smoothing != null ? smoothing : TextureSmoothing.defaultTextureSmoothing);
		this.repeat = repeat;
	}

	/** @return Deep copy of the sampler state. */
	public function clone():SamplerState
	{
		var copy = new SamplerState();
		copy._smoothing = _smoothing;
		copy.smoothingMode = smoothingMode;
		copy.repeat = repeat;
		return copy;
	}

	/**
	 * Copies another sampler state.
	 *
	 * @param other Source sampler state.
	 */
	public function copyFrom(other:SamplerState):Void
	{
		_smoothing = other._smoothing;
		smoothingMode = other.smoothingMode;
		repeat = other.repeat;
	}

	/** @return `true` when two sampler states are equivalent for batching. */
	public inline function equals(other:SamplerState):Bool
	{
		return other != null && smoothingMode == other.smoothingMode && repeat == other.repeat;
	}

	/** @return Stable batching key for this sampler state. */
	public inline function getBatchKey():String
	{
		return _smoothing + ":" + (repeat ? "repeat" : "clamp");
	}

	private inline function get_smoothing():TextureSmoothing
	{
		return _smoothing;
	}

	private function set_smoothing(value:TextureSmoothing):TextureSmoothing
	{
		setSmoothingInternal(value);
		return _smoothing;
	}

	private inline function setSmoothingInternal(value:TextureSmoothing):Void
	{
		var resolved = TextureSmoothing.resolve(value);
		_smoothing = resolved;
		smoothingMode = resolveMode(resolved);
	}

	private static inline function resolveMode(smoothing:TextureSmoothing):Int
	{
		return switch (smoothing)
		{
			case TextureSmoothing.NONE: MODE_NONE;
			case TextureSmoothing.TRILINEAR: MODE_TRILINEAR;
			default: MODE_BILINEAR;
		};
	}
}
