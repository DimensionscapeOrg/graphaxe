package gx.display;

import gx.rendering.TriangleCulling;

/**
 * Basic display-object container with optional 3D transform state.
 */
class Sprite extends DisplayObjectContainer
{
	/** Triangle culling mode used when the sprite is rendered with 3D transforms. */
	public var cullMode(get, set):TriangleCulling;

	/** Perspective focal length used for local 3D transforms. */
	public var focalLength(get, set):Float;

	/** `true` when the sprite behaves as a normal 2D container. */
	public var isFlat(get, never):Bool;

	/** Z-axis pivot used for local 3D transforms. */
	public var pivotZ(get, set):Float;

	/** X-axis rotation in radians. */
	public var rotationX(get, set):Float;

	/** Y-axis rotation in radians. */
	public var rotationY(get, set):Float;

	/** Z-axis rotation alias for {@link DisplayObject.rotation}. */
	public var rotationZ(get, set):Float;

	/** Z-axis scale factor. */
	public var scaleZ(get, set):Float;

	/** Local z-position. */
	public var z(get, set):Float;

	private var _cullMode:TriangleCulling = TriangleCulling.NONE;
	private var _focalLength:Float = Math.NaN;
	private var _pivotZ:Float = 0.0;
	private var _rotationX:Float = 0.0;
	private var _rotationY:Float = 0.0;
	private var _scaleZ:Float = 1.0;
	private var _z:Float = 0.0;

	/** Creates an empty sprite container. */
	public function new()
	{
		super();
	}

	/**
	 * Creates a sprite initialized from a timeline definition.
	 *
	 * @param timeline Timeline to apply to the new sprite.
	 * @return Initialized sprite instance.
	 */
	public static function fromTimeline(timeline:Timeline):Sprite
	{
		var sprite = new Sprite();
		if (timeline != null)
		{
			timeline.__initializeSprite(sprite);
		}
		return sprite;
	}

	private inline function get_cullMode():TriangleCulling
	{
		return _cullMode;
	}

	private function set_cullMode(value:TriangleCulling):TriangleCulling
	{
		if (_cullMode == value) return value;
		_cullMode = value;
		invalidateRenderState();
		return value;
	}

	private function get_focalLength():Float
	{
		if (!Math.isNaN(_focalLength) && _focalLength > 0.0) return _focalLength;
		if (Std.isOfType(parent, Sprite)) return cast(parent, Sprite).focalLength;
		if (stage != null) return stage.focalLength;
		return 480.0;
	}

	private function set_focalLength(value:Float):Float
	{
		var nextValue = value > 0.0 ? value : Math.NaN;
		if ((_focalLength == nextValue) || (Math.isNaN(_focalLength) && Math.isNaN(nextValue))) return value;
		_focalLength = nextValue;
		invalidateRenderState();
		return value;
	}

	private function get_isFlat():Bool
	{
		return _rotationX == 0.0
			&& _rotationY == 0.0
			&& _z == 0.0
			&& _pivotZ == 0.0
			&& _scaleZ == 1.0;
	}

	private function get_pivotZ():Float
	{
		return _pivotZ;
	}

	private function set_pivotZ(value:Float):Float
	{
		if (_pivotZ == value) return value;
		_pivotZ = value;
		update3DRenderState();
		return value;
	}

	private function get_rotationX():Float
	{
		return _rotationX;
	}

	private function set_rotationX(value:Float):Float
	{
		if (_rotationX == value) return value;
		_rotationX = value;
		update3DRenderState();
		return value;
	}

	private function get_rotationY():Float
	{
		return _rotationY;
	}

	private function set_rotationY(value:Float):Float
	{
		if (_rotationY == value) return value;
		_rotationY = value;
		update3DRenderState();
		return value;
	}

	private function get_rotationZ():Float
	{
		return rotation;
	}

	private function set_rotationZ(value:Float):Float
	{
		rotation = value;
		return value;
	}

	private function get_scaleZ():Float
	{
		return _scaleZ;
	}

	private function set_scaleZ(value:Float):Float
	{
		if (_scaleZ == value) return value;
		_scaleZ = value;
		update3DRenderState();
		return value;
	}

	private function get_z():Float
	{
		return _z;
	}

	private function set_z(value:Float):Float
	{
		if (_z == value) return value;
		_z = value;
		update3DRenderState();
		return value;
	}

	private inline function update3DRenderState():Void
	{
		_renderKind = isFlat ? DisplayObject.KIND_CONTAINER : DisplayObject.KIND_PROJECTED_SPRITE;
		invalidateRenderState();
	}

	override public function getTweenValue(property:gx.motion.tween.TweenProperty):Float
	{
		return switch (property)
		{
			case Z: z;
			case SCALE_Z: scaleZ;
			case ROTATION_X: rotationX;
			case ROTATION_Y: rotationY;
			case ROTATION_Z: rotationZ;
			case PIVOT_Z: pivotZ;
			case FOCAL_LENGTH: focalLength;
			default: super.getTweenValue(property);
		}
	}

	override public function setTweenValue(property:gx.motion.tween.TweenProperty, value:Float):Void
	{
		switch (property)
		{
			case Z: z = value;
			case SCALE_Z: scaleZ = value;
			case ROTATION_X: rotationX = value;
			case ROTATION_Y: rotationY = value;
			case ROTATION_Z: rotationZ = value;
			case PIVOT_Z: pivotZ = value;
			case FOCAL_LENGTH: focalLength = value;
			default: super.setTweenValue(property, value);
		}
	}
}
