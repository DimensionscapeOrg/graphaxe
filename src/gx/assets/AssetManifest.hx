package gx.assets;

import haxe.Json;

/**
 * Runtime manifest for a staged asset root that should be discovered dynamically instead of
 * generating one typed ref per file.
 */
class AssetManifest
{
	/** Entries contained within the manifest root. */
	public var entries(default, null):Array<AssetManifestEntry>;
	/** Logical catalog path for the manifest root itself. */
	public var logicalRoot(default, null):String;
	/** Runtime root path for the manifest data set. */
	public var runtimeRoot(default, null):String;
	/** Logical path tree nodes contained in the manifest. */
	public var nodes(default, null):Array<AssetManifestNode>;

	private var entryByPath:Map<String, AssetManifestEntry>;
	private var nodeByPath:Map<String, AssetManifestNode>;

	public function new(logicalRoot:String, runtimeRoot:String, entries:Array<AssetManifestEntry>, nodes:Array<AssetManifestNode>)
	{
		this.logicalRoot = AssetCatalog.normalizePath(logicalRoot);
		this.runtimeRoot = AssetCatalog.normalizePath(runtimeRoot);
		this.entries = entries != null ? entries.copy() : [];
		this.nodes = nodes != null ? nodes.copy() : [];
		entryByPath = new Map();
		nodeByPath = new Map();

		for (entry in this.entries)
		{
			if (entry == null) continue;
			entry.logicalPath = normalizePath(entry.logicalPath);
			entry.runtimePath = AssetCatalog.normalizePath(entry.runtimePath);
			entryByPath.set(entry.logicalPath, entry);
		}

		for (node in this.nodes)
		{
			if (node == null) continue;
			node.path = normalizePath(node.path);
			if (node.entryPath != null) node.entryPath = normalizePath(node.entryPath);
			nodeByPath.set(node.path, node);
		}

		if (!nodeByPath.exists(""))
		{
			var root = new AssetManifestNode();
			root.path = "";
			root.name = "";
			nodeByPath.set("", root);
			this.nodes.unshift(root);
		}
	}

	/** Returns the immediate child nodes below a logical path inside the manifest. */
	public function children(path:String = ""):Array<AssetManifestNode>
	{
		var node = getNode(path);
		if (node == null || node.children == null || node.children.length == 0) return [];

		var results:Array<AssetManifestNode> = [];
		for (childPath in node.children)
		{
			var child = getNode(childPath);
			if (child != null) results.push(child);
		}
		return results;
	}

	/**
	 * Returns entries under a logical path within the manifest.
	 *
	 * @param path Relative logical path inside the manifest root.
	 * @param recursive When `true`, include descendant entries.
	 */
	public function entriesAt(path:String = "", recursive:Bool = false):Array<AssetManifestEntry>
	{
		var node = getNode(path);
		if (node == null) return [];

		var results:Array<AssetManifestEntry> = [];
		var seen:Map<String, Bool> = new Map();
		appendNodeEntries(node, recursive, results, seen);
		return results;
	}

	/** Returns a single manifest entry by relative logical path. */
	public function entry(path:String):AssetManifestEntry
	{
		return entryByPath.get(normalizePath(path));
	}

	/** Returns the runtime path for a relative logical path, or `null` when not present. */
	public function resolve(path:String):String
	{
		var item = entry(path);
		return item != null ? item.runtimePath : null;
	}

	/** Returns a logical node by path. */
	public function getNode(path:String):AssetManifestNode
	{
		return nodeByPath.get(normalizePath(path));
	}

	/** Parses a manifest from JSON text. */
	public static function parse(text:String):AssetManifest
	{
		return fromDynamic(Json.parse(text));
	}

