package gx.textures;

import gx.errors.StateError;
import gx.math.Rectangle;
import gx.textures.TextureArrayFamily;

/**
 * Named collection of atlas regions stored inside a single base texture.
 *
 * The atlas owns the root texture instance passed to it, but the textures returned by
 * {@link getTexture} are lightweight shared subtextures.
 */
class TextureAtlas
{
	private var frames:Map<String, Rectangle> = new Map();
	private var regions:Map<String, Rectangle> = new Map();
	private var rotations:Map<String, Bool> = new Map();
	private var flipsX:Map<String, Bool> = new Map();
	private var flipsY:Map<String, Bool> = new Map();

	/** Root texture that backs the atlas regions. */
	public var texture(default, null):Texture;

	/**
	 * Creates an atlas around a root texture and optional XML atlas data.
	 *
	 * @param texture Root atlas texture.
	 * @param atlasData Optional XML atlas payload or string representation.
	 */
	public function new(texture:Texture, ?atlasData:Dynamic)
	{
		this.texture = texture;
		if (atlasData != null)
		{
			parseAtlasData(atlasData);
		}
	}

	/**
	 * Creates an atlas from XML text.
	 *
	 * @param texture Root atlas texture.
	 * @param xmlText XML atlas text in Starling/OpenFL atlas format.
	 * @return Parsed texture atlas.
	 */
	public static function fromXml(texture:Texture, xmlText:String):TextureAtlas
	{
		var atlas = new TextureAtlas(texture);
		atlas.parseAtlasData(xmlText);
		return atlas;
	}

	/**
	 * Parses atlas XML data and appends the discovered regions to this atlas.
	 *
	 * This is the Starling format, with `flipX="true"` or `flipY="true"` on a `SubTexture` that is drawn as the mirror image
	 * of its rectangle.
	 *
	 * @param atlasData XML text or an object convertible to XML text.
	 */
	public function parseAtlasData(atlasData:Dynamic):Void
	{
		if (atlasData == null) return;

		var xmlText = Std.isOfType(atlasData, String) ? cast atlasData : Std.string(atlasData);
		var xml = Xml.parse(xmlText).firstElement();
		var scale = texture != null ? texture.scale : 1.0;
		// Guard against a non-positive/non-finite scale that would otherwise turn every
		// region coordinate into NaN/Infinity when used as a divisor below.
		if (!(scale > 0.0)) scale = 1.0;

		for (node in xml.elements())
		{
			if (node.nodeName != "SubTexture") continue;

			var name = node.get("name");
			var x = Std.parseFloat(node.get("x")) / scale;
			var y = Std.parseFloat(node.get("y")) / scale;
			var width = Std.parseFloat(node.get("width")) / scale;
			var height = Std.parseFloat(node.get("height")) / scale;
			var rotated = node.get("rotated") == "true";
			var frame:Rectangle = null;

			// Skip malformed/missing region attributes so non-finite values never reach geometry.
			if (!Math.isFinite(x) || !Math.isFinite(y) || !Math.isFinite(width) || !Math.isFinite(height)) continue;

			if (node.get("frameWidth") != null && node.get("frameHeight") != null)
			{
				var frameX = node.get("frameX") != null ? Std.parseFloat(node.get("frameX")) / scale : 0.0;
				var frameY = node.get("frameY") != null ? Std.parseFloat(node.get("frameY")) / scale : 0.0;
				var frameWidth = Std.parseFloat(node.get("frameWidth")) / scale;
				var frameHeight = Std.parseFloat(node.get("frameHeight")) / scale;

				if (Math.isFinite(frameX) && Math.isFinite(frameY) && frameWidth > 0.0 && frameHeight > 0.0)
				{
					frame = new Rectangle(frameX, frameY, frameWidth, frameHeight);
				}
			}

			addRegion(name, new Rectangle(x, y, width, height), frame, rotated, node.get("flipX") == "true", node.get("flipY") == "true");
		}
	}

	/**
	 * Adds or replaces a named atlas region.
	 *
	 * @param name Region name.
	 * @param region Visible region inside the root texture.
	 * @param frame Optional untrimmed frame rectangle.
	 * @param rotated Whether the region is stored rotated in atlas space.
	 * @param flipX Whether the region is drawn mirrored left to right.
	 * @param flipY Whether the region is drawn mirrored top to bottom.
	 */
	public function addRegion(name:String, region:Rectangle, ?frame:Rectangle, rotated:Bool = false, flipX:Bool = false, flipY:Bool = false):Void
	{
		regions.set(name, region);
		rotations.set(name, rotated);
		if (flipX) flipsX.set(name, true);
		else flipsX.remove(name);
		if (flipY) flipsY.set(name, true);
		else flipsY.remove(name);
		if (frame != null) frames.set(name, frame);
		else frames.remove(name);
	}

