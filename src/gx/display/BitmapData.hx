package gx.display;

import haxe.ds.ObjectMap;
import haxe.io.Bytes;
import lime.app.Future;
import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.PixelFormat;
import lime.math.Rectangle as LimeRectangle;
import lime.math.Vector2;
import lime.utils.BytePointer;
import lime.utils.UInt8Array;
import gx.errors.ArgumentError;
import gx.errors.AssetError;
import gx.errors.NotSupportedError;
import gx.errors.StateError;
import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Matrix;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.utils.Color;

/**
 * CPU-backed bitmap pixel buffer used for read-write image manipulation and texture upload.
 */
class BitmapData {
	/** Bitmap height in pixels. */
	public var height(default, null):Int;

	/** Backing Lime image buffer. */
	public var image(default, null):Image;

	/** Whether the backing image stores premultiplied alpha. */
	public var premultipliedAlpha(get, never):Bool;

	/** Full bitmap bounds in pixel coordinates. */
	public var rect(default, null):Rectangle;

	/** Whether the bitmap stores alpha. */
	public var transparent(default, null):Bool;

	/** Bitmap width in pixels. */
	public var width(default, null):Int;

	/**
	 * Creates a bitmap.
	 *
	 * @param width Bitmap width in pixels.
	 * @param height Bitmap height in pixels.
	 * @param transparent Whether the bitmap stores alpha.
	 * @param fillColor Initial fill color in `0xAARRGGBB` form.
	 */
	public function new(width:Int, height:Int, transparent:Bool = true, fillColor:Int = 0xFFFFFFFF) {
		__setImage(createImage(width, height, transparent, false, fillColor));
	}

	/**
	 * Creates a deep copy of the bitmap.
	 *
	 * @return Cloned bitmap data.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function clone():BitmapData {
		return fromImage(requireImage().clone(), false);
	}

	/**
	 * Copies a rectangle of pixels from another bitmap.
	 *
	 * @param sourceBitmapData Source bitmap.
	 * @param sourceRect Source rectangle in pixel coordinates.
	 * @param destPoint Destination top-left point in pixel coordinates.
	 * @param mergeAlpha Whether alpha should be composited instead of overwritten.
	 * @throws StateError If this bitmap or the source bitmap has been disposed.
	 */
	public function copyPixels(sourceBitmapData:BitmapData, sourceRect:Rectangle, destPoint:Point, mergeAlpha:Bool = false):Void {
		var targetImage = requireImage();
		var sourceImage = sourceBitmapData != null ? sourceBitmapData.requireImage() : null;
		targetImage.copyPixels(sourceImage, toLimeRectangle(sourceRect), toLimeVector(destPoint), null, null, mergeAlpha);
	}

	/**
	 * Renders a display object into the bitmap.
	 *
	 * @param source Display object to draw.
	 * @param transform Optional transform applied while drawing.
	 * @param alpha Additional alpha multiplier.
	 * @param clearColor Optional clear color in `0xAARRGGBB` form. When omitted, Graphaxe uses a
	 * transparent clear for transparent bitmaps and opaque black otherwise.
	 * @throws ArgumentError If `source` is null.
	 * @throws StateError If the bitmap is disposed or no live Graphaxe runtime is available.
	 */
	public function draw(source:DisplayObject, ?transform:Matrix, alpha:Float = 1.0, ?clearColor:Int):Void {
		requireImage();
		if (source == null) {
			throw new ArgumentError("BitmapData.draw requires a DisplayObject.");
		}

		var runtime = source.runtime != null ? source.runtime : GraphaxeRuntime.current;
		if (runtime == null) {
			throw new StateError("BitmapData.draw requires a live GraphaxeRuntime.");
		}

		var resolvedClearColor = clearColor != null ? clearColor : (transparent ? 0x00000000 : 0xFF000000);
		var renderTexture = runtime.createRenderTexture(width, height, transparent, false, 1.0);
		var captured:BitmapData = null;
		var caughtError:Dynamic = null;
		var detachedStageBindings = source.runtime == null ? attachDetachedTree(source, runtime.stage) : null;
		try {
			// Use the full offscreen render path here instead of the lightweight inline
			// variant, because BitmapData.draw is often called outside the main render
			// frame and needs a fully initialized render state before readback.
			runtime.renderToTexture(renderTexture, source, transform, alpha, true, resolvedClearColor & 0x00FFFFFF, Color.getAlpha(resolvedClearColor) / 255.0);
			captured = renderTexture.toBitmapData();
		} catch (error:Dynamic) {
			caughtError = error;
		}
		restoreDetachedTree(detachedStageBindings);
		renderTexture.dispose();
		if (caughtError != null)
			throw caughtError;

		if (captured != null) {
			var nextImage = captured.requireImage();
			captured.image = null;
			__setImage(nextImage);
		}
	}

