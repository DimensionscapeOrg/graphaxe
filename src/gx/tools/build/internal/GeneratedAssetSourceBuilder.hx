package gx.tools.build.internal;

import gx.build.BuildCondition;
import gx.assets.AssetCacheHint;
import gx.assets.AssetKind;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.AssetPathTools;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.GeneratedAssetCatalogModel;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.GeneratedAssetEntry;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.GeneratedAssetNode;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.GeneratedPackedTextureVariant;

@:dox(hide)
class GeneratedAssetSourceBuilder
{
	// Max population statements per generated helper function. hxcpp compiles each Haxe function to
	// one C++ function whose ENTIRE local frame is reserved on entry; a single create() with
	// thousands of inline addEntry()/addNode() temporaries overflows the ~1MB native thread stack
	// before the app runs. Splitting into populateN() helpers (invoked sequentially, so their frames
	// don't coexist) keeps each frame small and lets the catalog scale to any asset count.
	static inline var POPULATE_CHUNK_SIZE:Int = 250;

	public static function buildAssetsSource(model:GeneratedAssetCatalogModel):String
	{
		var lines:Array<String> = [];
		lines.push("package " + model.packageName + ";");
		lines.push("");
		lines.push("import gx.assets.*;");
		lines.push("");
		lines.push("class Assets");
		lines.push("{");
		appendNodeGetters(lines, model.root, true);
		lines.push("}");
		lines.push("");

		for (node in model.nodes)
		{
			if (node == model.root || node.children.length == 0) continue;
			lines.push("abstract " + nodeTypeName(node) + "(Int)");
			lines.push("{");
			if (node.entry != null && node.entry.kind == AssetKind.ATLAS)
			{
				lines.push("\t@:to public inline function toAtlasRef():AtlasRef");
				lines.push("\t{");
				lines.push("\t\treturn cast this;");
				lines.push("\t}");
				lines.push("");
			}
			if (node.entry != null && node.entry.kind == AssetKind.MANIFEST)
			{
				lines.push("\t@:to public inline function toManifestRef():ManifestRef");
				lines.push("\t{");
				lines.push("\t\treturn cast this;");
				lines.push("\t}");
				lines.push("");
			}
			appendNodeGetters(lines, node, false);
			lines.push("}");
			lines.push("");
		}

		return lines.join("\n");
	}

	public static function buildBundlesSource(model:GeneratedAssetCatalogModel):String
	{
		var lines:Array<String> = [];
		lines.push("package " + model.packageName + ";");
		lines.push("");
		lines.push("import gx.assets.AssetBundleRef;");
		lines.push("");
		lines.push("class Bundles");
		lines.push("{");
		for (bundle in model.bundles)
		{
			lines.push("\tpublic static var " + bundle.getterName + "(get, never):AssetBundleRef;");
			lines.push("\tprivate static inline function get_" + bundle.getterName + "():AssetBundleRef");
			lines.push("\t{");
			lines.push("\t\treturn cast " + bundle.id + ";");
			lines.push("\t}");
			lines.push("");
		}
		lines.push("}");
		lines.push("");
		return lines.join("\n");
	}

