package cases.assets;

import gx.errors.AssetError;
import gx.assets.AssetManager;
import gx.assets.IAssetBackend;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.textures.Texture;
import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

class AssetLoadOperationTest extends Test
{
	public function testCompletionCallbackErrorReachesOnError():Void
	{
		var operation = new AssetManager(new TextBackend()).createLoadOperation();
		operation.enqueueText("a", "a.txt");
		var reported:Dynamic = null;
		operation.load(null, function() throw "completion failed", function(error) reported = error);
		Assert.isTrue(Std.isOfType(reported, AssetError));
		Assert.isTrue((reported : AssetError).message.indexOf("completion callback failed") >= 0);
	}

	public function testCompletionCallbackErrorIsThrownWithoutOnError():Void
	{
		var operation = new AssetManager(new TextBackend()).createLoadOperation();
		operation.enqueueText("a", "a.txt");
		Assert.raises(function() operation.load(null, function() throw "completion failed"), AssetError);
	}

	public function testErrorThrownByOnErrorIsNotSwallowed():Void
	{
		var operation = new AssetManager(new TextBackend()).createLoadOperation();
		operation.enqueueText("a", "a.txt");
		var reports = 0;
		Assert.raises(function() operation.load(null, function() throw "completion failed", function(error) {
			reports++;
			throw error;
		}), AssetError);
		Assert.equals(1, reports);
	}
}

private class TextBackend implements IAssetBackend
{
	public function new() {}
	public function loadText(path:String, complete:String->Void, error:Dynamic->Void):Void complete("text");
	public function loadBytes(path:String, complete:Bytes->Void, error:Dynamic->Void):Void error("unexpected bytes load");
	public function loadBitmapData(path:String, complete:BitmapData->Void, error:Dynamic->Void):Void error("unexpected bitmap load");
	public function loadTexture(path:String, complete:Texture->Void, error:Dynamic->Void):Void error("unexpected texture load");
	public function loadSound(path:String, complete:ISound->Void, error:Dynamic->Void):Void error("unexpected sound load");
}
