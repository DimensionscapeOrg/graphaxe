package cases.assets;

import gx._internal.lime.assets.LimeAssetBackend;
import gx.assets.AssetManager;
import utest.Assert;
import utest.Test;

/**
 * A file read there and then, as native builds read text and bytes. What whoever is handed it throws isn't a file that
 * couldn't be read (see `LoadCallbackErrorTest`). Needs files, so it runs in `LogicTestMain` only.
 */
class FileLoadErrorTest extends Test
{
	#if sys
	static inline final FILE = "haxelib.json";

	public function testTheBackendLetsItPass():Void
	{
		var backend = new LimeAssetBackend(), failed = 0;
		Assert.equals("mine", thrownBy(() -> backend.loadText(FILE, _ -> throw "mine", _ -> failed++)));
		Assert.equals("mine", thrownBy(() -> backend.loadBytes(FILE, _ -> throw "mine", _ -> failed++)));
		Assert.equals(0, failed);
		backend.loadText("no such file", _ -> Assert.fail("there is no such file"), _ -> failed++);
		backend.loadBytes("no such file", _ -> Assert.fail("there is no such file"), _ -> failed++);
		Assert.equals(2, failed);
	}

	public function testTheManagerTellsIt():Void
	{
		var assets = new AssetManager(new LimeAssetBackend()), faults:Array<Dynamic> = [];
		for (load in [
			fail -> assets.loadText("a", FILE, _ -> throw "mine", fail),
			fail -> assets.loadBytes("a", FILE, _ -> throw "mine", fail),
			fail -> assets.loadJson("a", FILE, _ -> throw "mine", fail)
		])
		{
			faults = [];
			load(faults.push);
			Assert.same(["mine"], faults);
			Assert.equals("mine", thrownBy(() -> load(null)));
		}
		assets.dispose();
	}

	/** A load operation with nobody to tell throws too, where the file's load kept the error. */
	public function testALoadOperation():Void
	{
		var assets = new AssetManager(new LimeAssetBackend()), operation = assets.createLoadOperation();
		operation.enqueueText("a", FILE);
		Assert.raises(() -> operation.load(null, () -> throw "completion failed"), gx.errors.AssetError);
		assets.dispose();
	}

	static function thrownBy(call:Void->Void):Dynamic
	{
		try call() catch (error:Dynamic) return error;
		return null;
	}
	#end
}
