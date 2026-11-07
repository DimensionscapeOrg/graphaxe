package cases.filters;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.DropShadowFilter;
import gx.filters.FilterChain;
import gx.filters.FragmentFilter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/**
	Filter shaders see a top-left texture origin: `v_texCoord.y` grows down the content and `texture2D(u_texture,
	v_texCoord)` reads the pixel under the fragment, on the direct path, through a chain and through a multi-pass filter.
	The subject is 32x32: red on top, blue below.
**/
@:access(lime.graphics.opengl.GL)
class FilterOrientationWebGlTest extends Test
{
	static inline var RED = 0xFFFF0000;
	static inline var BLUE = 0xFF0000FF;
	static inline var GREEN = 0xFF00FF00;
	static inline var BLACK = 0xFF000000;
	static inline var BACKGROUND = 0xFF112233;

	public function testTopHalfIsTheTopOfVTexCoord():Void
	{
		forEachApi(function(render) {
			// Green where v_texCoord.y < 0.5: the top half when the origin is top-left
			var pixels = render(new ShaderFilter("gl_FragColor = vec4(0.0, v_texCoord.y < 0.5 ? 1.0 : 0.0, 0.0, 1.0);"));
			Assert.equals(GREEN, pixels.getPixel32(8, 4), "top of the content");
			Assert.equals(BLACK, pixels.getPixel32(8, 28), "bottom of the content");
		});
	}

	public function testSamplingAtVTexCoordIsUpright():Void
	{
		forEachApi(function(render) {
			var pixels = render(new FragmentFilter());
			Assert.equals(RED, pixels.getPixel32(8, 4), "red on top");
			Assert.equals(BLUE, pixels.getPixel32(8, 28), "blue below");
		});
	}

	public function testAnOffsetDownInUvReadsTheContentBelow():Void
	{
		forEachApi(function(render) {
			// Read 8 pixels lower, as a refraction worked out from v_texCoord does
			var pixels = render(new ShaderFilter("gl_FragColor = texture2D(u_texture, v_texCoord + vec2(0.0, 0.25));"));
			Assert.equals(RED, pixels.getPixel32(8, 4), "4 px down reads row 12, red");
			Assert.equals(BLUE, pixels.getPixel32(8, 12), "12 px down reads row 20, blue");
		});
	}

	public function testChainedPassesKeepTheOrigin():Void
	{
		forEachApi(function(render) {
			var probe = new ShaderFilter("gl_FragColor = vec4(0.0, v_texCoord.y < 0.5 ? 1.0 : 0.0, 0.0, 1.0);");
			var pixels = render(new FilterChain([new FragmentFilter(), new FragmentFilter(), probe]));
			Assert.equals(GREEN, pixels.getPixel32(8, 4), "top after two passes");
			Assert.equals(BLACK, pixels.getPixel32(8, 28), "bottom after two passes");
			var upright = render(new FilterChain([new FragmentFilter(), new FragmentFilter()]));
			Assert.equals(RED, upright.getPixel32(8, 4), "content upright after two passes");
			Assert.equals(BLUE, upright.getPixel32(8, 28), "and its bottom");
		});
	}

	public function testDropShadowFallsDown():Void
	{
		forEachApi(function(render) {
			// 90 degrees: straight down, 6 px, opaque black, no blur
			var pixels = render(new DropShadowFilter(6.0, Math.PI / 2, 0x000000, 1.0, 0.0), 8);
			Assert.equals(BLACK, pixels.getPixel32(16, 8 + 32 + 3), "shadow below the content");
			Assert.equals(BACKGROUND, pixels.getPixel32(16, 8 - 3), "nothing above it");
		});
	}

	/** Calls `test` with a renderer for WebGL 1 and 2: it draws the subject at `offset` with a filter and reads the pixels back. */
	static function forEachApi(test:(FragmentFilter->?Int->BitmapData)->Void):Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement();
			canvas.width = 48;
			canvas.height = 48;
			var native:Dynamic = canvas.getContext(api);
			if (native == null)
			{
				Assert.pass();
				continue;
			}
			var previous = GL.context, previousRuntime = GraphaxeRuntime.current;
			GL.context = cast native;
			var context = new GLRenderContext(), root = new Sprite();
			var runtime = new GraphaxeRuntime(new GraphaxeConfig(48, 48), function() return root, context);
			var target = new RenderTexture(null, 48, 48, true, false, 1);
			var images:Array<BitmapData> = [];
			try
			{
				test(function(filter:FragmentFilter, ?offset:Int):BitmapData {
					root.removeChildren();
					var subject = new Sprite();
					var top = new Quad(32, 16, 0xFF0000), bottom = new Quad(32, 16, 0x0000FF);
					bottom.y = 16;
					subject.addChild(top);
					subject.addChild(bottom);
					subject.x = subject.y = offset == null ? 0 : offset;
					subject.filter = filter;
					root.addChild(subject);
					runtime.renderToTexture(target, root, null, 1, true, BACKGROUND & 0xFFFFFF, 1);
					var image = context.captureRenderTarget(target.renderTarget);
					images.push(image);
					return image;
				});
			}
			catch (error:Dynamic)
			{
				Assert.fail('$api: $error');
			}
			for (image in images) image.dispose();
			target.dispose();
			runtime.dispose();
			@:privateAccess GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
			GL.context = previous;
		}
		#else
		Assert.pass();
		#end
	}
}

/** A filter whose fragment shader ends with `body`. */
private class ShaderFilter extends FragmentFilter
{
	var body:String;

	public function new(body:String)
	{
		super();
		this.body = body;
	}

	override public function getProgramKey():String
	{
		return "ShaderFilter:" + body;
	}

	override public function getFragmentShaderSource():String
	{
		return "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
void main() {
	" + body + "
}";
	}
}
