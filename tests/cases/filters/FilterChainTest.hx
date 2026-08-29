package cases.filters;

import gx.filters.FilterChain;
import gx.filters.FragmentFilter;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureData;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for FilterChain texture ownership.
 *
 * A filter can return its input unchanged (a zero blur, for one). The chain used to release that texture to the
 * previous filter while it was still the next filter's input, so the next filter could be handed it as its own
 * output and render into its own input. The pass-through filter was later asked to release a texture it never made.
 */
class FilterChainTest extends Test
{
	public function testPassThroughFilterKeepsThePreviousOutputAlive():Void
	{
		var first = new RecordingFilter(false);
		var passThrough = new RecordingFilter(true);
		var last = new RecordingFilter(false);
		var chain = new FilterChain([first, passThrough, last]);

		var output = chain.process(null, null, new Texture(new TextureData(8, 8, null, false)), 8, 8);

		Assert.equals(last.produced, output);
		Assert.equals(first.produced, last.received);
		Assert.isFalse(last.inputWasReleased);
		// The texture `first` made is released once `last` has used it, and only by `first`.
		Assert.equals(1, first.released.length);
		Assert.equals(first.produced, first.released[0]);
		Assert.equals(0, passThrough.released.length);
	}

	public function testChainOfPassThroughFiltersReturnsTheInput():Void
	{
		var input = new Texture(new TextureData(8, 8, null, false));
		var a = new RecordingFilter(true);
		var b = new RecordingFilter(true);

		Assert.equals(input, new FilterChain([a, b]).process(null, null, input, 8, 8));
		Assert.equals(0, a.released.length + b.released.length);
	}
}

private class RecordingFilter extends FragmentFilter
{
	static var all:Array<RecordingFilter> = [];

	public var produced:Texture;
	public var received:Texture;
	public var inputWasReleased:Bool = false;
	public var released:Array<Texture> = [];

	var passThrough:Bool;

	public function new(passThrough:Bool)
	{
		super();
		this.passThrough = passThrough;
		all.push(this);
	}

	public override function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		received = input;
		for (filter in all)
		{
			if (filter.released.indexOf(input) >= 0) inputWasReleased = true;
		}
		if (passThrough) return input;
		produced = new Texture(new TextureData(width, height, null, false));
		return produced;
	}

	public override function releaseCacheTexture(?texture:Texture):Void
	{
		released.push(texture);
	}
}
