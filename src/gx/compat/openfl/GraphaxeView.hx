package gx.compat.openfl;

import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.events.MouseEvent;
import openfl.events.RenderEvent;
import openfl.events.TouchEvent;
#if lime
import lime.graphics.opengl.GL;
#end
import gx.GraphaxeConfig;
import gx.display.DisplayObject;
import gx.errors.GraphaxeError;
import gx.events.MouseWheelDeltaMode;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.TouchPhase;
import gx.events.UncaughtErrorPhase;
import gx._internal.MainLoopDriver;
import gx._internal.lime.MainLoopBridge;
import gx._internal.lime.assets.LimeAssetBackend;
import gx._internal.lime.rendering.GLRenderDevice;
import gx.math.Matrix;
import gx.ui.Mouse;
import gx.utils.TimeTools;

/**
 * OpenFL host view that embeds a Graphaxe runtime inside an OpenFL display list.
 */
class GraphaxeView extends Sprite
{
	/** Clips rendering to the view bounds when possible. */
	public var clipToBounds:Bool = true;
	/** Returns `true` while automatic enter-frame updates are enabled. */
	public var playing(default, null):Bool = true;
	/** Runtime owned by this view. */
	public var runtime(default, null):gx.runtime.GraphaxeRuntime;

	private var config:GraphaxeConfig;
	private var device:GLRenderDevice;
	private var updateClockInitialized:Bool = false;
	private var lastUpdateTimestamp:Float = 0.0;
	private var activeMouseButton:Int = 0;
	private var mainLoopDriver:MainLoopDriver;
	private var mouseIsDown:Bool = false;
	/**
		Pointer input arrived since the cursor was last shown. The mouse handlers only queue the pointer, so the cursor
		is resolved once the runtime has handled it, when the frame advances, not in the handler, where the display
		list still reflects the previous event (a click showed the arrow over a text field until the next move).
	**/
	private var cursorStale:Bool = false;
	private var graphaxeRoot:DisplayObject;
	#if lime
	/** The window whose graphics context this draws with. Off the stage it is still heard: the textures are lost with it then too. */
	private var hostWindow:lime.ui.Window;
	#end

