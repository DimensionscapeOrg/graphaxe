package gx.assets._internal;

import gx.audio.ISound;
import gx.display.BitmapData;
import gx.errors.AssetError;
import gx.textures.Texture;
import haxe.io.Bytes;
import haxe.io.Path;
import lime.graphics.Image;

/**
 * Mounted archives share one byte source per pack. Entry slices have independent
 * ranges and lifetimes. Reads run on the owning thread, so a file cursor is safe
 * to reuse across slices.
 */
@:dox(hide)
class PackedAssetBackend implements IAssetBackend implements IAssetByteSourceBackend
{
	private final base:IAssetBackend;
	private final paths:Map<String, String>;
	private final mounted:Map<String, MountedAssetPack> = new Map();
	private var disposed = false;

	public function new(base:IAssetBackend, paths:Map<String, String>)
	{
		this.base = base;
		this.paths = paths;
	}

	public function dispose():Void
	{
		if (disposed) return;
		disposed = true;
		for (pack in mounted) pack.retire();
		mounted.clear();
	}

	public function openByteSource(path:String, onComplete:IAssetByteSource->Void, onError:Dynamic->Void):Void
	{
		var packPath = packFor(path);
		if (packPath == null)
		{
			if (Std.isOfType(base, IAssetByteSourceBackend))
				(cast base:IAssetByteSourceBackend).openByteSource(path, onComplete, onError);
			else
				base.loadBytes(path, function(bytes) onComplete(new BytesAssetSource(bytes)), onError);
			return;
		}
		path = normalizePath(path);

		var pack = mounted.get(packPath);
		if (pack != null)
		{
			openEntry(pack, path, onComplete, onError);
			return;
		}
		if (disposed || !Std.isOfType(base, IAssetByteSourceBackend))
		{
			onError(new AssetError("A live seekable asset backend is required for `" + packPath + "`."));
			return;
		}
		(cast base:IAssetByteSourceBackend).openByteSource(packPath, function(source)
		{
			if (disposed)
			{
				source.close();
				onError(new AssetError("Asset pack backend closed while opening `" + packPath + "`."));
				return;
			}
			var ready = mounted.get(packPath);
			if (ready != null)
			{
				source.close();
			}
			else
			{
				try
				{
					if (!source.streaming) throw new AssetError("Expected a streaming byte source for `" + packPath + "`.");
					ready = new MountedAssetPack(source);
					mounted.set(packPath, ready);
				}
				catch (error:Dynamic)
				{
					source.close();
					onError(error);
					return;
				}
			}
			openEntry(ready, path, onComplete, onError);
		}, onError);
	}

	public function loadBytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void
	{
		if (packFor(path) == null)
		{
			base.loadBytes(path, onComplete, onError);
			return;
		}
		openByteSource(path, function(source)
		{
			var bytes:Bytes;
			try
			{
				bytes = Bytes.alloc(source.length);
				source.readAt(0, bytes, 0, bytes.length);
			}
			catch (error:Dynamic)
			{
				source.close();
				onError(error);
				return;
			}
			source.close();
			onComplete(bytes);
		}, onError);
	}

	public function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void
	{
		if (packFor(path) == null) base.loadText(path, onComplete, onError);
		else loadBytes(path, function(bytes) onComplete(bytes.toString()), onError);
	}

	public function loadBitmapData(path:String, onComplete:BitmapData->Void, onError:Dynamic->Void):Void
	{
		if (packFor(path) == null)
		{
			base.loadBitmapData(path, onComplete, onError);
			return;
		}
		loadBytes(path, function(bytes)
		{
			var bitmap:BitmapData;
			try
			{
				var image = Image.fromBytes(bytes);
				if (image == null) throw new AssetError("Could not decode packed image `" + path + "`.");
				bitmap = BitmapData.fromImage(image, false);
			}
			catch (error:Dynamic) { onError(error); return; }
			onComplete(bitmap);
		}, onError);
	}

	public function loadTexture(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		if (packFor(path) == null)
		{
			base.loadTexture(path, onComplete, onError);
			return;
		}
		loadBitmapData(path, function(bitmap)
		{
			var texture:Texture;
			try texture = Texture.fromBitmapData(bitmap) catch (error:Dynamic)
			{
				bitmap.dispose();
				onError(error);
				return;
			}
			bitmap.dispose();
			onComplete(texture);
		}, onError);
	}

	public function loadSound(path:String, onComplete:ISound->Void, onError:Dynamic->Void):Void
	{
		base.loadSound(path, onComplete, onError);
	}

	private function packFor(path:String):String
	{
		return path != null ? paths.get(normalizePath(path)) : null;
	}

	private static function normalizePath(path:String):String
	{
		return Path.normalize(StringTools.replace(path, "\\", "/"));
	}

	private static function openEntry(pack:MountedAssetPack, path:String, onComplete:IAssetByteSource->Void, onError:Dynamic->Void):Void
	{
		var entry:IAssetByteSource;
		try entry = pack.open(path) catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		onComplete(entry);
	}
}

private class MountedAssetPack
{
	private final source:IAssetByteSource;
	private final index:AssetPackIndex;
	private var active = 0;
	private var retired = false;

	public function new(source:IAssetByteSource)
	{
		this.source = source;
		index = new AssetPackIndex(source);
	}

	public function open(path:String):IAssetByteSource
	{
		var entry = index.open(source, path, release);
		active++;
		return entry;
	}

	public function retire():Void
	{
		retired = true;
		if (active == 0) source.close();
	}

	private function release():Void
	{
		active--;
		if (retired && active == 0) source.close();
	}
}
