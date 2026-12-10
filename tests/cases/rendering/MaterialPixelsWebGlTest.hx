package cases.rendering;

import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.rendering.Material;
import gx.rendering.SDFMaterial;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.textures.Texture;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Distance fields and shaders of one's own, over each other and with pictures of several textures, worked out by hand. */
class MaterialPixelsWebGlTest extends Test {
	static inline final SIZE = 32;
	static inline final BACK = 0x405060;
	static final PLACES = [[1, 1], [6, 4], [11, 7], [4, 12], [14, 3], [17, 15]];

	public function testDistanceFields():Void
		for (mode in [SDFMaterial.MODE_BASIC, SDFMaterial.MODE_OUTLINE, SDFMaterial.MODE_GLOW]) check(mode, texture -> {
			var material = new SDFMaterial(0.2, 0.5);
			if (mode == SDFMaterial.MODE_OUTLINE) material.setupOutline(0.25, 0x20C0FF, 0.8);
			if (mode == SDFMaterial.MODE_GLOW) material.setupGlow(0.3, 0xFFC020, 0.9);
			material.texture = texture;
			return material;
		}, (texel, under, material) -> {
			var sdf:SDFMaterial = cast material, value = (texel >> 16 & 255) / 255, inner = step(0.3, 0.7, value), alpha = inner, outer = 0.0;
			if (mode != SDFMaterial.MODE_BASIC) {
				var from = Math.max(sdf.outerThreshold - 0.2, 0), to = sdf.outerThreshold + 0.2;
				var part = step(from, Math.max(0.3, from + 0.0001), value);
				outer = (sdf.outerAlphaEnd + (sdf.outerAlphaStart - sdf.outerAlphaEnd) * part) * Math.max(step(from, to, value) - inner, 0);
				alpha += outer;
			}
			return mix(shift -> inner + (sdf.outerColor >> shift & 255) / 255 * outer, alpha, under);
		});

	public function testAShaderOfOnesOwn():Void check("a shader", texture -> new ShaderMaterial(texture, new TurnedColors()),
		(texel, under, _) -> mix(shift -> (texel >> (16 - shift) & 255) / 255, 1, under));

	/** Pictures of one texture, then of three by turns: each is over what came before it. In a mask they are cut like others. */
	function check(name:String, material:Texture->Material, over:(texel:Int, under:Int, Material) -> Int):Void {
		for (textures in [1, 3]) for (masked in [false, true]) {
			var rig = GlRig.open(4, "webgl2", SIZE);
			if (rig == null) {
				Assert.pass();
				return;
			}
			var arts = [for (index in 0...textures) field(index)], pages = [for (art in arts) art.texture()], scene = new Sprite();
			var hand = new PictureFixture(SIZE, SIZE);
			for (y in 0...SIZE) for (x in 0...SIZE) hand.set(x, y, 0xFF000000 | BACK);
			for (index => place in PLACES) {
				var art = arts[index % textures], seen = PageAudit.argb(art), image = new Image(pages[index % textures]), made = material(pages[index % textures]);
				image.material = made;
				image.x = place[0];
				image.y = place[1];
				scene.addChild(image);
				for (y in 0...art.height) for (x in 0...art.width) {
					var toX = place[0] + x, toY = place[1] + y;
					if (!masked || toX >= 5 && toY >= 3 && toX < 25 && toY < 21) hand.set(toX, toY, over(seen.get(x, y), hand.get(toX, toY), made));
				}
			}
			if (masked) {
				var mask = new Quad(20, 18);
				mask.x = 5;
				mask.y = 3;
				scene.mask = mask;
			}
			var fault = PageAudit.unlike(rig.draw(scene, SIZE, SIZE, BACK), hand, 6);
			Assert.isNull(fault, '$name, $textures textures, masked: $masked: $fault');
			Assert.equals(0, rig.error());
			scene.dispose();
			for (page in pages) page.dispose();
			rig.dispose();
		}
	}

	static function field(seed:Int):PictureFixture {
		var art = new PictureFixture(12, 11);
		for (y in 0...art.height) for (x in 0...art.width)
			art.set(x, y, 0xFF000000 | (x * 21 + seed * 8 << 16) | (y * 20 + 10 << 8) | (seed * 90 + 20));
		return art;
	}

	/** What is there with a color that has its alpha in it over it. */
	static function mix(color:(shift:Int) -> Float, alpha:Float, under:Int):Int {
		var mixed = 0xFF000000;
		for (shift in [0, 8, 16]) mixed |= Math.round(Math.min(color(shift) + (under >> shift & 255) / 255 * (1 - alpha), 1) * 255) << shift;
		return mixed;
	}

	static function step(from:Float, to:Float, value:Float):Float {
		var part = Math.max(0, Math.min(1, (value - from) / (to - from)));
		return part * part * (3 - 2 * part);
	}
}

/** Red for blue. */
private class TurnedColors extends ShaderEffect {
	public function new() super("cases.rendering.MaterialPixelsWebGlTest.turned");

	override public function getFragmentSource():String return "
vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	return vec4(sampledColor.b, sampledColor.g, sampledColor.r, sampledColor.a) * vertexColor;
}";
}
