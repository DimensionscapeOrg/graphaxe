package gx.utils;

import gx.display.GridMode;
import gx.display.Image;
import gx.math.Rectangle;
import gx.textures.Texture;

/**
 * Convenience helpers for configuring repeated image presentation without exposing
 * `GridMode.Tile(...)` call sites everywhere.
 *
 * These helpers are intentionally thin sugar over `Image.gridMode`; they do not
 * maintain any hidden side state outside the image itself.
 */
class ImageTools
{
	/**
	 * Binds an image to an asynchronously requested texture.
	 *
	 * If the same image receives another async bind before the previous request completes,
	 * stale completions are ignored. The optional `prepare` hook may swap or register the
	 * loaded texture before it is assigned to the image. Nothing comes of a request whose image was
	 * disposed meanwhile: none of the callbacks is called.
	 *
	 * @param image Target image.
	 * @param assetId Logical asset identifier to request.
	 * @param request Function that performs the async request.
	 * @param prepare Optional hook to transform or register the loaded texture.
	 * @param placeholder Optional placeholder texture to assign immediately.
	 * @param onReady Optional callback after the resolved texture is applied.
	 * @param onError Optional callback when the request fails.
	 * @return The same image for chaining.
	 */
	public static function loadAsync(image:Image, assetId:String, request:(String, Texture->Void, Dynamic->Void)->Void, ?prepare:Texture->Texture,
			?placeholder:Texture, ?onReady:Texture->Void, ?onError:Dynamic->Void):Image
	{
		if (image == null) return null;

		if (request == null || assetId == null || assetId.length == 0)
		{
			clearAsync(image, placeholder);
			if (onReady != null) onReady(placeholder);
			return image;
		}

		var token = ++image.asyncRequest;
		if (image.texture != placeholder)
		{
			image.texture = placeholder;
		}

		request(assetId, function(texture:Texture):Void
		{
			if (!isAwaited(image, token)) return;
			var resolved = prepare != null ? prepare(texture) : texture;
			image.texture = resolved;
			if (onReady != null) onReady(resolved);
		}, function(error:Dynamic):Void
		{
			if (!isAwaited(image, token)) return;
			if (onError != null) onError(error);
		});

		return image;
	}

	/**
	 * Invalidates any pending async bind for an image.
	 *
	 * @param image Target image.
	 * @param placeholder Optional replacement texture.
	 * @return The same image for chaining.
	 */
	public static function clearAsync(image:Image, ?placeholder:Texture):Image
	{
		if (image == null) return null;
		image.asyncRequest++;
		if (image.texture != placeholder)
		{
			image.texture = placeholder;
		}
		return image;
	}

	/**
	 * Enables scale-9 geometry with optional tiled center-band repetition.
	 *
	 * @param image Target image.
	 * @param grid Scale-9 rectangle in local image space.
	 * @param repeatCenterX Whether the center column should repeat horizontally.
	 * @param repeatCenterY Whether the center row should repeat vertically.
	 * @return The same image for chaining.
	 */
	public static function setScale9Tiled(image:Image, grid:Rectangle, repeatCenterX:Bool = true, repeatCenterY:Bool = true):Image
	{
		if (image == null) return null;
		image.gridMode = grid != null ? GridMode.Scale9Tiled(grid.clone(), repeatCenterX, repeatCenterY) : GridMode.None;
		return image;
	}

	/**
	 * Enables tiled repeat mode for an image.
	 *
	 * @param image Target image.
	 * @param width Local repeat width.
	 * @param height Local repeat height.
	 * @param offsetX Initial repeat phase x-offset.
	 * @param offsetY Initial repeat phase y-offset.
	 * @return The same image for chaining.
	 */
	public static function setTileRepeat(image:Image, width:Float, height:Float, offsetX:Float = 0.0, offsetY:Float = 0.0):Image
	{
		if (image == null) return null;

		var resolvedWidth = width > 0.0 ? width : resolveDefaultTileWidth(image);
		var resolvedHeight = height > 0.0 ? height : resolveDefaultTileHeight(image);
		image.__setTileGridRaw(
			normalizeOffset(offsetX, resolvedWidth),
			normalizeOffset(offsetY, resolvedHeight),
			resolvedWidth,
			resolvedHeight
		);
		return image;
	}

