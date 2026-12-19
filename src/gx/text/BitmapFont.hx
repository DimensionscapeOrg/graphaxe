package gx.text;

import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Sprite;
import gx.errors.ArgumentError;
import gx.errors.AssetError;
import gx.math.Rectangle;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.text._internal.MiniBitmapFont;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.utils.Align;

/**
 * Bitmap font backed by atlas glyph textures and metrics data.
 */
class BitmapFont
{
	public static inline var MINI:String = "mini";
	/** Special size marker that means "use the bitmap font's native size". */
	public static inline var NATIVE_SIZE:Int = -1;

	private static inline var CHAR_CARRIAGE_RETURN:Int = 13;
	private static inline var CHAR_MISSING:Int = 0;
	private static inline var CHAR_NEWLINE:Int = 10;
	private static inline var CHAR_SPACE:Int = 32;
	private static inline var CHAR_TAB:Int = 9;

	private static var sDefaultOptions:TextOptions = new TextOptions();
	/** The lines `arrangeChars` last laid out, and the scale of their characters. */
	private static var sLines:Array<Array<BitmapCharLocation>> = [];
	private static var sScale:Float = 1.0;

	/** Baseline position in font-space pixels. */
	public var baseline(get, set):Float;
	/** Line height in font-space pixels. */
	public var lineHeight(get, never):Float;
	/** Font name from the bitmap-font data. */
	public var name(get, never):String;
	/** Global horizontal glyph offset. */
	public var offsetX(get, set):Float;
	/** Global vertical glyph offset. */
	public var offsetY(get, set):Float;
	/** Extra padding applied inside arrangement containers. */
	public var padding(get, set):Float;
	/** Native bitmap-font size in pixels. */
	public var size(get, never):Float;
	/** Texture smoothing used for generated images and mesh output. */
	public var smoothing(get, set):TextureSmoothing;

	private var _baseline:Float = 14.0;
	private var _chars:Map<Int, BitmapChar>;
	private var _helperImage:Image;
	private var _lineHeight:Float = 14.0;
	private var _name:String = "unknown";
	private var _offsetX:Float = 0.0;
	private var _offsetY:Float = 0.0;
	private var _padding:Float = 0.0;
	private var _size:Float = 14.0;
	private var _texture:Texture;

	public function new(?texture:Texture, ?fontData:Dynamic)
	{
		if (texture == null && fontData == null)
		{
			texture = MiniBitmapFont.texture;
			fontData = MiniBitmapFont.xml;
		}
		else if (texture == null || fontData == null)
		{
			throw new ArgumentError("BitmapFont requires both texture and fontData in the bitmap-only Graphaxe text path.");
		}

		_texture = texture;
		_chars = new Map();
		_helperImage = new Image(texture);
		addChar(CHAR_MISSING, new BitmapChar(CHAR_MISSING, null, 0.0, 0.0, 0.0));
		parseFontData(fontData);
	}

	/**
	 * Adds or replaces a glyph entry.
	 *
	 * @param charID Character code.
	 * @param bitmapChar Glyph metadata.
	 */
	public function addChar(charID:Int, bitmapChar:BitmapChar):Void
	{
		_chars.set(charID, bitmapChar);
	}