	/** Releases the backing image and resets the bitmap to an empty disposed state. */
	public function dispose():Void {
		image = null;
		width = 0;
		height = 0;
		transparent = true;
		if (rect == null)
			rect = new Rectangle();
		rect.setTo(0.0, 0.0, 0.0, 0.0);
	}

	/**
	 * Fills a rectangle with a solid color.
	 *
	 * @param fillRect Rectangle in pixel coordinates.
	 * @param color Fill color in `0xAARRGGBB` form.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function fillRect(fillRect:Rectangle, color:Int):Void {
		requireImage().fillRect(toLimeRectangle(fillRect), color, PixelFormat.ARGB32);
	}

	/**
	 * Returns an opaque RGB pixel value.
	 *
	 * @param x Pixel x-coordinate.
	 * @param y Pixel y-coordinate.
	 * @return Pixel color in `0xRRGGBB` form.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function getPixel(x:Int, y:Int):Int {
		return requireImage().getPixel32(x, y, PixelFormat.ARGB32) & 0x00FFFFFF;
	}

	/**
	 * Returns a full ARGB pixel value.
	 *
	 * @param x Pixel x-coordinate.
	 * @param y Pixel y-coordinate.
	 * @return Pixel color in `0xAARRGGBB` form.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function getPixel32(x:Int, y:Int):Int {
		return requireImage().getPixel32(x, y, PixelFormat.ARGB32);
	}

	/**
	 * Reads a rectangle of pixels into a byte buffer.
	 *
	 * @param sourceRect Rectangle in pixel coordinates.
	 * @return Pixel bytes in the backing image format.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function getPixels(sourceRect:Rectangle):Bytes {
		return requireImage().getPixels(toLimeRectangle(sourceRect), PixelFormat.RGBA32);
	}

	/**
	 * Writes an opaque RGB pixel value.
	 *
	 * @param x Pixel x-coordinate.
	 * @param y Pixel y-coordinate.
	 * @param color Pixel color in `0xRRGGBB` form.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function setPixel(x:Int, y:Int, color:Int):Void {
		requireImage().setPixel32(x, y, 0xFF000000 | (color & 0x00FFFFFF), PixelFormat.ARGB32);
	}

	/**
	 * Writes a full ARGB pixel value.
	 *
	 * @param x Pixel x-coordinate.
	 * @param y Pixel y-coordinate.
	 * @param color Pixel color in `0xAARRGGBB` form.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function setPixel32(x:Int, y:Int, color:Int):Void {
		requireImage().setPixel32(x, y, color, PixelFormat.ARGB32);
	}

	/**
	 * Writes pixel bytes into a destination rectangle.
	 *
	 * @param destinationRect Rectangle in pixel coordinates.
	 * @param bytes Pixel bytes to write.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function setPixels(destinationRect:Rectangle, bytes:Bytes):Void {
		requireImage().setPixels(toLimeRectangle(destinationRect), BytePointer.fromBytes(bytes), PixelFormat.RGBA32);
	}

	/**
	 * Uploads the bitmap to a Graphaxe texture.
	 *
	 * @param mipMappingOrOptions Mipmap flag or texture-options object accepted by `Texture.fromBitmapData`.
	 * @param optimizeForRenderToTexture Whether the texture should be optimized for render-target use.
	 * @param scale Content scale to associate with the texture.
	 * @return Uploaded texture.
	 */
	public function toTexture(mipMappingOrOptions:Dynamic = false, optimizeForRenderToTexture:Bool = false, scale:Float = 1.0):Texture {
		return Texture.fromBitmapData(this, mipMappingOrOptions, optimizeForRenderToTexture, scale);
	}

