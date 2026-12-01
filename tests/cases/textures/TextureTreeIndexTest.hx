package cases.textures;

import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** The numbers a tree gives its entries. */
class TextureTreeIndexTest extends Test {
	/** Entries are numbered without gaps, in the order they came, however many go before anybody asks. */
	public function testEntriesAreNumberedInOrder():Void {
		var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 1)), left = [for (i in 0...200) "p" + i];
		for (i in 0...200) add(tree, left[i], i);
		for (i in 0...180) {
			var id = left[(i * 37) % left.length];
			left.remove(id);
			Assert.isTrue(tree.evict(id));
			if (i % 50 == 0) Assert.equals(left[left.length - 1], tree.getEntryIdAt(left.length - 1));
		}
		Assert.equals(20, tree.textureCount);
		Assert.isTrue(@:privateAccess tree.entryIds.length < 100);
		add(tree, "late", 1);
		left.push("late");
		Assert.equals(20, tree.getEntry("late").index);
		Assert.same(left, tree.getEntryIds());
		Assert.equals(-1, tree.getEntryIndex("p0" == left[0] ? "p1" : "p0"));
		tree.clearManaged();
		Assert.equals(0, tree.textureCount);
		Assert.same([], tree.getEntryIds());
		tree.dispose();
	}

	static function add(tree:TextureTree, id:String, seed:Int):Void {
		var source = PictureFixture.numbered(16, 16, null, seed).texture();
		tree.addTexture(id, source);
		source.dispose();
	}
}