	/**
	 * Arranges bitmap glyphs inside a rectangle.
	 *
	 * @param width Layout width.
	 * @param height Layout height.
	 * @param text Text to arrange.
	 * @param format Layout format.
	 * @param options Optional text options.
	 * @return Pooled glyph locations.
	 */
	public function arrangeChars(width:Float, height:Float, text:String, format:TextFormat, ?options:Dynamic):Array<BitmapCharLocation>
	{
		if (text == null || text.length == 0) return BitmapCharLocation.vectorFromPool();
		var resolvedOptions:TextOptions = Std.isOfType(options, TextOptions) ? cast options : sDefaultOptions;

		var kerning = format.kerning == true;
		var leading:Float = format.leading != null ? format.leading : 0.0;
		var spacing:Float = format.letterSpacing != null ? format.letterSpacing : 0.0;
		var hAlign = format.horizontalAlign;
		var vAlign = format.verticalAlign;
		var fontSize:Float = format.size != null ? format.size : _size;
		var autoScale = resolvedOptions.autoScale;
		var wordWrap = resolvedOptions.wordWrap;
		var finished = false;
		var numChars = 0;
		var containerWidth = 0.0;
		var containerHeight = 0.0;
		var scale = 1.0;
		var currentY = 0.0;
		var charLocation:BitmapCharLocation = null;

		if (fontSize < 0) fontSize *= -_size;

		sLines.resize(0);

		while (!finished)
		{
			sLines.resize(0);
			scale = fontSize / _size;
			containerWidth = (width - 2 * _padding) / scale;
			containerHeight = (height - 2 * _padding) / scale;

			if (_size <= containerHeight)
			{
				var lastWhiteSpace = -1;
				var lastCharID = -1;
				var currentLine = BitmapCharLocation.vectorFromPool();
				var currentX = 0.0;
				currentY = 0.0;
				numChars = text.length;
				var i = 0;

				while (i < numChars)
				{
					var lineFull = false;
					var charID = text.charCodeAt(i);
					if (charID == null) charID = CHAR_MISSING;
					var char = getChar(charID);

					if (charID == CHAR_NEWLINE || charID == CHAR_CARRIAGE_RETURN)
					{
						lineFull = true;
					}
					else
					{
						if (char == null)
						{
							charID = CHAR_MISSING;
							char = getChar(CHAR_MISSING);
						}

						if (charID == CHAR_SPACE || charID == CHAR_TAB)
						{
							lastWhiteSpace = i;
						}

						if (kerning) currentX += char.getKerning(lastCharID);

						charLocation = BitmapCharLocation.instanceFromPool(char);
						charLocation.index = i;
						charLocation.x = currentX + char.xOffset + _offsetX;
						charLocation.y = currentY + char.yOffset + _offsetY;
						currentLine.push(charLocation);

						currentX += char.xAdvance + spacing;
						lastCharID = charID;

						if (charLocation.x + char.width > containerWidth)
						{
							if (wordWrap)
							{
								if (autoScale && lastWhiteSpace == -1) break;

								var numCharsToRemove = lastWhiteSpace == -1 ? 1 : i - lastWhiteSpace;
								var removeIndex = 0;
								while (removeIndex < numCharsToRemove && currentLine.length > 0)
								{
									currentLine.pop();
									removeIndex++;
								}

								if (currentLine.length == 0) break;
								i -= numCharsToRemove;
							}
							else
							{
								if (autoScale) break;
								currentLine.pop();
								while (i < numChars - 1)
								{
									var nextCharID = text.charCodeAt(i);
									if (nextCharID == CHAR_NEWLINE) break;
									i++;
								}
							}

							lineFull = true;
						}
					}

					if (i == numChars - 1)
					{
						sLines.push(currentLine);
						finished = true;
					}
					else if (lineFull)
					{
						sLines.push(currentLine);
						if (lastWhiteSpace == i && currentLine.length > 0)
						{
							currentLine.pop();
						}

						if (currentY + _lineHeight + leading + _size <= containerHeight)
						{
							currentLine = BitmapCharLocation.vectorFromPool();
							currentX = 0.0;
							currentY += _lineHeight + leading;
							lastWhiteSpace = -1;
							lastCharID = -1;
						}
						else
						{
							break;
						}
					}

					i++;
				}
			}

			if (autoScale && !finished && fontSize > 3.0) fontSize -= 1.0;
			else finished = true;
		}

		sScale = scale;
		var finalLocations = BitmapCharLocation.vectorFromPool();
		var bottom = currentY + _lineHeight;
		var yOffset = 0;

		if (vAlign == Align.BOTTOM) yOffset = Std.int(containerHeight - bottom);
		else if (vAlign == Align.CENTER) yOffset = Std.int((containerHeight - bottom) / 2.0);

		for (line in sLines)
		{
			numChars = line.length;
			if (numChars == 0) continue;

			var xOffset = 0;
			var lastLocation = line[numChars - 1];
			var right = lastLocation.x - lastLocation.char.xOffset + lastLocation.char.xAdvance;

			if (hAlign == Align.RIGHT) xOffset = Std.int(containerWidth - right);
			else if (hAlign == Align.CENTER) xOffset = Std.int((containerWidth - right) / 2.0);

			for (location in line)
			{
				location.x = scale * (location.x + xOffset + _padding);
				location.y = scale * (location.y + yOffset + _padding);
				location.scale = scale;

				if (location.char.width > 0.0 && location.char.height > 0.0)
				{
					finalLocations.push(location);
				}
			}
		}

		return finalLocations;
	}

