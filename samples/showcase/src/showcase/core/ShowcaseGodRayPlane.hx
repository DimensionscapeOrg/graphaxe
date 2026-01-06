package showcase.core;

import gx.display.BitmapData;
import gx.display.Mesh;
import gx.motion.IAdvanceable;
import gx.rendering.IndexData;
import gx.rendering.ShaderMaterial;
import gx.rendering.VertexData;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;

class ShowcaseGodRayPlane extends Mesh implements IAdvanceable
{
	private static inline final SETTINGS_ATTRIBUTE:String = "settings";
	private static inline final TEXTURE_HEIGHT:Int = 32;
	private static inline final TEXTURE_WIDTH:Int = 512;

	public static var VERTEX_FORMAT(default, null) = VertexDataFormat.custom([
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, 0, 2),
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS, 2, 2),
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_COLOR, 4, 4),
		new VertexDataAttribute(SETTINGS_ATTRIBUTE, 8, 3)
	], 11);

	private static var SETTINGS_OFFSET:Int = VERTEX_FORMAT.requireAttribute(SETTINGS_ATTRIBUTE).offset;

	private var bitmapData:BitmapData;
	private var colorValue:Int = 0xFFFFFF;
	private var contrastValue:Float = 1.0;
	private var fadeValue:Float = 1.0;
	private var planeHeight:Float;
	private var planeWidth:Float;
	private var shearValue:Float = 0.0;
	private var sizeValue:Float = 0.1;
	private var skewValue:Float = 0.0;
	private var speedValue:Float = 0.1;
	private var textureOffsetValue:Float = 0.0;

	public var color(get, set):Int;
	public var contrast(get, set):Float;
	public var fade(get, set):Float;
	public var shear(get, set):Float;
	public var size(get, set):Float;
	public var skew(get, set):Float;
	public var speed(get, set):Float;
	public var textureOffset(get, set):Float;

	public function new(width:Float, height:Float)
	{
		var material = new ShaderMaterial(Texture.sharedWhitePixel(), new ShowcaseGodRayMaterialEffect("showcase.fx.godrayPlane.effect"));
		material.customVertexFormat = VERTEX_FORMAT;
		material.setPremultipliedVertexColor(false);
		super(new VertexData(4, VERTEX_FORMAT), createIndexData(), material);

		bitmapData = new BitmapData(TEXTURE_WIDTH, TEXTURE_HEIGHT, false, 0xFF808080);
		planeWidth = width;
		planeHeight = height;
		interactive = false;
		textureRepeat = true;

		updateTexture();
		updateGeometry();
	}

	public function advanceTime(time:Float):Void
	{
		if (speedValue > 0.0 && time > 0.0)
		{
			textureOffset = textureOffsetValue + time * speedValue;
		}
	}

	public override function dispose():Void
	{
		if (bitmapData != null)
		{
			bitmapData.dispose();
			bitmapData = null;
		}
		if (texture != null && texture != Texture.sharedWhitePixel())
		{
			texture.dispose();
		}
		super.dispose();
	}

	private static function createIndexData():IndexData
	{
		var data = new IndexData(6);
		data.setIndex(0, 0);
		data.setIndex(1, 1);
		data.setIndex(2, 2);
		data.setIndex(3, 0);
		data.setIndex(4, 2);
		data.setIndex(5, 3);
		return data;
	}

	private function updateTexture():Void
	{
		if (bitmapData == null) return;

		var periodX:Int = Std.int(Math.max(2, Math.round(1.0 / sizeValue)));
		var periodY:Int = Std.int(Math.max(1, Math.round(1.0 / 0.2)));
		var periodX2 = periodX * 2;
		var periodY2 = periodY * 2;
		for (y in 0...TEXTURE_HEIGHT)
		{
			var ny = y / TEXTURE_HEIGHT;
			for (x in 0...TEXTURE_WIDTH)
			{
				var nx = x / TEXTURE_WIDTH;
				var value = samplePeriodicNoise(nx * periodX, ny * periodY, periodX, periodY, 17) * 0.72;
				value += samplePeriodicNoise(nx * periodX2, ny * periodY2, periodX2, periodY2, 53) * 0.28;
				var channel = Std.int(clamp01(value) * 255.0);
				var color = 0xFF000000 | (channel << 16) | (channel << 8) | channel;
				bitmapData.setPixel32(x, y, color);
			}
		}

		if (texture != null && texture != Texture.sharedWhitePixel())
		{
			texture.dispose();
		}
		texture = bitmapData.toTexture();
		textureRepeat = true;
	}

	private function updateGeometry():Void
	{
		vertexData.setPosition(0, 0.0, 0.0);
		vertexData.setPosition(1, planeWidth, 0.0);
		vertexData.setPosition(2, planeWidth, planeHeight);
		vertexData.setPosition(3, 0.0, planeHeight);

		vertexData.setTexCoords(0, 0.0, 0.0);
		vertexData.setTexCoords(1, 1.0, 0.0);
		vertexData.setTexCoords(2, 1.0 - skewValue, 1.0);
		vertexData.setTexCoords(3, -skewValue, 1.0);

		vertexData.setColor(0, colorValue);
		vertexData.setColor(1, colorValue);
		vertexData.setColor(2, colorValue);
		vertexData.setColor(3, colorValue);

		vertexData.setAlpha(0, 1.0);
		vertexData.setAlpha(1, 1.0);
		vertexData.setAlpha(2, 1.0 - fadeValue);
		vertexData.setAlpha(3, 1.0 - fadeValue);

		vertexData.setFloat3(0, SETTINGS_OFFSET, textureOffsetValue, shearValue, contrastValue);
		vertexData.setFloat3(1, SETTINGS_OFFSET, textureOffsetValue, shearValue, contrastValue);
		vertexData.setFloat3(2, SETTINGS_OFFSET, textureOffsetValue, shearValue, contrastValue);
		vertexData.setFloat3(3, SETTINGS_OFFSET, textureOffsetValue, shearValue, contrastValue);

		setVertexDataChanged();
	}

	private function get_color():Int
	{
		return colorValue;
	}

	private function set_color(value:Int):Int
	{
		if (colorValue == value) return value;
		colorValue = value;
		updateGeometry();
		return value;
	}

	private function get_contrast():Float
	{
		return contrastValue;
	}

	private function set_contrast(value:Float):Float
	{
		contrastValue = value < 0.0 ? 0.0 : value;
		updateGeometry();
		return contrastValue;
	}

	private function get_fade():Float
	{
		return fadeValue;
	}

	private function set_fade(value:Float):Float
	{
		fadeValue = clamp(value, 0.0, 1.0);
		updateGeometry();
		return fadeValue;
	}

	private function get_shear():Float
	{
		return shearValue;
	}

	private function set_shear(value:Float):Float
	{
		shearValue = clamp(value, -1.0, 16.0);
		updateGeometry();
		return shearValue;
	}

	private function get_size():Float
	{
		return sizeValue;
	}

	private function set_size(value:Float):Float
	{
		sizeValue = clamp(value, 0.0001, 1.0);
		updateTexture();
		return sizeValue;
	}

	private function get_skew():Float
	{
		return skewValue;
	}

	private function set_skew(value:Float):Float
	{
		skewValue = clamp(value, -8.0, 8.0);
		updateGeometry();
		return skewValue;
	}

	private function get_speed():Float
	{
		return speedValue;
	}

	private function set_speed(value:Float):Float
	{
		speedValue = value < 0.0 ? 0.0 : value;
		return speedValue;
	}

	private function get_textureOffset():Float
	{
		return textureOffsetValue;
	}

	private function set_textureOffset(value:Float):Float
	{
		while (value > 1.0) value -= 1.0;
		while (value < 0.0) value += 1.0;
		textureOffsetValue = value;
		updateGeometry();
		return textureOffsetValue;
	}

	private function samplePeriodicNoise(x:Float, y:Float, periodX:Int, periodY:Int, seed:Int):Float
	{
		var x0 = wrapFloor(x, periodX);
		var y0 = wrapFloor(y, periodY);
		var x1 = (x0 + 1) % periodX;
		var y1 = (y0 + 1) % periodY;
		var tx = smoothStep(x - Math.floor(x));
		var ty = smoothStep(y - Math.floor(y));
		var v00 = randomUnit(x0, y0, seed);
		var v10 = randomUnit(x1, y0, seed);
		var v01 = randomUnit(x0, y1, seed);
		var v11 = randomUnit(x1, y1, seed);
		var top = v00 * (1.0 - tx) + v10 * tx;
		var bottom = v01 * (1.0 - tx) + v11 * tx;
		return top * (1.0 - ty) + bottom * ty;
	}

	private inline function randomUnit(x:Int, y:Int, seed:Int):Float
	{
		var value = x * 374761393 + y * 668265263 + seed * 1442695041;
		value = value ^ (value >> 13);
		value = value * 1274126177;
		value = value ^ (value >> 16);
		return (value & 0x7FFFFFFF) / 2147483647.0;
	}

	private inline function wrapFloor(value:Float, period:Int):Int
	{
		var wrapped = Std.int(Math.floor(value));
		if (period <= 0) return 0;
		while (wrapped < 0) wrapped += period;
		while (wrapped >= period) wrapped -= period;
		return wrapped;
	}

	private static inline function smoothStep(value:Float):Float
	{
		return value * value * (3.0 - 2.0 * value);
	}

	private static inline function clamp(value:Float, minimum:Float, maximum:Float):Float
	{
		return value < minimum ? minimum : (value > maximum ? maximum : value);
	}

	private static inline function clamp01(value:Float):Float
	{
		return clamp(value, 0.0, 1.0);
	}
}
