package gx.rendering._internal;

/**
 * Typed provenance snapshot for one display-object contribution to a draw-call group.
 */
@:dox(hide)
class RenderBatchSourceTelemetry
{
	public var key(default, null):String;
	public var label(default, null):String;
	public var type(default, null):String;
	public var shortType(default, null):String;
	public var name(default, null):Null<String>;
	public var depth(default, null):Int;
	public var path(default, null):Array<String>;
	public var pathKeys(default, null):Array<String>;
	public var pathTypes(default, null):Array<String>;
	public var pathText(default, null):String;

	public var submissions:Int;
	public var quads:Int;
	public var vertices:Int;
	public var indices:Int;

	public function new(key:String, label:String, type:String, shortType:String, name:Null<String>, depth:Int, path:Array<String>, pathKeys:Array<String>,
			pathTypes:Array<String>, pathText:String, submissions:Int = 0, quads:Int = 0, vertices:Int = 0, indices:Int = 0)
	{
		this.key = key;
		this.label = label;
		this.type = type;
		this.shortType = shortType;
		this.name = name;
		this.depth = depth;
		this.path = path != null ? path.copy() : [];
		this.pathKeys = pathKeys != null ? pathKeys.copy() : [];
		this.pathTypes = pathTypes != null ? pathTypes.copy() : [];
		this.pathText = pathText;
		this.submissions = submissions;
		this.quads = quads;
		this.vertices = vertices;
		this.indices = indices;
	}

	public function clone():RenderBatchSourceTelemetry
	{
		return new RenderBatchSourceTelemetry(key, label, type, shortType, name, depth, path, pathKeys, pathTypes, pathText, submissions, quads, vertices,
			indices);
	}

	public function toDynamic():Dynamic
	{
		return {
			key: key,
			label: label,
			type: type,
			shortType: shortType,
			name: name,
			depth: depth,
			path: path != null ? path.copy() : [],
			pathKeys: pathKeys != null ? pathKeys.copy() : [],
			pathTypes: pathTypes != null ? pathTypes.copy() : [],
			pathText: pathText,
			submissions: submissions,
			quads: quads,
			vertices: vertices,
			indices: indices
		};
	}

	public static function cloneArray(values:Array<RenderBatchSourceTelemetry>):Array<RenderBatchSourceTelemetry>
	{
		if (values == null) return [];
		var result:Array<RenderBatchSourceTelemetry> = [];
		for (value in values)
		{
			if (value != null) result.push(value.clone());
		}
		return result;
	}

	public static function toDynamicArray(values:Array<RenderBatchSourceTelemetry>):Array<Dynamic>
	{
		if (values == null) return [];
		var result:Array<Dynamic> = [];
		for (value in values)
		{
			if (value != null) result.push(value.toDynamic());
		}
		return result;
	}
}
