package bench;

import gx.display.TileMapRenderMode;
import gx.textures.TextureBatchMode;
import haxe.io.Bytes;
import lime.graphics.opengl.GL;
import scenes.Scenes;
import scenes.TypicalScene;
import support.GlRig;

/**
 * One checkout's side of a comparison: it draws the scenes on a screen of its own, a frame whenever it is told to.
 * `compare.js` has two of these take turns.
 */
class BenchPlayer {
	static inline final PAGE = 256;

	final width:Int;
	final height:Int;
	var rig:GlRig;
	var scene:TypicalScene;
	var n:Int = 0;

	public function new(width:Int, height:Int) {
		this.width = width;
		this.height = height;
	}

	public function begin(name:String, advanced:Bool):Void {
		rig = GlRig.open(0, "webgl2", width, height);
		if (rig == null) throw "There is nothing to draw with here.";
		var make = [for (one in Scenes.ALL) if (one.name == name) one.make][0];
		scene = make({width: width, height: height, runtime: rig.runtime, mode: advanced ? TextureBatchMode.ADVANCED : TextureBatchMode.STANDARD, page: PAGE, map: TileMapRenderMode.AUTO});
		rig.runtime.stage.addChild(scene.root);
		n = 0;
	}

	/** Counting costs time of its own: after this there are only times. **/
	public function stopCounting():Void rig.meter.dispose();

	/** Draws the next frame and tells how many milliseconds of the CPU it took. What the card still does isn't in it. **/
	public function frame():Float {
		rig.meter.reset();
		var from = now();
		scene.step(n++);
		scene.art.tidy();
		var stats = rig.runtime.render();
		var took = now() - from;
		last = {
			draws: stats.drawCalls, quads: stats.quads, glDraws: rig.meter.draws, vertexBytes: rig.meter.bufferBytes, textureBytes: rig.meter.textureBytes,
			pages: scene.art.tree.pageCount, textureMemory: GlRig.COUNTS ? rig.meter.textureMemory : 0
		};
		// So that the work of one side isn't still under way when the other begins
		GL.finish();
		return took;
	}

	/** What the last frame took of everything else. **/
	public var last(default, null):BenchCounts;

	/** What is on the screen now. **/
	public function picture():Bytes return rig.drawScreen().pixels;

	public function end():Void {
		scene.root.removeFromParent();
		scene.dispose();
		rig.dispose();
	}

	static inline function now():Float return #if js js.Browser.window.performance.now() #else haxe.Timer.stamp() * 1000 #end;
}

typedef BenchCounts = {
	final draws:Int;
	final quads:Int;
	final glDraws:Int;
	final vertexBytes:Int;
	final textureBytes:Int;
	final pages:Int;
	final textureMemory:Int;
}