	public static function buildCatalogSource(model:GeneratedAssetCatalogModel):String
	{
		var lines:Array<String> = [];
		lines.push("package " + model.packageName + ";");
		lines.push("");
		lines.push("import gx.assets.*;");
		lines.push("");
		lines.push("@:keep");
		lines.push("class AssetCatalogGenerated");
		lines.push("{");
		lines.push("\tpublic static function create():AssetCatalog");
		lines.push("\t{");
		lines.push("\t\tvar entries:Array<AssetCatalogEntry> = [];");
		lines.push("\t\tvar nodes:Array<AssetCatalogNode> = [];");
		lines.push("\t\tvar bundles:Array<AssetCatalogBundle> = [];");
		lines.push("\t\tvar packedPaths:Map<String, String> = new Map();");
		lines.push("");

		// Collect each item's statement(s) as an atomic group (an entry keeps its #if/#end with it),
		// then pack groups into chunked populateN() helpers so no single function frame is huge.
		var groups:Array<Array<String>> = [];

		for (entry in model.entries)
		{
			var group:Array<String> = [];
			appendConditionOpen(group, entry.condition, 2);
			group.push("\t\taddEntry(entries, " + entry.id + ", " + quote(entry.logicalPath) + ", " + quote(entry.kind) + ", " + quote(entry.sourcePath) + ", "
				+ quote(entry.runtimePath) + ", " + quote(entry.manifestPath) + ", " + entry.residentId + ", " + quote(entry.cacheHint) + ", "
				+ buildTextureVariants(entry.textureVariants) + ", " + quote(entry.subTextureName) + ", " + quote(entry.texturePath) + ", " + quote(entry.xmlPath) + ", " + quote(entry.decoderTypeName) + ", "
				+ quote(entry.decoderMethodPath) + ", " + quote(entry.decoderSource) + ");");
			if (entry.frame != null || entry.flipX || entry.flipY)
			{
				group.push("\t\tsetView(entries, " + (entry.frame != null ? "new gx.math.Rectangle(" + entry.frame.join(", ") + ")" : "null") + ", " + entry.flipX
					+ ", " + entry.flipY + ");");
			}
			appendConditionClose(group, entry.condition, 2);
			groups.push(group);
		}

		for (node in model.nodes)
		{
			var childPaths:Array<String> = [];
			for (child in node.children) childPaths.push(quote(child.path));
			groups.push(["\t\taddNode(nodes, " + quote(node.path) + ", " + quote(node.name) + ", " + (node.entry != null ? node.entry.id : -1) + ", ["
				+ childPaths.join(", ") + "]);"]);
		}

		for (bundle in model.bundles)
		{
			groups.push(["\t\taddBundle(bundles, " + bundle.id + ", " + quote(bundle.name) + ", [" + bundle.entryIds.join(", ") + "]);"]);
		}

		for (pack in model.assetPacks)
		{
			for (path in pack.entries)
			{
				var group:Array<String> = [];
				appendConditionOpen(group, pack.condition, 2);
				group.push("\t\tpackedPaths.set(" + quote(path) + ", " + quote(pack.runtimePath) + ");");
				appendConditionClose(group, pack.condition, 2);
				groups.push(group);
			}
		}

		var chunkCount = Math.ceil(groups.length / POPULATE_CHUNK_SIZE);
		for (chunkIndex in 0...chunkCount)
		{
			lines.push("\t\tpopulate" + chunkIndex + "(entries, nodes, bundles, packedPaths);");
		}

		lines.push("");
		lines.push("\t\treturn new AssetCatalog(" + quote(model.packageName) + ", entries, nodes, bundles, packedPaths);");
		lines.push("\t}");
		lines.push("");

		for (chunkIndex in 0...chunkCount)
		{
			lines.push("\tprivate static function populate" + chunkIndex
				+ "(entries:Array<AssetCatalogEntry>, nodes:Array<AssetCatalogNode>, bundles:Array<AssetCatalogBundle>, packedPaths:Map<String, String>):Void");
			lines.push("\t{");
			var start = chunkIndex * POPULATE_CHUNK_SIZE;
			var end = start + POPULATE_CHUNK_SIZE;
			if (end > groups.length) end = groups.length;
			for (groupIndex in start...end)
			{
				for (line in groups[groupIndex]) lines.push(line);
			}
			lines.push("\t}");
			lines.push("");
		}
		lines.push("");
		lines.push("\tprivate static function addEntry(entries:Array<AssetCatalogEntry>, id:Int, logicalPath:String, kind:AssetKind, sourcePath:String, runtimePath:String, manifestPath:String,");
		lines.push("\t\t\tresidentId:Int, cacheHint:AssetCacheHint, textureVariants:Array<PackedTextureVariant>, subTextureName:String, texturePath:String, xmlPath:String, decoderTypeName:String,");
		lines.push("\t\t\tdecoderMethodPath:String, decoderSource:AssetKind):Void");
		lines.push("\t{");
		lines.push("\t\tvar entry = new AssetCatalogEntry();");
		lines.push("\t\tentry.id = id;");
		lines.push("\t\tentry.logicalPath = logicalPath;");
		lines.push("\t\tentry.kind = kind;");
		lines.push("\t\tentry.sourcePath = sourcePath;");
		lines.push("\t\tentry.runtimePath = runtimePath;");
		lines.push("\t\tentry.manifestPath = manifestPath;");
		lines.push("\t\tentry.residentId = residentId;");
		lines.push("\t\tentry.cacheHint = cacheHint;");
		lines.push("\t\tentry.textureVariants = textureVariants;");
		lines.push("\t\tentry.subTextureName = subTextureName;");
		lines.push("\t\tentry.texturePath = texturePath;");
		lines.push("\t\tentry.xmlPath = xmlPath;");
		lines.push("\t\tentry.decoderTypeName = decoderTypeName;");
		lines.push("\t\tentry.decoderMethodPath = decoderMethodPath;");
		lines.push("\t\tentry.decoderSource = decoderSource;");
		lines.push("\t\tentries.push(entry);");
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function setView(entries:Array<AssetCatalogEntry>, frame:gx.math.Rectangle, flipX:Bool, flipY:Bool):Void");
		lines.push("\t{");
		lines.push("\t\tvar entry = entries[entries.length - 1];");
		lines.push("\t\tentry.frame = frame;");
		lines.push("\t\tentry.flipX = flipX;");
		lines.push("\t\tentry.flipY = flipY;");
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function addNode(nodes:Array<AssetCatalogNode>, path:String, name:String, entryId:Int, children:Array<String>):Void");
		lines.push("\t{");
		lines.push("\t\tvar node = new AssetCatalogNode();");
		lines.push("\t\tnode.path = path;");
		lines.push("\t\tnode.name = name;");
		lines.push("\t\tnode.entryId = entryId;");
		lines.push("\t\tnode.children = children;");
		lines.push("\t\tnodes.push(node);");
		lines.push("\t}");
		lines.push("");
		lines.push("\tprivate static function addBundle(bundles:Array<AssetCatalogBundle>, id:Int, name:String, entryIds:Array<Int>):Void");
		lines.push("\t{");
		lines.push("\t\tvar bundle = new AssetCatalogBundle();");
		lines.push("\t\tbundle.id = id;");
		lines.push("\t\tbundle.name = name;");
		lines.push("\t\tbundle.entryIds = entryIds;");
		lines.push("\t\tbundles.push(bundle);");
		lines.push("\t}");
		lines.push("}");
		lines.push("");
		return lines.join("\n");
	}

