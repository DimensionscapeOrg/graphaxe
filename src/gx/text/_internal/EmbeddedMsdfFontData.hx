package gx.text._internal;

import haxe.Json;
import haxe.ds.IntMap;
import lime.utils.Assets;
import gx.display.BitmapData;
import gx.math.Rectangle;
import gx.text.FontAtlas.GlyphRenderInfo;

final class EmbeddedMsdfFontData
{
	private static var _loadedByFontAssetId:Map<String, EmbeddedMsdfFontData> = [];
	private static var _missingFontAssetIds:Map<String, Bool> = [];

	/** Lets ids that were missing be looked up again, after an asset library was registered or loaded. **/
	public static function forgetMissing():Void
	{
		_missingFontAssetIds = [];
	}

	public static function resolve(fontAssetId:String):EmbeddedMsdfFontData
	{
		if (fontAssetId == null || fontAssetId.length == 0) return null;
		if (_loadedByFontAssetId.exists(fontAssetId)) return _loadedByFontAssetId.get(fontAssetId);
		if (_missingFontAssetIds.exists(fontAssetId)) return null;

		var baseAssetId = haxe.io.Path.withoutExtension(fontAssetId);
		var jsonAssetId = baseAssetId + ".msdf.json";
		var imageAssetId = baseAssetId + ".msdf.png";
		if (!Assets.exists(jsonAssetId) || !Assets.exists(imageAssetId))
		{
			_missingFontAssetIds.set(fontAssetId, true);
			return null;
		}

		try
		{
			var parsed:Dynamic = Json.parse(Assets.getText(jsonAssetId));
			var image = Assets.getImage(imageAssetId);
			if (parsed == null || image == null)
			{
				_missingFontAssetIds.set(fontAssetId, true);
				return null;
			}

			var data = new EmbeddedMsdfFontData(fontAssetId, jsonAssetId, imageAssetId, parsed, BitmapData.fromImage(image, false));
			_loadedByFontAssetId.set(fontAssetId, data);
			return data;
		}
		catch (_:Dynamic)
		{
			_missingFontAssetIds.set(fontAssetId, true);
			return null;
		}
	}

	public var atlasSize(default, null):Float;
	public var atlasType(default, null):String;
	/** The atlas's distance range in atlas pixels: how far from an edge its distances reach, outside and in together. **/
	public var distanceRange(default, null):Float;
	public var fontAssetId(default, null):String;
	public var imageAssetId(default, null):String;
	public var jsonAssetId(default, null):String;
	public var multiChannel(default, null):Bool;
	public var tileset(default, null):TextTileset;

	private var _glyphsByIndex:IntMap<EmbeddedMsdfGlyphInfo>;
	private var _glyphsByCharCode:IntMap<EmbeddedMsdfGlyphInfo>;

	private function new(fontAssetId:String, jsonAssetId:String, imageAssetId:String, parsed:Dynamic, bitmapData:BitmapData)
	{
		this.fontAssetId = fontAssetId;
		this.imageAssetId = imageAssetId;
		this.jsonAssetId = jsonAssetId;
		var atlas:Dynamic = Reflect.field(parsed, "atlas");
		var atlasHeight:Float = parseFloatField(atlas, "height", bitmapData != null ? bitmapData.height : 0.0);
		this.atlasSize = parseFloatField(atlas, "size", 0.0);
		this.atlasType = parseStringField(atlas, "type", "msdf");
		// msdf-atlas-gen writes it; its own default is 2
		this.distanceRange = parseFloatField(atlas, "distanceRange", 2.0);
		this.multiChannel = this.atlasType == "msdf" || this.atlasType == "mtsdf";
		this.tileset = new TextTileset(bitmapData);
		this._glyphsByIndex = new IntMap();
		this._glyphsByCharCode = new IntMap();

		var variants:Array<Dynamic> = cast Reflect.field(parsed, "variants");
		if (variants != null && variants.length > 0)
		{
			for (variant in variants)
			{
				parseGlyphs(cast Reflect.field(variant, "glyphs"), bitmapData, atlasHeight);
			}
		}
		else
		{
			parseGlyphs(cast Reflect.field(parsed, "glyphs"), bitmapData, atlasHeight);
		}
	}

	public inline function hasGlyphInfo(glyphIndex:Int):Bool
	{
		#if html5
		return _glyphsByCharCode.exists(glyphIndex) || _glyphsByIndex.exists(glyphIndex);
		#else
		return _glyphsByIndex.exists(glyphIndex);
		#end
	}

	/**
	 * How far outside a glyph's edge the atlas reaches at `size`, in pixels, past which an outline can't grow: half the
	 * distance range, less `margin` (in distance units, 0 to 0.5) for the edge's anti-aliasing.
	 **/
	public function getOutlineReach(size:Int, margin:Float):Float
	{
		if (atlasSize <= 0.0 || distanceRange <= 0.0) return 0.0;
		var reach = 0.5 - margin;
		return reach <= 0.0 ? 0.0 : reach * distanceRange * size / atlasSize;
	}

