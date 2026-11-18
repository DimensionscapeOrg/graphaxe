package gx.motion.tween._internal;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.utils.Color;

@:dox(hide)
class TweenPropertyBinding
{
	private static inline var PROPERTY_DYNAMIC:Int = 0;
	private static inline var PROPERTY_ALPHA:Int = 1;
	private static inline var PROPERTY_HEIGHT:Int = 2;
	private static inline var PROPERTY_PIVOT_X:Int = 3;
	private static inline var PROPERTY_PIVOT_Y:Int = 4;
	private static inline var PROPERTY_ROTATION:Int = 5;
	private static inline var PROPERTY_SCALE:Int = 6;
	private static inline var PROPERTY_SCALE_X:Int = 7;
	private static inline var PROPERTY_SCALE_Y:Int = 8;
	private static inline var PROPERTY_SKEW_X:Int = 9;
	private static inline var PROPERTY_SKEW_Y:Int = 10;
	private static inline var PROPERTY_WIDTH:Int = 11;
	private static inline var PROPERTY_X:Int = 12;
	private static inline var PROPERTY_Y:Int = 13;
	private static inline var PROPERTY_FOCAL_LENGTH:Int = 14;
	private static inline var PROPERTY_PIVOT_Z:Int = 15;
	private static inline var PROPERTY_ROTATION_X:Int = 16;
	private static inline var PROPERTY_ROTATION_Y:Int = 17;
	private static inline var PROPERTY_ROTATION_Z:Int = 18;
	private static inline var PROPERTY_SCALE_Z:Int = 19;
	private static inline var PROPERTY_Z:Int = 20;

	private static inline var HINT_STANDARD:Int = 0;
	private static inline var HINT_COLOR_RGB:Int = 1;
	private static inline var HINT_ANGLE_RAD:Int = 2;
	private static inline var HINT_ANGLE_DEG:Int = 3;

	public var endValue:Float;
	public var property(default, null):String;
	public var startValue(default, null):Float;

	private var propertyHint:Int = HINT_STANDARD;
	private var propertyId:Int;
	private var startValueValid:Bool = false;
	/** The target as the type its property id needs, resolved once in `reset` so a frame writes without a checked cast. */
	private var displayTarget:DisplayObject;
	private var spriteTarget:Sprite;

	public function new(property:String, propertyId:Int, startValue:Float, endValue:Float)
	{
		this.property = property;
		this.propertyId = propertyId;
		this.startValue = startValue;
		this.endValue = endValue;
	}

	public static function resolve(target:Dynamic, property:String, endValue:Float):TweenPropertyBinding
	{
		return new TweenPropertyBinding(property, PROPERTY_DYNAMIC, 0.0, endValue).reset(target, property, endValue);
	}

	public static function readCurrentValue(target:Dynamic, property:String):Float
	{
		var normalizedProperty = normalizePropertyName(property);
		return readValue(target, resolvePropertyId(target, normalizedProperty), normalizedProperty);
	}

	public static function writeCurrentValue(target:Dynamic, property:String, value:Float):Void
	{
		var normalizedProperty = normalizePropertyName(property);
		writeValue(target, resolvePropertyId(target, normalizedProperty), normalizedProperty, value);
	}

	public function reset(target:Dynamic, property:String, endValue:Float):TweenPropertyBinding
	{
		var normalizedProperty = normalizePropertyName(property);
		this.property = normalizedProperty;
		propertyId = resolvePropertyId(target, normalizedProperty);
		propertyHint = resolvePropertyHint(property, normalizedProperty);
		displayTarget = propertyId != PROPERTY_DYNAMIC ? cast(target, DisplayObject) : null;
		spriteTarget = propertyId >= PROPERTY_FOCAL_LENGTH ? cast(target, Sprite) : null;
		startValue = 0.0;
		startValueValid = false;
		this.endValue = endValue;
		return this;
	}

	public function resetFrom(target:Dynamic, property:String, startValue:Float, endValue:Float):TweenPropertyBinding
	{
		reset(target, property, endValue);
		this.startValue = startValue;
		startValueValid = true;
		return this;
	}

	public inline function apply(target:Dynamic, ratio:Float, roundToInt:Bool = false):Void
	{
		if (!startValueValid)
		{
			startValue = readValue(target, propertyId, property);
			startValueValid = true;
		}

		var value = propertyHint == HINT_STANDARD ? (roundToInt ? Math.round(startValue + (endValue - startValue) * ratio) : startValue
			+ (endValue - startValue) * ratio) : interpolateValue(startValue, endValue, ratio, roundToInt);
		if (propertyId == PROPERTY_DYNAMIC) writeValue(target, propertyId, property, value);
		else writeTyped(value);
	}