	#if openfl
	/**
	 * Converts the bitmap into an OpenFL `BitmapData`.
	 *
	 * @param cloneImage If `true`, clones the backing image before handing it to OpenFL.
	 * @return OpenFL bitmap data.
	 * @throws StateError If the bitmap has been disposed.
	 */
	public function toOpenFLBitmapData(cloneImage:Bool = true):openfl.display.BitmapData {
		var sourceImage = requireImage();
		return openfl.display.BitmapData.fromImage(cloneImage ? sourceImage.clone() : sourceImage, transparent);
	}
	#end

	/**
	 * Creates bitmap data from raw pixel bytes.
	 *
	 * @param width Bitmap width in pixels.
	 * @param height Bitmap height in pixels.
	 * @param bytes Raw pixel bytes.
	 * @param transparent Whether the bitmap stores alpha.
	 * @param premultipliedAlpha Whether the pixel data is premultiplied.
	 * @return New bitmap data instance.
	 */
	public static function fromBytes(width:Int, height:Int, bytes:Bytes, transparent:Bool = true, premultipliedAlpha:Bool = false):BitmapData {
		return fromImage(createImageFromBytes(width, height, cloneBytes(bytes), transparent, premultipliedAlpha), false);
	}

	/**
	 * Loads bitmap data synchronously from a file path.
	 *
	 * @param path File-system path.
	 * @return Loaded bitmap data.
	 * @throws AssetError If the image cannot be loaded.
	 */
	public static function fromFile(path:String):BitmapData {
		var image = Image.fromFile(path);
		if (image == null) {
			throw new AssetError('Failed to load BitmapData from file: $path');
		}

		return fromImage(image, false);
	}

	/**
	 * Creates bitmap data from an existing Lime image.
	 *
	 * @param image Source Lime image.
	 * @param cloneImage If `true`, clones the source image first.
	 * @return New bitmap data instance, or `null` when `image` is `null`.
	 */
	public static function fromImage(image:Image, cloneImage:Bool = true):BitmapData {
		if (image == null)
			return null;
		return createWithImage(cloneImage ? image.clone() : image);
	}

	#if openfl
	/**
	 * Creates bitmap data from an OpenFL `BitmapData`.
	 *
	 * @param bitmapData Source OpenFL bitmap.
	 * @param cloneBitmapData If `true`, clones the underlying image first.
	 * @return New bitmap data instance, or `null` when `bitmapData` is `null`.
	 * @throws NotSupportedError If the OpenFL bitmap does not expose a readable image buffer.
	 */
	public static function fromOpenFLBitmapData(bitmapData:openfl.display.BitmapData, cloneBitmapData:Bool = true):BitmapData {
		if (bitmapData == null)
			return null;
		if (bitmapData.image == null) {
			throw new NotSupportedError("fromOpenFLBitmapData requires a readable OpenFL BitmapData with a live image buffer.");
		}

		var sourceImage = cloneBitmapData ? bitmapData.image.clone() : bitmapData.image;
		return fromImage(sourceImage, false);
	}
	#end

