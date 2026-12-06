package faults;

import gx.errors.StateError;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * A picture that is put on a page bit by bit (`beginPixels`) can be taken away before it is all there. Whoever writes it on
 * then writes over what has its place now: it should be refused, or do nothing.
 */
class AtlasFaults extends Test {
	public function testWrittenOnAfterItWasEvicted():Void check(atlas -> atlas.evict("a"));

	public function testWrittenOnAfterThePageWasCleared():Void check(atlas -> atlas.clear());

	function check(goes:DynamicTextureAtlas->Void):Void {
		// There is room for one
		var atlas = new DynamicTextureAtlas(null, new DynamicTextureAtlasOptions(8, 7, 1)), one = PictureFixture.numbered(6, 5), two = PictureFixture.numbered(6, 5, null, 4);
		var begun = atlas.beginPixels("a", 6, 5, one.pixels, false);
		begun.advance(8 * 4);
		goes(atlas);
		atlas.addPixels("b", 6, 5, two.pixels, false);
		try begun.advance(1000) catch (refused:StateError) {}
		var fault = PageAudit.wrong(atlas.getTexture("b"), two, 1);
		Assert.isNull(fault, fault);
		atlas.dispose();
	}
}
