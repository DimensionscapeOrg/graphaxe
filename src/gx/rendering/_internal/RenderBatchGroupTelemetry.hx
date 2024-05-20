#if telemetry
package gx.rendering._internal;

/**
 * Typed draw-call group snapshot captured during telemetry frames.
 */
@:dox(hide)
class RenderBatchGroupTelemetry
{
	public var drawIndex(default, null):Int;
	public var kind(default, null):String;
	public var batchMode(default, null):String;
	public var blendMode(default, null):String;
	public var quadCount(default, null):Int;
	public var vertexCount(default, null):Int;
	public var indexCount(default, null):Int;
	public var projected(default, null):Bool;
	public var material(default, null):String;
	public var textureSlotCount(default, null):Int;
	public var textureSlotCapacity(default, null):Int;
	public var splitReason(default, null):Null<String>;
	public var textures(default, null):Array<String>;
	public var textureItems(default, null):Array<RenderBatchTextureTelemetry>;
	public var detail(default, null):Null<String>;
	public var sourceCount(default, null):Int;
	public var sourceItems(default, null):Array<RenderBatchSourceTelemetry>;

	public function new(drawIndex:Int, kind:String, batchMode:String, blendMode:String, quadCount:Int, vertexCount:Int, indexCount:Int, projected:Bool,
			material:String, textureSlotCount:Int, textureSlotCapacity:Int, ?splitReason:String, ?textures:Array<String>,
			?textureItems:Array<RenderBatchTextureTelemetry>, ?detail:String, ?sourceItems:Array<RenderBatchSourceTelemetry>)
	{
		this.drawIndex = drawIndex;
		this.kind = kind;
		this.batchMode = batchMode;
		this.blendMode = blendMode;
		this.quadCount = quadCount;
		this.vertexCount = vertexCount;
		this.indexCount = indexCount;
		this.projected = projected;
		this.material = material;
		this.textureSlotCount = textureSlotCount;
		this.textureSlotCapacity = textureSlotCapacity;
		this.splitReason = splitReason;
		this.textures = textures != null ? textures.copy() : [];
		this.textureItems = RenderBatchTextureTelemetry.cloneArray(textureItems);
		this.detail = detail;
		this.sourceItems = RenderBatchSourceTelemetry.cloneArray(sourceItems);
		this.sourceCount = this.sourceItems.length;
	}

	public function clone():RenderBatchGroupTelemetry
	{
		return new RenderBatchGroupTelemetry(drawIndex, kind, batchMode, blendMode, quadCount, vertexCount, indexCount, projected, material, textureSlotCount,
			textureSlotCapacity, splitReason, textures, textureItems, detail, sourceItems);
	}

	public function toDynamic():Dynamic
	{
		return {
			drawIndex: drawIndex,
			kind: kind,
			batchMode: batchMode,
			blendMode: blendMode,
			quadCount: quadCount,
			vertexCount: vertexCount,
			indexCount: indexCount,
			projected: projected,
			material: material,
			textureSlotCount: textureSlotCount,
			textureSlotCapacity: textureSlotCapacity,
			splitReason: splitReason,
			textures: textures != null ? textures.copy() : [],
			textureItems: RenderBatchTextureTelemetry.toDynamicArray(textureItems),
			detail: detail,
			sourceCount: sourceCount,
			sourceItems: RenderBatchSourceTelemetry.toDynamicArray(sourceItems)
		};
	}

	public static function cloneArray(values:Array<RenderBatchGroupTelemetry>):Array<RenderBatchGroupTelemetry>
	{
		if (values == null) return [];
		var result:Array<RenderBatchGroupTelemetry> = [];
		for (value in values)
		{
			if (value != null) result.push(value.clone());
		}
		return result;
	}

	public static function toDynamicArray(values:Array<RenderBatchGroupTelemetry>):Array<Dynamic>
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
#end
