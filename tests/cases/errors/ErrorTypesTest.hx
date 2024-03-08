package cases.errors;

import gx.errors.ArgumentError;
import gx.errors.AssetError;
import gx.errors.GraphaxeError;
import gx.errors.LookupError;
import gx.errors.NotSupportedError;
import gx.errors.RangeError;
import gx.errors.RenderError;
import gx.errors.StateError;
import haxe.Exception;
import utest.Assert;
import utest.Test;

class ErrorTypesTest extends Test
{
	public function testFromReturnsExistingExceptionOrWrapsPlainValue():Void
	{
		var existing = new Exception("boom");
		var native = { code: 7 };
		var wrapped = GraphaxeError.from(native);

		Assert.isTrue(GraphaxeError.from(existing) == existing);
		Assert.isTrue(Std.isOfType(wrapped, GraphaxeError));
		Assert.equals(Std.string(native), wrapped.message);
		Assert.equals(native, wrapped.native);
	}

	public function testPublicErrorTypesPreserveMessagesAndInheritance():Void
	{
		var previous = new Exception("root");
		var argument = new ArgumentError("bad argument", previous);
		var range = new RangeError("out of range", previous);
		var lookup = new LookupError("missing key", previous);
		var asset = new AssetError("missing asset", previous);
		var unsupported = new NotSupportedError("unsupported");
		var render = new RenderError("render failed", previous);
		var state = new StateError("bad state", previous);

		Assert.equals("bad argument", argument.message);
		Assert.equals(previous, argument.previous);
		Assert.isTrue(Std.isOfType(argument, GraphaxeError));

		Assert.equals("out of range", range.message);
		Assert.equals(previous, range.previous);
		Assert.isTrue(Std.isOfType(range, ArgumentError));
		Assert.isTrue(Std.isOfType(range, GraphaxeError));

		Assert.equals("missing key", lookup.message);
		Assert.equals(previous, lookup.previous);
		Assert.isTrue(Std.isOfType(lookup, GraphaxeError));

		Assert.equals("missing asset", asset.message);
		Assert.equals(previous, asset.previous);
		Assert.isTrue(Std.isOfType(asset, GraphaxeError));

		Assert.equals("unsupported", unsupported.message);
		Assert.isNull(unsupported.previous);
		Assert.isTrue(Std.isOfType(unsupported, GraphaxeError));

		Assert.equals("render failed", render.message);
		Assert.equals(previous, render.previous);
		Assert.isTrue(Std.isOfType(render, GraphaxeError));

		Assert.equals("bad state", state.message);
		Assert.equals(previous, state.previous);
		Assert.isTrue(Std.isOfType(state, GraphaxeError));
	}
}
