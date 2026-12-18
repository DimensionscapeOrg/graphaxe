package cases.utils;

import gx.display.Image;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.utils.ImageTools;
import utest.Assert;
import utest.Test;

/** Pictures that come later than the image they are for. */
class ImageToolsTest extends Test
{
	private var loaded:Map<String, Texture->Void>;
	private var failed:Map<String, Dynamic->Void>;
	private var log:Array<String>;

	public function setup():Void
	{
		loaded = [];
		failed = [];
		log = [];
	}

	private function request(id:String, onLoaded:Texture->Void, onFailed:Dynamic->Void):Void
	{
		loaded[id] = onLoaded;
		failed[id] = onFailed;
	}

	private static function picture(width:Int):Texture return new Texture(new TextureData(width, 8, null, false));

	private function load(image:Image, id:String, ?placeholder:Texture):Void
	{
		ImageTools.loadAsync(image, id, request, function(texture:Texture):Texture
		{
			log.push("prepare " + id);
			return texture;
		}, placeholder, _ -> log.push("ready " + id), error -> log.push(error + " " + id));
	}

	public function testThePictureComesWhenItIsLoaded():Void
	{
		var first = picture(1), waiting = picture(2), second = picture(3), image = new Image(first);
		load(image, "a", waiting);
		Assert.isTrue(image.texture == waiting);
		loaded["a"](second);
		Assert.isTrue(image.texture == second);
		load(image, "b", waiting);
		failed["b"]("lost");
		Assert.isTrue(image.texture == waiting);
		Assert.same(["prepare a", "ready a", "lost b"], log);
	}

	public function testOnlyTheLastRequestCounts():Void
	{
		var waiting = picture(2), wanted = picture(3), image = new Image(waiting);
		load(image, "a", waiting);
		load(image, "b", waiting);
		loaded["b"](wanted);
		loaded["a"](picture(4));
		Assert.isTrue(image.texture == wanted);

		load(image, "c", waiting);
		ImageTools.clearAsync(image, wanted);
		loaded["c"](picture(5));
		failed["c"]("lost");
		Assert.isTrue(image.texture == wanted);
		Assert.same(["prepare b", "ready b"], log);
	}

	public function testNothingComesOfAnImageThatIsGone():Void
	{
		var waiting = picture(2), image = new Image(waiting);
		load(image, "a", waiting);
		load(new Image(waiting), "b", waiting);
		image.dispose();
		loaded["a"](picture(3));
		loaded["b"](picture(3));
		Assert.same(["prepare b", "ready b"], log);

		var other = new Image(waiting);
		load(other, "c", waiting);
		other.dispose();
		failed["c"]("lost");
		Assert.equals(2, log.length);
	}
}
