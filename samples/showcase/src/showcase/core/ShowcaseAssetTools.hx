package showcase.core;

import gx.assets.AssetRef;
import gx.assets.PackedTextureVariantFamily;
import gx.audio.ISound;
import gx.display.Image;
import gx.errors.StateError;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;

class ShowcaseAssetTools
{
	public static function describeAssetRef<T>(runtime:GraphaxeRuntime, ref:AssetRef<T>):String
	{
		if (runtime == null || runtime.assets == null || runtime.assets.catalog == null) return "unknown";
		var entry = runtime.assets.catalog.getEntry(ref);
		return entry != null ? entry.logicalPath : "ref#" + ref.id;
	}

	public static function formatBytes(bytes:Float):String
	{
		if (bytes < 0.0) return "unknown";
		if (bytes == 0.0) return "0 B";
		var units = ["B", "KB", "MB", "GB"];
		var value = bytes;
		var unitIndex = 0;
		while (value >= 1024.0 && unitIndex < units.length - 1)
		{
			value /= 1024.0;
			unitIndex++;
		}
		return formatFloat(value, value >= 10.0 || unitIndex == 0 ? 0 : 1) + " " + units[unitIndex];
	}

	public static function formatFloat(value:Float, digits:Int = 1):String
	{
		var factor = Math.pow(10.0, digits);
		var rounded = Math.round(value * factor) / factor;
		var text = Std.string(rounded);
		var dot = text.indexOf(".");
		if (digits <= 0)
		{
			return dot >= 0 ? text.substr(0, dot) : text;
		}
		if (dot < 0)
		{
			return text + "." + StringTools.lpad("", "0", digits);
		}
		var decimals = text.length - dot - 1;
		if (decimals < digits)
		{
			text += StringTools.lpad("", "0", digits - decimals);
		}
		return text;
	}

	public static function resolveRuntimePath<T>(runtime:GraphaxeRuntime, ref:AssetRef<T>):String
	{
		if (runtime == null || runtime.assets == null || runtime.assets.catalog == null) return null;
		var entry = runtime.assets.catalog.getEntry(ref);
		return entry != null ? entry.runtimePath : null;
	}

	private static function describeRefState<T>(runtime:GraphaxeRuntime, ref:AssetRef<T>):String
	{
		if (runtime == null || runtime.assets == null) return "assetManager=null";
		return runtime.assets.__describeRefState(ref);
	}

	public static function requireSound(runtime:GraphaxeRuntime, ref):ISound
	{
		var typedRef:AssetRef<Dynamic> = cast ref;
		if (runtime == null || runtime.assets == null)
		{
			throw new StateError("Sound `" + describeAssetRef(runtime, typedRef) + "` was requested without an active asset manager.");
		}
		var sound:ISound = cast runtime.assets.get(typedRef);
		if (sound == null)
		{
			throw new StateError("Sound `" + describeAssetRef(runtime, typedRef)
				+ "` is not resident in the asset cache. This usually means the required bundle was never prepared, the asset failed to load, or the ref is out of sync. "
				+ describeRefState(runtime, typedRef));
		}
		return sound;
	}

	public static function requireTexture(runtime:GraphaxeRuntime, ref):Texture
	{
		var typedRef:AssetRef<Dynamic> = cast ref;
		if (runtime == null || runtime.assets == null)
		{
			throw new StateError("Texture `" + describeAssetRef(runtime, typedRef) + "` was requested without an active asset manager.");
		}
		var texture:Texture = cast runtime.assets.get(typedRef);
		if (texture == null)
		{
			throw new StateError("Texture `" + describeAssetRef(runtime, typedRef)
				+ "` is not resident in the asset cache. This usually means the required bundle was never prepared, the asset failed to load, or the ref is out of sync. "
				+ describeRefState(runtime, typedRef));
		}
		return texture;
	}

	public static function resolveTextureVariantPath<T>(runtime:GraphaxeRuntime, ref:AssetRef<T>, family:PackedTextureVariantFamily):String
	{
		if (runtime == null || runtime.assets == null || runtime.assets.catalog == null || !ref.isValid()) return null;
		var entry = runtime.assets.catalog.getEntry(ref);
		if (entry == null) return null;
		if (entry.textureVariants != null)
		{
			for (variant in entry.textureVariants)
			{
				if (variant != null && variant.family == family && variant.path != null && variant.path.length > 0)
				{
					return variant.path;
				}
			}
		}
		return entry.runtimePath;
	}

	public static function loadTextureVariant(runtime:GraphaxeRuntime, ref, family:PackedTextureVariantFamily, cacheName:String, onComplete:Texture->Void, ?onError:Dynamic->Void):Void
	{
		var typedRef:AssetRef<Dynamic> = cast ref;
		if (runtime == null || runtime.assets == null)
		{
			(onError != null ? onError : function(_:Dynamic) {})(new StateError("Texture variant load requires an active asset manager."));
			return;
		}

		var resolvedCacheName = cacheName != null && cacheName.length > 0 ? cacheName : describeAssetRef(runtime, typedRef) + "@" + Std.string(family);
		var cached = runtime.assets.getTexture(resolvedCacheName);
		if (cached != null)
		{
			if (onComplete != null) onComplete(cached);
			return;
		}

		var path = resolveTextureVariantPath(runtime, typedRef, family);
		if (path == null || path.length == 0)
		{
			(onError != null ? onError : function(_:Dynamic) {})(new StateError("No texture variant path could be resolved for `" + describeAssetRef(runtime, typedRef) + "`."));
			return;
		}

		runtime.assets.loadTexture(resolvedCacheName, path, onComplete, onError);
	}

	public static function solid(width:Float, height:Float, color:Int, alpha:Float = 1.0, ?runtime:GraphaxeRuntime):Image
	{
		if (runtime != null && runtime.theme != null)
		{
			return runtime.theme.createSolidImage(width, height, color, alpha, runtime);
		}

		var theme = gx.ui.Theme.current;
		if (theme != null)
		{
			return theme.createSolidImage(width, height, color, alpha, runtime);
		}

		var fallback = new Image(Texture.sharedWhitePixel());
		fallback.textureSmoothing = TextureSmoothing.NONE;
		fallback.width = width;
		fallback.height = height;
		fallback.color = color;
		fallback.alpha = alpha;
		fallback.interactive = false;
		return fallback;
	}
}
