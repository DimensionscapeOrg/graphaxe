package support;

import gx.assets.IAssetBackend;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.textures.Texture;
import haxe.io.Bytes;

/** Files a test makes up. One it wasn't given fails to load, and with `later` nothing arrives until `arrive()`. */
class ArtBackend implements IAssetBackend {
	public final pictures = new Map<String, PictureFixture>();
	public final texts = new Map<String, String>();
	public final bytes = new Map<String, Bytes>();
	/** Every texture it has made, to see which are still held. **/
	public final textures:Array<Texture> = [];
	public final bitmaps:Array<BitmapData> = [];
	public var later:Bool = false;

	var waiting:Array<Void->Void> = [];

	public function new() {}

	/** A BC7 file as small as they come. **/
	public static function dds(width:Int, height:Int):Bytes {
		var size = Std.int(width * height), out = Bytes.alloc(148 + size);
		for (at => value in [
			0 => 0x20534444, 4 => 124, 8 => 0x1007, 12 => height, 16 => width, 20 => size, 28 => 1, 76 => 32, 80 => 4, 84 => 0x30315844, 108 => 0x1000, 128 => 98, 132 => 3, 140 => 1
		]) out.setInt32(at, value);
		return out;
	}

	/** Hands over what was asked for since, the last first if `backwards`. **/
	public function arrive(backwards:Bool = false):Void {
		var ready = waiting;
		waiting = [];
		if (backwards) ready.reverse();
		for (give in ready) give();
	}

	public function loadTexture(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void
		give(path, pictures, (picture:PictureFixture) -> {
			var texture = picture.texture();
			textures.push(texture);
			onComplete(texture);
		}, onError);

	public function loadBitmapData(path:String, onComplete:BitmapData->Void, onError:Dynamic->Void):Void
		give(path, pictures, (picture:PictureFixture) -> {
			var texture = picture.texture(), bitmap = texture.toBitmapData();
			texture.dispose();
			bitmaps.push(bitmap);
			onComplete(bitmap);
		}, onError);

	public function loadBytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void give(path, bytes, onComplete, onError);

	public function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void give(path, texts, onComplete, onError);

	public function loadSound(path:String, onComplete:ISound->Void, onError:Dynamic->Void):Void onError("no sounds here");

	function give<T>(path:String, from:Map<String, T>, onComplete:T->Void, onError:Dynamic->Void):Void {
		var answer = () -> if (from.exists(path)) onComplete(from.get(path)) else onError('no file $path');
		if (later) waiting.push(answer) else answer();
	}
}