	/**
	 * Sets the repeat phase for a tiled image while preserving the existing repeat size.
	 *
	 * When the image is not already tiled, this enables tiled mode using the texture's
	 * natural frame dimensions as the repeat size.
	 *
	 * @param image Target image.
	 * @param offsetX Repeat phase x-offset.
	 * @param offsetY Repeat phase y-offset.
	 * @return The same image for chaining.
	 */
	public static function setTileOffset(image:Image, offsetX:Float, offsetY:Float):Image
	{
		if (image == null) return null;

		var repeat = getOrCreateTileRepeat(image);
		image.__setTileGridRaw(
			normalizeOffset(offsetX, repeat.width),
			normalizeOffset(offsetY, repeat.height),
			repeat.width,
			repeat.height
		);
		return image;
	}

	/**
	 * Offsets the repeat phase by a delta.
	 *
	 * @param image Target image.
	 * @param deltaX Repeat phase delta x-offset.
	 * @param deltaY Repeat phase delta y-offset.
	 * @return The same image for chaining.
	 */
	public static function scrollTile(image:Image, deltaX:Float, deltaY:Float):Image
	{
		if (image == null) return null;

		var repeat = getOrCreateTileRepeat(image);
		image.__setTileGridRaw(
			normalizeOffset(repeat.x + deltaX, repeat.width),
			normalizeOffset(repeat.y + deltaY, repeat.height),
			repeat.width,
			repeat.height
		);
		return image;
	}

	/**
	 * Disables tiled repeat mode.
	 *
	 * @param image Target image.
	 * @return The same image for chaining.
	 */
	public static function clearTileRepeat(image:Image):Image
	{
		if (image == null) return null;
		image.gridMode = GridMode.None;
		return image;
	}

	/**
	 * Returns whether tiled repeat mode is active.
	 *
	 * @param image Target image.
	 * @return `true` when the image currently uses `GridMode.Tile`.
	 */
	public static function isTileRepeatEnabled(image:Image):Bool
	{
		return image != null && image.__getTileGridRaw() != null;
	}

	/**
	 * Reads the active repeat rectangle.
	 *
	 * @param image Target image.
	 * @param out Optional rectangle to populate.
	 * @return A populated repeat rectangle, or `null` when tiled mode is disabled.
	 */
	public static function getTileRepeat(image:Image, ?out:Rectangle):Rectangle
	{
		if (image == null) return null;

		var tileGrid = image.__getTileGridRaw();
		if (tileGrid == null) return null;

		var result = out != null ? out : new Rectangle();
		result.copyFrom(tileGrid);
		return result;
	}

	private static function getOrCreateTileRepeat(image:Image):Rectangle
	{
		var existing = image != null ? image.__getTileGridRaw() : null;
		if (existing != null) return existing;

		var width = resolveDefaultTileWidth(image);
		var height = resolveDefaultTileHeight(image);
		image.__setTileGridRaw(0.0, 0.0, width, height);
		return image.__getTileGridRaw();
	}

	private static function resolveDefaultTileWidth(image:Image):Float
	{
		var texture = image != null ? image.texture : null;
		if (texture != null && texture.frameWidth > 0.0) return texture.frameWidth;
		return image != null && image.width > 0.0 ? image.width : 1.0;
	}

	private static function resolveDefaultTileHeight(image:Image):Float
	{
		var texture = image != null ? image.texture : null;
		if (texture != null && texture.frameHeight > 0.0) return texture.frameHeight;
		return image != null && image.height > 0.0 ? image.height : 1.0;
	}

	private static function normalizeOffset(value:Float, tileSize:Float):Float
	{
		if (tileSize <= 0.0) return value;
		var wrapped = value % tileSize;
		if (wrapped < 0.0) wrapped += tileSize;
		return wrapped;
	}

	/** Whether an image still waits for a request: it asked for nothing since, and wasn't disposed. */
	private static function isAwaited(image:Image, token:Int):Bool
	{
		return image.asyncRequest == token && image.material != null;
	}
}
