#if telemetry
package gx.rendering;

import StringTools;
import gx.display.DisplayObject;
import gx.display.BlendMode;
import gx.rendering._internal.RenderBatchGroupTelemetry;
import gx.rendering._internal.RenderBatchSourceTelemetry;
import gx.rendering._internal.RenderBatchTextureTelemetry;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;

/**
 * Telemetry-only render capture that records draw-call groups and their contributing display
 * objects.
 */
@:dox(hide)
class RenderTelemetryCapture
{
	/** Captured draw-call groups for the current frame. */
	public var groups(default, null):Array<RenderBatchGroupTelemetry>;

	private var nextDrawIndex:Int = 1;
	private var sourceStack:Array<RenderBatchSourceTelemetry>;
	private var objectStack:Array<DisplayObject>;

	/** Creates an empty render-telemetry capture. */
	public function new()
	{
		groups = [];
		sourceStack = [];
		objectStack = [];
	}

	/** Clears the current frame snapshot. */
	public function reset():Void
	{
		groups.resize(0);
		sourceStack.resize(0);
		objectStack.resize(0);
		nextDrawIndex = 1;
	}

	/** Pushes the current display object as the active telemetry source. */
	public function pushObject(object:DisplayObject, depth:Int):Void
	{
		sourceStack.push(buildSource(object, depth));
		objectStack.push(object);
	}

	/** Pops the last active display object source. */
	public inline function popObject():Void
	{
		if (sourceStack.length > 0)
		{
			sourceStack.pop();
			objectStack.pop();
		}
	}

	/** Returns a stable copy of the current source descriptor. */
	public function snapshotCurrentSource():RenderBatchSourceTelemetry
	{
		if (sourceStack.length == 0) return buildFallbackSource();
		return sourceStack[sourceStack.length - 1].clone();
	}

	/** Creates an empty contribution map for one pending draw group. */
	public inline function createContributionMap():Map<String, RenderBatchSourceTelemetry>
	{
		return new Map();
	}

	/** Records contribution from the current active source into one pending draw group. */
	public function addContribution(contributions:Map<String, RenderBatchSourceTelemetry>, orderedItems:Array<RenderBatchSourceTelemetry>, quads:Int, vertices:Int,
			indices:Int):Void
	{
		addContributionFromSource(contributions, orderedItems, sourceStack.length > 0 ? sourceStack[sourceStack.length - 1] : null, quads, vertices, indices);
	}

	/** Records contribution from an explicit source snapshot into one pending draw group. */
	public function addContributionFromSource(contributions:Map<String, RenderBatchSourceTelemetry>, orderedItems:Array<RenderBatchSourceTelemetry>,
			source:RenderBatchSourceTelemetry, quads:Int, vertices:Int, indices:Int):Void
	{
		if (contributions == null || orderedItems == null) return;
		var resolvedSource = source != null ? source : buildFallbackSource();
		var sourceKey:String = resolvedSource.key;
		var item = contributions.get(sourceKey);
		if (item == null)
		{
			item = new RenderBatchSourceTelemetry(sourceKey, resolvedSource.label, resolvedSource.type, resolvedSource.shortType, resolvedSource.name,
				resolvedSource.depth, resolvedSource.path, resolvedSource.pathKeys, resolvedSource.pathTypes, resolvedSource.pathText);
			contributions.set(sourceKey, item);
			orderedItems.push(item);
		}

		item.submissions += 1;
		item.quads += quads > 0 ? quads : 0;
		item.vertices += vertices > 0 ? vertices : 0;
		item.indices += indices > 0 ? indices : 0;
	}

	/** `TextureBatchMode` is an Int abstract, so `Std.string` would give the number; the profiler shows the name. */
	private static function batchModeName(mode:TextureBatchMode):String
	{
		return switch (mode)
		{
			case SINGLE: "SINGLE";
			case MULTI_SAMPLER: "MULTI_SAMPLER";
			case TEXTURE_ARRAY: "TEXTURE_ARRAY";
			case MULTI_ARRAY_SAMPLER: "MULTI_ARRAY_SAMPLER";
			default: Std.string(mode);
		};
	}

