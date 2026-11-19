package gx.display;

import gx.math.Point;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.VertexData;
import gx.textures.Texture;

/**
 * Rectangular mesh with four vertices and a uniform color.
 */
class Quad extends Mesh
{
	/**
	 * Creates a textured quad for Starling-style port compatibility.
	 *
	 * Textured rectangle rendering is backed by {@link gx.display.Image};
	 * this helper keeps `Quad.fromTexture(...)` call sites working during ports.
	 */
	public static inline function fromTexture(texture:Texture, color:Int = 0xFFFFFF):Image
	{
		return new Image(texture, color);
	}

	/** Uniform vertex color applied across the quad. */
	public var color(get, set):Int;

	private var _color:Int;
	private var _height:Float;
	private var _quadHitTestPoint:Point;
	private var _width:Float;

	/**
	 * Creates a quad.
	 *
	 * @param width Quad width in local coordinates.
	 * @param height Quad height in local coordinates.
	 * @param color Uniform vertex color in `0xRRGGBB` form.
	 */
	public function new(width:Float, height:Float, color:Int = 0xFFFFFF)
	{
		super(createVertexData(), createIndexData(), new Material());
		_width = width;
		_height = height;
		_quadHitTestPoint = new Point();
		_color = color;
		updateVertexData();
	}

	/**
	 * Performs an axis-aligned bounds hit test against the quad.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return The quad when the point lies inside its local rectangle, otherwise `null`.
	 */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;

		var local = globalToLocal(stageX, stageY, _quadHitTestPoint);
		return (local.x >= 0.0 && local.y >= 0.0 && local.x <= width && local.y <= height) ? this : null;
	}

	public override function getLocalBoundsWidth():Float
	{
		return _width;
	}

	public override function getLocalBoundsHeight():Float
	{
		return _height;
	}

	function get_color():Int
	{
		return _color;
	}

	function set_color(value:Int):Int
	{
		if (_color == value) return value;
		_color = value;
		updateColor();
		return value;
	}

	override private function get_height():Float
	{
		return _height;
	}

	override private function set_height(value:Float):Float
	{
		if (_height == value) return value;
		_height = value;
		updateGeometry();
		return value;
	}

	override private function get_width():Float
	{
		return _width;
	}

	override private function set_width(value:Float):Float
	{
		if (_width == value) return value;
		_width = value;
		updateGeometry();
		return value;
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

	private static function createVertexData():VertexData
	{
		var data = new VertexData(4);
		data.setTexCoords(0, 0.0, 0.0);
		data.setTexCoords(1, 1.0, 0.0);
		data.setTexCoords(2, 1.0, 1.0);
		data.setTexCoords(3, 0.0, 1.0);

		for (vertexID in 0...4)
		{
			data.setColor(vertexID, 0xFFFFFF);
			data.setAlpha(vertexID, 1.0);
		}

		return data;
	}

	private inline function updateColor():Void
	{
		for (vertexID in 0...vertexData.numVertices)
		{
			vertexData.setColor(vertexID, _color);
		}
		setVertexDataChanged();
	}

	private inline function updateGeometry():Void
	{
		vertexData.setPosition(0, 0.0, 0.0);
		vertexData.setPosition(1, _width, 0.0);
		vertexData.setPosition(2, _width, _height);
		vertexData.setPosition(3, 0.0, _height);
		setVertexDataChanged();
	}

	private inline function updateVertexData():Void
	{
		updateGeometry();
		updateColor();
	}

	@:dox(hide)
	@:allow(gx.display.Image)
	private inline function __setSizeRaw(width:Float, height:Float):Void
	{
		_width = width;
		_height = height;
	}

	override public function getTweenValue(property:gx.motion.tween.TweenProperty):Float
	{
		return property == gx.motion.tween.TweenProperty.COLOR ? color : super.getTweenValue(property);
	}

	override public function setTweenValue(property:gx.motion.tween.TweenProperty, value:Float):Void
	{
		if (property == gx.motion.tween.TweenProperty.COLOR) color = Std.int(value);
		else super.setTweenValue(property, value);
	}
}
