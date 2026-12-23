package gx._internal.lime;

import haxe.ds.IntMap;
import lime.app.Application;
import lime.graphics.RenderContext;
import lime.ui.MouseButton;
import lime.ui.MouseWheelMode;
import lime.ui.KeyCode;
import lime.ui.KeyModifier;
import lime.ui.Touch;
import gx.GraphaxeConfig;
import gx.assets.AssetCatalog;
import gx.assets.IAssetBackend;
import gx.display.DisplayObject;
import gx.errors.GraphaxeError;
import gx.events.DragDropEvent;
import gx.events.Event;
import gx.events.FileDropEvent;
import gx.events.MouseWheelDeltaMode;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.UncaughtErrorPhase;
import gx._internal.MainLoopDriver;
import gx._internal.lime.StageViewLayout;
import gx._internal.lime.assets.LimeAssetBackend;
import gx._internal.lime.input.DragDropTools;
import gx._internal.lime.rendering.RenderBackendTools;
import gx._internal.lime.rendering.RenderDeviceFactory;
import gx.events.TouchPhase;
import gx.math.Matrix;
import gx.rendering.RenderDevice;
import gx.ui.Mouse;
import gx.utils.TimeTools;
#if (js && html5)
import js.html.DragEvent;
#end

@:access(lime.app.Application)
class GraphaxeApplication extends Application
{
	public var runtime(default, null):gx.runtime.GraphaxeRuntime;
	public var runtimeWindow(default, null):gx.runtime.Window;

	private var assetBackend:IAssetBackend;
	private var config:GraphaxeConfig;
	private var device:RenderDevice;
	private var projectAssetCatalog:AssetCatalog;
	private var activeMouseButton:Int = 0;
	private var mouseIsDown:Bool = false;
	/**
		Pointer input arrived since the cursor was last shown. The mouse handlers only queue the pointer, so the cursor
		is resolved once the runtime has handled it, when the frame advances, not in the handler, where the display
		list still reflects the previous event (a click showed the arrow over a text field until the next move).
	**/
	private var cursorStale:Bool = false;
	private var framePacer:IdleFramePacer;
	private var mainLoopDriver:MainLoopDriver;
	private var managedWindowCloseHandlers:IntMap<Void->Void> = new IntMap();
	private var managedHtml5DropAttached:Bool = false;
	private var closingManagedWindow:lime.ui.Window;
	private var pendingParkedPrimaryClose:Bool = false;
	private var parkedPrimaryWindow:lime.ui.Window;
	private var renderScaleX:Float = 1.0;
	private var renderScaleY:Float = 1.0;
	private var renderX:Float = 0.0;
	private var renderY:Float = 0.0;
	private var root:DisplayObject;
	private var rootFactory:Void->DisplayObject;
	private var stageViewHeight:Float = 0.0;
	private var stageViewLayout:StageViewLayout = new StageViewLayout();
	private var stageViewWidth:Float = 0.0;
	private var viewX:Float = 0.0;
	private var viewY:Float = 0.0;
	private var viewScaleX:Float = 1.0;
	private var viewScaleY:Float = 1.0;

	public function new(?config:GraphaxeConfig, ?assetBackend:IAssetBackend, ?rootFactory:Void->DisplayObject)
	{
		super();
		this.config = config;
		this.assetBackend = assetBackend;
		this.rootFactory = rootFactory;
	}

	public override function onWindowCreate():Void
	{
		// The app starts once lime's preloader is done, as lime promises its applications: the asset libraries the
		// project manifest names (embedded fonts among them) are registered then. Starting earlier left
		// `lime.utils.Assets` lookups racing the preloader.
		if (preloader != null && !preloader.complete)
		{
			if (!waitingForPreloader)
			{
				waitingForPreloader = true;
				preloader.onComplete.add(startAfterPreload, true);
			}
			return;
		}
		startGraphaxe();
	}

	private var waitingForPreloader:Bool = false;
	private var preloadAbandoned:Bool = false;

	private function startAfterPreload():Void
	{
		waitingForPreloader = false;
		if (preloadAbandoned || window == null || runtime != null) return;
		startGraphaxe();
	}

