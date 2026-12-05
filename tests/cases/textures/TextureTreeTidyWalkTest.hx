package cases.textures;

import gx.events.TextureTreeEvent;
import gx.textures.TextureResourceChangeType;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import utest.Assert;

/** The walks of `TextureTreeWalkTest` with a tree that tidies itself between the steps, a little or as much as there is to do. */
class TextureTreeTidyWalkTest extends TextureTreeWalkTest {
	var moved:Int = 0;
	var heard:TextureTree;

	/** Without its rest, which counts real seconds, and as soon as there is any room for it. */
	override function prepare(options:TextureTreeOptions):Void {
		options.tidyRestSeconds = 0;
		options.tidySpareRoom = 0;
	}

	override function between(tree:TextureTree, step:Int):Void {
		if (tree != heard) (heard = tree).addEventListener(TextureTreeEvent.CHANGE, (event:TextureTreeEvent) -> if (event.changeType == TextureResourceChangeType.ENTRY_MOVED) moved++);
		if (step % 3 == 0) tree.tidy(1000, step % 2 == 0 ? 600 : 262144);
	}

	public function testPicturesAreMoved():Void {
		moved = 0;
		walk(new TextureTreeOptions(64, 64, 1), 31, 260);
		Assert.isTrue(moved > 20, 'only $moved pictures were moved');
	}
}
