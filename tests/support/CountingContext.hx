package support;

import gx._internal.lime.rendering.GLRenderContext;

/** Counts its draws, with room for a number of pictures in each if one is given. */
class CountingContext extends GLRenderContext
{
	public var draws:Int = 0;

	private final slots:Int;

	public function new(slots:Int)
	{
		super();
		this.slots = slots;
	}

	override public function getMaxBatchTextureSlots():Int
	{
		var most = super.getMaxBatchTextureSlots();
		return slots > 0 ? slots : most;
	}

	override public function endOffscreenPass(interop:Bool = false):Void
	{
		draws = getDrawCallCount();
		super.endOffscreenPass(interop);
	}

	override public function endFrame():Void
	{
		draws = getDrawCallCount();
		super.endFrame();
	}
}
