package gx.display;

import gx.math.Point;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.VertexData;
import gx.textures.Texture;

/**
 * Textured radial section mesh that fills a rectangular quad from the top center outward.
 *
 * This is useful for circular gauges and Starling-style ports that need a lightweight pie-slice
 * mesh instead of a separate masked image.
 */
class QuadSection extends Mesh
{
	private static inline var EPSILON:Float = 0.0001;
	private static inline var MAX_VERTICES:Int = 7;
	private static inline var MAX_INDICES:Int = 15;

	/** Uniform vertex color applied across the section. */
	public var color(get, set):Int;
	/** Whether the fill should proceed clockwise from top center. */
	public var clockwise(get, set):Bool;
	/** Fill amount from `0.0` to `1.0`. */
	public var ratio(get, set):Float;

	private static var scratchPoint:Point = new Point();

	private var colorValue:Int;
	private var clockwiseValue:Bool = true;
	private var heightValue:Float;
	private var ratioValue:Float = 1.0;
	private var sliceRatios:Array<Float>;
	private var sliceXs:Array<Float>;
	private var sliceYs:Array<Float>;
	private var widthValue:Float;

	/**
	 * Creates a radial section mesh sized to the supplied rectangle.
	 *
	 * @param width Local width of the fill area.
	 * @param height Local height of the fill area.
	 * @param color Uniform vertex color in `0xRRGGBB` form.
	 */
	public function new(width:Float, height:Float, color:Int = 0xFFFFFF)
	{
		super(new VertexData(MAX_VERTICES), new IndexData(MAX_INDICES), new Material());
		widthValue = width;
		heightValue = height;
		colorValue = color;
		sliceRatios = [0.0, 0.125, 0.375, 0.625, 0.875, 1.0];
		sliceXs = [width * 0.5, width, width, 0.0, 0.0, width * 0.5];
		sliceYs = [0.0, 0.0, height, height, 0.0, 0.0];
		updateVertices();
	}

	/**
	 * Creates a section preconfigured from a texture.
	 *
	 * @param texture Texture to display.
	 * @param color Uniform vertex color in `0xRRGGBB` form.
	 * @return A textured section sized from the texture's frame dimensions.
	 */
	public static function fromTexture(texture:Texture, color:Int = 0xFFFFFF):QuadSection
	{
		var section = new QuadSection(texture.frameWidth, texture.frameHeight, color);
		section.texture = texture;
		return section;
	}

	private function get_color():Int
	{
		return colorValue;
	}

	private function set_color(value:Int):Int
	{
		if (colorValue == value) return value;
		colorValue = value;
		updateVertices();
		return value;
	}

	private function get_clockwise():Bool
	{
		return clockwiseValue;
	}

	private function set_clockwise(value:Bool):Bool
	{
		if (clockwiseValue == value) return value;
		clockwiseValue = value;
		updateVertices();
		return value;
	}

	private function get_ratio():Float
	{
		return ratioValue;
	}

	private function set_ratio(value:Float):Float
	{
		var clamped = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		if (ratioValue == clamped) return clamped;
		ratioValue = clamped;
		updateVertices();
		return clamped;
	}

	override private function set_texture(value:Texture):Texture
	{
		if (material.texture == value) return value;
		material.texture = value;
		updateVertices();
		return value;
	}

	override private function __onTexturePlacementChanged():Void
	{
		if (material.texture != null) updateVertices();
	}

	private function updateVertices():Void
	{
		if (ratioValue <= 0.0 || widthValue <= 0.0 || heightValue <= 0.0)
		{
			vertexData.setNumVertices(0);
			indexData.setNumIndices(0);
			setVertexDataChanged();
			setIndexDataChanged();
			return;
		}

		var centerX = widthValue * 0.5;
		var centerY = heightValue * 0.5;
		var angle = ratioValue * Math.PI * 2.0 - Math.PI * 0.5;
		var vertexCount = 1;
		var indexCount = 0;
		var consumedAllSlices = true;

		updateVertex(0, centerX, centerY);

		for (sliceIndex in 1...sliceRatios.length)
		{
			var outerVertexID = sliceIndex;
			var nextVertexID = sliceIndex + 1;
			var prevIndex = sliceIndex - 1;

			updateVertex(outerVertexID, sliceXs[prevIndex], sliceYs[prevIndex]);

			if (ratioValue + EPSILON >= sliceRatios[sliceIndex])
			{
				updateVertex(nextVertexID, sliceXs[sliceIndex], sliceYs[sliceIndex]);
			}
			else
			{
				intersectLineWithSlice(sliceXs[prevIndex], sliceYs[prevIndex], sliceXs[sliceIndex], sliceYs[sliceIndex], angle, scratchPoint);
				updateVertex(nextVertexID, scratchPoint.x, scratchPoint.y);
				consumedAllSlices = false;
			}

			indexData.setIndex(indexCount++, 0);
			indexData.setIndex(indexCount++, outerVertexID);
			indexData.setIndex(indexCount++, nextVertexID);
			vertexCount = nextVertexID + 1;

			if (!consumedAllSlices) break;
		}

		vertexData.setNumVertices(vertexCount);
		indexData.setNumIndices(indexCount);
		setVertexDataChanged();
		setIndexDataChanged();
	}

	private inline function updateVertex(vertexID:Int, x:Float, y:Float):Void
	{
		if (!clockwiseValue) x = widthValue - x;

		vertexData.setPosition(vertexID, x, y);
		writeNormalizedTexCoords(vertexID, x / widthValue, y / heightValue);
		vertexData.setColor(vertexID, colorValue);
		vertexData.setAlpha(vertexID, 1.0);
	}

	private inline function writeNormalizedTexCoords(vertexID:Int, localU:Float, localV:Float):Void
	{
		var activeTexture = texture;
		if (activeTexture == null)
		{
			vertexData.setTexCoords(vertexID, localU, localV);
			return;
		}

		var u:Float;
		var v:Float;

		if (activeTexture.rotated)
		{
			u = activeTexture.u2 + (activeTexture.u1 - activeTexture.u2) * localV;
			v = activeTexture.v1 + (activeTexture.v2 - activeTexture.v1) * localU;
		}
		else
		{
			u = activeTexture.u1 + (activeTexture.u2 - activeTexture.u1) * localU;
			v = activeTexture.v1 + (activeTexture.v2 - activeTexture.v1) * localV;
		}

		vertexData.setTexCoords(vertexID, u, v);
	}

	private function intersectLineWithSlice(ax:Float, ay:Float, bx:Float, by:Float, angle:Float, out:Point):Point
	{
		var abx = bx - ax;
		var aby = by - ay;
		var cdx = Math.cos(angle);
		var cdy = Math.sin(angle);
		var denominator = cdy * abx - cdx * aby;

		if (Math.abs(denominator) <= EPSILON)
		{
			return out.setTo(bx, by);
		}

		var centerX = widthValue * 0.5;
		var centerY = heightValue * 0.5;
		var t = (aby * (centerX - ax) - abx * (centerY - ay)) / denominator;
		return out.setTo(centerX + t * cdx, centerY + t * cdy);
	}
}
