package cases.textures;

import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureUploadQueue;
import utest.Assert;
import utest.Test;

@:access(gx.runtime.GraphaxeRuntime)
class TextureStreamRuntimeDefaultsTest extends Test
{
	function runtime():GraphaxeRuntime return Type.createEmptyInstance(GraphaxeRuntime);
	public function testDefaultsAreConstructionOnlyAndExplicitOptionsWin():Void
	{
		var owner = runtime(), defaults = new TextureStreamOptions(); defaults.pngRowUploads = true;
		defaults.maxResidentBytes = 1234; owner.textureStreamDefaults = defaults;
		var inherited = new TextureStream(null, null, owner);
		var explicit = new TextureStream(null, new TextureStreamOptions(), owner);
		var standalone = new TextureStream();
		Assert.isTrue(inherited.options.pngRowUploads);
		Assert.equals(1234, inherited.options.maxResidentBytes);
		Assert.isFalse(explicit.options.pngRowUploads);
		Assert.isFalse(standalone.options.pngRowUploads);
		defaults.pngRowUploads = false; defaults.defaultTextureOptions.scale = 3;
		Assert.isTrue(inherited.options.pngRowUploads);
		Assert.equals(1., inherited.options.defaultTextureOptions.scale);
		Assert.isNull(owner.textureUploadQueue);
		inherited.dispose(); explicit.dispose(); standalone.dispose();
	}
	public function testQueueFactoryIsOnceOnlyAndFailureCanRetry():Void
	{
		var owner = runtime(), calls = 0;
		Assert.raises(function() owner.initializeTextureUploads(function() return null), gx.errors.ArgumentError);
		Assert.isNull(owner.textureUploadQueue);
		Assert.raises(function() owner.initializeTextureUploads(function() return owner.initializeTextureUploads()), gx.errors.StateError);
		Assert.isNull(owner.textureUploadQueue);
		var queue = owner.initializeTextureUploads(function() { calls++; return new TextureUploadQueue(function() return null); });
		Assert.equals(queue, owner.textureUploads);
		Assert.equals(queue, owner.initializeTextureUploads(function() { calls++; throw "must not replace live queue"; }));
		Assert.equals(1, calls);
		queue.dispose();
	}
	public function testUnavailableAndActiveRuntimeRejectCustomInitialization():Void
	{
		var owner = runtime(), calls = 0;
		owner.explicitRenderDepth = 1;
		Assert.raises(function() owner.initializeTextureUploads(function() { calls++; return null; }), gx.errors.StateError);
		Assert.equals(0, calls); Assert.isNull(owner.textureUploadQueue);
		owner.explicitRenderDepth = 0; owner.faulted = true;
		Assert.raises(function() owner.initializeTextureUploads(), gx.errors.StateError);
		owner.faulted = false; owner.disposed = true;
		Assert.raises(function() owner.initializeTextureUploads(), gx.errors.StateError);
	}
}