	private static function appendNodeGetters(lines:Array<String>, node:GeneratedAssetNode, isStatic:Bool):Void
	{
		for (child in node.children)
		{
			var condition = child.entry != null ? child.entry.condition : null;
			appendConditionOpen(lines, condition, 1);
			if (child.children.length > 0)
			{
				var getterType = nodeTypeName(child);
				lines.push("\tpublic " + (isStatic ? "static " : "") + "var " + child.getterName + "(get, never):" + getterType + ";");
				lines.push("\tprivate " + (isStatic ? "static " : "") + "inline function get_" + child.getterName + "():" + getterType);
				lines.push("\t{");
				lines.push("\t\treturn cast " + (child.entry != null ? child.entry.id : 0) + ";");
				lines.push("\t}");
			}
			else
			{
				var getterType = refType(child.entry);
				lines.push("\tpublic " + (isStatic ? "static " : "") + "var " + child.getterName + "(get, never):" + getterType + ";");
				lines.push("\tprivate " + (isStatic ? "static " : "") + "inline function get_" + child.getterName + "():" + getterType);
				lines.push("\t{");
				lines.push("\t\treturn cast " + child.entry.id + ";");
				lines.push("\t}");
			}
			lines.push("");
			appendConditionClose(lines, condition, 1);
		}
	}