	/** Lets go of the target, so a pooled binding keeps nothing alive. */
	public function release():Void
	{
		displayTarget = null;
		spriteTarget = null;
	}

	private function writeTyped(value:Float):Void
	{
		var display = displayTarget;
		switch (propertyId)
		{
			case PROPERTY_ALPHA: display.alpha = value;
			case PROPERTY_HEIGHT: display.height = value;
			case PROPERTY_PIVOT_X: display.pivotX = value;
			case PROPERTY_PIVOT_Y: display.pivotY = value;
			case PROPERTY_ROTATION: display.rotation = value;
			case PROPERTY_SCALE: display.scale = value;
			case PROPERTY_SCALE_X: display.scaleX = value;
			case PROPERTY_SCALE_Y: display.scaleY = value;
			case PROPERTY_SKEW_X: display.skewX = value;
			case PROPERTY_SKEW_Y: display.skewY = value;
			case PROPERTY_WIDTH: display.width = value;
			case PROPERTY_X: display.x = value;
			case PROPERTY_Y: display.y = value;
			case PROPERTY_FOCAL_LENGTH: spriteTarget.focalLength = value;
			case PROPERTY_PIVOT_Z: spriteTarget.pivotZ = value;
			case PROPERTY_ROTATION_X: spriteTarget.rotationX = value;
			case PROPERTY_ROTATION_Y: spriteTarget.rotationY = value;
			case PROPERTY_ROTATION_Z: spriteTarget.rotationZ = value;
			case PROPERTY_SCALE_Z: spriteTarget.scaleZ = value;
			case PROPERTY_Z: spriteTarget.z = value;
			default:
		}
	}

	private function interpolateValue(startValue:Float, endValue:Float, ratio:Float, roundToInt:Bool):Float
	{
		return switch (propertyHint)
		{
			case HINT_COLOR_RGB:
				cast Color.interpolate(cast Std.int(startValue), cast Std.int(endValue), ratio);
			case HINT_ANGLE_RAD:
				interpolateAngle(startValue, endValue, ratio, Math.PI);
			case HINT_ANGLE_DEG:
				interpolateAngle(startValue, endValue, ratio, 180.0);
			default:
				var value = startValue + (endValue - startValue) * ratio;
				roundToInt ? Math.round(value) : value;
		};
	}

	private static function interpolateAngle(startValue:Float, endValue:Float, ratio:Float, wrapHalfTurn:Float):Float
	{
		var start = startValue;
		var end = endValue;
		var fullTurn = wrapHalfTurn * 2.0;

		while (Math.abs(end - start) > wrapHalfTurn)
		{
			if (start < end) end -= fullTurn;
			else end += fullTurn;
		}

		return start + (end - start) * ratio;
	}

	private static function normalizePropertyName(property:String):String
	{
		var hintMarkerIndex = property.indexOf("#");
		return hintMarkerIndex == -1 ? property : property.substring(0, hintMarkerIndex);
	}

	private static function resolvePropertyHint(property:String, normalizedProperty:String):Int
	{
		var hintMarkerIndex = property.indexOf("#");
		if (hintMarkerIndex != -1)
		{
			return switch (property.substring(hintMarkerIndex + 1))
			{
				case "deg": HINT_ANGLE_DEG;
				case "rad": HINT_ANGLE_RAD;
				case "rgb": HINT_COLOR_RGB;
				default: HINT_STANDARD;
			};
		}

		return normalizedProperty.indexOf("color") != -1 || normalizedProperty.indexOf("Color") != -1 ? HINT_COLOR_RGB : HINT_STANDARD;
	}

	private static function resolvePropertyId(target:Dynamic, property:String):Int
	{
		var sprite:Sprite = Std.downcast(target, Sprite);
		if (sprite != null)
		{
			switch (property)
			{
				case "focalLength": return PROPERTY_FOCAL_LENGTH;
				case "pivotZ": return PROPERTY_PIVOT_Z;
				case "rotationX": return PROPERTY_ROTATION_X;
				case "rotationY": return PROPERTY_ROTATION_Y;
				case "rotationZ": return PROPERTY_ROTATION_Z;
				case "scaleZ": return PROPERTY_SCALE_Z;
				case "z": return PROPERTY_Z;
				default:
			}
		}

		var displayObject:DisplayObject = Std.downcast(target, DisplayObject);
		if (displayObject != null)
		{
			switch (property)
			{
				case "alpha": return PROPERTY_ALPHA;
				case "height": return PROPERTY_HEIGHT;
				case "pivotX": return PROPERTY_PIVOT_X;
				case "pivotY": return PROPERTY_PIVOT_Y;
				case "rotation": return PROPERTY_ROTATION;
				case "scale": return PROPERTY_SCALE;
				case "scaleX": return PROPERTY_SCALE_X;
				case "scaleY": return PROPERTY_SCALE_Y;
				case "skewX": return PROPERTY_SKEW_X;
				case "skewY": return PROPERTY_SKEW_Y;
				case "width": return PROPERTY_WIDTH;
				case "x": return PROPERTY_X;
				case "y": return PROPERTY_Y;
				default:
			}
		}

		return PROPERTY_DYNAMIC;
	}