	/** Builds a manifest value object from decoded JSON data. */
	public static function fromDynamic(value:Dynamic):AssetManifest
	{
		var entries:Array<AssetManifestEntry> = [];
		var rawEntries:Array<Dynamic> = value != null ? cast Reflect.field(value, "entries") : null;
		for (rawEntry in (rawEntries != null ? rawEntries : []))
		{
			if (rawEntry == null) continue;
			var entry = new AssetManifestEntry();
			var rawLogicalPath:Dynamic = Reflect.field(rawEntry, "logicalPath");
			var rawRuntimePath:Dynamic = Reflect.field(rawEntry, "runtimePath");
			var rawKind:Dynamic = Reflect.field(rawEntry, "kind");
			entry.logicalPath = rawLogicalPath != null ? Std.string(rawLogicalPath) : "";
			entry.runtimePath = rawRuntimePath != null ? Std.string(rawRuntimePath) : "";
			entry.kind = rawKind != null ? cast Std.string(rawKind) : AssetKind.BYTES;
			entries.push(entry);
		}

		var nodes:Array<AssetManifestNode> = [];
		var rawNodes:Array<Dynamic> = value != null ? cast Reflect.field(value, "nodes") : null;
		for (rawNode in (rawNodes != null ? rawNodes : []))
		{
			if (rawNode == null) continue;
			var node = new AssetManifestNode();
			var rawPath:Dynamic = Reflect.field(rawNode, "path");
			var rawName:Dynamic = Reflect.field(rawNode, "name");
			var rawEntryPath:Dynamic = Reflect.field(rawNode, "entryPath");
			var rawChildren:Array<Dynamic> = cast Reflect.field(rawNode, "children");
			node.path = rawPath != null ? Std.string(rawPath) : "";
			node.name = rawName != null ? Std.string(rawName) : "";
			node.entryPath = rawEntryPath != null ? Std.string(rawEntryPath) : null;
			node.children = [];
			for (rawChild in (rawChildren != null ? rawChildren : []))
			{
				if (rawChild == null) continue;
				node.children.push(Std.string(rawChild));
			}
			nodes.push(node);
		}

		var rawLogicalRoot:Dynamic = value != null ? Reflect.field(value, "logicalRoot") : null;
		var rawRuntimeRoot:Dynamic = value != null ? Reflect.field(value, "runtimeRoot") : null;
		return new AssetManifest(rawLogicalRoot != null ? Std.string(rawLogicalRoot) : "", rawRuntimeRoot != null ? Std.string(rawRuntimeRoot) : "", entries, nodes);
	}

	private function appendNodeEntries(node:AssetManifestNode, recursive:Bool, results:Array<AssetManifestEntry>, seen:Map<String, Bool>):Void
	{
		if (node == null) return;
		appendEntry(node.entryPath, results, seen);
		if (node.children == null || node.children.length == 0) return;

		for (childPath in node.children)
		{
			var child = getNode(childPath);
			if (child == null) continue;
			appendEntry(child.entryPath, results, seen);
			if (recursive) appendNodeEntries(child, true, results, seen);
		}
	}

	private function appendEntry(path:String, results:Array<AssetManifestEntry>, seen:Map<String, Bool>):Void
	{
		var normalized = normalizePath(path);
		if (normalized.length == 0 || seen.exists(normalized)) return;
		var resolved = entryByPath.get(normalized);
		if (resolved == null) return;
		seen.set(normalized, true);
		results.push(resolved);
	}

	private static function normalizePath(path:String):String
	{
		return AssetCatalog.normalizePath(path);
	}
}

/** One discoverable file inside an {@link AssetManifest}. */
class AssetManifestEntry
{
	/** Relative logical path beneath the manifest root. */
	public var logicalPath:String;
	/** Runtime path that can be passed back into `AssetManager` direct loading helpers. */
	public var runtimePath:String;
	/** Best-effort file kind classification. */
	public var kind:AssetKind;

	public function new()
	{
		kind = AssetKind.BYTES;
	}
}

/** Node in the manifest directory tree used for discovery and grouping. */
class AssetManifestNode
{
	/** Immediate child node paths relative to the manifest root. */
	public var children:Array<String>;
	/** Relative entry path for a direct file child at this node, if any. */
	public var entryPath:String;
	/** Display name for this path segment. */
	public var name:String;
	/** Relative path beneath the manifest root. */
	public var path:String;

	public function new()
	{
		children = [];
		name = "";
		path = "";
	}
}
