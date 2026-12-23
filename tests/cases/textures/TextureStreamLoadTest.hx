package cases.textures;

import gx.assets.AssetManager;
import gx.events.TextureStreamEvent;
import gx.textures.Texture;
import gx.textures.TextureResourceChangeType;
import gx.textures.TextureStream;
import support.ArtBackend;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What `TextureStream.loadTexture` and a stream's listeners are told, and what they can count on after it. */
class TextureStreamLoadTest extends Test
{
	static final PATHS = ["a.png", "a.dds"];

	var assets:AssetManager;
	var faults:Array<Dynamic>;
	var stream:TextureStream;

	function setup():Void
	{
		var files = new ArtBackend();
		files.pictures.set("a.png", PictureFixture.numbered(16, 16));
		files.pictures.set("b.png", PictureFixture.numbered(16, 16));
		files.bytes.set("a.dds", ArtBackend.dds(16, 16));
		assets = new AssetManager(files);
		stream = new TextureStream(assets);
		faults = [];
	}

	function teardown():Void
	{
		stream.dispose();
		assets.dispose();
	}

	/** Their error is not the stream's: the texture stays, and nothing is said to have failed. */
	public function testAListenerThatThrows():Void
	{
		var kinds:Array<Void->Void> = [for (path in PATHS) () -> stream.addPath("a", path)];
		kinds.push(() -> stream.addTexture("a", PictureFixture.numbered(16, 16).texture()));
		for (kind => add in kinds)
		{
			add();
			var failed = 0;
			var listener = (event:TextureStreamEvent) ->
			{
				if (event.changeType == TextureResourceChangeType.LOAD_FAILED) failed++;
				if (event.changeType == TextureResourceChangeType.RESIDENT_CHANGED) throw "mine";
			};
			stream.addEventListener(TextureStreamEvent.CHANGE, listener);
			Assert.equals("mine", thrownBy(() -> stream.request("a")), 'source $kind');
			Assert.equals(0, failed);
			Assert.equals(0, stream.loadingCount);
			Assert.equals(1, stream.residentCount);
			var texture = stream.getTexture("a");
			Assert.isTrue(texture.data != null && !texture.data.disposed, 'source $kind is in use and gone');
			stream.removeEventListener(TextureStreamEvent.CHANGE, listener);
			stream.remove("a");
		}
	}

	/** It is asked for when it is there already as well: a prefetched one isn't let go of while they draw it. */
	public function testEachLoadIsARequest():Void
	{
		stream.addPath("a", "a.png");
		stream.prefetch("a");
		Assert.equals(0, stream.getEntry("a").requestCount);
		for (count in 1...4)
		{
			stream.loadTexture("a", "a.png", null);
			Assert.equals(count, stream.getEntry("a").requestCount);
		}
		stream.release("a");
		stream.release("a");
		Assert.isFalse(stream.evict("a"), "one of them still has it");
		stream.release("a");
		Assert.isTrue(stream.evict("a"));
	}

	public function testWhoeverAskedThrows():Void
	{
		for (path in PATHS)
		{
			// Loaded by the first, there already for the second
			for (_ in 0...2)
			{
				faults = [];
				stream.loadTexture("a", path, _ -> throw "mine", faults.push);
				Assert.same(["mine"], faults);
				Assert.equals("mine", thrownBy(() -> stream.loadTexture("a", path, _ -> throw "mine")));
			}
			Assert.isFalse(stream.getTexture("a").data.disposed);
			stream.remove("a");
		}
	}

	static function thrownBy(call:Void->Void):Dynamic
	{
		try call() catch (error:Dynamic) return error;
		return null;
	}
}
