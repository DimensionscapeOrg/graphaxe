package bench;

import haxe.Json;
import lime.app.Application;
import sys.io.File;
import support.NativeGl;

/** As a program: does what it is told on its input, a line at a time, and answers each with a line. `compare.js` talks to two of them. **/
class NativeBench extends Application {
	var begun = false;

	override public function update(deltaTime:Int):Void {
		if (begun || window == null) return;
		begun = true;
		if (!NativeGl.begin(window)) Sys.exit(2);
		var input = Sys.stdin(), size = input.readLine().split(" "), player = new BenchPlayer(Std.parseInt(size[1]), Std.parseInt(size[2]));
		answer({ready: NativeGl.described()});
		while (true) {
			var words = input.readLine().split(" ");
			switch (words[0]) {
				case "begin": player.begin(words[1], words[2] == "ADVANCED");
				case "frame":
					var took = player.frame();
					answer({ms: took, counts: player.last});
					continue;
				case "picture": File.saveBytes(words.slice(1).join(" "), player.picture());
				case "end": player.end();
				default: Sys.exit(0);
			}
			answer({});
		}
	}

	static function answer(it:Dynamic):Void {
		Sys.println("> " + Json.stringify(it));
		Sys.stdout().flush();
	}
}
