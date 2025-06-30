package gx.assets;

import haxe.io.Bytes;
import gx.audio.ISound;
import gx.display.BitmapData;
import gx.textures.Texture;

@:dox(hide)
interface IAssetBackend
{
	function loadBitmapData(path:String, onComplete:BitmapData->Void, onError:Dynamic->Void):Void;
	function loadBytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void;
	function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void;
	function loadTexture(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void;
	function loadSound(path:String, onComplete:ISound->Void, onError:Dynamic->Void):Void;
}