	private static function readValue(target:Dynamic, propertyId:Int, property:String):Float
	{
		return switch (propertyId)
		{
			case PROPERTY_ALPHA: cast(target, DisplayObject).alpha;
			case PROPERTY_HEIGHT: cast(target, DisplayObject).height;
			case PROPERTY_PIVOT_X: cast(target, DisplayObject).pivotX;
			case PROPERTY_PIVOT_Y: cast(target, DisplayObject).pivotY;
			case PROPERTY_ROTATION: cast(target, DisplayObject).rotation;
			case PROPERTY_SCALE: cast(target, DisplayObject).scale;
			case PROPERTY_SCALE_X: cast(target, DisplayObject).scaleX;
			case PROPERTY_SCALE_Y: cast(target, DisplayObject).scaleY;
			case PROPERTY_SKEW_X: cast(target, DisplayObject).skewX;
			case PROPERTY_SKEW_Y: cast(target, DisplayObject).skewY;
			case PROPERTY_WIDTH: cast(target, DisplayObject).width;
			case PROPERTY_X: cast(target, DisplayObject).x;
			case PROPERTY_Y: cast(target, DisplayObject).y;
			case PROPERTY_FOCAL_LENGTH: cast(target, Sprite).focalLength;
			case PROPERTY_PIVOT_Z: cast(target, Sprite).pivotZ;
			case PROPERTY_ROTATION_X: cast(target, Sprite).rotationX;
			case PROPERTY_ROTATION_Y: cast(target, Sprite).rotationY;
			case PROPERTY_ROTATION_Z: cast(target, Sprite).rotationZ;
			case PROPERTY_SCALE_Z: cast(target, Sprite).scaleZ;
			case PROPERTY_Z: cast(target, Sprite).z;
			default: Std.parseFloat(Std.string(Reflect.getProperty(target, property)));
		};
	}

	private static function writeValue(target:Dynamic, propertyId:Int, property:String, value:Float):Void
	{
		switch (propertyId)
		{
			case PROPERTY_ALPHA:
				cast(target, DisplayObject).alpha = value;
			case PROPERTY_HEIGHT:
				cast(target, DisplayObject).height = value;
			case PROPERTY_PIVOT_X:
				cast(target, DisplayObject).pivotX = value;
			case PROPERTY_PIVOT_Y:
				cast(target, DisplayObject).pivotY = value;
			case PROPERTY_ROTATION:
				cast(target, DisplayObject).rotation = value;
			case PROPERTY_SCALE:
				cast(target, DisplayObject).scale = value;
			case PROPERTY_SCALE_X:
				cast(target, DisplayObject).scaleX = value;
			case PROPERTY_SCALE_Y:
				cast(target, DisplayObject).scaleY = value;
			case PROPERTY_SKEW_X:
				cast(target, DisplayObject).skewX = value;
			case PROPERTY_SKEW_Y:
				cast(target, DisplayObject).skewY = value;
			case PROPERTY_WIDTH:
				cast(target, DisplayObject).width = value;
			case PROPERTY_X:
				cast(target, DisplayObject).x = value;
			case PROPERTY_Y:
				cast(target, DisplayObject).y = value;
			case PROPERTY_FOCAL_LENGTH:
				cast(target, Sprite).focalLength = value;
			case PROPERTY_PIVOT_Z:
				cast(target, Sprite).pivotZ = value;
			case PROPERTY_ROTATION_X:
				cast(target, Sprite).rotationX = value;
			case PROPERTY_ROTATION_Y:
				cast(target, Sprite).rotationY = value;
			case PROPERTY_ROTATION_Z:
				cast(target, Sprite).rotationZ = value;
			case PROPERTY_SCALE_Z:
				cast(target, Sprite).scaleZ = value;
			case PROPERTY_Z:
				cast(target, Sprite).z = value;
			default:
				Reflect.setProperty(target, property, value);
		}
	}
}