	private function startGraphaxe():Void
	{
		try
		{
			root = resolveRoot();
			config = resolveGraphaxeConfig();
			// No usable graphics context (a driver without OpenGL and no software fallback): the app hears it instead
			// of the device failing deep in its first GL call
			var unusable = RenderDeviceFactory.unusableContext(config != null ? config.renderBackend : null, window);
			if (unusable != null)
			{
				var handler = gx.rendering.RenderAvailability.onUnavailable;
				if (handler == null) throw new gx.errors.RenderError(unusable);
				handler(unusable);
				return;
			}
			device = RenderDeviceFactory.create(config != null ? config.renderBackend : null, window);
			if (assetBackend == null) assetBackend = new LimeAssetBackend();
			// Build the runtime with the root detached, wire the managed window back-reference,
			// then attach: application ADDED_TO_STAGE handlers must observe a valid stage.window.
			runtime = new gx.runtime.GraphaxeRuntime(config, function() return root, cast device.context, assetBackend, projectAssetCatalog, true);
			runtimeWindow = gx.runtime.Window.__registerExisting(this, window, runtime, device, config, assetBackend, root);
			runManagedHostCallback(runtime.__attachDeferredRoot);
			if (!onCreateWindow.has(onManagedWindowCreated)) onCreateWindow.add(onManagedWindowCreated);
			attachManagedWindowCloseGuard(window);
			attachManagedHtml5DropBridge();
			mainLoopDriver = new MainLoopDriver();
			updateViewport();
			runtime.primeGraphicsCapabilities();
			if (runtimeWindow != null) runtimeWindow.__applyManagedMainLoopSettings();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.STARTUP, error);
		}
	}

	public override function onWindowExpose():Void
	{
		if (runtime != null) runtime.requestPresent();
	}

	public override function onWindowRestore():Void
	{
		if (runtime != null) runtime.requestPresent();
	}

	public override function onWindowResize(width:Int, height:Int):Void
	{
		if (runtime != null) runtime.requestPresent(); // the window's contents may be stale: draw the next frame
		runManagedHostCallback(function()
		{
			if (runtime == null || runtime.faulted) return;
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				updateViewport();
				if (runtimeWindow != null) runtimeWindow.__dispatchManagedResize(width, height);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.RESIZE, error);
			}
		});
	}

	public override function onWindowClose():Void
	{
		runManagedHostCallback(function()
		{
			var closingWindow = closingManagedWindow != null ? closingManagedWindow : window;
			closingManagedWindow = null;
			if (!shouldDisposeForWindowClose(closingWindow))
			{
				return;
			}

			if (runtimeWindow != null) runtimeWindow.__dispatchManagedEvent(Event.CLOSE);
			disposeGraphaxe();
		});
	}

	/**
		The host's event loop. An error thrown outside the runtime's own phases (a timer callback, say) would leave it
		and end the program without the runtime's report, its uncaught-error event or its log: it gets them here as
		`HOST`, and is thrown on as before. An error a phase already reported has faulted the runtime, and is thrown on untouched.
	**/
	public override function exec():Int
	{
		try
		{
			return super.exec();
		}
		catch (error:Dynamic)
		{
			if (runtime != null && !runtime.faulted) runtime.handleUncaughtError(UncaughtErrorPhase.HOST, error);
			throw error;
		}
	}

	public override function onModuleExit(code:Int):Void
	{
		disposeGraphaxe();
		super.onModuleExit(code);
	}

	public override function onKeyDown(keyCode:KeyCode, modifier:KeyModifier):Void
	{
		runManagedHostCallback(function()
		{
			if (runtime != null && !runtime.faulted)
			{
				try
				{
					if (runtimeWindow != null) runtimeWindow.activate(true);
					var keyboardEvent = runtime.handleKey(keyCode, true, modifier.shiftKey, modifier.ctrlKey, modifier.altKey, modifier.metaKey);
					if (runtimeWindow != null)
					{
						runtimeWindow.__recordManagedKeyDownDefault(keyCode, keyboardEvent != null && keyboardEvent.defaultPrevented);
					}
				}
				catch (error:Dynamic)
				{
					handleUncaughtError(UncaughtErrorPhase.INPUT, error);
				}
			}
		});
	}

	public override function onKeyUp(keyCode:KeyCode, modifier:KeyModifier):Void
	{
		runManagedHostCallback(function()
		{
			if (runtime != null && !runtime.faulted)
			{
				try
				{
					if (runtimeWindow != null) runtimeWindow.activate(true);
					if (runtimeWindow != null) runtimeWindow.__recordManagedKeyUp(keyCode);
					runtime.handleKey(keyCode, false, modifier.shiftKey, modifier.ctrlKey, modifier.altKey, modifier.metaKey);
				}
				catch (error:Dynamic)
				{
					handleUncaughtError(UncaughtErrorPhase.INPUT, error);
				}
			}
		});
	}

	public override function onRenderContextLost():Void
	{
		runManagedHostCallback(function() {
			try {if (runtime != null) runtime.suspendContext();}
			catch (error:Dynamic) handleUncaughtError(UncaughtErrorPhase.CONTEXT_LOSS, error);
		});
	}

	public override function onRenderContextRestored(context:RenderContext):Void
	{
		if (runtime != null) runtime.requestPresent(); // the window's contents may be stale: draw the next frame
		runManagedHostCallback(function()
		{
			if (runtime == null || runtime.faulted) return;
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				runtime.restoreContext();
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.CONTEXT_RESTORE, error);
			}
		});
	}

	public override function update(deltaTime:Int):Void
	{
		runManagedHostCallback(function()
		{
			processPendingManagedWindowClose();
			if (runtime != null && !runtime.faulted)
			{
				try
				{
					gx.runtime.Window.__refreshGlobalSensorListeners();
					if (runtimeWindow != null) runtimeWindow.activate(true);
					if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
					mainLoopDriver.advanceFromHostUpdate(runtime, TimeTools.millisecondsToSeconds(deltaTime));
					if (cursorStale) refreshCursor();
				}
				catch (error:Dynamic)
				{
					handleUncaughtError(UncaughtErrorPhase.UPDATE, error);
				}
			}
		});
	}

	public override function render(context:RenderContext):Void
	{
		runManagedHostCallback(function()
		{
			if (runtime == null || runtime.faulted) return;
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				updateViewport();
				if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
				mainLoopDriver.advanceFromPresentationTick(runtime);
				if (cursorStale) refreshCursor();
				// An unchanged frame is neither drawn nor presented when the app opts in (GraphaxeRuntime.skipUnchangedFrames).
				if (!runtime.needsFrame())
				{
					if (window != null) window.onRender.cancel();
				}
				else runtime.render(createHostTransform(), config.autoClear);
				if (runtime.idleFrameRate > 0.0 && window != null && framePacer == null) framePacer = new IdleFramePacer(runtime, window);
				if (framePacer != null) framePacer.frameDone();
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.RENDER, error);
			}
		});
	}

	public override function onMouseDown(x:Float, y:Float, button:MouseButton):Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = true;
			activeMouseButton = normalizeMouseButton(button);
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handlePointer(x, y, PointerPhase.BEGAN, activeMouseButton);
				cursorStale = true;
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onMouseMove(x:Float, y:Float):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handlePointer(x, y, mouseIsDown ? PointerPhase.MOVED : PointerPhase.HOVER, mouseIsDown ? activeMouseButton : 0);
				cursorStale = true;
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onMouseUp(x:Float, y:Float, button:MouseButton):Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = false;
			var resolvedButton = normalizeMouseButton(button);
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handlePointer(x, y, PointerPhase.ENDED, resolvedButton);
				activeMouseButton = 0;
				handlePointer(x, y, PointerPhase.HOVER, 0);
				cursorStale = true;
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onMouseWheel(deltaX:Float, deltaY:Float, deltaMode:MouseWheelMode):Void
	{
		runManagedHostCallback(function()
		{
			if (runtime != null && !runtime.faulted)
			{
				try
				{
					if (runtimeWindow != null) runtimeWindow.activate(true);
					runtime.handleMouseWheel(deltaX, deltaY, convertMouseWheelMode(deltaMode));
				}
				catch (error:Dynamic)
				{
					handleUncaughtError(UncaughtErrorPhase.INPUT, error);
				}
			}
		});
	}

	public override function onTouchCancel(touch:Touch):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handleTouch(touch, TouchPhase.ENDED, true);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onTouchEnd(touch:Touch):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handleTouch(touch, TouchPhase.ENDED);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onTouchMove(touch:Touch):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handleTouch(touch, TouchPhase.MOVED);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onTouchStart(touch:Touch):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				handleTouch(touch, TouchPhase.BEGAN);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onWindowLeave():Void
	{
		runManagedHostCallback(function()
		{
			if (runtime == null || runtime.faulted) return;
			try
			{
				if (runtimeWindow != null) runtimeWindow.activate(true);
				runtime.enqueueMouseLeftStage();
				resetCursor();
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	public override function onWindowDeactivate():Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = false;
			activeMouseButton = 0;
			if (runtimeWindow != null) runtimeWindow.activate(true);
			if (runtime != null && !runtime.faulted)
			{
				runtime.resetInputState();
			}
			if (mainLoopDriver != null) mainLoopDriver.reset();
			resetCursor();
			if (runtimeWindow != null) runtimeWindow.__dispatchManagedEvent(Event.DEACTIVATE);
		});
	}

	public override function onWindowActivate():Void
	{
		if (runtime != null) runtime.requestPresent(); // the window's contents may be stale: draw the next frame
		runManagedHostCallback(function()
		{
			if (runtimeWindow != null)
			{
				runtimeWindow.activate(true);
				runtimeWindow.__dispatchManagedEvent(Event.ACTIVATE);
			}
		});
	}

	public override function onWindowFocusIn():Void
	{
		if (runtime != null) runtime.requestPresent(); // the window's contents may be stale: draw the next frame
		runManagedHostCallback(function()
		{
			if (runtimeWindow != null)
			{
				runtimeWindow.activate(true);
				runtimeWindow.__dispatchManagedEvent(Event.FOCUS_IN);
			}
		});
	}

	public override function onWindowFocusOut():Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = false;
			activeMouseButton = 0;
			if (runtimeWindow != null) runtimeWindow.activate(true);
			if (runtime != null && !runtime.faulted)
			{
				runtime.resetInputState();
			}
			if (mainLoopDriver != null) mainLoopDriver.reset();
			resetCursor();
			if (runtimeWindow != null) runtimeWindow.__dispatchManagedEvent(Event.FOCUS_OUT);
		});
	}

	public override function onWindowDropFile(path:String):Void
	{
		runManagedHostCallback(function()
		{
			if (runtimeWindow != null)
			{
				var rawPayload:Dynamic = path;
				#if !(js && html5)
				runtimeWindow.dispatchEvent(DragDropTools.createDragDropEventFromNativePayload(rawPayload));
				#end
				runtimeWindow.dispatchEvent(DragDropTools.createFileDropEventFromNativePayload(rawPayload));
			}
		});
	}

	private function resolveGraphaxeConfig():GraphaxeConfig
	{
		var resolved = config;
		if (resolved == null)
		{
			var stageWidth = measureStageWidth();
			var stageHeight = measureStageHeight();
			resolved = new GraphaxeConfig(stageWidth, stageHeight, resolveClearColor(), 1.0, window != null ? window.scale : 1.0, true, resolveCurrentAntialiasing());
		}

		if (resolved.stageWidth <= 0)
		{
			resolved.stageWidth = measureStageWidth();
		}

		if (resolved.stageHeight <= 0)
		{
			resolved.stageHeight = measureStageHeight();
		}

		if (resolved.contentScaleFactor <= 0.0 && window != null)
		{
			resolved.contentScaleFactor = window.scale;
		}

		if (resolved.antialiasing <= 0)
		{
			resolved.antialiasing = resolveCurrentAntialiasing();
		}

		if (resolved.mainLoop == null)
		{
			resolved.mainLoop = new gx.runtime.MainLoopSettings();
		}

		return resolved;
	}

	private inline function runManagedHostCallback(action:Void->Void):Void
	{
		gx.runtime.Window.__runGraphaxeHostCallback(action);
	}

	public function createRoot():DisplayObject
	{
		return rootFactory != null ? rootFactory() : null;
	}

	public function setProjectConfig(value:GraphaxeConfig):Void
	{
		config = value;
	}

	public inline function getProjectConfig():GraphaxeConfig
	{
		return config;
	}

	public inline function getRequestedContextType():lime.graphics.RenderContextType
	{
		return config != null ? RenderBackendTools.toContextType(config.renderBackend) : null;
	}

	public function getProjectAssetCatalog():AssetCatalog
	{
		return projectAssetCatalog;
	}

	public function setProjectAssetCatalog(value:AssetCatalog):Void
	{
		projectAssetCatalog = value;
		if (runtime != null) runtime.assets.setCatalog(value);
		for (managedWindow in gx.runtime.Window.windows)
		{
			if (managedWindow != null && managedWindow.application == this)
			{
				managedWindow.__setInheritedAssetCatalog(value);
			}
		}
	}

	private function resolveRoot():DisplayObject
	{
		if (root != null) return root;
		root = createRoot();
		if (root == null)
		{
			throw new GraphaxeError("GraphaxeApplication requires a root DisplayObject. Override createRoot() or provide a rootFactory.");
		}
		return root;
	}

	private function measureStageWidth():Int
	{
		var measured = root != null ? Math.ceil(root.getLocalBoundsWidth()) : 0;
		if (measured <= 0 && window != null) measured = window.width;
		return measured > 0 ? measured : 320;
	}

	private function measureStageHeight():Int
	{
		var measured = root != null ? Math.ceil(root.getLocalBoundsHeight()) : 0;
		if (measured <= 0 && window != null) measured = window.height;
		return measured > 0 ? measured : 480;
	}

	private function resolveClearColor():Int
	{
		if (window != null && window.context != null && window.context.attributes != null && window.context.attributes.background != null)
		{
			return window.context.attributes.background;
		}

		return 0x101820;
	}

	private function resolveCurrentAntialiasing():Int
	{
		if (window != null && window.context != null && window.context.attributes != null && window.context.attributes.antialiasing != null)
		{
			return window.context.attributes.antialiasing > 0 ? window.context.attributes.antialiasing : 0;
		}

		return 0;
	}

	private function updateViewport():Void
	{
		if (runtime == null || window == null) return;

		var layout = stageViewLayout.configure(window.width, window.height, window.scale, config.stageWidth, config.stageHeight, config.scaleMode, config.stageAlign);
		viewX = layout.viewX;
		viewY = layout.viewY;
		stageViewWidth = layout.viewWidth;
		stageViewHeight = layout.viewHeight;
		viewScaleX = layout.stageScaleX;
		viewScaleY = layout.stageScaleY;
		renderX = layout.renderX;
		renderY = layout.renderY;
		renderScaleX = layout.renderScaleX;
		renderScaleY = layout.renderScaleY;
		runtime.applyViewLayout(layout.stageWidth, layout.stageHeight, layout.viewWidth, layout.viewHeight, layout.viewportX, layout.viewportY, layout.viewportWidth,
			layout.viewportHeight, window.scale, layout.contentScaleFactor);
		if (runtimeWindow != null)
		{
			runtimeWindow.__syncManagedLayout(layout.viewX, layout.viewY, layout.viewWidth, layout.viewHeight, layout.stageScaleX, layout.stageScaleY, layout.renderX,
				layout.renderY, layout.renderScaleX, layout.renderScaleY);
		}
	}

	private function createHostTransform():Matrix
	{
		return new Matrix(renderScaleX, 0, 0, renderScaleY, renderX, renderY);
	}

	private function handlePointer(x:Float, y:Float, phase:PointerPhase, button:Int):Void
	{
		if (runtime == null || window == null) return;

		// Only a press is turned away outside the view, in a letterbox bar. A drag still moves and ends out there, and what
		// the mouse was over is told that it has left, once.
		var outside = x < viewX || y < viewY || x > viewX + stageViewWidth || y > viewY + stageViewHeight;
		if (outside && (phase == PointerPhase.BEGAN || (phase == PointerPhase.HOVER && !runtime.mouseInStage))) return;

		var stageX = (x - viewX) / viewScaleX;
		var stageY = (y - viewY) / viewScaleY;
		runtime.enqueuePointer(0, phase, stageX, stageY, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, button);
	}

	private function handleTouch(touch:Touch, phase:TouchPhase, cancelled:Bool = false):Void
	{
		if (runtime == null || window == null) return;
		var normalized = touch.x >= 0.0 && touch.x <= 1.0 && touch.y >= 0.0 && touch.y <= 1.0;
		var touchX = normalized ? touch.x * window.width : touch.x;
		var touchY = normalized ? touch.y * window.height : touch.y;
		// Only a touch's start is turned away outside the view. One that began on the stage still moves and ends out there,
		// in a letterbox bar: without its end, whatever it holds would stay held.
		var outside = touchX < viewX || touchY < viewY || touchX > viewX + stageViewWidth || touchY > viewY + stageViewHeight;
		if (outside && phase == TouchPhase.BEGAN) return;

		var stageX = (touchX - viewX) / viewScaleX;
		var stageY = (touchY - viewY) / viewScaleY;
		runtime.touchProcessor.enqueue(touch.id, cancelled ? TouchPhase.CANCELLED : phase, stageX, stageY, touch.pressure, 1.0, 1.0, false, false, false, false,
			cancelled);
	}

	// Set on every refresh, not only on a change: the cursor is one for the process, which another window may have
	// changed since (lime NativeWindow.setCursor).
	private inline function refreshCursor():Void
	{
		cursorStale = false;
		if (window == null || runtime == null) return;
		Mouse.show(Mouse.resolveWindowCursor(runtime), window);
	}

	private inline function resetCursor():Void
	{
		if (window != null) Mouse.show(Mouse.resolveWindowCursor(null), window);
	}

	private static inline function normalizeMouseButton(button:Int):Int
	{
		return button >= 0 ? button : 0;
	}

	private static function convertMouseWheelMode(mode:MouseWheelMode):MouseWheelDeltaMode
	{
		return switch (mode)
		{
			case PIXELS: MouseWheelDeltaMode.PIXEL;
			case LINES: MouseWheelDeltaMode.LINE;
			case PAGES: MouseWheelDeltaMode.PAGE;
			default: MouseWheelDeltaMode.UNKNOWN;
		};
	}

	private function disposeGraphaxe():Void
	{
		// A window closed while the preloader was still running never starts the app
		preloadAbandoned = true;
		if (runtimeWindow != null && (runtime != null || device != null)) runtimeWindow.activate(true);
		if (framePacer != null)
		{
			framePacer.dispose();
			framePacer = null;
		}
		detachManagedHtml5DropBridge();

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

		// The managed wrapper owns the runtime's window identity, not its GPU
		// lifetime. Unregister it only after runtime listeners and the device finish.
		if (runtimeWindow != null)
		{
			runtimeWindow.dispose();
			runtimeWindow = null;
			if (gx.runtime.Window.current != null) gx.runtime.Window.current.activate(true);
		}

		assetBackend = null;
		root = null;
	}

	private function attachManagedHtml5DropBridge():Void
	{
		#if (js && html5)
		if (managedHtml5DropAttached || window == null || window.element == null) return;
		window.element.addEventListener("drop", onManagedHtml5Drop, true);
		managedHtml5DropAttached = true;
		#end
	}

	private function detachManagedHtml5DropBridge():Void
	{
		#if (js && html5)
		if (!managedHtml5DropAttached || window == null || window.element == null) return;
		window.element.removeEventListener("drop", onManagedHtml5Drop, true);
		managedHtml5DropAttached = false;
		#end
	}

	#if (js && html5)
	private function onManagedHtml5Drop(event:DragEvent):Void
	{
		if (runtimeWindow == null || event == null) return;
		var dropEvent = DragDropTools.createDragDropEventFromHtml5DataTransfer(event.dataTransfer);
		if (!dropEvent.hasFiles && !dropEvent.hasText && !dropEvent.hasHtml && !dropEvent.hasUriList) return;
		runtimeWindow.dispatchEvent(dropEvent);
		if (event.cancelable) event.preventDefault();
	}
	#end

	private function onManagedWindowCreated(createdWindow:lime.ui.Window):Void
	{
		attachManagedWindowCloseGuard(createdWindow);
	}

	private function attachManagedWindowCloseGuard(targetWindow:lime.ui.Window):Void
	{
		if (targetWindow == null || managedWindowCloseHandlers.exists(targetWindow.id))
		{
			return;
		}

		var handler = function():Void
		{
			onManagedWindowCloseAttempt(targetWindow);
		};
		managedWindowCloseHandlers.set(targetWindow.id, handler);
		targetWindow.onClose.add(handler, false, 10000);
	}

	private function onManagedWindowCloseAttempt(closingWindow:lime.ui.Window):Void
	{
		if (closingWindow == null)
		{
			return;
		}

		if (parkedPrimaryWindow != null && closingWindow == parkedPrimaryWindow)
		{
			closingManagedWindow = closingWindow;
			parkedPrimaryWindow = null;
			pendingParkedPrimaryClose = false;
			return;
		}

		if (closingWindow == window)
		{
			if (findManagedFallbackNativeWindow(closingWindow) != null)
			{
				closingWindow.onClose.cancel();
				closingWindow.visible = false;
				parkedPrimaryWindow = closingWindow;
				pendingParkedPrimaryClose = false;
				closingManagedWindow = null;
				return;
			}
			closingManagedWindow = closingWindow;
			return;
		}

		if (parkedPrimaryWindow != null)
		{
			pendingParkedPrimaryClose = true;
		}
		// Preserve the actual child window for Application.onWindowClose. If this is left
		// null, Lime's application close callback falls back to the primary window and can
		// incorrectly dispose the whole app when only a tool/popout window was closed.
		closingManagedWindow = closingWindow;
	}

	private function processPendingManagedWindowClose():Void
	{
		if (!pendingParkedPrimaryClose || parkedPrimaryWindow == null)
		{
			return;
		}

		if (hasVisibleManagedWindowExcluding(parkedPrimaryWindow))
		{
			return;
		}

		pendingParkedPrimaryClose = false;
		var parked = parkedPrimaryWindow;
		parkedPrimaryWindow = null;
		parked.close();
	}

	@:allow(gx.tests.ApiSmoke)
	private function findManagedFallbackNativeWindow(closingWindow:lime.ui.Window):lime.ui.Window
	{
		for (index in 0...gx.runtime.Window.windows.length)
		{
			var candidate = gx.runtime.Window.windows[gx.runtime.Window.windows.length - 1 - index];
			if (candidate == null || candidate.nativeWindow == null || candidate.nativeWindow == closingWindow) continue;
			if (parkedPrimaryWindow != null && candidate.nativeWindow == parkedPrimaryWindow) continue;
			if (candidate.parkOnClose || !candidate.nativeWindow.visible) continue;
			return candidate.nativeWindow;
		}

		return null;
	}

	private function hasVisibleManagedWindowExcluding(excludedWindow:lime.ui.Window):Bool
	{
		for (candidate in gx.runtime.Window.windows)
		{
			if (candidate == null || candidate.nativeWindow == null) continue;
			if (candidate.nativeWindow == excludedWindow) continue;
			if (candidate.parkOnClose) continue;
			if (!candidate.nativeWindow.visible) continue;
			return true;
		}

		return false;
	}

	@:allow(gx.tests.ApiSmoke)
	private function shouldDisposeForWindowClose(closingWindow:lime.ui.Window):Bool
	{
		if (runtimeWindow == null || runtimeWindow.nativeWindow == null || closingWindow == null)
		{
			return true;
		}

		return runtimeWindow.nativeWindow == closingWindow;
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
}