	/** Commits a buffered batch draw group to the current frame. */
	public function commitBufferedGroup(kind:String, batchMode:TextureBatchMode, blendMode:BlendMode, quadCount:Int, vertexCount:Int, indexCount:Int, projected:Bool,
			materialLabel:String, textureSlotCount:Int, textureSlotCapacity:Int, splitReason:String, textureItems:Array<RenderBatchTextureTelemetry>,
			sourceItems:Array<RenderBatchSourceTelemetry>):Void
	{
		groups.push(new RenderBatchGroupTelemetry(nextDrawIndex++, kind, batchModeName(batchMode), blendMode != null ? Std.string(blendMode) : "UNKNOWN",
			quadCount, vertexCount, indexCount, projected, materialLabel, textureSlotCount, textureSlotCapacity, splitReason, textureLabelsFromItems(textureItems),
			textureItems, null, sourceItems));
	}

	/** Commits a direct one-call draw group to the current frame. */
	public function recordDirectGroup(kind:String, batchMode:String, blendMode:BlendMode, quadCount:Int, vertexCount:Int, indexCount:Int, projected:Bool,
			materialLabel:String, textureSlotCount:Int, textureSlotCapacity:Int, ?splitReason:String, ?textureItems:Array<RenderBatchTextureTelemetry>,
			?detail:String, ?source:RenderBatchSourceTelemetry):Void
	{
		var contributions = createContributionMap();
		var orderedItems:Array<RenderBatchSourceTelemetry> = [];
		addContributionFromSource(contributions, orderedItems, source, quadsOrFallback(quadCount, vertexCount, indexCount), vertexCount, indexCount);
		groups.push(new RenderBatchGroupTelemetry(nextDrawIndex++, kind, batchMode, blendMode != null ? Std.string(blendMode) : "UNKNOWN", quadCount,
			vertexCount, indexCount, projected, materialLabel, textureSlotCount, textureSlotCapacity, splitReason, textureLabelsFromItems(textureItems),
			textureItems, detail, orderedItems));
	}

	/** Returns a stable copy of all currently captured draw groups. */
	public function copyGroups():Array<RenderBatchGroupTelemetry>
	{
		return RenderBatchGroupTelemetry.cloneArray(groups);
	}

	/** Describes a material in compact user-facing form. */
	public static function describeMaterial(material:Material):String
	{
		if (material == null) return "none";
		var className = Type.getClassName(Type.getClass(material));
		return shortTypeName(className);
	}

	/** Describes a single texture. */
	public static function describeTexture(texture:Texture):String
	{
		var info = captureTexture(texture);
		return info != null ? info.label : "none";
	}

	/** Describes a texture-array family. */
	public static function describeArrayFamily(family:TextureArrayFamily):String
	{
		var info = captureArrayFamily(family);
		return info != null ? info.label : "TextureArrayFamily";
	}

	public static function captureTexture(texture:Texture):RenderBatchTextureTelemetry
	{
		if (texture == null || texture.data == null) return null;

		var renderTarget = texture.data.renderTarget != null;
		var prefix = renderTarget ? "RenderTexture" : "Texture";
		var size = texture.nativeWidth + "x" + texture.nativeHeight;
		var regionX:Null<Float> = null;
		var regionY:Null<Float> = null;
		var regionWidth:Null<Float> = null;
		var regionHeight:Null<Float> = null;
		var region = "";
		if (texture.region != null && (texture.region.x != 0.0 || texture.region.y != 0.0 || texture.region.width != texture.width || texture.region.height != texture.height))
		{
			regionX = texture.region.x;
			regionY = texture.region.y;
			regionWidth = texture.region.width;
			regionHeight = texture.region.height;
			region = " region(" + trimFloat(texture.region.x) + "," + trimFloat(texture.region.y) + " "
				+ trimFloat(texture.region.width) + "x" + trimFloat(texture.region.height) + ")";
		}
		return new RenderBatchTextureTelemetry(prefix + " " + size + region, renderTarget ? "render_texture" : "texture", texture.nativeWidth,
			texture.nativeHeight, regionX, regionY, regionWidth, regionHeight, texture.rotated, texture.scale, renderTarget);
	}