	/** The lines that text is laid out in, as `TextField.getLineMetrics` tells of them. */
	@:allow(gx.text.TextField)
	private function measureLines(width:Float, height:Float, text:String, format:TextFormat, options:TextOptions):Array<TextLineMetrics>
	{
		sLines.resize(0);
		arrangeChars(width, height, text, format, options);
		var leading:Float = format.leading != null ? format.leading : 0.0;
		var metrics:Array<TextLineMetrics> = [];
		for (line in sLines)
		{
			var left = _padding * sScale, right = left;
			if (line.length > 0)
			{
				// Where the pen was before the first character, and after the last
				var first = line[0], last = line[line.length - 1];
				left = first.x - (first.char.xOffset + _offsetX) * sScale;
				right = last.x + (last.char.xAdvance - last.char.xOffset - _offsetX) * sScale;
			}
			metrics.push(new TextLineMetrics(left, right - left, (_lineHeight + leading) * sScale, _baseline * sScale, (_lineHeight - _baseline) * sScale,
				leading * sScale));
		}
		BitmapCharLocation.rechargePool();
		return metrics;
	}

	/**
	 * Creates a sprite containing images for the arranged glyphs.
	 *
	 * @param width Layout width.
	 * @param height Layout height.
	 * @param text Text to render.
	 * @param format Layout format.
	 * @param options Optional text options.
	 * @return Sprite containing glyph images.
	 */
	public function createSprite(width:Float, height:Float, text:String, format:TextFormat, ?options:Dynamic):Sprite
	{
		var charLocations = arrangeChars(width, height, text, format, options);
		var sprite = new Sprite();
		var color = format.color != null ? format.color : 0x0;

		for (charLocation in charLocations)
		{
			var charImage = charLocation.char.createImage();
			charImage.x = charLocation.x;
			charImage.y = charLocation.y;
			charImage.scaleX = charLocation.scale;
			charImage.scaleY = charLocation.scale;
			charImage.color = color;
			charImage.textureSmoothing = smoothing;
			sprite.addChild(charImage);
		}

		BitmapCharLocation.rechargePool();
		return sprite;
	}

	/**
	 * Writes arranged glyphs into a mesh renderer.
	 *
	 * @param renderer Destination mesh renderer.
	 * @param width Layout width.
	 * @param height Layout height.
	 * @param text Text to render.
	 * @param format Layout format.
	 * @param options Optional text options.
	 * @param outBounds Optional measured bounds output.
	 * @param smoothingOverride Optional smoothing override.
	 * @return Measured bounds.
	 */
	public function fillRenderer(renderer:GraphaxeTextMeshRenderer, width:Float, height:Float, text:String, format:TextFormat, ?options:Dynamic,
			?outBounds:Rectangle, smoothingOverride:TextureSmoothing = null, ?geometry:gx.text._internal.BitmapTextGeometry):Rectangle
	{
		var charLocations = arrangeChars(width, height, text, format, options);
		var color = format.color != null ? format.color : 0x0;
		var resolvedSmoothing:TextureSmoothing = smoothingOverride != null ? TextureSmoothing.resolve(smoothingOverride) : smoothing;
		if (geometry != null && renderer != null) geometry.compose(renderer,charLocations,color,resolvedSmoothing);
		if (outBounds == null) outBounds = new Rectangle();

		var hasBounds = false;
		var minX = 0.0;
		var minY = 0.0;
		var maxX = 0.0;
		var maxY = 0.0;

		for (charLocation in charLocations)
		{
			var char = charLocation.char;
			if (renderer != null && geometry == null)
			{
				renderer.addGlyph(char.texture, charLocation.x, charLocation.y, charLocation.scale, charLocation.scale, color, 1.0, resolvedSmoothing);
			}

			var left = charLocation.x;
			var top = charLocation.y;
			var right = left + char.width * charLocation.scale;
			var bottom = top + char.height * charLocation.scale;

			if (!hasBounds)
			{
				minX = left;
				minY = top;
				maxX = right;
				maxY = bottom;
				hasBounds = true;
			}
			else
			{
				if (left < minX) minX = left;
				if (top < minY) minY = top;
				if (right > maxX) maxX = right;
				if (bottom > maxY) maxY = bottom;
			}
		}

		if (!hasBounds) outBounds.setTo(0.0, 0.0, 0.0, 0.0);
		else outBounds.setTo(minX, minY, maxX - minX, maxY - minY);

		BitmapCharLocation.rechargePool();
		return outBounds;
	}

