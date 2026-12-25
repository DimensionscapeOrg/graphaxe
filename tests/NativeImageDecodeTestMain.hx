package;

import gx._internal.lime.assets.LimeAssetBackend;
import gx.assets.AssetManager;
import gx.display.BitmapData;
import gx.errors.AssetError;
import gx.textures.Texture;
import haxe.io.Path;
import lime.app.Application;
import lime.graphics.Image;
import lime.graphics.ImageFileFormat;
import sys.FileSystem;
import sys.io.File;

/**
	On native targets pictures are read and decoded away from the thread that asks for them, and handed to it later, as a
	browser does: the call returns before the picture is there, and the picture is the one in the file. A missing file
	reaches the error callback, and so does what the game's own callback throws, or it comes out of the application's
	update when nobody listens. Built with hxcpp and Lime's native library (test-native-decode.hxml).
**/
class NativeImageDecodeTestMain {
	static var failures = 0;
	static var app:Application;

	public static function main():Void {
		// Lime's workers report back through the application's updates, which this test makes itself.
		app = new Application();
		var folder = Path.join([Sys.getCwd(), "bin", "test", "native-decode-files"]);
		FileSystem.createDirectory(folder);
		var picture = Path.join([folder, "picture.png"]);
		File.saveBytes(picture, made().encode(ImageFileFormat.PNG));
		var backend = new LimeAssetBackend();

		var textures:Array<Texture> = [], errors:Array<Dynamic> = [];
		backend.loadTexture(picture, textures.push, errors.push);
		check(textures.length == 0 && errors.length == 0, "a texture is not decoded on the thread that asks for it");
		pumpUntil(() -> textures.length + errors.length > 0);
		check(errors.length == 0, "a texture loads: " + errors);
		if (textures.length == 1) {
			var t = textures[0], d = t.data;
			check(t.nativeWidth == 3 && t.nativeHeight == 2, 'the texture is 3 by 2, not ${t.nativeWidth} by ${t.nativeHeight}');
			check(d.pixels != null && !d.premultipliedAlpha, "the texture keeps its pixels, in straight alpha");
			if (d.pixels != null) {
				check(rgba(d.pixels, 0) == 0xFF0000FF, "the first pixel is opaque red, not " + StringTools.hex(rgba(d.pixels, 0), 8));
				check(rgba(d.pixels, 5) == 0x00FF0080, "the last pixel is half-transparent green, not " + StringTools.hex(rgba(d.pixels, 5), 8));
			}
		}

		var bitmaps:Array<BitmapData> = [];
		errors = [];
		backend.loadBitmapData(picture, bitmaps.push, errors.push);
		check(bitmaps.length == 0 && errors.length == 0, "bitmap data is not decoded on the thread that asks for it");
		pumpUntil(() -> bitmaps.length + errors.length > 0);
		check(errors.length == 0 && bitmaps.length == 1 && bitmaps[0].width == 3 && bitmaps[0].height == 2, "bitmap data loads: " + errors);

		errors = [];
		var missing = Path.join([folder, "missing.png"]);
		backend.loadTexture(missing, _ -> check(false, "a missing file gives no texture"), errors.push);
		pumpUntil(() -> errors.length > 0);
		check(errors.length == 1 && Std.isOfType(errors[0], AssetError) && Std.string(errors[0]).indexOf("missing.png") >= 0,
			"a missing file is an asset error that names it: " + errors);

		errors = [];
		var assets = new AssetManager(backend);
		assets.loadTexture("told", picture, _ -> throw "the game's own fault", errors.push);
		pumpUntil(() -> errors.length > 0);
		check(errors.length == 1 && Std.string(errors[0]) == "the game's own fault", "what the callback throws reaches the error callback: " + errors);

		var thrown:Dynamic = null;
		assets.loadTexture("untold", picture, _ -> throw "nobody was told");
		pumpUntil(() -> thrown != null, error -> thrown = error);
		check(Std.string(thrown) == "nobody was told", "without one it comes out of the update: " + thrown);
		check(assets.getTexture("untold") != null, "and the texture is there all the same");
		assets.dispose();

		FileSystem.deleteFile(picture);
		Sys.println(failures == 0 ? "native image decoding: all passed" : 'native image decoding: $failures failed');
		Sys.exit(failures == 0 ? 0 : 1);
	}

	/** Three by two: opaque red first, half-transparent green last. **/
	static function made():Image {
		// Lime's colours are RGBA
		var image = new Image(null, 0, 0, 3, 2, 0xFFFFFFFF);
		image.setPixel32(0, 0, 0xFF0000FF);
		image.setPixel32(2, 1, 0x00FF0080);
		return image;
	}

	/** The pixel at `index`, as RGBA. **/
	static function rgba(pixels:haxe.io.Bytes, index:Int):Int
		return (pixels.get(index * 4) << 24) | (pixels.get(index * 4 + 1) << 16) | (pixels.get(index * 4 + 2) << 8) | pixels.get(index * 4 + 3);

	/** Lets the application update, as its loop would, until `done` or five seconds have gone. **/
	static function pumpUntil(done:Void->Bool, ?onThrown:Dynamic->Void):Void {
		var until = Sys.time() + 5;
		while (!done() && Sys.time() < until) {
			if (onThrown == null)
				app.onUpdate.dispatch(16);
			else
				try app.onUpdate.dispatch(16) catch (error:Dynamic) onThrown(error);
			Sys.sleep(0.002);
		}
		check(done(), "it was there within five seconds");
	}

	static function check(ok:Bool, what:String):Void {
		if (ok)
			return;
		failures++;
		Sys.println("FAIL: " + what);
	}
}
