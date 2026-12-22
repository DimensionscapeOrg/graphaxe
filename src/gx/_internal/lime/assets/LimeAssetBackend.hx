package gx._internal.lime.assets;

import haxe.io.Bytes;
import haxe.io.Path;
import lime.graphics.Image;
import lime.utils.AssetType;
import lime.utils.Assets;
import lime.net.HTTPRequest;
import gx.assets.IAssetBackend;
import gx.assets.IAssetByteSource;
import gx.assets.IAssetByteSourceBackend;
import gx.assets.BytesAssetSource;
import gx.assets._internal.FileAssetSource;
import gx.audio.ISound;
import gx.audio.Sound;
import gx.display.BitmapData;
import gx.errors.AssetError;
import gx.textures.Texture;

/**
 * Loads assets through Lime.
 *
 * Images are loaded past Lime's own cache. It would keep each one it ever loaded, at about three times its size in pixels,
 * whatever the asset manager evicted: more and more as a player crosses a large world. What is kept is the asset manager's
 * to say.
 */
class LimeAssetBackend implements IAssetBackend implements IAssetByteSourceBackend
{
	public function new() {}

	public function openByteSource(path:String, onComplete:IAssetByteSource->Void, onError:Dynamic->Void):Void
	{
		#if sys
		var source:IAssetByteSource;
		try
		{
			var resolved = resolveFilePath(path, AssetType.BINARY);
			requireResolvedFilePath(path, resolved);
			// A packaged file has no descriptor to seek on: it is read whole.
			source = PackagedFiles.isPackaged(resolved) ? new BytesAssetSource(PackagedFiles.getBytes(resolved)) : new FileAssetSource(resolved);
		}
		catch (error:Dynamic) { onError(error); return; }
		onComplete(source);
		#else
		// Bundled/browser sources keep the established whole-byte path until a range provider exists.
		loadBytes(path, function(bytes) onComplete(new BytesAssetSource(bytes)), onError);
		#end
	}

	public function loadBitmapData(path:String, onComplete:BitmapData->Void, onError:Dynamic->Void):Void
	{
		#if sys
		decodeImage(path, function(image, _) return BitmapData.fromImage(image, false), onComplete, onError);
		return;
		#end

		if (isLimeAsset(path, AssetType.IMAGE))
		{
			Assets.loadImage(path, false).onComplete(function(image)
			{
				var data = image != null ? BitmapData.fromImage(image, false) : null;
				if (data != null) onComplete(data);
				else onError(new AssetError("Could not load bitmap data `" + path + "` from Lime assets."));
			}).onError(onError);
			return;
		}

		BitmapData.loadFromFile(path).onComplete(onComplete).onError(onError);
	}

	public function loadBytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void
	{
		#if sys
		var bytes:Bytes;
		try
		{
			bytes = PackagedFiles.getBytes(resolveFilePath(path, AssetType.BINARY));
		}
		catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		// Outside of it: what this throws is not the file's failure to load
		onComplete(bytes);
		#else
		if (isLimeAsset(path, AssetType.BINARY))
		{
			Assets.loadBytes(path).onComplete(onComplete).onError(onError);
			return;
		}

		new HTTPRequest<Bytes>().load(path).onComplete(onComplete).onError(onError);
		#end
	}

	public function loadText(path:String, onComplete:String->Void, onError:Dynamic->Void):Void
	{
		#if sys
		var text:String;
		try
		{
			text = PackagedFiles.getContent(resolveFilePath(path, AssetType.TEXT));
		}
		catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		onComplete(text);
		#else
		if (isLimeAsset(path, AssetType.TEXT))
		{
			Assets.loadText(path).onComplete(onComplete).onError(onError);
			return;
		}

		new HTTPRequest<String>().load(path).onComplete(onComplete).onError(onError);
		#end
	}