	/**
	 * Writes arranged glyphs into a mesh batch.
	 *
	 * @param meshBatch Destination mesh batch.
	 * @param width Layout width.
	 * @param height Layout height.
	 * @param text Text to render.
	 * @param format Layout format.
	 * @param options Optional text options.
	 */
	public function fillMeshBatch(meshBatch:MeshBatch, width:Float, height:Float, text:String, format:TextFormat, ?options:Dynamic):Void
	{
		var charLocations = arrangeChars(width, height, text, format, options);
		var color = format.color != null ? format.color : 0x0;
		syncHelperStyle(meshBatch);
		_helperImage.color = color;
		_helperImage.textureSmoothing = smoothing;

		for (charLocation in charLocations)
		{
			_helperImage.texture = charLocation.char.texture;
			_helperImage.x = charLocation.x;
			_helperImage.y = charLocation.y;
			_helperImage.scaleX = charLocation.scale;
			_helperImage.scaleY = charLocation.scale;
			meshBatch.addMeshAt(_helperImage);
		}

		BitmapCharLocation.rechargePool();
	}

	private function syncHelperStyle(meshBatch:MeshBatch):Void
	{
		if (meshBatch == null || meshBatch.material == null) return;

		var helperTexture = _helperImage.texture;
		var targetMaterial = meshBatch.material;
		if (_helperImage.material == null || !_helperImage.material.hasSameMaterialType(targetMaterial))
		{
			_helperImage.material = targetMaterial.clone();
		}
		else
		{
			_helperImage.material.copyFrom(targetMaterial);
		}

		// Keep the helper image internally consistent across fields/recompositions.
		// The batch material may still reference the previous field's first glyph texture,
		// while the helper image geometry/UVs reflect the last glyph it rendered.
		// Restoring the helper texture after the material sync prevents the next field's
		// first glyph from reusing stale geometry.
		if (helperTexture != null)
		{
			_helperImage.__restoreTextureAfterMaterialSync(helperTexture);
		}
	}

	/**
	 * Returns glyph metadata by character code.
	 *
	 * @param charID Character code.
	 * @return Glyph metadata, or `null`.
	 */
	public function getChar(charID:Int):BitmapChar
	{
		return _chars.get(charID);
	}

	/**
	 * Returns whether the font contains glyphs for every character in the string.
	 *
	 * @param text Text to test.
	 * @return `true` when every character is available.
	 */
	public function hasChars(text:String):Bool
	{
		if (text == null) return true;

		for (index in 0...text.length)
		{
			var charID = text.charCodeAt(index);
			if (charID == null) continue;

			if (charID != CHAR_SPACE
				&& charID != CHAR_TAB
				&& charID != CHAR_NEWLINE
				&& charID != CHAR_CARRIAGE_RETURN
				&& getChar(charID) == null)
			{
				return false;
			}
		}

		return true;
	}

	private function parseFontData(data:Dynamic):Void
	{
		try
		{
			var fontXml:Xml = null;
			if (Std.isOfType(data, String)) fontXml = Xml.parse(cast data);
			else if (data != null) fontXml = cast data;
			if (fontXml == null) throw new AssetError("BitmapFont font data is null.");
			parseFontXml(fontXml);
		}
		catch (error:Dynamic)
		{
			throw new AssetError("BitmapFont currently supports AngelCode-style XML font data only. " + Std.string(error));
		}
	}

