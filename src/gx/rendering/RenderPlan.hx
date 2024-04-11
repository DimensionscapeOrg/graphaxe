package gx.rendering;

import gx.runtime.Viewport;

/**
 * Reusable backend-neutral frame plan. The shared renderer can fill this with
 * draw/pass descriptions while each backend keeps submission concrete.
 */
@:dox(hide)
class RenderPlan
{
	public var batches(default, null):Array<RenderBatchPlan>;
	public var frameLabel:String;
	public var viewport(default, null):Viewport;

	public function new()
	{
		batches = [];
		viewport = new Viewport();
		frameLabel = "";
	}

	public inline function begin(viewport:Viewport, ?label:String):Void
	{
		this.viewport.copyFrom(viewport);
		frameLabel = label != null ? label : "";
		batches.resize(0);
	}

	public inline function add(batch:RenderBatchPlan):Void
	{
		if (batch != null) batches.push(batch);
	}

	public inline function reset():Void
	{
		batches.resize(0);
		frameLabel = "";
		viewport.copyFrom(null);
	}
}
