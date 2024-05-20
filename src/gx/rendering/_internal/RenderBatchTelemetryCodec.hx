#if telemetry
package gx.rendering._internal;

/**
 * Compact telemetry codec for detailed draw-call provenance payloads.
 */
@:dox(hide)
class RenderBatchTelemetryCodec
{
	public static inline final FORMAT_VERSION:Int = 2;

	public static function encodeGroups(groups:Array<RenderBatchGroupTelemetry>):Dynamic
	{
		if (groups == null || groups.length == 0) return null;

		var strings:Array<String> = [];
		var stringToIndex:Map<String, Int> = new Map();
		var encodedGroups:Array<Dynamic> = [];

		inline function internString(value:Null<String>):Int
		{
			if (value == null) return -1;
			if (stringToIndex.exists(value)) return stringToIndex.get(value);
			var index = strings.length;
			strings.push(value);
			stringToIndex.set(value, index);
			return index;
		}

		for (group in groups)
		{
			if (group == null) continue;

			var encodedTextures:Array<Int> = [];
			if (group.textures != null)
			{
				for (texture in group.textures)
				{
					encodedTextures.push(internString(texture));
				}
			}

			var encodedSources:Array<Dynamic> = [];
			if (group.sourceItems != null)
			{
				for (source in group.sourceItems)
				{
					if (source == null) continue;

					var encodedPath:Array<Int> = [];
					if (source.path != null)
					{
						for (segment in source.path)
						{
							encodedPath.push(internString(segment));
						}
					}

					encodedSources.push([
						internString(source.label),
						internString(source.type),
						internString(source.shortType),
						internString(source.name),
						source.depth,
						encodedPath,
						encodeStringArray(source.pathKeys, strings, stringToIndex),
						encodeStringArray(source.pathTypes, strings, stringToIndex),
						source.submissions,
						source.quads,
						source.vertices,
						source.indices
					]);
				}
			}

			var encodedTextureItems:Array<Dynamic> = [];
			if (group.textureItems != null)
			{
				for (textureItem in group.textureItems)
				{
					if (textureItem == null) continue;
					encodedTextureItems.push([
						internString(textureItem.label),
						internString(textureItem.kind),
						textureItem.width,
						textureItem.height,
						textureItem.regionX,
						textureItem.regionY,
						textureItem.regionWidth,
						textureItem.regionHeight,
						textureItem.rotated ? 1 : 0,
						textureItem.scale,
						textureItem.renderTarget ? 1 : 0,
						internString(textureItem.arrayFamilyId),
						textureItem.layerCount
					]);
				}
			}

			encodedGroups.push([
				group.drawIndex,
				internString(group.kind),
				internString(group.batchMode),
				internString(group.blendMode),
				group.quadCount,
				group.vertexCount,
				group.indexCount,
				group.projected ? 1 : 0,
				internString(group.material),
				group.textureSlotCount,
				group.textureSlotCapacity,
				internString(group.splitReason),
				encodedTextures,
				internString(group.detail),
				encodedSources,
				encodedTextureItems
			]);
		}

		return {
			v: FORMAT_VERSION,
			s: strings,
			g: encodedGroups
		};
	}

	private static function encodeStringArray(values:Array<String>, strings:Array<String>, stringToIndex:Map<String, Int>):Array<Int>
	{
		var encoded:Array<Int> = [];
		if (values == null) return encoded;
		for (value in values)
		{
			encoded.push(internStringValue(value, strings, stringToIndex));
		}
		return encoded;
	}

	private static function internStringValue(value:Null<String>, strings:Array<String>, stringToIndex:Map<String, Int>):Int
	{
		if (value == null) return -1;
		if (stringToIndex.exists(value)) return stringToIndex.get(value);
		var index = strings.length;
		strings.push(value);
		stringToIndex.set(value, index);
		return index;
	}
}
#end