	@:allow(gx.textures.DynamicTextureAtlas)
	private function __clearRegions():Void
	{
		frames = new Map();
		regions = new Map();
		rotations = new Map();
		flipsX = new Map();
		flipsY = new Map();
	}

	@:allow(gx.textures.DynamicTextureAtlas)
	private function __replaceTexture(texture:Texture):Void
	{
		this.texture = texture;
	}

	/**
	 * Removes a named atlas region.
	 *
	 * @param name Region name to remove.
	 */
	public function removeRegion(name:String):Void
	{
		regions.remove(name);
		frames.remove(name);
		rotations.remove(name);
		flipsX.remove(name);
		flipsY.remove(name);
	}

	/** Disposes the atlas and its owned root texture. */
	public function dispose():Void
	{
		if (texture != null)
		{
			// TextureAtlas owns the texture instance passed to it.
			texture.dispose();
		}

		texture = null;
		__clearRegions();
	}

	/**
	 * Assigns the root atlas texture to a texture-array family.
	 *
	 * This is the advanced path for combining atlas batching with texture-array batching. When
	 * several same-sized atlas pages join the same family, every subtexture from those pages can
	 * keep normal atlas behavior while the base pages still batch together through the array path.
	 *
	 * @param family Target texture-array family.
	 * @param layer Optional explicit family layer.
	 * @return This atlas.
	 * @throws StateError If the atlas has already been disposed.
	 */
	public function assignArrayFamily(family:TextureArrayFamily, layer:Int = -1):TextureAtlas
	{
		if (texture == null) throw new StateError("Cannot assign a family to a disposed TextureAtlas.");
		texture.assignArrayFamily(family, layer);
		return this;
	}

	/**
	 * Creates a shared subtexture for a named atlas region.
	 *
	 * @param name Region name.
	 * @return Shared subtexture, or `null` when the region does not exist.
	 */
	public function getTexture(name:String):Texture
	{
		if (texture == null) return null;
		var region = regions.get(name);
		return region != null ? Texture.fromTexture(texture, region, frames.get(name), rotations.get(name) == true, getFlipX(name), getFlipY(name)) : null;
	}

	/**
	 * Returns a copy of a named region rectangle.
	 *
	 * @param name Region name.
	 * @return Region copy, or `null` when the region does not exist.
	 */
	public function getRegion(name:String):Rectangle
	{
		var region = regions.get(name);
		return region != null ? region.clone() : null;
	}

	/**
	 * Returns a copy of a region's untrimmed frame rectangle.
	 *
	 * @param name Region name.
	 * @return Frame copy, or `null` when the region has no frame metadata.
	 */
	public function getFrame(name:String):Rectangle
	{
		var frame = frames.get(name);
		return frame != null ? frame.clone() : null;
	}

	/**
	 * Returns whether a region is stored rotated in atlas space.
	 *
	 * @param name Region name.
	 * @return `true` when the region is rotated.
	 */
	public function getRotation(name:String):Bool
	{
		return rotations.get(name) == true;
	}

	/**
	 * Returns whether a region is drawn mirrored left to right.
	 *
	 * @param name Region name.
	 * @return `true` when the region is mirrored left to right.
	 */
	public function getFlipX(name:String):Bool
	{
		return flipsX.exists(name);
	}

	/**
	 * Returns whether a region is drawn mirrored top to bottom.
	 *
	 * @param name Region name.
	 * @return `true` when the region is mirrored top to bottom.
	 */
	public function getFlipY(name:String):Bool
	{
		return flipsY.exists(name);
	}

	/**
	 * Returns region names sorted lexicographically.
	 *
	 * @param prefix Optional prefix filter.
	 * @return Sorted region names.
	 */
	public function getNames(prefix:String = ""):Array<String>
	{
		var names:Array<String> = [];
		for (name in regions.keys())
		{
			if (prefix == "" || StringTools.startsWith(name, prefix))
			{
				names.push(name);
			}
		}

		names.sort(function(left:String, right:String):Int
		{
			if (left < right) return -1;
			if (left > right) return 1;
			return 0;
		});

		return names;
	}

	/**
	 * Returns shared subtextures for all atlas entries that match a prefix.
	 *
	 * @param prefix Optional prefix filter.
	 * @return Sorted shared subtextures.
	 */
	public function getTextures(prefix:String = ""):Array<Texture>
	{
		var results:Array<Texture> = [];
		var names = getNames(prefix);

		for (name in names)
		{
			results.push(getTexture(name));
		}

		return results;
	}
}
