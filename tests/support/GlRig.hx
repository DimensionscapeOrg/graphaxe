package support;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;

/** A renderer of its own to draw with, out of sight, and what it was told to do. Null where there is no such thing. */
@:access(lime.graphics.opengl.GL)
@:access(gx.runtime.GraphaxeRuntime)
class GlRig {
	/** Those that are open, the last of them last. **/
	static final OPEN:Array<GlRig> = [];

	public final context:RigContext;
	public final painter:Painter = new Painter();
	/** For what asks a runtime what the device can do, such as `ADVANCED` trees. **/
	public final runtime:GraphaxeRuntime;
	/** Whether what is sent to the card is counted here. Elsewhere those numbers are -1, and 0 in `meter`. **/
	public static inline final COUNTS = #if (js && html5) true #else false #end;

	/** Whether what is on the screen can be read back, for `drawScreen`: not with Vulkan. **/
	public static inline final READS_SCREEN = #if vulkan false #else true #end;
	/** Whether one draw can read several texture arrays. **/
	public static inline final BINDS_ARRAYS_TOGETHER = #if vulkan false #else true #end;

	public final meter:GlMeter;
	#if (js && html5)
	public final native:Dynamic;

	final before:lime.graphics.WebGLRenderContext;
	#end
	final runtimeBefore:GraphaxeRuntime;

	/** `size` is both its width and its height, unless that is given too. `slots`: how many textures a draw may read, or 0 for as many as it can. `api`: `webgl` or `webgl2`, in a browser. **/
	public static function open(slots:Int = 0, api:String = "webgl2", size:Int = 64, ?height:Int):Null<GlRig> {
		if (height == null) height = size;
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = size;
		canvas.height = height;
		var native:Dynamic = canvas.getContext(api);
		return native == null ? null : new GlRig(slots, native, size, height);
		#else
		return support.NativeGl.ready() ? new GlRig(slots, null, size, height) : null;
		#end
	}

	function new(slots:Int, native:Dynamic, size:Int, height:Int) {
		#if (js && html5)
		this.native = native;
		before = GL.context;
		GL.context = cast native;
		#end
		meter = new GlMeter(native);
		context = new RigContext(slots);
		runtimeBefore = GraphaxeRuntime.current;
		runtime = new GraphaxeRuntime(new GraphaxeConfig(size, height), () -> new Sprite(), context);
		OPEN.push(this);
	}

	/** Disposes what a test that threw left open: a window can have one Vulkan renderer at a time, and in a browser the next would draw with it. **/
	public static function closeLeft():Void while (OPEN.length > 0) OPEN[OPEN.length - 1].dispose();

	/** Draws `node` once and gives back what is seen. The counts are of the drawing alone. **/
	public function draw(node:DisplayObject, width:Int, height:Int, background:Int = 0):PictureFixture {
		var root = new Sprite(), target = new RenderTexture(null, width, height, true, true, 1), parent = node.parent;
		if (parent != null) throw "Draw what is in nothing";
		root.addChild(node);
		// The target's own texture isn't what is being counted
		painter.renderToTarget(new Sprite(), context, target.renderTarget, width, height, new Matrix(), 1, background, 1, true);
		meter.reset();
		painter.renderToTarget(root, context, target.renderTarget, width, height, new Matrix(), 1, background, 1, true);
		var counts = this.counts(), capture = context.captureRenderTarget(target.renderTarget), picture = new PictureFixture(width, height);
		for (y in 0...height) for (x in 0...width) picture.set(x, y, capture.getPixel32(x, y));
		capture.dispose();
		root.removeChild(node);
		root.dispose();
		target.dispose();
		last = counts;
		return picture;
	}

	/** Draws `node`, which is on `runtime.stage`, the way the stage is drawn: filters, caches and 3D need one. **/
	public function drawStaged(node:DisplayObject, width:Int, height:Int, background:Int = 0):PictureFixture {
		var target = new RenderTexture(null, width, height, true, true, 1), picture = new PictureFixture(width, height);
		meter.reset();
		staged = runtime.renderToTexture(target, node, null, 1, true, background, 1);
		var capture = context.captureRenderTarget(target.renderTarget);
		for (y in 0...height) for (x in 0...width) picture.set(x, y, capture.getPixel32(x, y));
		capture.dispose();
		target.dispose();
		return picture;
	}