	private function parseFontXml(fontXml:Xml):Void
	{
		if (fontXml == null) throw new AssetError("BitmapFont font XML is null.");
		if (fontXml.nodeType == Xml.Document)
		{
			fontXml = fontXml.firstElement();
		}

		if (fontXml == null || fontXml.nodeType != Xml.Element)
		{
			throw new AssetError("BitmapFont root XML node must be an element.");
		}

		if (fontXml.nodeName != "font")
		{
			throw new AssetError("BitmapFont root XML node must be <font>, got <" + fontXml.nodeName + ">.");
		}

		var scale = _texture.data != null && _texture.data.options != null ? _texture.data.options.scale : 1.0;
		// Guard against a non-positive/non-finite scale that would otherwise turn every
		// metric/region coordinate into NaN/Infinity when used as a divisor below.
		if (!(scale > 0.0)) scale = 1.0;
		var frame = _texture.frame;
		var frameX = frame != null ? frame.x : 0.0;
		var frameY = frame != null ? frame.y : 0.0;

		var info:Xml = null;
		for (node in fontXml.elementsNamed("info"))
		{
			info = node;
			break;
		}

		var common:Xml = null;
		for (node in fontXml.elementsNamed("common"))
		{
			common = node;
			break;
		}

		_name = info != null ? info.get("face") : "";
		_size = info != null && info.get("size") != null ? Std.parseFloat(info.get("size")) / scale : Math.NaN;
		_lineHeight = common != null && common.get("lineHeight") != null ? Std.parseFloat(common.get("lineHeight")) / scale : Math.NaN;
		_baseline = common != null && common.get("base") != null ? Std.parseFloat(common.get("base")) / scale : Math.NaN;

		if (info != null && info.get("smooth") == "0")
		{
			smoothing = TextureSmoothing.NONE;
		}

		if (Math.isNaN(_size) || _size <= 0.0) _size = 16.0;
		if (Math.isNaN(_lineHeight) || _lineHeight <= 0.0) _lineHeight = _size;

		for (chars in fontXml.elementsNamed("chars"))
		{
			for (charElement in chars.elementsNamed("char"))
			{
				var id = Std.parseInt(charElement.get("id"));
				var xOffset = Std.parseFloat(charElement.get("xoffset")) / scale;
				var yOffset = Std.parseFloat(charElement.get("yoffset")) / scale;
				var xAdvance = Std.parseFloat(charElement.get("xadvance")) / scale;

				var regionX = Std.parseFloat(charElement.get("x")) / scale + frameX;
				var regionY = Std.parseFloat(charElement.get("y")) / scale + frameY;
				var regionWidth = Std.parseFloat(charElement.get("width")) / scale;
				var regionHeight = Std.parseFloat(charElement.get("height")) / scale;

				// Skip malformed/missing glyph attributes so non-finite values never reach geometry.
				if (id == null
					|| !Math.isFinite(xOffset) || !Math.isFinite(yOffset) || !Math.isFinite(xAdvance)
					|| !Math.isFinite(regionX) || !Math.isFinite(regionY)
					|| !Math.isFinite(regionWidth) || !Math.isFinite(regionHeight))
				{
					continue;
				}

				var region = new Rectangle();
				region.x = regionX;
				region.y = regionY;
				region.width = regionWidth;
				region.height = regionHeight;

				var texture = _texture.subTexture(region);
				addChar(id, new BitmapChar(id, texture, xOffset, yOffset, xAdvance));
			}
			break;
		}

		for (kernings in fontXml.elementsNamed("kernings"))
		{
			for (kerningElement in kernings.elementsNamed("kerning"))
			{
				var first = Std.parseInt(kerningElement.get("first"));
				var second = Std.parseInt(kerningElement.get("second"));
				var amount = Std.parseFloat(kerningElement.get("amount")) / scale;
				// Skip malformed/missing kerning attributes so non-finite values never reach geometry.
				if (first == null || second == null || !Math.isFinite(amount)) continue;
				var target = getChar(second);
				if (target != null) target.addKerning(first, amount);
			}
			break;
		}
	}

	private function get_name():String
	{
		return _name;
	}

	private function get_size():Float
	{
		return _size;
	}

	private function get_lineHeight():Float
	{
		return _lineHeight;
	}

	private function get_smoothing():TextureSmoothing
	{
		return _helperImage.textureSmoothing;
	}

	private function set_smoothing(value:TextureSmoothing):TextureSmoothing
	{
		_helperImage.textureSmoothing = TextureSmoothing.resolve(value);
		return _helperImage.textureSmoothing;
	}

	private function get_baseline():Float
	{
		return _baseline;
	}

	private function set_baseline(value:Float):Float
	{
		_baseline = value;
		return value;
	}

	private function get_offsetX():Float
	{
		return _offsetX;
	}

	private function set_offsetX(value:Float):Float
	{
		_offsetX = value;
		return value;
	}

	private function get_offsetY():Float
	{
		return _offsetY;
	}

	private function set_offsetY(value:Float):Float
	{
		_offsetY = value;
		return value;
	}

	private function get_padding():Float
	{
		return _padding;
	}

	private function set_padding(value:Float):Float
	{
		_padding = value;
		return value;
	}
}