	public function getGlyphRenderInfo(glyphIndex:Int, size:Int):GlyphRenderInfo
	{
		#if html5
		var glyph = _glyphsByCharCode.exists(glyphIndex) ? _glyphsByCharCode.get(glyphIndex) : _glyphsByIndex.get(glyphIndex);
		#else
		var glyph = _glyphsByIndex.exists(glyphIndex) ? _glyphsByIndex.get(glyphIndex) : _glyphsByCharCode.get(glyphIndex);
		#end
		if (glyph == null || glyph.tileIndex < 0 || tileset == null || atlasSize <= 0.0) return null;

		var renderScale:Float = size / atlasSize;
		return new GlyphRenderInfo(glyph.tileIndex, tileset, glyph.planeLeft * size, glyph.planeTop * size, renderScale);
	}

	private function parseGlyphs(rawGlyphs:Array<Dynamic>, bitmapData:BitmapData, atlasHeight:Float):Void
	{
		for (rawGlyph in (rawGlyphs != null ? rawGlyphs : []))
		{
			if (rawGlyph == null) continue;
			var glyphIndex = parseIntField(rawGlyph, "index", -1);
			var glyphCharCode = parseIntField(rawGlyph, "charCode", -1);
			if (glyphCharCode < 0)
			{
				glyphCharCode = parseIntField(rawGlyph, "unicode", -1);
			}
			if (glyphIndex < 0 && glyphCharCode < 0) continue;

			var advance = parseFloatField(rawGlyph, "advance", 0.0);
			var planeBounds:Dynamic = Reflect.field(rawGlyph, "planeBounds");
			var atlasBounds:Dynamic = Reflect.field(rawGlyph, "atlasBounds");
			var planeLeft:Float = planeBounds != null ? parseFloatField(planeBounds, "left", 0.0) : 0.0;
			var planeBottom:Float = planeBounds != null ? parseFloatField(planeBounds, "bottom", 0.0) : 0.0;
			var planeRight:Float = planeBounds != null ? parseFloatField(planeBounds, "right", 0.0) : 0.0;
			var planeTop:Float = planeBounds != null ? parseFloatField(planeBounds, "top", 0.0) : 0.0;
			var tileIndex:Int = -1;
			if (atlasBounds != null && bitmapData != null)
			{
				var atlasLeft:Float = parseFloatField(atlasBounds, "left", 0.0);
				var atlasBottom:Float = parseFloatField(atlasBounds, "bottom", 0.0);
				var atlasRight:Float = parseFloatField(atlasBounds, "right", 0.0);
				var atlasTop:Float = parseFloatField(atlasBounds, "top", 0.0);
				var rectWidth:Float = atlasRight - atlasLeft;
				var rectHeight:Float = atlasTop - atlasBottom;
				if (rectWidth > 0.0 && rectHeight > 0.0)
				{
					var rectY:Float = atlasHeight - atlasTop;
					tileIndex = tileset.addRect(new Rectangle(atlasLeft, rectY, rectWidth, rectHeight));
				}
			}

			var glyphInfo = new EmbeddedMsdfGlyphInfo(glyphIndex, tileIndex, advance, planeLeft, planeBottom, planeRight, planeTop);
			if (glyphIndex >= 0)
			{
				_glyphsByIndex.set(glyphIndex, glyphInfo);
			}
			if (glyphCharCode >= 0)
			{
				_glyphsByCharCode.set(glyphCharCode, glyphInfo);
			}
		}
	}

	private static function parseStringField(source:Dynamic, fieldName:String, fallback:String):String
	{
		var value:Dynamic = source != null ? Reflect.field(source, fieldName) : null;
		if (value == null) return fallback;
		var stringValue = Std.string(value);
		return stringValue.length > 0 ? stringValue : fallback;
	}

	private static function parseIntField(source:Dynamic, fieldName:String, fallback:Int):Int
	{
		var value:Dynamic = source != null ? Reflect.field(source, fieldName) : null;
		if (value == null) return fallback;
		if (Std.isOfType(value, Int)) return cast value;
		var parsed = Std.parseInt(Std.string(value));
		return parsed != null ? parsed : fallback;
	}

	private static function parseFloatField(source:Dynamic, fieldName:String, fallback:Float):Float
	{
		var value:Dynamic = source != null ? Reflect.field(source, fieldName) : null;
		if (value == null) return fallback;
		if (Std.isOfType(value, Float) || Std.isOfType(value, Int)) return cast value;
		var parsed = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? fallback : parsed;
	}
}

private final class EmbeddedMsdfGlyphInfo
{
	public var advance:Float;
	public var glyphIndex:Int;
	public var planeBottom:Float;
	public var planeLeft:Float;
	public var planeRight:Float;
	public var planeTop:Float;
	public var tileIndex:Int;

	public function new(glyphIndex:Int, tileIndex:Int, advance:Float, planeLeft:Float, planeBottom:Float, planeRight:Float, planeTop:Float)
	{
		this.advance = advance;
		this.glyphIndex = glyphIndex;
		this.planeBottom = planeBottom;
		this.planeLeft = planeLeft;
		this.planeRight = planeRight;
		this.planeTop = planeTop;
		this.tileIndex = tileIndex;
	}
}
