package gx.text;

import gx.display.Image;
import gx.textures.Texture;

/**
 * Single glyph entry inside a {@link BitmapFont}.
 */
class BitmapChar
{
	/** Character code represented by the glyph. */
	public var charID(get, never):Int;
	/** Glyph texture height. */
	public var height(get, never):Float;
	/** Glyph texture region. */
	public var texture(get, never):Texture;
	/** Glyph texture width. */
	public var width(get, never):Float;
	/** Horizontal cursor advance after drawing this glyph. */
	public var xAdvance(get, never):Float;
	/** Horizontal glyph offset relative to the cursor. */
	public var xOffset(get, never):Float;
	/** Vertical glyph offset relative to the baseline. */
	public var yOffset(get, never):Float;

	private var _charID:Int;
	private var _kernings:Map<Int, Float>;
	private var _texture:Texture;
	private var _xAdvance:Float;
	private var _xOffset:Float;
	private var _yOffset:Float;

	/**
	 * Creates a bitmap glyph entry.
	 *
	 * @param id Character code.
	 * @param texture Glyph texture.
	 * @param xOffset Horizontal glyph offset.
	 * @param yOffset Vertical glyph offset.
	 * @param xAdvance Horizontal cursor advance after drawing the glyph.
	 */
	public function new(id:Int, texture:Texture, xOffset:Float, yOffset:Float, xAdvance:Float)
	{
		_charID = id;
		_texture = texture;
		_xOffset = xOffset;
		_yOffset = yOffset;
		_xAdvance = xAdvance;
	}

	/**
	 * Adds kerning information for a preceding character.
	 *
	 * @param charID Preceding character code.
	 * @param amount Kerning adjustment.
	 */
	public function addKerning(charID:Int, amount:Float):Void
	{
		if (_kernings == null) _kernings = new Map();
		_kernings.set(charID, amount);
	}

	/** @return New image instance that displays the glyph texture. */
	public function createImage():Image
	{
		return new Image(_texture);
	}

	/**
	 * Returns kerning adjustment for a preceding character.
	 *
	 * @param charID Preceding character code.
	 * @return Kerning adjustment.
	 */
	public function getKerning(charID:Int):Float
	{
		if (_kernings == null) return 0.0;
		var value = _kernings.get(charID);
		return value != null ? value : 0.0;
	}

	private function get_charID():Int
	{
		return _charID;
	}

	private function get_xOffset():Float
	{
		return _xOffset;
	}

	private function get_yOffset():Float
	{
		return _yOffset;
	}

	private function get_xAdvance():Float
	{
		return _xAdvance;
	}

	private function get_texture():Texture
	{
		return _texture;
	}

	private function get_width():Float
	{
		return _texture != null ? _texture.frameWidth : 0.0;
	}

	private function get_height():Float
	{
		return _texture != null ? _texture.frameHeight : 0.0;
	}
}