	private static function refType(entry:GeneratedAssetEntry):String
	{
		return switch (entry.kind)
		{
			case AssetKind.TEXT: "TextRef";
			case AssetKind.BYTES: "BytesRef";
			case AssetKind.XML: "XmlRef";
			case AssetKind.JSON:
				entry.decoderTypeName != null && entry.decoderTypeName.length > 0 ? "JsonRef<" + entry.decoderTypeName + ">" : "JsonRef<Dynamic>";
			case AssetKind.MANIFEST: "ManifestRef";
			case AssetKind.BITMAP_DATA: "BitmapDataRef";
			case AssetKind.FONT: "FontRef";
			case AssetKind.BITMAP_FONT: "BitmapFontRef";
			case AssetKind.PARTICLE_EFFECT: "ParticleEffectRef";
			case AssetKind.TEXTURE: "TextureRef";
			case AssetKind.SOUND: "SoundRef";
			case AssetKind.ATLAS: "AtlasRef";
			case AssetKind.SUB_TEXTURE: "SubTextureRef";
			default: "AssetRef<Any>";
		};
	}

	private static function buildTextureVariants(variants:Array<GeneratedPackedTextureVariant>):String
	{
		if (variants == null || variants.length == 0) return "[]";
		var parts:Array<String> = [];
		for (variant in variants)
		{
			if (variant == null) continue;
			parts.push("new PackedTextureVariant(" + quote(variant.family) + ", " + quote(variant.path) + ")");
		}
		return "[" + parts.join(", ") + "]";
	}

	private static function nodeTypeName(node:GeneratedAssetNode):String
	{
		var parts = node.path.length > 0 ? node.path.split("/") : [];
		var text = "Assets";
		for (part in parts)
		{
			var getter = AssetPathTools.toGetterName(part);
			text += getter.substr(0, 1).toUpperCase() + getter.substr(1);
		}
		return text + "Access";
	}

	private static function appendConditionOpen(lines:Array<String>, condition:BuildCondition, indent:Int):Void
	{
		var expr = buildConditionExpr(condition);
		if (expr != null) lines.push(indentText(indent) + "#if " + expr);
	}

	private static function appendConditionClose(lines:Array<String>, condition:BuildCondition, indent:Int):Void
	{
		var expr = buildConditionExpr(condition);
		if (expr != null) lines.push(indentText(indent) + "#end");
	}

	private static function buildConditionExpr(condition:BuildCondition):String
	{
		if (condition == null) return null;
		var parts:Array<String> = [];
		for (token in condition.ifTokens)
		{
			parts.push(sanitizeToken(token));
		}
		for (token in condition.unlessTokens)
		{
			parts.push("!" + sanitizeToken(token));
		}
		return parts.length > 0 ? parts.join(" && ") : null;
	}

	private static function sanitizeToken(token:String):String
	{
		return ~/[^A-Za-z0-9_]/g.replace(token, "_");
	}

	private static function quote(value:Dynamic):String
	{
		if (value == null) return "null";
		var text = Std.string(value);
		text = StringTools.replace(text, "\\", "\\\\");
		text = StringTools.replace(text, "\"", "\\\"");
		text = StringTools.replace(text, "\n", "\\n");
		text = StringTools.replace(text, "\r", "\\r");
		text = StringTools.replace(text, "\t", "\\t");
		return "\"" + text + "\"";
	}

	private static function indentText(count:Int):String
	{
		var result = new StringBuf();
		for (_ in 0...count) result.add("\t");
		return result.toString();
	}
}