	/**
	 * Creates a new OpenFL host view.
	 *
	 * @param rootFactory Factory that creates the Graphaxe root display object.
	 * @param config Optional explicit runtime configuration.
	 */
	public function new(rootFactory:Void->DisplayObject, ?config:GraphaxeConfig)
	{
		super();
		graphaxeRoot = rootFactory();
		this.config = config != null ? config : resolveConfig(graphaxeRoot);

		device = new GLRenderDevice();
		runtime = new gx.runtime.GraphaxeRuntime(this.config, function() return graphaxeRoot, cast device.context, new LimeAssetBackend());
		runtime.__setMainLoopSettingsApplier(applyMainLoopSettings);
		mainLoopDriver = new MainLoopDriver();

		graphics.beginFill(0x000000, 0.0);
		graphics.drawRect(0, 0, this.config.stageWidth, this.config.stageHeight);
		graphics.endFill();

		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
		addEventListener(RenderEvent.RENDER_OPENGL, onRenderOpenGL);
		addEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
		addEventListener(MouseEvent.MIDDLE_MOUSE_DOWN, onMiddleMouseDown);
		addEventListener(MouseEvent.RIGHT_MOUSE_DOWN, onRightMouseDown);
		addEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
		addEventListener(MouseEvent.MOUSE_UP, onMouseUp);
		addEventListener(MouseEvent.MIDDLE_MOUSE_UP, onMiddleMouseUp);
		addEventListener(MouseEvent.RIGHT_MOUSE_UP, onRightMouseUp);
		addEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheel);
		addEventListener(TouchEvent.TOUCH_BEGIN, onTouchBegin);
		addEventListener(TouchEvent.TOUCH_MOVE, onTouchMove);
		addEventListener(TouchEvent.TOUCH_END, onTouchEnd);
	}

	/** Disposes the embedded runtime, render device, and host listeners. */
	public function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		removeEventListener(RenderEvent.RENDER_OPENGL, onRenderOpenGL);
		removeEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
		removeEventListener(MouseEvent.MIDDLE_MOUSE_DOWN, onMiddleMouseDown);
		removeEventListener(MouseEvent.RIGHT_MOUSE_DOWN, onRightMouseDown);
		removeEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
		removeEventListener(MouseEvent.MOUSE_UP, onMouseUp);
		removeEventListener(MouseEvent.MIDDLE_MOUSE_UP, onMiddleMouseUp);
		removeEventListener(MouseEvent.RIGHT_MOUSE_UP, onRightMouseUp);
		removeEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheel);
		removeEventListener(TouchEvent.TOUCH_BEGIN, onTouchBegin);
		removeEventListener(TouchEvent.TOUCH_MOVE, onTouchMove);
		removeEventListener(TouchEvent.TOUCH_END, onTouchEnd);

		if (stage != null)
		{
			stage.removeEventListener(Event.RESIZE, onStageResize);
			stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
			stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
			stage.removeEventListener(Event.MOUSE_LEAVE, onMouseLeave);
			stage.removeEventListener(Event.DEACTIVATE, onDeactivate);
		}
		#if lime
		setHostWindow(null);
		#end

		if (runtime != null)
		{
			runtime.dispose();
			runtime = null;
		}

		if (device != null)
		{
			device.dispose();
			device = null;
		}

		config = null;
		graphaxeRoot = null;
	}

	private function onAddedToStage(event:Event):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			#if lime
			setHostWindow(stage.window);
			#end
			resetUpdateClock();
			updateViewport();
			stage.addEventListener(Event.RESIZE, onStageResize);
			stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
			stage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);
			stage.addEventListener(Event.MOUSE_LEAVE, onMouseLeave);
			stage.addEventListener(Event.DEACTIVATE, onDeactivate);
			applyMainLoopSettings();
			stage.invalidate();
			invalidate();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.STARTUP, error);
		}
	}

	private function onRemovedFromStage(event:Event):Void
	{
		if (runtime != null && runtime.faulted) return;
		if (stage != null)
		{
			stage.removeEventListener(Event.RESIZE, onStageResize);
			stage.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
			stage.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
			stage.removeEventListener(Event.MOUSE_LEAVE, onMouseLeave);
			stage.removeEventListener(Event.DEACTIVATE, onDeactivate);
		}

		if (runtime != null)
		{
			runtime.cancelPointers();
		}
		if (mainLoopDriver != null) mainLoopDriver.reset();
		resetUpdateClock();
	}

	#if lime
	private function setHostWindow(value:lime.ui.Window):Void
	{
		if (hostWindow == value) return;
		if (hostWindow != null)
		{
			hostWindow.onRenderContextLost.remove(onRenderContextLost);
			hostWindow.onRenderContextRestored.remove(onRenderContextRestored);
		}
		hostWindow = value;
		if (hostWindow != null)
		{
			hostWindow.onRenderContextLost.add(onRenderContextLost);
			hostWindow.onRenderContextRestored.add(onRenderContextRestored);
		}
	}

	private function onRenderContextLost():Void
	{
		if (runtime == null) return;
		try
		{
			runtime.suspendContext();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.CONTEXT_LOSS, error);
		}
	}

	private function onRenderContextRestored(context:lime.graphics.RenderContext):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.restoreContext();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.CONTEXT_RESTORE, error);
		}
	}
	#end

	private function onEnterFrame(event:Event):Void
	{
		if (!playing || runtime == null || runtime.faulted) return;
		try
		{
			if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
			mainLoopDriver.advanceFromHostUpdate(runtime, consumeUpdateDeltaSeconds());
			if (cursorStale) refreshCursor();

			invalidate();
			if (stage != null)
			{
				stage.invalidate();
			}
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.UPDATE, error);
		}
	}

	private function onStageResize(event:Event):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			updateViewport();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.RESIZE, error);
		}
	}

	private function onRenderOpenGL(event:RenderEvent):Void
	{
		if (!playing || runtime == null || runtime.faulted) return;
		try
		{
			updateViewport();
			runtime.primeGraphicsCapabilities();
			if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
			mainLoopDriver.advanceFromPresentationTick(runtime);
			if (cursorStale) refreshCursor();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.RENDER, error);
			return;
		}
		#if lime
		var scissorState = applyClipRect();
		#end
		#if (js && html5 && lime)
		var state = captureGLState();
		#end
		var renderError:Dynamic = null;
		try
		{
			renderNow(fromOpenFLMatrix(event.objectMatrix), false);
		}
		catch (error:Dynamic)
		{
			renderError = error;
		}
		#if (js && html5 && lime)
		restoreGLState(state);
		#elseif lime
		restoreClipRect(scissorState);
		#end
		if (renderError != null)
		{
			handleUncaughtError(UncaughtErrorPhase.RENDER, renderError);
		}
	}

	private function onMouseDown(event:MouseEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		mouseIsDown = true;
		activeMouseButton = 0;
		try
		{
			runtime.enqueuePointer(0, PointerPhase.BEGAN, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, activeMouseButton, event.shiftKey, event.ctrlKey, event.altKey,
				event.commandKey);
			cursorStale = true;
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onMiddleMouseDown(event:MouseEvent):Void
	{
		handleMouseButtonDown(event, 1);
	}

	private function onRightMouseDown(event:MouseEvent):Void
	{
		handleMouseButtonDown(event, 2);
	}

	private function onMouseMove(event:MouseEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.enqueuePointer(0, mouseIsDown ? PointerPhase.MOVED : PointerPhase.HOVER, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0,
				mouseIsDown ? activeMouseButton : 0,
				event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
			cursorStale = true;
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onMouseUp(event:MouseEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		mouseIsDown = false;
		try
		{
			runtime.enqueuePointer(0, PointerPhase.ENDED, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, 0, event.shiftKey, event.ctrlKey,
				event.altKey, event.commandKey);
			activeMouseButton = 0;
			runtime.enqueuePointer(0, PointerPhase.HOVER, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, 0, event.shiftKey, event.ctrlKey,
				event.altKey, event.commandKey);
			cursorStale = true;
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onMiddleMouseUp(event:MouseEvent):Void
	{
		handleMouseButtonUp(event, 1);
	}

	private function onRightMouseUp(event:MouseEvent):Void
	{
		handleMouseButtonUp(event, 2);
	}

	private function onMouseWheel(event:MouseEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.handleMouseWheel(0.0, event.delta, MouseWheelDeltaMode.LINE, event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onTouchBegin(event:TouchEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.touchProcessor.enqueue(event.touchPointID, TouchPhase.BEGAN, event.localX, event.localY, resolvePressure(event.pressure), resolveTouchSize(event.sizeX),
				resolveTouchSize(event.sizeY), event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onTouchMove(event:TouchEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.touchProcessor.enqueue(event.touchPointID, TouchPhase.MOVED, event.localX, event.localY, resolvePressure(event.pressure), resolveTouchSize(event.sizeX),
				resolveTouchSize(event.sizeY), event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onTouchEnd(event:TouchEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.touchProcessor.enqueue(event.touchPointID, TouchPhase.ENDED, event.localX, event.localY, resolvePressure(event.pressure), resolveTouchSize(event.sizeX),
				resolveTouchSize(event.sizeY), event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onKeyDown(event:KeyboardEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.handleKey(event.keyCode, true, event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onKeyUp(event:KeyboardEvent):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.handleKey(event.keyCode, false, event.shiftKey, event.ctrlKey, event.altKey, event.commandKey);
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onMouseLeave(event:Event):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			runtime.enqueueMouseLeftStage();
			resetCursor();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function onDeactivate(event:Event):Void
	{
		mouseIsDown = false;
		activeMouseButton = 0;
		if (runtime != null && !runtime.faulted)
		{
			runtime.cancelPointers();
			runtime.clearMouseState();
		}
		if (mainLoopDriver != null) mainLoopDriver.reset();
		resetUpdateClock();
		resetCursor();
	}

	private function handleMouseButtonDown(event:MouseEvent, button:Int):Void
	{
		if (runtime == null || runtime.faulted) return;
		mouseIsDown = true;
		activeMouseButton = button;
		try
		{
			runtime.enqueuePointer(0, PointerPhase.BEGAN, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, button, event.shiftKey, event.ctrlKey, event.altKey,
				event.commandKey);
			cursorStale = true;
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private function handleMouseButtonUp(event:MouseEvent, button:Int):Void
	{
		if (runtime == null || runtime.faulted) return;
		mouseIsDown = false;
		try
		{
			runtime.enqueuePointer(0, PointerPhase.ENDED, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, button, event.shiftKey, event.ctrlKey, event.altKey,
				event.commandKey);
			activeMouseButton = 0;
			runtime.enqueuePointer(0, PointerPhase.HOVER, event.localX, event.localY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, 0, event.shiftKey, event.ctrlKey,
				event.altKey, event.commandKey);
			cursorStale = true;
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.INPUT, error);
		}
	}

	private inline function refreshCursor():Void
	{
		cursorStale = false;
		#if lime
		if (stage != null && stage.window != null && runtime != null)
		{
			Mouse.show(Mouse.resolveWindowCursor(runtime), stage.window);
		}
		#end
	}

	private inline function resetCursor():Void
	{
		#if lime
		if (stage != null && stage.window != null) Mouse.show(Mouse.resolveWindowCursor(null), stage.window);
		#end
	}

	private inline function resetUpdateClock():Void
	{
		updateClockInitialized = false;
		lastUpdateTimestamp = 0.0;
	}

	private inline function consumeUpdateDeltaSeconds():Float
	{
		var now = TimeTools.nowSeconds();
		if (!updateClockInitialized)
		{
			updateClockInitialized = true;
			lastUpdateTimestamp = now;
			return 0.0;
		}

		var delta = now - lastUpdateTimestamp;
		lastUpdateTimestamp = now;
		return delta > 0.0 ? delta : 0.0;
	}

	private function updateViewport():Void
	{
		if (stage == null) return;
		var bufferWidth = Std.int(stage.window.width * stage.window.scale);
		var bufferHeight = Std.int(stage.window.height * stage.window.scale);
		runtime.resize(bufferWidth, bufferHeight, stage.window.scale);
	}

	/** Starts automatic enter-frame advancement and rendering. */
	public function start():Void
	{
		playing = true;
		resetUpdateClock();
		if (mainLoopDriver != null) mainLoopDriver.reset();
		invalidate();
		if (stage != null) stage.invalidate();
	}

	/** Stops automatic enter-frame advancement and rendering. */
	public function stop():Void
	{
		playing = false;
	}

	/**
	 * Advances the embedded runtime manually.
	 *
	 * @param deltaSeconds Seconds to advance.
	 */
	public function advanceTime(deltaSeconds:Float):Void
	{
		if (runtime != null && !runtime.faulted)
		{
			runtime.advanceTime(deltaSeconds);
		}
	}

	/**
	 * Renders the embedded runtime immediately.
	 *
	 * @param hostTransform Optional transform from the OpenFL host.
	 * @param clear Set to `true` to clear the active target before rendering.
	 */
	public function renderNow(?hostTransform:Matrix, clear:Bool = false):Void
	{
		if (runtime == null || runtime.faulted) return;
		runtime.render(hostTransform, clear);
	}

	private function handleUncaughtError(phase:UncaughtErrorPhase, error:Dynamic):Void
	{
		if (runtime != null)
		{
			runtime.handleUncaughtError(phase, error);
			return;
		}

		throw GraphaxeError.from(error);
	}

	private function resolveConfig(root:DisplayObject):GraphaxeConfig
	{
		var stageWidth = Math.ceil(root.getLocalBoundsWidth());
		var stageHeight = Math.ceil(root.getLocalBoundsHeight());
		var antialiasing = 0;
		if (stageWidth <= 0) stageWidth = 320;
		if (stageHeight <= 0) stageHeight = 480;
		if (stage != null && stage.window != null && stage.window.context != null && stage.window.context.attributes != null && stage.window.context.attributes.antialiasing != null)
		{
			antialiasing = stage.window.context.attributes.antialiasing;
		}
		return new GraphaxeConfig(stageWidth, stageHeight, 0x101820, 1.0, 1.0, true, antialiasing);
	}

	private function applyMainLoopSettings():Void
	{
		var settings = runtime != null ? runtime.mainLoop : config != null ? config.mainLoop : new gx.runtime.MainLoopSettings();
		var stageWindow = stage != null ? stage.window : null;
		var application = stageWindow != null ? stageWindow.application : null;
		MainLoopBridge.apply(application, stageWindow, settings);
		MainLoopBridge.applyMetrics(device, runtime, settings);
		if (mainLoopDriver != null) mainLoopDriver.reset();
	}

	private function fromOpenFLMatrix(matrix:openfl.geom.Matrix):Matrix
	{
		if (matrix == null) return new Matrix();
		return new Matrix(matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
	}

	private inline function resolvePressure(value:Float):Float
	{
		return value > 0.0 ? value : 1.0;
	}

	private inline function resolveTouchSize(value:Float):Float
	{
		return value > 0.0 ? value : 1.0;
	}

	#if lime
	private function applyClipRect():Null<ScissorState>
	{
		if (!clipToBounds || stage == null || stage.window == null) return null;

		var bounds = getBounds(stage);
		var scale = stage.window.scale;
		var x = Std.int(Math.floor(bounds.x * scale));
		var y = Std.int(Math.floor(bounds.y * scale));
		var width = Std.int(Math.ceil(bounds.width * scale));
		var height = Std.int(Math.ceil(bounds.height * scale));
		if (width <= 0 || height <= 0) return null;

		var bufferHeight = Std.int(stage.window.height * scale);
		var previousEnabled = GL.isEnabled(GL.SCISSOR_TEST);
		var previousBox = cloneIntState(GL.getParameter(GL.SCISSOR_BOX), 4);

		GL.enable(GL.SCISSOR_TEST);
		GL.scissor(x, bufferHeight - (y + height), width, height);

		return {
			enabled: previousEnabled,
			box: previousBox
		};
	}

	private function restoreClipRect(state:Null<ScissorState>):Void
	{
		if (state == null) return;
		if (state.enabled) GL.enable(GL.SCISSOR_TEST); else GL.disable(GL.SCISSOR_TEST);
		GL.scissor(state.box[0], state.box[1], state.box[2], state.box[3]);
	}

	private function cloneIntState(value:Dynamic, length:Int):Array<Int>
	{
		var result:Array<Int> = [];
		for (index in 0...length)
		{
			result.push(Std.int(value[index]));
		}
		return result;
	}
	#end

	#if (js && html5 && lime)
	private function captureGLState():GLStateSnapshot
	{
		return {
			arrayBuffer: GL.getParameter(GL.ARRAY_BUFFER_BINDING),
			currentProgram: GL.getParameter(GL.CURRENT_PROGRAM),
			elementArrayBuffer: GL.getParameter(GL.ELEMENT_ARRAY_BUFFER_BINDING),
			framebuffer: GL.getParameter(GL.FRAMEBUFFER_BINDING),
			texture2D: GL.getParameter(GL.TEXTURE_BINDING_2D),
			activeTexture: GL.getParameter(GL.ACTIVE_TEXTURE),
			viewport: cloneIntState(GL.getParameter(GL.VIEWPORT), 4),
			scissorBox: cloneIntState(GL.getParameter(GL.SCISSOR_BOX), 4),
			scissorEnabled: GL.isEnabled(GL.SCISSOR_TEST),
			blendEnabled: GL.isEnabled(GL.BLEND),
			cullEnabled: GL.isEnabled(GL.CULL_FACE),
			depthEnabled: GL.isEnabled(GL.DEPTH_TEST),
			stencilEnabled: GL.isEnabled(GL.STENCIL_TEST),
			blendSrcRGB: GL.getParameter(GL.BLEND_SRC_RGB),
			blendDstRGB: GL.getParameter(GL.BLEND_DST_RGB),
			blendSrcAlpha: GL.getParameter(GL.BLEND_SRC_ALPHA),
			blendDstAlpha: GL.getParameter(GL.BLEND_DST_ALPHA),
			blendEquationRGB: GL.getParameter(GL.BLEND_EQUATION_RGB),
			blendEquationAlpha: GL.getParameter(GL.BLEND_EQUATION_ALPHA)
		};
	}

	private function restoreGLState(state:GLStateSnapshot):Void
	{
		GL.useProgram(cast state.currentProgram);
		GL.bindFramebuffer(GL.FRAMEBUFFER, cast state.framebuffer);
		GL.bindBuffer(GL.ARRAY_BUFFER, cast state.arrayBuffer);
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, cast state.elementArrayBuffer);
		GL.activeTexture(state.activeTexture);
		GL.bindTexture(GL.TEXTURE_2D, cast state.texture2D);

		if (state.blendEnabled) GL.enable(GL.BLEND); else GL.disable(GL.BLEND);
		if (state.cullEnabled) GL.enable(GL.CULL_FACE); else GL.disable(GL.CULL_FACE);
		if (state.depthEnabled) GL.enable(GL.DEPTH_TEST); else GL.disable(GL.DEPTH_TEST);
		if (state.stencilEnabled) GL.enable(GL.STENCIL_TEST); else GL.disable(GL.STENCIL_TEST);
		if (state.scissorEnabled) GL.enable(GL.SCISSOR_TEST); else GL.disable(GL.SCISSOR_TEST);

		GL.blendEquationSeparate(state.blendEquationRGB, state.blendEquationAlpha);
		GL.blendFuncSeparate(state.blendSrcRGB, state.blendDstRGB, state.blendSrcAlpha, state.blendDstAlpha);
		GL.viewport(state.viewport[0], state.viewport[1], state.viewport[2], state.viewport[3]);
		GL.scissor(state.scissorBox[0], state.scissorBox[1], state.scissorBox[2], state.scissorBox[3]);
	}

	#end
}

#if lime
private typedef ScissorState =
{
	var enabled:Bool;
	var box:Array<Int>;
}
#end

#if (js && html5 && lime)
private typedef GLStateSnapshot =
{
	var activeTexture:Int;
	var arrayBuffer:Dynamic;
	var blendDstAlpha:Int;
	var blendDstRGB:Int;
	var blendEnabled:Bool;
	var blendEquationAlpha:Int;
	var blendEquationRGB:Int;
	var blendSrcAlpha:Int;
	var blendSrcRGB:Int;
	var cullEnabled:Bool;
	var currentProgram:Dynamic;
	var depthEnabled:Bool;
	var elementArrayBuffer:Dynamic;
	var framebuffer:Dynamic;
	var scissorBox:Array<Int>;
	var scissorEnabled:Bool;
	var stencilEnabled:Bool;
	var texture2D:Dynamic;
	var viewport:Array<Int>;
}
#end