	/**
	 * Captures bitmap data from a texture.
	 *
	 * @param texture Source texture.
	 * @param includeFrame If `true`, expands the result to include the texture frame.
	 * @return Captured bitmap data, or `null` when `texture` is `null`.
	 * @throws NotSupportedError If the texture cannot be read back.
	 */
	public static function fromTexture(texture:Texture, includeFrame:Bool = false):BitmapData {
		if (texture == null)
			return null;

		var data = texture.data;
		if (data == null) {
			throw new NotSupportedError("Texture.toBitmapData requires texture data.");
		}

		var sourceBitmapData:BitmapData;
		if (data.isRenderTarget()) {
			if (data.__context == null || data.renderTarget == null) {
				throw new NotSupportedError("Texture.toBitmapData requires an initialized render target context.");
			}

			sourceBitmapData = data.__context.captureRenderTarget(data.renderTarget);
		} else if (data.__context != null) {
			sourceBitmapData = data.__context.captureTextureData(data);
		} else if (data.pixels != null) {
			sourceBitmapData = fromImage(createImageFromBytes(data.width, data.height, data.pixels, true, data.premultipliedAlpha), false);
		} else if (GraphaxeRuntime.current != null) {
			var scale = texture.scale > 0.0 ? texture.scale : 1.0;
			var drawWidth = includeFrame
				&& texture.frame != null ? roundPixels(texture.frame.width * scale) : roundPixels(texture.trimmedWidth * scale);
			var drawHeight = includeFrame
				&& texture.frame != null ? roundPixels(texture.frame.height * scale) : roundPixels(texture.trimmedHeight * scale);
			sourceBitmapData = fromImage(createImage(drawWidth, drawHeight, true, data.premultipliedAlpha, 0x00000000), false);
			var drawImage = new gx.display.Image(texture);
			drawImage.scaleX = scale;
			drawImage.scaleY = scale;
			if (!includeFrame && texture.frame != null) {
				drawImage.x = roundPixels(-texture.frame.x * scale);
				drawImage.y = roundPixels(-texture.frame.y * scale);
			}
			sourceBitmapData.draw(drawImage);
			return sourceBitmapData;
		} else {
			throw new NotSupportedError("Texture.toBitmapData requires a live texture context, a live runtime fallback, or CPU-backed pixels.");
		}

		var scale = texture.scale > 0.0 ? texture.scale : 1.0;
		var sourceX = roundPixels(texture.region.x * scale);
		var sourceY = roundPixels(texture.region.y * scale);
		var sourceWidth = roundPixels(texture.region.width * scale);
		var sourceHeight = roundPixels(texture.region.height * scale);

		var outputWidth = sourceWidth;
		var outputHeight = sourceHeight;
		var outputX = 0;
		var outputY = 0;

		if (includeFrame && texture.frame != null) {
			outputWidth = roundPixels(texture.frame.width * scale);
			outputHeight = roundPixels(texture.frame.height * scale);
			outputX = roundPixels(-texture.frame.x * scale);
			outputY = roundPixels(-texture.frame.y * scale);
		}

		var bitmapData = fromImage(createImage(outputWidth, outputHeight, true, data.premultipliedAlpha, 0x00000000), false);
		bitmapData.copyPixels(sourceBitmapData, new Rectangle(sourceX, sourceY, sourceWidth, sourceHeight), new Point(outputX, outputY));
		if (texture.flipX || texture.flipY) bitmapData.mirrorRegion(outputX, outputY, sourceWidth, sourceHeight, texture.flipX, texture.flipY);
		bitmapData.image.premultiplied = data.premultipliedAlpha;
		return bitmapData;
	}

	/**
	 * Loads bitmap data asynchronously from a file path.
	 *
	 * @param path File-system path.
	 * @return Future that resolves to loaded bitmap data.
	 */
	public static function loadFromFile(path:String):Future<BitmapData> {
		return Image.loadFromFile(path).then(function(image) {
			return Future.withValue(fromImage(image, false));
		});
	}

	private function get_premultipliedAlpha():Bool {
		return image != null && image.premultiplied;
	}

	private function mirrorRegion(x:Int, y:Int, width:Int, height:Int, flipX:Bool, flipY:Bool):Void {
		if (width <= 0 || height <= 0) return;
		var region = new Rectangle(x, y, width, height);
		var pixels = getPixels(region);
		var mirrored = Bytes.alloc(width * height * 4);
		for (row in 0...height) {
			var from = (flipY ? height - 1 - row : row) * width * 4;
			var to = row * width * 4;
			if (!flipX) mirrored.blit(to, pixels, from, width * 4);
			else for (column in 0...width) mirrored.blit(to + column * 4, pixels, from + (width - 1 - column) * 4, 4);
		}
		setPixels(region, mirrored);
	}

	private function requireImage():Image {
		if (image == null) {
			throw new StateError("BitmapData has been disposed.");
		}

		return image;
	}