	/** What a person sees: the runtime draws its stage as it does each frame, moved by `host`, and the picture is read from the screen. **/
	public function drawScreen(?host:Matrix):PictureFixture {
		if (!READS_SCREEN) throw "What is on the screen can't be read back with Vulkan.";
		meter.reset();
		staged = runtime.render(host);
		var width = runtime.stage.stageWidth, height = runtime.stage.stageHeight, bytes = new lime.utils.UInt8Array(width * height * 4), picture = new PictureFixture(width, height);
		GL.bindFramebuffer(GL.FRAMEBUFFER, null);
		#if (js && html5)
		native.readPixels(0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, bytes);
		#else
		lime.graphics.opengl.GL.context.readPixels(0, 0, width, height, GL.RGBA, GL.UNSIGNED_BYTE, bytes);
		#end
		for (y in 0...height) for (x in 0...width) {
			var at = ((height - 1 - y) * width + x) * 4;
			picture.set(x, y, 0xFF000000 | (bytes[at] << 16) | (bytes[at + 1] << 8) | bytes[at + 2]);
		}
		return picture;
	}

	/** What was counted in the last `drawStaged` or `drawScreen`. **/
	public var staged(default, null):gx.rendering.RenderStats;

	/** The same with every node in a frame of its own over what is there, so that none can share a draw with another. **/
	public function drawApart(nodes:Array<DisplayObject>, width:Int, height:Int, background:Int = 0):PictureFixture {
		var target = new RenderTexture(null, width, height, true, true, 1), picture = new PictureFixture(width, height);
		painter.renderToTarget(new Sprite(), context, target.renderTarget, width, height, new Matrix(), 1, background, 1, true);
		for (node in nodes) {
			var root = new Sprite();
			root.addChild(node);
			painter.renderToTarget(root, context, target.renderTarget, width, height, new Matrix(), 1, background, 1, false);
			root.removeChild(node);
			root.dispose();
		}
		var capture = context.captureRenderTarget(target.renderTarget);
		for (y in 0...height) for (x in 0...width) picture.set(x, y, capture.getPixel32(x, y));
		capture.dispose();
		target.dispose();
		return picture;
	}

	/** Of the last `draw`. **/
	public var last(default, null):RigCounts;

	function counts():RigCounts return {
		draws: painter.stats.drawCalls,
		quads: painter.stats.quads,
		#if (js && html5)
		glDraws: meter.draws,
		textureBytes: meter.textureBytes,
		textureUploads: meter.textureUploads,
		vertexBytes: meter.bufferBytes
		#else
		glDraws: painter.stats.drawCalls,
		textureBytes: -1,
		textureUploads: painter.stats.textureUploads,
		vertexBytes: -1
		#end
	}

	/**
	 * The graphics card is lost and comes back, as when a phone puts a page away. Everything on it is gone.
	 * `after` is given false where that can't be done here.
	 */
	public function lose(after:Bool->Void):Void {
		#if (js && html5)
		var extension:Dynamic = native.getExtension("WEBGL_lose_context"), canvas:js.html.CanvasElement = native.canvas;
		if (extension == null) {
			after(false);
			return;
		}
		canvas.addEventListener("webglcontextlost", (event:js.html.Event) -> {
			event.preventDefault();
			runtime.suspendContext();
			meter.lost();
			haxe.Timer.delay(() -> extension.restoreContext(), 1);
		}, {once: true});
		canvas.addEventListener("webglcontextrestored", _ -> {
			runtime.restoreContext();
			after(true);
		}, {once: true});
		extension.loseContext();
		#else
		after(false);
		#end
	}

	/** Bytes of texture on the card, or -1 where that isn't counted. **/
	public function textureMemory():Int return COUNTS ? meter.textureMemory : -1;

	/** What the renderer says went wrong since it was last asked, or 0. Vulkan throws at once instead. **/
	public function error():Int return #if vulkan 0 #else GL.getError() #end;

	public function dispose():Void {
		if (!OPEN.remove(this)) return;
		runtime.dispose();
		context.dispose();
		GraphaxeRuntime.__setCurrentRuntime(runtimeBefore);
		#if (js && html5)
		meter.dispose();
		GL.context = before;
		// A page may have only so many at once, and these would wait for the collector
		var lose:Dynamic = native.getExtension("WEBGL_lose_context");
		if (lose != null) lose.loseContext();
		#end
	}
}

typedef RigCounts = {
	/** As the library counts them, and as the browser was told. **/
	var draws:Int;
	var glDraws:Int;
	var quads:Int;
	var textureBytes:Int;
	var textureUploads:Int;
	var vertexBytes:Int;
}

/** The renderer with a number of textures a draw, if one is given. */
class RigContext extends #if vulkan gx._internal.lime.rendering.VulkanRenderContext #else GLRenderContext #end {
	final slots:Int;

	public function new(slots:Int) {
		super(#if vulkan support.NativeGl.window #end);
		this.slots = slots;
	}

	override public function getMaxBatchTextureSlots():Int {
		var most = super.getMaxBatchTextureSlots();
		return slots > 0 && slots < most ? slots : most;
	}
}