	public function loadTexture(path:String, onComplete:Texture->Void, onError:Dynamic->Void):Void
	{
		#if sys
		decodeImage(path, function(image, resolvedPath)
		{
			var data = BitmapData.fromImage(image, false);
			var texture = Texture.fromBitmapData(data);
			data.dispose();
			if (texture == null) throw new AssetError("Could not upload texture `" + path + "` from `" + resolvedPath + "`.");
			return texture;
		}, onComplete, onError);
		return;
		#end

		if (isLimeAsset(path, AssetType.IMAGE))
		{
			Assets.loadImage(path, false).onComplete(function(image)
			{
				var texture:Texture;
				try
				{
					var bitmapData = image != null ? BitmapData.fromImage(image, false) : null;
					texture = bitmapData != null ? Texture.fromBitmapData(bitmapData) : null;
					if (texture == null) throw new AssetError("Could not load texture `" + path + "` from Lime assets.");
				}
				catch (error:Dynamic)
				{
					onError(error);
					return;
				}
				onComplete(texture);
			}).onError(onError);
			return;
		}

		Texture.loadFromFile(path).onComplete(onComplete).onError(onError);
	}

	public function loadSound(path:String, onComplete:ISound->Void, onError:Dynamic->Void):Void
	{
		Sound.load(path, function(clip)
		{
			if (clip != null) onComplete(cast clip);
			else onError(new AssetError("Could not load sound `" + path + "`."));
		}, onError);
	}

	private static inline function isLimeAsset(path:String, type:AssetType):Bool
	{
		return path != null && path.length > 0 && Assets.exists(path, type);
	}

	#if sys
	/**
	 * Reads and decodes a picture away from the main thread, as a browser does: Lime reads the file on its file worker and
	 * decodes it on its decode pool, and `make` is called on the main thread with the picture and the file it came from.
	 * Decoded on the main thread, a frame stopped for every picture it asked for: a seamless world asks for over a
	 * hundred in a frame as its first chunks arrive. What `make` throws, and a file that is missing or isn't a picture,
	 * reach `onError`. What `onComplete` throws passes.
	 */
	private static function decodeImage<T>(path:String, make:(Image, String) -> T, onComplete:T->Void, onError:Dynamic->Void):Void
	{
		var resolvedPath:String;
		try
		{
			resolvedPath = resolveFilePath(path, AssetType.IMAGE);
		}
		catch (error:Dynamic)
		{
			onError(error);
			return;
		}
		// Lime's read says when the file is missing, on its worker: it is not looked for here first
		Image.loadFromFile(resolvedPath).onComplete(function(image)
		{
			var made:T;
			try
			{
				if (image == null) throw new AssetError("Could not decode `" + path + "` from `" + resolvedPath + "`.");
				made = make(image, resolvedPath);
			}
			catch (error:Dynamic)
			{
				onError(error);
				return;
			}
			onComplete(made);
		}).onError(function(error:Dynamic)
		{
			// Lime's HTTPRequest is a bare class when documentation is built, without the type its errors come in
			#if doc_gen
			var why:Dynamic = error;
			#else
			var why:Dynamic = Std.isOfType(error, lime.net.HTTPRequest._HTTPRequestErrorResponse) ? (cast error : lime.net.HTTPRequest._HTTPRequestErrorResponse<Dynamic>).error : error;
			#end
			var said = why == null ? "" : Std.string(why);
			onError(new AssetError("Could not load `" + path + "` from `" + resolvedPath + "`" + (said == "" ? ": it isn't a picture." : ": " + said)));
		});
	}

	private static function requireResolvedFilePath(path:String, resolvedPath:String):Void
	{
		// A packaged file is not read twice to be sure of it: its read says when it is missing.
		if (PackagedFiles.isPackaged(resolvedPath)) return;
		if (resolvedPath == null || resolvedPath.length == 0 || !sys.FileSystem.exists(resolvedPath))
		{
			throw new AssetError("Resolved asset path does not exist for `" + path + "`: `" + resolvedPath + "`.");
		}
	}

	private static function resolveFilePath(path:String, type:AssetType):String
	{
		if (path == null || path.length == 0) return path;

		var assetPath = isLimeAsset(path, type) ? Assets.getPath(path) : null;
		if (assetPath != null && assetPath.length > 0) return assetPath;
		if (Path.isAbsolute(path) || sys.FileSystem.exists(path)) return path;

		var programDirectory = Path.directory(Sys.programPath());
		var candidate = Path.join([programDirectory, path]);
		return sys.FileSystem.exists(candidate) ? candidate : path;
	}
	#end
}
