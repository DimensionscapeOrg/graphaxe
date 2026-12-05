package bench;

/** In a browser: puts a player where the page finds it. **/
class WebBench {
	static function main():Void {
		var window:Dynamic = js.Browser.window;
		if (window.sides == null) window.sides = [];
		window.sides.push((width:Int, height:Int) -> new BenchPlayer(width, height));
	}
}
