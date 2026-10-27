package cases.text;

import gx.text.Font;
import gx.text.GlyphCacheManager;
import utest.Assert;
import utest.Test;

@:access(gx.text.Font)
@:access(gx.text.GlyphCacheManager)
class GlyphPrewarmTest extends Test
{
	public function testBrowserPrewarmMatchesBackendRasterKeys():Void
	{
		#if (js && html5)
		var font = new Font();
		font.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Arial", Font.FONT_STYLE_REGULAR, false, "test|prewarm", null);
		var result = support.GlyphPrewarmOracle.run(font);
		font._fontAtlas.dispose();
		Assert.isTrue(result.success, haxe.Json.stringify(result));
		#end
	}

	public function testBrowserCharacterContractAndIgnoredControls():Void
	{
		#if (js && html5)
		var font = new Font();
		var glyphs = GlyphCacheManager._resolvePrewarmGlyphs(font, " \t\nAéA");
		Assert.same([65, 233, 65], [for (glyph in glyphs) (cast glyph:Int)]);
		#end
	}
}