	private function __setImage(image:Image):Void {
		this.image = image;
		width = image != null ? image.width : 0;
		height = image != null ? image.height : 0;
		transparent = image != null ? image.transparent : true;
		if (rect == null)
			rect = new Rectangle();
		rect.setTo(0.0, 0.0, width, height);
	}

	private static function cloneBytes(bytes:Bytes):Bytes {
		if (bytes == null)
			return null;
		var copy = Bytes.alloc(bytes.length);
		copy.blit(0, bytes, 0, bytes.length);
		return copy;
	}

	private static function createImage(width:Int, height:Int, transparent:Bool, premultipliedAlpha:Bool, fillColor:Int):Image {
		var image = createImageFromBytes(width, height, Bytes.alloc(width * height * 4), transparent, premultipliedAlpha);
		if (fillColor != 0x00000000) {
			image.fillRect(new LimeRectangle(0, 0, width, height), fillColor, PixelFormat.ARGB32);
		}
		return image;
	}

	private static function createImageFromBytes(width:Int, height:Int, bytes:Bytes, transparent:Bool, premultipliedAlpha:Bool):Image {
		var safeWidth = width > 0 ? width : 1;
		var safeHeight = height > 0 ? height : 1;
		var buffer = new ImageBuffer(UInt8Array.fromBytes(bytes), safeWidth, safeHeight, 32, PixelFormat.RGBA32);
		buffer.transparent = transparent;
		buffer.premultiplied = premultipliedAlpha;

		var image = new Image(buffer, 0, 0, safeWidth, safeHeight);
		image.transparent = transparent;
		image.premultiplied = premultipliedAlpha;
		return image;
	}

	private static function createWithImage(image:Image):BitmapData {
		var bitmapData:BitmapData = Type.createEmptyInstance(BitmapData);
		bitmapData.__setImage(image);
		return bitmapData;
	}

	private static function attachDetachedTree(root:DisplayObject, stage:Stage):Array<DetachedStageBinding> {
		if (root == null || stage == null)
			return null;

		var bindings:Array<DetachedStageBinding> = [];
		var visited:ObjectMap<DisplayObject, Bool> = new ObjectMap();
		attachDetachedTreeRecursive(root, stage, bindings, visited);
		return bindings;
	}

	private static function attachDetachedTreeRecursive(node:DisplayObject, stage:Stage, bindings:Array<DetachedStageBinding>,
			visited:ObjectMap<DisplayObject, Bool>):Void {
		if (node == null || visited.exists(node))
			return;
		visited.set(node, true);

		if (node.stage == null) {
			bindings.push(new DetachedStageBinding(node, null));
			node.__setStage(stage);
		}

		var mask = node.mask;
		if (mask != null) {
			attachDetachedTreeRecursive(mask, stage, bindings, visited);
		}

		var container:DisplayObjectContainer = Std.downcast(node, DisplayObjectContainer);
		if (container == null)
			return;

		for (index in 0...container.numChildren) {
			attachDetachedTreeRecursive(container.getChildAt(index), stage, bindings, visited);
		}
	}

	private static function restoreDetachedTree(bindings:Array<DetachedStageBinding>):Void {
		if (bindings == null || bindings.length == 0)
			return;

		var index = bindings.length - 1;
		while (index >= 0) {
			var binding = bindings[index];
			binding.object.__setStage(binding.previousStage);
			index--;
		}
	}

	private static function roundPixels(value:Float):Int {
		return Std.int(Math.max(0.0, Math.round(value)));
	}

	private static function toLimeRectangle(rectangle:Rectangle):LimeRectangle {
		return new LimeRectangle(rectangle.x, rectangle.y, rectangle.width, rectangle.height);
	}

	private static function toLimeVector(point:Point):Vector2 {
		return new Vector2(point.x, point.y);
	}
}

private class DetachedStageBinding {
	public var object(default, null):DisplayObject;
	public var previousStage(default, null):Stage;

	public function new(object:DisplayObject, previousStage:Stage) {
		this.object = object;
		this.previousStage = previousStage;
	}
}
