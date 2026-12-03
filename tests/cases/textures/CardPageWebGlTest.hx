package cases.textures;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is drawn onto a texture on the graphics card lies where it was put, counted from the top as everywhere else. */
@:access(lime.graphics.opengl.GL)
class CardPageWebGlTest extends Test {
	#if (js && html5)
	var context:GLRenderContext;
	var runtime:GraphaxeRuntime;
	var previous:Dynamic;
	var previousRuntime:GraphaxeRuntime;

	function setup():Void {
		previous = GL.context;
		previousRuntime = GraphaxeRuntime.current;
		var native:Dynamic = js.Browser.document.createCanvasElement().getContext("webgl2");
		if (native == null) return;
		GL.context = cast native;
		context = new GLRenderContext();
		runtime = new GraphaxeRuntime(new GraphaxeConfig(32, 32), () -> new Sprite(), context);
	}

	function teardown():Void {
		if (runtime != null) runtime.dispose();
		runtime = null;
		context = null;
		@:privateAccess GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
		GL.context = previous;
	}

	public function testATextureDrawnOntoAnother():Void {
		if (!drawable()) return;
		var page = PictureFixture.numbered(16, 8), small = PictureFixture.numbered(5, 3, null, 3), texture = page.texture(), stamp = small.texture();
		runtime.drawTextureToTextureInline(texture, stamp, 4, 1);
		Assert.equals(0, differences(texture, page.paste(small, 4, 1)));
		texture.dispose();
		stamp.dispose();
	}

	/** A page drawn on the card has on it what one put together in memory has, the repeated edges of its pictures too. */
	public function testAPageDrawnOnTheCard():Void {
		if (!drawable()) return;
		for (padding in [0, 1, 2]) {
			var pages = [for (mode in [DynamicTextureAtlasBuildMode.CPU, DynamicTextureAtlasBuildMode.GPU])
				new DynamicTextureAtlas(runtime, new DynamicTextureAtlasOptions(32, 32, padding, 1, mode))];
			var pictures = [for (i => size in [[6, 9], [11, 5], [3, 3], [8, 8]]) PictureFixture.numbered(size[0], size[1], null, i + 1)];
			for (page in pages) for (i => picture in pictures) {
				var texture = picture.texture();
				page.addTexture("picture" + i, texture);
				texture.dispose();
			}
			var made = new PictureFixture(32, 32, pages[0].texture.data.pixels);
			Assert.equals(0, differences(pages[1].texture, made), 'edges of $padding');
			for (i in 0...pictures.length) Assert.isTrue(pages[0].getTexture("picture" + i).region.equals(pages[1].getTexture("picture" + i).region));
			for (page in pages) page.dispose();
		}
	}

	/** What was drawn on a place before doesn't show through a picture that is clear in part, on an emptied page or beside others. */
	public function testAPlaceUsedAgain():Void {
		if (!drawable()) return;
		for (padding in [0, 1]) for (alone in [true, false]) {
			var pages = [for (mode in [DynamicTextureAtlasBuildMode.CPU, DynamicTextureAtlasBuildMode.GPU])
				new DynamicTextureAtlas(runtime, new DynamicTextureAtlasOptions(32, 32, padding, 1, mode))];
			var regions = [for (page in pages) {
				var put = (name:String, picture:PictureFixture) -> {
					var texture = picture.texture();
					page.addTexture(name, texture);
					texture.dispose();
				};
				if (!alone) put("beside it", PictureFixture.numbered(12, 12, null, 5));
				put("before", PictureFixture.numbered(10, 10));
				var before = page.getTexture("before").region.clone();
				page.evict("before");
				put("after", PictureFixture.numbered(10, 10, new Rectangle(3, 3, 4, 4), 2));
				Assert.isTrue(before.equals(page.getTexture("after").region));
				before;
			}];
			Assert.isTrue(regions[0].equals(regions[1]));
			var made = new PictureFixture(32, 32, pages[0].texture.data.pixels);
			Assert.equals(0, differences(pages[1].texture, made), 'edges of $padding, ${alone ? "alone" : "beside another"}');
			for (page in pages) page.dispose();
		}
	}

	function differences(texture:Texture, wanted:PictureFixture):Int {
		var seen = context.captureTextureData(texture.data), wrong = 0;
		for (y in 0...wanted.height) for (x in 0...wanted.width) {
			var color = seen.getPixel32(x, y), swapped = (color & 0xFF00FF00) | ((color & 0xFF) << 16) | ((color >> 16) & 0xFF);
			if (swapped != wanted.get(x, y)) wrong++;
		}
		seen.dispose();
		return wrong;
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}
	#end
}
