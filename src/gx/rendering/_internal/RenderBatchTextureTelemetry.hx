#if telemetry
package gx.rendering._internal;

/**
 * Typed texture descriptor for one draw-call group.
 */
@:dox(hide)
class RenderBatchTextureTelemetry
{
	public var label(default, null):String;
	public var kind(default, null):String;
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var regionX(default, null):Null<Float>;
	public var regionY(default, null):Null<Float>;
	public var regionWidth(default, null):Null<Float>;
	public var regionHeight(default, null):Null<Float>;
	public var rotated(default, null):Bool;
	public var scale(default, null):Float;
	public var renderTarget(default, null):Bool;
	public var arrayFamilyId(default, null):Null<String>;
	public var layerCount(default, null):Int;

	public function new(label:String, kind:String, width:Int, height:Int, regionX:Null<Float>, regionY:Null<Float>, regionWidth:Null<Float>,
			regionHeight:Null<Float>, rotated:Bool, scale:Float, renderTarget:Bool, ?arrayFamilyId:String, layerCount:Int = 0)
	{
		this.label = label;
		this.kind = kind;
		this.width = width;
		this.height = height;
		this.regionX = regionX;
		this.regionY = regionY;
		this.regionWidth = regionWidth;
		this.regionHeight = regionHeight;
		this.rotated = rotated;
		this.scale = scale;
		this.renderTarget = renderTarget;
		this.arrayFamilyId = arrayFamilyId;
		this.layerCount = layerCount;
	}

	public function clone():RenderBatchTextureTelemetry
	{
		return new RenderBatchTextureTelemetry(label, kind, width, height, regionX, regionY, regionWidth, regionHeight, rotated, scale, renderTarget,
			arrayFamilyId, layerCount);
	}

	public function toDynamic():Dynamic
	{
		return {
			label: label,
			kind: kind,
			width: width,
			height: height,
			regionX: regionX,
			regionY: regionY,
			regionWidth: regionWidth,
			regionHeight: regionHeight,
			rotated: rotated,
			scale: scale,
			renderTarget: renderTarget,
			arrayFamilyId: arrayFamilyId,
			layerCount: layerCount
		};
	}

	public static function cloneArray(values:Array<RenderBatchTextureTelemetry>):Array<RenderBatchTextureTelemetry>
	{
		if (values == null) return [];
		var result:Array<RenderBatchTextureTelemetry> = [];
		for (value in values)
		{
			if (value != null) result.push(value.clone());
		}
		return result;
	}

	public static function toDynamicArray(values:Array<RenderBatchTextureTelemetry>):Array<Dynamic>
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
