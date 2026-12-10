package cases.rendering;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.BackdropBlurFilter;
import gx.filters.BloomFilter;
import gx.filters.ColorGradeFilter;
import gx.filters.FilterTextureInput;
import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import gx.filters.FragmentFilter;
import gx.textures.Texture;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What filters make of a picture, worked out by hand: those of the library that others don't cover, and one with a shader of its own. */
class FilterPixelsWebGlTest extends Test {
	static inline final SIZE = 48;

	public function testAShaderOfOnesOwn():Void {
		each((rig, scene, api) -> {
			var other = new BitmapData(4, 4, true, 0);
			for (y in 0...4) for (x in 0...4) other.setPixel32(x, y, 0xFF000000 | (x * 60 << 16) | (y * 60 << 8) | 40);
			var texture = Texture.fromBitmapData(other), quad = new Quad(32, 32, 0x406080);
			quad.x = 8;
			quad.y = 4;
			quad.filter = new OwnFilter(texture);
			scene.addChild(quad);
			compare(rig, scene, api, (x, y) -> {
				var inX = x - 8, inY = y - 4;
				if (inX < 0 || inY < 0 || inX >= 32 || inY >= 32) return 0xFF000000;
				// Its place, half of what the other picture has there, and what was drawn
				var tileX = inX >> 3, tileY = inY >> 3;
				return color((inX + 0.5) / 32 * 0.5 * 255 + tileX * 60 * 0.5, (inY + 0.5) / 32 * 0.5 * 255 + tileY * 60 * 0.5, 0x80 * 0.75 + 40 * 0.25);
			});
			texture.dispose();
		});
	}

	public function testATableOfColors():Void {
		each((rig, scene, api) -> {
			var size = 4, strip = new BitmapData(size * size, size, true, 0);
			// Red and green change places, and blue is turned around
			for (y in 0...size) for (x in 0...size * size) {
				strip.setPixel32(x, y, 0xFF000000 | (y * 85 << 16) | (x % size * 85 << 8) | (255 - Std.int(x / size) * 85));
			}
			var table = Texture.fromBitmapData(strip);
			twoColors(scene);
			scene.filter = new ColorGradeFilter(table, size, 1);
			compare(rig, scene, api, (x, y) -> y < 20 ? 0xFF40FFDF : 0xFF402000);
			table.dispose();
		});
	}

	/** With nothing blurred what is bright gets half of itself on top. */
	public function testTheGlowOfWhatIsBright():Void {
		each((rig, scene, api) -> {
			twoColors(scene);
			var dark = new Quad(16, 16, 0x203040);
			dark.x = 4;
			dark.y = 4;
			scene.addChild(dark);
			scene.filter = new BloomFilter(0.5, 0.1, 0.5, 0, 1);
			compare(rig, scene, api, (x, y) -> x >= 4 && x < 20 && y >= 4 && y < 20 ? 0xFF203040 : y < 20 ? 0xFFFF6030 : 0xFF3060FF);
		});
	}

	/** The right part of what is behind is seen through it, the right way up, with its color and saturation. */
	public function testFrostedGlass():Void {
		each((rig, scene, api) -> {
			twoColors(scene);
			var glass = new Sprite(), filter = new BackdropBlurFilter(0, 0x00FF00, 0.25, 0.5);
			filter.resolution = 1;
			glass.addChild(new Quad(24, 30, 0xFFFFFF)).alpha = 0;
			glass.x = 6;
			glass.y = 10;
			glass.backdropFilter = filter;
			scene.addChild(glass);
			compare(rig, scene, api, (x, y) -> {
				var behind = y < 20 ? 0xFF4020 : 0x2040FF;
				if (x < 6 || y < 10 || x >= 30 || y >= 40) return 0xFF000000 | behind;
				var red = behind >> 16 & 255, green = behind >> 8 & 255, blue = behind & 255, grey = red * 0.2126 + green * 0.7152 + blue * 0.0722;
				return color((grey + red) / 2 * 0.75, (grey + green) / 2 * 0.75 + 255 * 0.25, (grey + blue) / 2 * 0.75);
			});
		});
	}

	static function twoColors(scene:Sprite):Void {
		scene.addChild(new Quad(SIZE, 20, 0xFF4020));
		scene.addChild(new Quad(SIZE, 28, 0x2040FF)).y = 20;
	}

	static function color(red:Float, green:Float, blue:Float):Int return 0xFF000000 | (Math.round(red) << 16) | (Math.round(green) << 8) | Math.round(blue);

	static function each(test:(GlRig, Sprite, String) -> Void):Void {
		for (api in ["webgl2", "webgl"]) {
			var rig = GlRig.open(0, api, SIZE);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			var scene = new Sprite();
			rig.runtime.stage.addChild(scene);
			test(rig, scene, api);
			Assert.equals(0, rig.error());
			scene.dispose();
			rig.dispose();
		}
	}

	static function compare(rig:GlRig, scene:Sprite, api:String, should:(Int, Int) -> Int):Void {
		var wanted = new PictureFixture(SIZE, SIZE);
		for (y in 0...SIZE) for (x in 0...SIZE) wanted.set(x, y, should(x, y));
		// Again, when all there is to it has been made
		for (round in 0...2) {
			var wrong = PageAudit.unlike(rig.drawStaged(scene, SIZE, SIZE, 0xFF000000), wanted, 3);
			Assert.isNull(wrong, '$api, round $round: $wrong');
		}
	}
}

/** Reads two pictures through a function of its own, with names that are more than names to others than OpenGL ES 2. */
private class OwnFilter extends FragmentFilter {
	final other:Texture;

	public function new(other:Texture) {
		super();
		this.other = other;
	}

	override public function getProgramKey():String return "FilterPixelsWebGlTest.OwnFilter";

	override public function getUniforms():Array<FilterUniform> return [
		new FilterUniform("u_share", FilterUniformType.FLOAT1, [0.5]), new FilterUniform("u_blue", FilterUniformType.FLOAT2, [0.75, 0.25]),
		new FilterUniform("u_place", FilterUniformType.FLOAT4, [0.5, 0, 0, 0.5])
	];

	override public function getTextureInputs():Array<FilterTextureInput> return [new FilterTextureInput("u_other", other, "u_otherPma")];

	override public function getFragmentShaderSource():String {
		return "
#ifdef GL_ES
precision highp float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_texturePma;
uniform sampler2D u_other;
uniform float u_otherPma;
uniform float u_share; // of the other
uniform vec2 u_blue;
uniform vec4 u_place;

vec4 read(sampler2D sampler, vec2 at, float pma) {
	vec4 sample = texture2D(sampler, at);
	sample.rgb = mix(sample.rgb * sample.a, sample.rgb, pma);
	return sample;
}

void main() {
	vec4 drawn = read(u_texture, v_texCoord, u_texturePma);
	vec4 other = read(u_other, (floor(v_texCoord * 4.0) + 0.5) / 4.0, u_otherPma);
	vec2 place = vec2(dot(v_texCoord, u_place.xy), dot(v_texCoord, u_place.zw));
	gl_FragColor = vec4(place + other.rg * u_share, dot(vec2(drawn.b, other.b), u_blue), 1.0) * v_color;
}";
	}
}