	public static function captureArrayFamily(family:TextureArrayFamily):RenderBatchTextureTelemetry
	{
		if (family == null) return null;
		return new RenderBatchTextureTelemetry("TextureArrayFamily(" + family.id + ", " + family.layerCount + " layers)", "texture_array_family", family.width,
			family.height, null, null, null, null, false, 1.0, false, family.id, family.layerCount);
	}

	private function buildSource(object:DisplayObject, depth:Int):RenderBatchSourceTelemetry
	{
		if (object == null) return buildFallbackSource();

		var path:Array<String> = [];
		var pathKeys:Array<String> = [];
		var pathTypes:Array<String> = [];
		var current:DisplayObject = object;
		var parentSource = sourceStack.length > 0 && object.parent != null
			&& objectStack[objectStack.length - 1] == object.parent ? sourceStack[sourceStack.length - 1] : null;
		// Reuse only the active traversal prefix, never a cross-frame cache. Detached roots and
		// non-hierarchical render callbacks still resolve their actual display-tree ancestry.
		if (parentSource != null)
		{
			path = parentSource.path.copy();
			pathKeys = parentSource.pathKeys.copy();
			pathTypes = parentSource.pathTypes.copy();
		}
		while (current != null)
		{
			var type = shortTypeName(Type.getClassName(Type.getClass(current)));
			var parent = current.parent;
			var index = parent != null ? parent.getChildIndex(current) : -1;
			var named = current.name != null && current.name.length > 0;
			var label = named ? current.name : index >= 0 ? type + "#" + index : type;
			var key = (named ? current.name + "|" : "") + type + "|" + index;
			if (parentSource != null)
			{
				path.push(label);
				pathKeys.push(key);
				pathTypes.push(type);
				break;
			}
			path.unshift(label);
			pathKeys.unshift(key);
			pathTypes.unshift(type);
			current = current.parent;
		}

		var className = Type.getClassName(Type.getClass(object));
		var shortType = shortTypeName(className);
		var name = object.name != null && object.name.length > 0 ? object.name : null;
		var pathText = path.join(" / ");
		return new RenderBatchSourceTelemetry(pathKeys.join("/") + "|" + className + "|" + depth, name != null ? name : shortType, className, shortType, name,
			depth, path, pathKeys, pathTypes, pathText);
	}

	private static function buildFallbackSource():RenderBatchSourceTelemetry
	{
		return new RenderBatchSourceTelemetry("unknown", "unknown", "unknown", "unknown", null, -1, ["unknown"], ["unknown"], ["unknown"], "unknown");
	}

	private static function textureLabelsFromItems(textureItems:Array<RenderBatchTextureTelemetry>):Array<String>
	{
		var labels:Array<String> = [];
		if (textureItems == null) return labels;
		for (item in textureItems)
		{
			if (item != null && item.label != null) labels.push(item.label);
		}
		return labels;
	}

	private static function shortTypeName(className:String):String
	{
		if (className == null || className.length == 0) return "Unknown";
		var lastDot = className.lastIndexOf(".");
		return lastDot >= 0 ? className.substr(lastDot + 1) : className;
	}

	private static function clonePath(path:Array<String>):Array<String>
	{
		return path != null ? path.copy() : [];
	}

	private static function cloneStringArray(values:Array<String>):Array<String>
	{
		return values != null ? values.copy() : [];
	}

	private static inline function quadsOrFallback(quads:Int, vertices:Int, indices:Int):Int
	{
		if (quads > 0) return quads;
		if (indices > 0) return Std.int(indices / 6);
		if (vertices > 0) return Std.int(vertices / 4);
		return 0;
	}

	private static function trimFloat(value:Float):String
	{
		var text = Std.string(value);
		if (text.indexOf(".") < 0) return text;
		while (StringTools.endsWith(text, "0"))
		{
			text = text.substr(0, text.length - 1);
		}
		if (StringTools.endsWith(text, "."))
		{
			text = text.substr(0, text.length - 1);
		}
		return text;
	}
}
#end
