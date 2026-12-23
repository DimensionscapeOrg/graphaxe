package gx.runtime;

import haxe.Timer;
import haxe.ds.IntMap;
import lime.app.Application;
import lime.graphics.RenderContext as LimeRenderContext;
import lime.system.Display;
import lime.system.DisplayMode;
import lime.system.Sensor;
import lime.ui.KeyCode;
import lime.ui.KeyModifier;
import lime.ui.Gamepad;
import lime.ui.GamepadAxis;
import lime.ui.GamepadButton;
import lime.ui.Joystick;
import lime.ui.JoystickHatPosition;
import lime.ui.MouseButton;
import lime.ui.MouseWheelMode;
import lime.ui.TextInputType;
import lime.ui.Touch;
import lime.ui.Window as LimeWindow;
import lime.ui.WindowAttributes;
import gx.GraphaxeConfig;
import gx.assets.AssetCatalog;
import gx.assets.IAssetBackend;
import gx.display.DisplayObject;
import gx.errors.StateError;
import gx.errors.GraphaxeError;
import gx.events.DragDropEvent;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.FileDropEvent;
import gx.events.GamepadEvent;
import gx.events.JoystickEvent;
import gx.events.MouseWheelDeltaMode;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.ResizeEvent;
import gx.events.SensorEvent;
import gx.events.TouchPhase;
import gx.events.UncaughtErrorPhase;
import gx._internal.MainLoopDriver;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.assets.LimeAssetBackend;
import gx._internal.lime.MainLoopBridge;
import gx._internal.lime.StageViewLayout;
import gx._internal.lime.input.DragDropTools;
import gx._internal.lime.rendering.RenderBackendTools;
import gx._internal.lime.rendering.RenderDeviceFactory;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.rendering.RenderDevice;
import gx.ui.Mouse;
import gx.ui.MouseCursor;
import gx.ui.Theme;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;
import gx.utils.TimeTools;
#if (js && html5)
import js.Browser;
import js.html.DragEvent;
#end

/**
 * Graphaxe-managed host window that owns a runtime, native viewport policy, and window-level host
 * integration such as fullscreen, input listeners, and drag/drop events.
 *
 * @event Event.ACTIVATE Dispatched when the host window becomes active.
 * @event Event.CLOSE Dispatched when the host requests that the window close.
 * @event Event.DEACTIVATE Dispatched when the host window loses its active state.
 * @event Event.FOCUS_IN Dispatched when the host window gains focus.
 * @event Event.FOCUS_OUT Dispatched when the host window loses focus.
 * @event ResizeEvent.RESIZE Dispatched when the host window size changes.
 * @event DragDropEvent.DROP Dispatched when normalized drag/drop payload data is delivered to the window.
 * @event FileDropEvent.DROP_FILE Dispatched as a legacy file-only drop compatibility event.
 * @event GamepadEvent.CONNECT Dispatched when a gamepad connects to the host.
 * @event GamepadEvent.AXIS_MOVE Dispatched when a connected gamepad axis changes.
 * @event GamepadEvent.BUTTON_DOWN Dispatched when a connected gamepad button is pressed.
 * @event GamepadEvent.BUTTON_UP Dispatched when a connected gamepad button is released.
 * @event GamepadEvent.DISCONNECT Dispatched when a gamepad disconnects from the host.
 * @event JoystickEvent.CONNECT Dispatched when a joystick connects to the host.
 * @event JoystickEvent.AXIS_MOVE Dispatched when a connected joystick axis changes.
 * @event JoystickEvent.BUTTON_DOWN Dispatched when a connected joystick button is pressed.
 * @event JoystickEvent.BUTTON_UP Dispatched when a connected joystick button is released.
 * @event JoystickEvent.HAT_MOVE Dispatched when a connected joystick hat changes position.
 * @event JoystickEvent.DISCONNECT Dispatched when a joystick disconnects from the host.
 * @event SensorEvent.UPDATE Dispatched when a connected host sensor reports a new reading.
 */
@:access(lime.ui.Window)
class Window extends EventDispatcher
{
	/** Whether this build includes native multiwindow support. */
	public static inline final multiwindowEnabled:Bool = #if multiwindow true #else false #end;

	/** The window currently active on this thread. */
	public static var current(default, null):Window;

	/** All live Graphaxe-managed windows. */
	public static var windows(default, null):Array<Window> = [];

	private static var gamepadListeners:IntMap<GamepadListenerSet> = new IntMap();
	private static var globalDeviceListenersAttached:Bool = false;
	private static var globalTouchListenersAttached:Bool = false;
	private static var joystickListeners:IntMap<JoystickListenerSet> = new IntMap();
	private static var sensorListeners:IntMap<SensorListenerSet> = new IntMap();
	private static var windowsById:IntMap<Window> = new IntMap();
	private static var deferredHostActions:Array<Void->Void> = [];
	private static var deferredHostActionFlushScheduled:Bool = false;
	private static var managedHostCallbackDepth:Int = 0;

	/** Owning Lime application. */
	public var application(default, null):Application;

	/** Asset backend bound to the window runtime. */
	public var assetBackend(default, null):IAssetBackend;

	private var textInputListeners:Array<TextInputListenerSet>;
	private var suppressedTextInputKeyCode:Null<Int>;

	/** Runtime configuration cloned for this window. */
	public var config(default, null):GraphaxeConfig;

	/** Requested host cursor for this window. */
	public var cursor(get, set):MouseCursor;

	/** Low-level render device wrapper for this window. */
	public var device(default, null):RenderDevice;

	/** Platform view element when the backend exposes one, such as an HTML canvas. */
	public var element(get, never):Dynamic;

	/** Underlying Lime window. */
	public var nativeWindow(default, null):LimeWindow;

	/** Root display object hosted in the window runtime. */
	public var root(default, null):DisplayObject;

	/** Graphaxe runtime hosted by this window. */
	public var runtime(default, null):GraphaxeRuntime;

	/** Effective host scale between window coordinates and native pixels. */
	public var scale(get, never):Float;

	/** Window width in host logical units. */
	public var width(get, set):Int;

	/** Window height in host logical units. */
	public var height(get, set):Int;

	/** If true, user close requests hide and pause this window instead of destroying the native host window. */
	public var parkOnClose:Bool = false;

	private var disposed:Bool = false;
	private var nativeCloseDispatching:Bool = false;
	private var desktopDisplayModeValue:DisplayMode;
	private var exclusiveDisplayModeValue:DisplayMode;
	private var html5ManagedDropAttached:Bool = false;
	private var initialized:Bool = false;
	private var pendingCloseDispose:Bool = false;
	private var pendingNativeWindowCreation:Bool = false;
	private var pendingNativeWindowAttributes:WindowAttributes = null;
	/** What was set on the native window while it was still to be created, in the order it was. */
	private var pendingNativeWindowSettings:Array<Void->Void> = [];
	private var pendingFocusRequest:Bool = false;
	private var pendingMinSizeWidth:Int = 0;
	private var pendingMinSizeHeight:Int = 0;
	private var pendingMinSizeRequested:Bool = false;
	private var pendingMaxSizeWidth:Int = 0;
	private var pendingMaxSizeHeight:Int = 0;
	private var pendingMaxSizeRequested:Bool = false;
	private var parkedByClose:Bool = false;
	private var activeMouseButton:Int = 0;
	private var assetCatalogValue:AssetCatalog = null;
	private var cursorValue:MouseCursor = MouseCursor.DEFAULT;
	private var exclusiveDisplayModeExplicit:Bool = false;
	private var fullscreenModeValue:FullScreenMode = FullScreenMode.DESKTOP;
	private var mainLoopDriver:MainLoopDriver;
	private var managedExternally:Bool = false;
	private var mouseIsDown:Bool = false;
	/**
		Pointer input arrived since the cursor was last shown. The mouse handlers only queue the pointer, so the cursor
		is resolved once the runtime has handled it, when the frame advances, not in the handler, where the display
		list still reflects the previous event (a click showed the arrow over a text field until the next move).
	**/
	private var cursorStale:Bool = false;
	private var renderScaleX:Float = 1.0;
	private var renderScaleY:Float = 1.0;
	private var renderX:Float = 0.0;
	private var renderY:Float = 0.0;
	private var stageViewHeight:Float = 0.0;
	private var stageViewLayout:StageViewLayout = new StageViewLayout();
	private var stageViewBoundsHelper:Rectangle = new Rectangle();
	private var stageViewWidth:Float = 0.0;
	private var themeValue:Theme = null;
	private var viewScaleX:Float = 1.0;
	private var viewScaleY:Float = 1.0;
	private var viewX:Float = 0.0;
	private var viewY:Float = 0.0;
	private var windowedContentHeightValue:Int = 0;
	private var windowedContentWidthValue:Int = 0;
	private var windowedNativeHeightValue:Int = 0;
	private var windowedNativeWidthValue:Int = 0;

	/** Whether the window is borderless. */
	public var borderless(get, set):Bool;

	/** Display currently hosting the window. */
	public var display(get, never):Display;

	/** Active host display mode preference for the window. */
	public var displayMode(get, set):DisplayMode;

	/** Whether the window is currently fullscreen. */
	public var fullscreen(get, set):Bool;

	/** Preferred fullscreen style to use when entering fullscreen. */
	public var fullscreenMode(get, set):FullScreenMode;

	/** Stable native window identifier. */
	public var id(get, never):Int;

	/** Whether the host window is maximized. */
	public var maximized(get, set):Bool;

	/** Maximum host window height. Assignments made before the native window exists are applied at creation. */
	public var maxHeight(get, set):Int;

	/** Maximum host window width. Assignments made before the native window exists are applied at creation. */
	public var maxWidth(get, set):Int;

	/** Minimum host window height. Assignments made before the native window exists are applied at creation. */
	public var minHeight(get, set):Int;

	/** Whether the host window is minimized. */
	public var minimized(get, set):Bool;

	/** Minimum host window width. Assignments made before the native window exists are applied at creation. */
	public var minWidth(get, set):Int;

	/** Whether the host cursor is captured or locked. */
	public var mouseLock(get, set):Bool;

	/** Native drawable height in physical pixels. */
	public var nativeHeight(get, never):Int;

	/** Native drawable width in physical pixels. */
	public var nativeWidth(get, never):Int;

	/** Window opacity when the platform supports it. */
	public var opacity(get, set):Float;

	/** Device pixel ratio of the host window. */
	public var pixelRatio(get, never):Float;

	/** Combined main-loop settings for the hosted runtime. */
	public var mainLoop(get, set):MainLoopSettings;

	/** Active loop advancement mode. */
	public var mainLoopMode(get, set):MainLoopMode;

	/** Active high-level pacing profile. */
	public var mainLoopProfile(get, set):MainLoopProfile;

	/** Whether the user can resize the window. */
	public var resizable(get, set):Bool;

	/** Preferred target frame rate for the hosted runtime. */
	public var targetFrameRate(get, set):Float;

	/** Window title text. */
	public var title(get, set):String;

	/** Whether the window is visible. */
	public var visible(get, set):Bool;

	/** Requested vertical-sync behavior. */
	public var vsyncMode(get, set):VSyncMode;

	/** Controls how much frame metrics work the hosted runtime performs. */
	public var frameMetricsMode(get, set):FrameMetricsMode;

	/**
	 * Requested back-buffer multisample antialiasing level for this window.
	 *
	 * Changing this on a live window updates the stored request, but the native context may need to be
	 * recreated before the new value takes effect.
	 */
	public var antialiasing(get, set):Int;

	/** Back-buffer multisample antialiasing level reported by the live native context. */
	public var currentAntialiasing(get, never):Int;

	/** Stage fitting policy applied to the hosted runtime. */
	public var scaleMode(get, set):ScaleMode;

	/** Stage alignment inside the fitted host view. */
	public var stageAlign(get, set):StageAlign;

	/** Uniform stage-view scale applied after fitting. */
	public var stageViewScale(get, never):Float;

	/** Horizontal stage-view scale applied after fitting. */
	public var stageViewScaleX(get, never):Float;

	/** Vertical stage-view scale applied after fitting. */
	public var stageViewScaleY(get, never):Float;

	/** Theme applied to the hosted runtime when controls do not override it locally. */
	public var theme(get, set):Theme;

	/** Window x-position in host logical units. */
	public var x(get, set):Int;

	/** Window y-position in host logical units. */
	public var y(get, set):Int;

	#if multiwindow
	public
	#else
	private
	#end
	/**
	 * Creates a new Graphaxe-managed window.
	 *
	 * @param root Root display object to attach to the window runtime.
	 * @param attributes Optional Lime window attributes used during native window creation.
	 * @param config Optional runtime configuration to clone for this window.
	 * @param assetBackend Optional asset backend to bind to the window runtime.
	 * @param application Optional owning Lime application. Defaults to `Application.current`.
	 *
	 * In an event the native window is created only once the event is over. What is set until then is set on it as it is created.
	 *
	 * @throws StateError If the root already belongs to another display tree, no Lime application is active, or the native window cannot be created.
	 */
	function new(root:DisplayObject, ?attributes:WindowAttributes, ?config:GraphaxeConfig, ?assetBackend:IAssetBackend, ?application:Application)
	{
		super();
		if (root != null && root.parent != null)
		{
			throw new StateError("A Graphaxe window root must not already belong to another display tree.");
		}

		this.application = application != null ? application : Application.current;
		if (this.application == null)
		{
			throw new StateError("gx.runtime.Window requires an active Lime Application.");
		}

		this.root = root;
		this.assetBackend = assetBackend;
		this.config = config != null ? cloneConfig(config) : null;
		this.assetCatalogValue = resolveInheritedAssetCatalog();
		mainLoopDriver = new MainLoopDriver();
		if (managedHostCallbackDepth > 0)
		{
			pendingNativeWindowCreation = true;
			pendingNativeWindowAttributes = prepareWindowAttributes(attributes);
			queueDeferredHostAction(__completePendingNativeWindowCreation);
		}
		else
		{
			__completeNativeWindowCreation(prepareWindowAttributes(attributes));
		}
	}

	private function __completePendingNativeWindowCreation():Void
	{
		if (disposed || !pendingNativeWindowCreation) return;
		var attributes = pendingNativeWindowAttributes;
		pendingNativeWindowAttributes = null;
		pendingNativeWindowCreation = false;
		__completeNativeWindowCreation(attributes);
		if (pendingFocusRequest)
		{
			pendingFocusRequest = false;
			focus();
		}
	}

	private function __completeNativeWindowCreation(attributes:WindowAttributes):Void
	{
		nativeWindow = application.createWindow(attributes);
		if (nativeWindow == null)
		{
			throw new StateError("Failed to create a Lime window for gx.runtime.Window.");
		}
		__applyPendingSizeConstraints();
		__adoptHtml5ManagedScalePolicy();
		captureWindowedFullscreenSizingState();
		// Before anything is told of the window, as whoever is may set it anew
		var settings = pendingNativeWindowSettings;
		pendingNativeWindowSettings = [];
		for (setting in settings) setting();
		__attachManagedListeners();
		__register(this);
	}

	/**
	 * Makes a setting once the native window is there, when that is still to be created: a window that is opened from an event
	 * gets it only after the event. There is nothing to set once this is disposed.
	 */
	private function whenNativeWindowIsThere(setting:Void->Void):Void
	{
		if (pendingNativeWindowCreation) pendingNativeWindowSettings.push(setting);
	}

	/**
	 * Looks up a managed window by native identifier.
	 *
	 * @param id Native Lime window identifier.
	 * @return The matching Graphaxe window, or `null` when it is unknown.
	 */
	public static function getById(id:Int):Window
	{
		return windowsById.get(id);
	}

	/**
	 * Makes this window and its runtime current for subsequent Graphaxe calls.
	 *
	 * @param makeNativeContextCurrent If `true`, also makes the native GL context current before activating the window.
	 */
	public function activate(makeNativeContextCurrent:Bool = true):Void
	{
		if (disposed) return;
		if (makeNativeContextCurrent) __makeNativeContextCurrent();
		current = this;
		if (runtime != null) GraphaxeRuntime.__setCurrentRuntime(runtime);
	}

	/** Requests that the host close this window. */
	public function close():Void
	{
		if (disposed) return;
		if (pendingNativeWindowCreation)
		{
			pendingNativeWindowCreation = false;
			pendingNativeWindowAttributes = null;
			pendingFocusRequest = false;
			dispose();
			return;
		}
		runOrDeferHostAction(function()
		{
			if (disposed) return;
			if (nativeWindow != null)
			{
				nativeWindow.close();
			}
			else
			{
				dispose();
			}
		});
	}

	/** Requests native focus for this window. Current-window promotion follows the native focus callback. */
	public function focus():Void
	{
		if (disposed) return;
		if (parkedByClose)
		{
			visible = true;
			parkedByClose = false;
		}
		if (pendingNativeWindowCreation)
		{
			pendingFocusRequest = true;
			return;
		}
		runOrDeferHostAction(function()
		{
			if (disposed) return;
			if (nativeWindow != null) nativeWindow.focus();
			else activate(true);
		});
	}

	/**
	 * Moves the window.
	 *
	 * @param x Window x-position in host logical units.
	 * @param y Window y-position in host logical units.
	 */
	public function move(x:Int, y:Int):Void
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> move(x, y));
			return;
		}
		nativeWindow.move(x, y);
	}

	/**
	 * Resizes the window.
	 *
	 * @param width Window width in host logical units.
	 * @param height Window height in host logical units.
	 */
	public function resize(width:Int, height:Int):Void
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> resize(width, height));
			return;
		}
		nativeWindow.resize(width, height);
	}

	/**
	 * Sets the minimum host window size.
	 *
	 * Safe at any lifecycle point: values assigned before the native window exists are stored and
	 * applied when it is created.
	 *
	 * @param width Minimum width in host logical units.
	 * @param height Minimum height in host logical units.
	 */
	public function setMinSize(width:Int, height:Int):Void
	{
		if (nativeWindow == null)
		{
			pendingMinSizeWidth = width;
			pendingMinSizeHeight = height;
			pendingMinSizeRequested = true;
			return;
		}
		nativeWindow.setMinSize(width, height);
	}

	/**
	 * Sets the maximum host window size.
	 *
	 * Safe at any lifecycle point: values assigned before the native window exists are stored and
	 * applied when it is created.
	 *
	 * @param width Maximum width in host logical units.
	 * @param height Maximum height in host logical units.
	 */
	public function setMaxSize(width:Int, height:Int):Void
	{
		if (nativeWindow == null)
		{
			pendingMaxSizeWidth = width;
			pendingMaxSizeHeight = height;
			pendingMaxSizeRequested = true;
			return;
		}
		nativeWindow.setMaxSize(width, height);
	}

	private function __applyPendingSizeConstraints():Void
	{
		if (nativeWindow == null) return;
		if (pendingMinSizeRequested)
		{
			pendingMinSizeRequested = false;
			nativeWindow.setMinSize(pendingMinSizeWidth, pendingMinSizeHeight);
		}
		if (pendingMaxSizeRequested)
		{
			pendingMaxSizeRequested = false;
			nativeWindow.setMaxSize(pendingMaxSizeWidth, pendingMaxSizeHeight);
		}
	}

	/**
	 * Updates the preferred fullscreen mode.
	 *
	 * @param mode Preferred fullscreen style.
	 * @param exclusiveDisplayMode Optional explicit exclusive display mode to use when `mode` is `EXCLUSIVE`.
	 * @return The normalized fullscreen mode preference now stored on the window.
	 */
	public function setFullscreenMode(mode:FullScreenMode, ?exclusiveDisplayMode:DisplayMode):FullScreenMode
	{
		var resolved = FullScreenMode.isValid(mode) ? mode : FullScreenMode.DESKTOP;
		if (nativeWindow == null)
		{
			fullscreenModeValue = resolved == FullScreenMode.EXCLUSIVE ? FullScreenMode.EXCLUSIVE : FullScreenMode.DESKTOP;
			if (exclusiveDisplayMode != null)
			{
				exclusiveDisplayModeValue = cloneDisplayMode(exclusiveDisplayMode);
				exclusiveDisplayModeExplicit = true;
			}
			if (resolved == FullScreenMode.WINDOWED) fullscreen = false;
			return get_fullscreenMode();
		}

		if (resolved == FullScreenMode.WINDOWED)
		{
			nativeWindow.fullscreen = false;
			return FullScreenMode.WINDOWED;
		}

		fullscreenModeValue = resolved == FullScreenMode.EXCLUSIVE ? FullScreenMode.EXCLUSIVE : FullScreenMode.DESKTOP;
		if (resolved == FullScreenMode.EXCLUSIVE && exclusiveDisplayMode != null)
		{
			exclusiveDisplayModeValue = cloneDisplayMode(exclusiveDisplayMode);
			exclusiveDisplayModeExplicit = true;
		}
		else if (!nativeWindow.fullscreen && !exclusiveDisplayModeExplicit)
		{
			captureWindowedFullscreenSizingState();
		}
		if (nativeWindow.fullscreen) applyFullscreenModePreference(fullscreenModeValue, exclusiveDisplayMode);
		return get_fullscreenMode();
	}

	/**
	 * Returns the fitted stage view bounds inside the host window.
	 *
	 * @param out Optional rectangle to reuse.
	 * @return Bounds of the logical stage view in host window coordinates.
	 */
	public function getStageViewBounds(?out:Rectangle):Rectangle
	{
		__ensureHelperState();
		if (out == null) out = stageViewBoundsHelper;
		var width = stageViewWidth;
		var height = stageViewHeight;
		if (width <= 0.0 || height <= 0.0)
		{
			var stageWidth = runtime != null && runtime.stage != null ? runtime.stage.stageWidth : (config != null ? config.stageWidth : 0);
			var stageHeight = runtime != null && runtime.stage != null ? runtime.stage.stageHeight : (config != null ? config.stageHeight : 0);
			width = stageWidth * viewScaleX;
			height = stageHeight * viewScaleY;
		}
		return out.setTo(viewX, viewY, width, height);
	}

	/**
	 * Converts a host window position into stage coordinates.
	 *
	 * @param windowX X-position in host window coordinates.
	 * @param windowY Y-position in host window coordinates.
	 * @param out Optional point to reuse.
	 * @return The corresponding stage-space position.
	 */
	public function windowToStage(windowX:Float, windowY:Float, ?out:Point):Point
	{
		__ensureHelperState();
		if (out == null) out = new Point();
		var scaleX = stageViewWidth != 0.0 ? runtime.stage.stageWidth / stageViewWidth : 1.0;
		var scaleY = stageViewHeight != 0.0 ? runtime.stage.stageHeight / stageViewHeight : 1.0;
		return out.setTo((windowX - viewX) * scaleX, (windowY - viewY) * scaleY);
	}

	/**
	 * Predicts the next mouse tap count for a stage position.
	 *
	 * @param stageX X-position in stage coordinates.
	 * @param stageY Y-position in stage coordinates.
	 * @param button Mouse button index.
	 * @return Predicted tap count.
	 */
	public function predictMouseTapCount(stageX:Float, stageY:Float, button:Int = 0):Int
	{
		return runtime != null ? runtime.predictMouseTapCount(stageX, stageY, button) : 0;
	}

	/** @return Native mouse click count reported by Lime, or `0` when unavailable. */
	public function getNativeMouseClickCount():Int
	{
		return nativeWindow != null ? @:privateAccess nativeWindow.clickCount : 0;
	}

	/**
	 * Updates the native IME or text-input candidate rectangle.
	 *
	 * @param rect Candidate rectangle in window coordinates, or `null` to clear it.
	 */
	public function setTextInputRect(rect:Rectangle):Void
	{
		if (nativeWindow == null)
		{
			var asked = rect != null ? rect.clone() : null;
			whenNativeWindowIsThere(() -> setTextInputRect(asked));
			return;
		}
		var limeRect = rect != null ? new lime.math.Rectangle(rect.x, rect.y, rect.width, rect.height) : null;
		nativeWindow.setTextInputRect(limeRect);
	}

	/**
	 * Tells the keyboard on the screen what kind of text is typed into the window, so that it offers no words for a
	 * password, nor learns it. A field that displays as a password asks for it while it takes text input.
	 *
	 * @param type Kind of text. Set it before text input begins, as the keyboard then opens for it.
	 */
	public function setTextInputType(type:TextInputType):Void
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> setTextInputType(type));
			return;
		}
		nativeWindow.textInputType = type;
	}

	/**
	 * Brings the keyboard on the screen back while text input goes on, as when the user put it away and presses the
	 * field again. Nothing happens where there is no such keyboard, or it is showing.
	 */
	public function showScreenKeyboard():Void
	{
		if (nativeWindow == null || textInputListeners == null || textInputListeners.length == 0) return;
		if (LimeWindow.supportsScreenKeyboard && !nativeWindow.screenKeyboardShown) nativeWindow.textInputEnabled = true;
	}

	/**
	 * Attaches native text-input callbacks to the window.
	 *
	 * @param onTextEdit Callback invoked for composition updates.
	 * @param onTextInput Callback invoked for committed text input.
	 * @param onKeyDown Callback invoked for native key-down events while text input is enabled.
	 */
	public function addTextInputListeners(onTextEdit:String->Int->Int->Void, onTextInput:String->Void, onKeyDown:KeyCode->KeyModifier->Void):Void
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> addTextInputListeners(onTextEdit, onTextInput, onKeyDown));
			return;
		}
		removeTextInputListeners(onTextEdit, onTextInput, onKeyDown);
		nativeWindow.onTextEdit.add(onTextEdit);
		if (textInputListeners == null) textInputListeners = [];
		var listenerSet = new TextInputListenerSet();
		listenerSet.onTextEdit = onTextEdit;
		listenerSet.onTextInput = onTextInput;
		listenerSet.onKeyDown = onKeyDown;
		listenerSet.onNativeTextInput = function(text:String):Void
		{
			// committed text (an IME, the emoji picker) can arrive without a key event; it is input all the same
			if (runtime != null) runtime.noteInput();
			if (shouldSuppressCommittedTextInput(text))
			{
				suppressedTextInputKeyCode = null;
				return;
			}
			if (listenerSet.onTextInput != null)
			{
				listenerSet.onTextInput(text);
			}
		};
		nativeWindow.onTextInput.add(listenerSet.onNativeTextInput);
		listenerSet.onNativeKeyDown = function(nextKeyCode:KeyCode, nextModifier:KeyModifier):Void
		{
			if (shouldSuppressTextInputKeyDown(nextKeyCode)) return;
			if (listenerSet.onKeyDown != null)
			{
				listenerSet.onKeyDown(nextKeyCode, nextModifier);
			}
		};
		nativeWindow.onKeyDown.add(listenerSet.onNativeKeyDown);
		textInputListeners.push(listenerSet);
		if (!nativeWindow.onTextEdit.has(onWindowTextEdit)) nativeWindow.onTextEdit.add(onWindowTextEdit);
		nativeWindow.textInputEnabled = textInputListeners.length > 0;
	}

	/** An IME composition changed: input, so an idle-paced window returns to its full frame rate. */
	private function onWindowTextEdit(text:String, start:Int, length:Int):Void
	{
		if (runtime != null) runtime.noteInput();
	}

	/**
	 * Removes native text-input callbacks from the window.
	 *
	 * @param onTextEdit Composition callback to remove.
	 * @param onTextInput Text input callback to remove.
	 * @param onKeyDown Key-down callback to remove.
	 */
	public function removeTextInputListeners(onTextEdit:String->Int->Int->Void, onTextInput:String->Void, onKeyDown:KeyCode->KeyModifier->Void):Void
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> removeTextInputListeners(onTextEdit, onTextInput, onKeyDown));
			return;
		}
		nativeWindow.onTextEdit.remove(onTextEdit);
		if (textInputListeners != null)
		{
			var index = textInputListeners.length - 1;
			while (index >= 0)
			{
				var listenerSet = textInputListeners[index];
				if (listenerSet != null
					&& listenerSet.onTextEdit == onTextEdit
					&& listenerSet.onTextInput == onTextInput
					&& listenerSet.onKeyDown == onKeyDown)
				{
					if (listenerSet.onNativeKeyDown != null)
					{
						nativeWindow.onKeyDown.remove(listenerSet.onNativeKeyDown);
					}
					if (listenerSet.onNativeTextInput != null)
					{
						nativeWindow.onTextInput.remove(listenerSet.onNativeTextInput);
					}
					textInputListeners.splice(index, 1);
				}
				index--;
			}
			if (textInputListeners.length == 0) textInputListeners = null;
		}
		if (textInputListeners == null) nativeWindow.onTextEdit.remove(onWindowTextEdit);
		nativeWindow.textInputEnabled = textInputListeners != null && textInputListeners.length > 0;
	}

	/** Forces the window to recompute and dispatch its current viewport layout. */
	public function refreshViewport():Void
	{
		if (disposed || nativeWindow == null) return;
		activate(true);
		if (!initialized) ensureInitialized();
		if (runtime != null && !runtime.faulted)
		{
			updateViewport();
		}
		dispatchWindowResize(nativeWindow.width, nativeWindow.height);
	}

	/** Disposes the hosted runtime and closes the window. `Event.CLOSE` isn't dispatched, and `parkOnClose` doesn't keep it. */
	public function dispose():Void
	{
		if (disposed) return;
		// Keep this runtime/window current through GPU resource teardown. Removing
		// the owner first promotes another window (or null) inside disposal hooks.
		if (!managedExternally && (runtime != null || device != null)) activate(true);
		disposed = true;
		pendingNativeWindowCreation = false;
		pendingNativeWindowAttributes = null;
		pendingFocusRequest = false;

		if (!managedExternally)
		{
			__detachManagedListeners();
		}

		if (!managedExternally)
		{
			if (runtime != null)
			{
				runtime.dispose();
			}

			if (device != null)
			{
				device.dispose();
			}
		}

		if (runtime != null) runtime.__setWindow(null);
		__unregister(this);
		if (!managedExternally)
		{
			runtime = null;
			device = null;
			if (current != null) current.activate(true);
		}

		// It has nobody else to close it, unless that is what this comes from
		var host = managedExternally || nativeCloseDispatching ? null : nativeWindow;
		assetBackend = null;
		config = null;
		root = null;
		nativeWindow = null;
		application = null;
		removeEventListeners();
		if (host != null) runOrDeferHostAction(() -> host.close());
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private static function __registerExisting(application:Application, nativeWindow:LimeWindow, runtime:GraphaxeRuntime, device:RenderDevice, config:GraphaxeConfig,
			assetBackend:IAssetBackend, root:DisplayObject):Window
	{
		var existing = nativeWindow != null ? windowsById.get(nativeWindow.id) : null;
		if (existing != null)
		{
			existing.application = application;
			existing.nativeWindow = nativeWindow;
			existing.runtime = runtime;
			existing.device = device;
			existing.config = config;
			existing.assetBackend = assetBackend;
			existing.assetCatalogValue = runtime != null && runtime.assets != null ? runtime.assets.catalog : existing.resolveInheritedAssetCatalog();
			existing.root = root;
			existing.managedExternally = true;
			existing.initialized = runtime != null && device != null;
			existing.__ensureHelperState();
			existing.__adoptHtml5ManagedScalePolicy();
			if (existing.mainLoopDriver == null) existing.mainLoopDriver = new MainLoopDriver();
			existing.mainLoopDriver.reset();
			if (runtime != null) runtime.__setWindow(existing);
			if (runtime != null) runtime.__setMainLoopSettingsApplier(existing.applyMainLoopSettings);
			if (runtime != null && GraphaxeRuntime.current == runtime) current = existing;
			return existing;
		}

		// Made without its constructor: as a dispatcher it needs none.
		var wrapper:Window = Type.createEmptyInstance(Window);
		wrapper.application = application;
		wrapper.nativeWindow = nativeWindow;
		wrapper.runtime = runtime;
		wrapper.device = device;
		wrapper.config = config;
		wrapper.assetBackend = assetBackend;
		wrapper.assetCatalogValue = runtime != null && runtime.assets != null ? runtime.assets.catalog : wrapper.resolveInheritedAssetCatalog();
		wrapper.root = root;
		wrapper.managedExternally = true;
		wrapper.initialized = runtime != null && device != null;
		wrapper.__ensureHelperState();
		wrapper.__adoptHtml5ManagedScalePolicy();
		wrapper.mainLoopDriver = new MainLoopDriver();
		wrapper.mainLoopDriver.reset();
		if (runtime != null) runtime.__setWindow(wrapper);
		if (runtime != null) runtime.__setMainLoopSettingsApplier(wrapper.applyMainLoopSettings);
		__register(wrapper);
		if (runtime != null && GraphaxeRuntime.current == runtime) current = wrapper;
		return wrapper;
	}

	private static function __register(window:Window):Void
	{
		if (window == null || window.nativeWindow == null) return;
		var existing = windowsById.get(window.nativeWindow.id);
		if (existing == window) return;
		if (existing != null) __unregister(existing);
		windows.push(window);
		windowsById.set(window.nativeWindow.id, window);
		ensureGlobalDeviceListeners();
		__refreshGlobalSensorListeners();
	}

	private static function __unregister(window:Window):Void
	{
		if (window == null) return;
		var shouldPromoteCurrent = current == window || (window.runtime != null && GraphaxeRuntime.current == window.runtime);
		if (window.nativeWindow != null) windowsById.remove(window.nativeWindow.id);
		windows.remove(window);
		if (shouldPromoteCurrent)
		{
			var fallback = __findFallbackCurrentWindow(window);
			current = fallback;
			GraphaxeRuntime.__setCurrentRuntime(fallback != null ? fallback.runtime : null);
		}
	}

	private static function __findFallbackCurrentWindow(excluding:Window):Window
	{
		var fallbackWithoutRuntime:Window = null;

		for (index in 0...windows.length)
		{
			var candidate = windows[windows.length - 1 - index];
			if (candidate == null || candidate == excluding || candidate.disposed) continue;
			if (candidate.runtime != null && !candidate.runtime.faulted) return candidate;
			if (fallbackWithoutRuntime == null) fallbackWithoutRuntime = candidate;
		}

		return fallbackWithoutRuntime;
	}

	private function __ensureHelperState():Void
	{
		if (stageViewLayout == null) stageViewLayout = new StageViewLayout();
		if (stageViewBoundsHelper == null) stageViewBoundsHelper = new Rectangle();
		if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
		if (cursorValue == null) cursorValue = MouseCursor.DEFAULT;
		if (Math.isNaN(renderScaleX) || renderScaleX == 0.0) renderScaleX = 1.0;
		if (Math.isNaN(renderScaleY) || renderScaleY == 0.0) renderScaleY = 1.0;
		if (Math.isNaN(viewScaleX) || viewScaleX == 0.0) viewScaleX = 1.0;
		if (Math.isNaN(viewScaleY) || viewScaleY == 0.0) viewScaleY = 1.0;
	}

	private function __attachManagedListeners():Void
	{
		if (application != null) application.onUpdate.add(onApplicationUpdate);
		if (nativeWindow == null) return;

		nativeWindow.onActivate.add(onWindowActivate);
		nativeWindow.onClose.add(onWindowClose);
		nativeWindow.onDeactivate.add(onWindowDeactivate);
		nativeWindow.onFocusIn.add(onWindowFocusIn);
		nativeWindow.onFocusOut.add(onWindowFocusOut);
		nativeWindow.onKeyDown.add(onWindowKeyDown);
		nativeWindow.onKeyUp.add(onWindowKeyUp);
		nativeWindow.onLeave.add(onWindowLeave);
		nativeWindow.onMouseDown.add(onWindowMouseDown);
		nativeWindow.onMouseMove.add(onWindowMouseMove);
		nativeWindow.onMouseUp.add(onWindowMouseUp);
		nativeWindow.onMouseWheel.add(onWindowMouseWheel);
		nativeWindow.onDropFile.add(onWindowDropFile);
		nativeWindow.onRender.add(onWindowRender);
		nativeWindow.onRenderContextLost.add(onWindowRenderContextLost);
		nativeWindow.onRenderContextRestored.add(onWindowRenderContextRestored);
		nativeWindow.onResize.add(onWindowResize);
		for (signal in [nativeWindow.onExpose, nativeWindow.onRestore, nativeWindow.onMaximize, nativeWindow.onFocusIn, nativeWindow.onActivate])
			if (signal != null) signal.add(onWindowNeedsPresent);
		nativeWindow.onResize.add(onWindowResizeNeedsPresent);
		if (nativeWindow.onRenderContextRestored != null) nativeWindow.onRenderContextRestored.add(onWindowContextNeedsPresent);
		__attachHtml5DropBridge();
	}

	private function __detachManagedListeners():Void
	{
		if (application != null) application.onUpdate.remove(onApplicationUpdate);
		if (nativeWindow == null) return;

		nativeWindow.onActivate.remove(onWindowActivate);
		if (nativeCloseDispatching)
		{
			// Lime dispatches over its live listener array. Removing this listener here
			// skips the following application cleanup, leaving a closed host registered.
			var closingHost = nativeWindow;
			queueDeferredHostAction(function() closingHost.onClose.remove(onWindowClose));
		}
		else nativeWindow.onClose.remove(onWindowClose);
		nativeWindow.onDeactivate.remove(onWindowDeactivate);
		nativeWindow.onFocusIn.remove(onWindowFocusIn);
		nativeWindow.onFocusOut.remove(onWindowFocusOut);
		nativeWindow.onKeyDown.remove(onWindowKeyDown);
		nativeWindow.onKeyUp.remove(onWindowKeyUp);
		nativeWindow.onLeave.remove(onWindowLeave);
		nativeWindow.onMouseDown.remove(onWindowMouseDown);
		nativeWindow.onMouseMove.remove(onWindowMouseMove);
		nativeWindow.onMouseUp.remove(onWindowMouseUp);
		nativeWindow.onMouseWheel.remove(onWindowMouseWheel);
		nativeWindow.onDropFile.remove(onWindowDropFile);
		nativeWindow.onRender.remove(onWindowRender);
		nativeWindow.onRenderContextLost.remove(onWindowRenderContextLost);
		nativeWindow.onRenderContextRestored.remove(onWindowRenderContextRestored);
		nativeWindow.onResize.remove(onWindowResize);
		for (signal in [nativeWindow.onExpose, nativeWindow.onRestore, nativeWindow.onMaximize, nativeWindow.onFocusIn, nativeWindow.onActivate])
			if (signal != null) signal.remove(onWindowNeedsPresent);
		nativeWindow.onResize.remove(onWindowResizeNeedsPresent);
		if (nativeWindow.onRenderContextRestored != null) nativeWindow.onRenderContextRestored.remove(onWindowContextNeedsPresent);
		__detachHtml5DropBridge();
	}

	private function __attachHtml5DropBridge():Void
	{
		#if (js && html5)
		if (html5ManagedDropAttached || nativeWindow == null || nativeWindow.element == null) return;
		nativeWindow.element.addEventListener("drop", onHtml5ManagedDrop, true);
		html5ManagedDropAttached = true;
		#end
	}

	private function __detachHtml5DropBridge():Void
	{
		#if (js && html5)
		if (!html5ManagedDropAttached || nativeWindow == null || nativeWindow.element == null) return;
		nativeWindow.element.removeEventListener("drop", onHtml5ManagedDrop, true);
		html5ManagedDropAttached = false;
		#end
	}

	private function ensureInitialized():Void
	{
		if (disposed || initialized || nativeWindow == null || nativeWindow.context == null) return;

		activate(true);
		config = resolveGraphaxeConfig();
		device = RenderDeviceFactory.create(config != null ? config.renderBackend : null, nativeWindow);
		if (assetBackend == null) assetBackend = new LimeAssetBackend();
		runtime = new GraphaxeRuntime(config, function() return root, cast device.context, assetBackend, assetCatalogValue, true);
		if (assetCatalogValue == null) assetCatalogValue = resolveInheritedAssetCatalog();
		runtime.assets.setCatalog(assetCatalogValue);
		runtime.__setWindow(this);
		runtime.__setMainLoopSettingsApplier(applyMainLoopSettings);
		// Attach only after the window back-reference exists so ADDED_TO_STAGE handlers
		// observe this window through stage.window instead of null or the previous current.
		runtime.__attachDeferredRoot();
		if (themeValue != null) runtime.theme = themeValue;
		updateViewport();
		captureWindowedFullscreenSizingState();
		runtime.primeGraphicsCapabilities();
		applyMainLoopSettings();
		initialized = true;
	}

	private function onApplicationUpdate(deltaTime:Int):Void
	{
		runManagedHostCallback(function()
		{
			if (disposed || parkedByClose) return;
			if (pendingCloseDispose)
			{
				pendingCloseDispose = false;
				dispose();
				return;
			}
			try
			{
				activate(true);
				ensureInitialized();
				if (runtime != null && !runtime.faulted)
				{
					if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
					mainLoopDriver.advanceFromHostUpdate(runtime, TimeTools.millisecondsToSeconds(deltaTime));
					if (cursorStale) refreshCursor();
				}
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.UPDATE, error);
			}
		});
	}

	private function __adoptHtml5ManagedScalePolicy():Void
	{
		#if (js && html5)
		if (nativeWindow == null) return;
		var backend:Dynamic = @:privateAccess nativeWindow.__backend;
		if (backend == null) return;

		var hostElement:Dynamic = nativeWindow.element;
		var hostWidth:Float = hostElement != null ? hostElement.clientWidth : Browser.window.innerWidth;
		var hostHeight:Float = hostElement != null ? hostElement.clientHeight : Browser.window.innerHeight;
		if (hostWidth <= 0.0) hostWidth = nativeWindow.width > 0 ? nativeWindow.width : (config != null ? config.stageWidth : 320);
		if (hostHeight <= 0.0) hostHeight = nativeWindow.height > 0 ? nativeWindow.height : (config != null ? config.stageHeight : 480);

		var resolvedWidth = Std.int(Math.max(1, Math.round(hostWidth)));
		var resolvedHeight = Std.int(Math.max(1, Math.round(hostHeight)));
		var resolvedScale = nativeWindow.scale > 0.0 ? nativeWindow.scale : 1.0;

		@:privateAccess backend.resizeElement = true;
		@:privateAccess backend.setWidth = 0;
		@:privateAccess backend.setHeight = 0;
		@:privateAccess backend.cacheElementWidth = hostWidth;
		@:privateAccess backend.cacheElementHeight = hostHeight;
		@:privateAccess nativeWindow.__width = resolvedWidth;
		@:privateAccess nativeWindow.__height = resolvedHeight;

		var canvas:Dynamic = backend.canvas;
		if (canvas != null)
		{
			canvas.width = Math.round(resolvedWidth * resolvedScale);
			canvas.height = Math.round(resolvedHeight * resolvedScale);
			canvas.style.width = resolvedWidth + "px";
			canvas.style.height = resolvedHeight + "px";
			canvas.style.marginLeft = "0px";
			canvas.style.marginTop = "0px";
		}

		var div:Dynamic = backend.div;
		if (div != null)
		{
			div.style.width = resolvedWidth + "px";
			div.style.height = resolvedHeight + "px";
			div.style.marginLeft = "0px";
			div.style.marginTop = "0px";
		}
		#end
	}

	private function onWindowActivate():Void
	{
		runManagedHostCallback(function()
		{
			activate(true);
			dispatchEventWith(Event.ACTIVATE);
		});
	}

	private function onWindowClose():Void
	{
		runManagedHostCallback(function()
		{
			if (disposed || pendingCloseDispose)
			{
				return;
			}

			if (parkOnClose && nativeWindow != null)
			{
				nativeWindow.onClose.cancel();
				dispatchEventWith(Event.CLOSE);
				parkedByClose = true;
				mouseIsDown = false;
				activeMouseButton = 0;
				if (runtime != null && !runtime.faulted)
				{
					runtime.resetInputState();
				}
				if (mainLoopDriver != null) mainLoopDriver.reset();
				resetCursor();
				try nativeWindow.visible = false catch (_:Dynamic) {}
				return;
			}

			dispatchEventWith(Event.CLOSE);
			activate(true);
			nativeCloseDispatching = true;
			dispose();
			nativeCloseDispatching = false;
		});
	}

	private function onWindowDeactivate():Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = false;
			activeMouseButton = 0;
			if (runtime != null && !runtime.faulted)
			{
				runtime.resetInputState();
			}
			if (mainLoopDriver != null) mainLoopDriver.reset();
			resetCursor();
			dispatchEventWith(Event.DEACTIVATE);
		});
	}

	private function onWindowFocusIn():Void
	{
		runManagedHostCallback(function()
		{
			activate(true);
			dispatchEventWith(Event.FOCUS_IN);
		});
	}

	private function onWindowFocusOut():Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = false;
			activeMouseButton = 0;
			if (runtime != null && !runtime.faulted)
			{
				runtime.resetInputState();
			}
			if (mainLoopDriver != null) mainLoopDriver.reset();
			resetCursor();
			dispatchEventWith(Event.FOCUS_OUT);
		});
	}

	private function onWindowKeyDown(keyCode:KeyCode, modifier:KeyModifier):Void
	{
		runManagedHostCallback(function()
		{
			clearStaleTextInputKeyDownSuppression(keyCode);
			try
			{
				activate(true);
				ensureInitialized();
				var keyboardEvent:gx.events.KeyboardEvent = null;
				if (runtime != null && !runtime.faulted)
				{
					keyboardEvent = runtime.handleKey(keyCode, true, modifier.shiftKey, modifier.ctrlKey, modifier.altKey, modifier.metaKey);
				}
				if (keyboardEvent != null && keyboardEvent.defaultPrevented)
				{
					suppressedTextInputKeyCode = cast keyCode;
				}
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	private function onWindowKeyUp(keyCode:KeyCode, modifier:KeyModifier):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				if (suppressedTextInputKeyCode != null && suppressedTextInputKeyCode == cast keyCode)
				{
					suppressedTextInputKeyCode = null;
				}
				activate(true);
				ensureInitialized();
				if (runtime != null && !runtime.faulted)
				{
					runtime.handleKey(keyCode, false, modifier.shiftKey, modifier.ctrlKey, modifier.altKey, modifier.metaKey);
				}
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private inline function __recordManagedKeyDownDefault(keyCode:KeyCode, defaultPrevented:Bool):Void
	{
		clearStaleTextInputKeyDownSuppression(keyCode);
		if (defaultPrevented)
		{
			suppressedTextInputKeyCode = cast keyCode;
		}
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private inline function __recordManagedKeyUp(keyCode:KeyCode):Void
	{
		if (suppressedTextInputKeyCode != null && suppressedTextInputKeyCode == cast keyCode)
		{
			suppressedTextInputKeyCode = null;
		}
	}

	private inline function shouldSuppressTextInputKeyDown(keyCode:KeyCode):Bool
	{
		return suppressedTextInputKeyCode != null && suppressedTextInputKeyCode == cast keyCode;
	}

	private inline function clearStaleTextInputKeyDownSuppression(keyCode:KeyCode):Void
	{
		if (suppressedTextInputKeyCode != null && suppressedTextInputKeyCode != cast keyCode)
		{
			suppressedTextInputKeyCode = null;
		}
	}

	private inline function shouldSuppressCommittedTextInput(text:String):Bool
	{
		if (suppressedTextInputKeyCode == null) return false;
		if (suppressedTextInputKeyCode != KeyCode.RETURN && suppressedTextInputKeyCode != KeyCode.NUMPAD_ENTER) return false;
		return text == "\n" || text == "\r" || text == "\r\n";
	}

	private function onWindowLeave():Void
	{
		runManagedHostCallback(function()
		{
			if (runtime == null || runtime.faulted)
			{
				resetCursor();
				return;
			}
			try
			{
				runtime.enqueueMouseLeftStage();
				resetCursor();
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	private function onWindowMouseDown(x:Float, y:Float, button:MouseButton):Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = true;
			activeMouseButton = normalizeMouseButton(button);
			try
			{
				activate(true);
				ensureInitialized();
				handlePointer(x, y, PointerPhase.BEGAN, activeMouseButton);
				cursorStale = true;
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	private function onWindowMouseMove(x:Float, y:Float):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				activate(true);
				ensureInitialized();
				handlePointer(x, y, mouseIsDown ? PointerPhase.MOVED : PointerPhase.HOVER, mouseIsDown ? activeMouseButton : 0);
				cursorStale = true;
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	private function onWindowMouseUp(x:Float, y:Float, button:Int):Void
	{
		runManagedHostCallback(function()
		{
			mouseIsDown = false;
			var resolvedButton = normalizeMouseButton(button);
			try
			{
				activate(true);
				ensureInitialized();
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

	private function onWindowMouseWheel(deltaX:Float, deltaY:Float, deltaMode:MouseWheelMode):Void
	{
		runManagedHostCallback(function()
		{
			try
			{
				activate(true);
				ensureInitialized();
				if (runtime != null && !runtime.faulted)
				{
					runtime.handleMouseWheel(deltaX, deltaY, convertMouseWheelMode(deltaMode));
				}
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	private function onWindowDropFile(path:String):Void
	{
		var rawPayload:Dynamic = path;
		#if !(js && html5)
		dispatchEvent(DragDropTools.createDragDropEventFromNativePayload(rawPayload));
		#end
		dispatchEvent(DragDropTools.createFileDropEventFromNativePayload(rawPayload));
	}

	#if (js && html5)
	private function onHtml5ManagedDrop(event:DragEvent):Void
	{
		if (disposed || event == null) return;
		var dropEvent = DragDropTools.createDragDropEventFromHtml5DataTransfer(event.dataTransfer);
		if (!dropEvent.hasFiles && !dropEvent.hasText && !dropEvent.hasHtml && !dropEvent.hasUriList) return;
		dispatchEvent(dropEvent);
		if (event.cancelable) event.preventDefault();
	}
	#end

	/** The window's contents may be gone or stale (exposed, restored, resized): draw the next frame. */
	private function onWindowNeedsPresent():Void
	{
		if (runtime != null) runtime.requestPresent();
	}

	private function onWindowResizeNeedsPresent(_:Int, _:Int):Void
	{
		onWindowNeedsPresent();
	}

	private function onWindowContextNeedsPresent(_:LimeRenderContext):Void
	{
		onWindowNeedsPresent();
	}

	private function onWindowRender(context:LimeRenderContext):Void
	{
		runManagedHostCallback(function()
		{
			if (disposed || pendingCloseDispose || parkedByClose)
			{
				if (parkedByClose && nativeWindow != null) nativeWindow.onRender.cancel();
				return;
			}
			try
			{
				if (!initialized) ensureInitialized();
				else activate(true);
				if (runtime == null || runtime.faulted) return;
				if (mainLoopDriver == null) mainLoopDriver = new MainLoopDriver();
				mainLoopDriver.advanceFromPresentationTick(runtime);
				if (cursorStale) refreshCursor();
				// An unchanged frame is neither drawn nor presented when the app opts in (GraphaxeRuntime.skipUnchangedFrames).
				if (!runtime.needsFrame())
				{
					nativeWindow.onRender.cancel();
					return;
				}
				runtime.render(createHostTransform(), config.autoClear);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.RENDER, error);
			}
		});
	}

	private function onWindowRenderContextLost():Void
	{
		runManagedHostCallback(function() {
			try {if (runtime != null) runtime.suspendContext();}
			catch (error:Dynamic) handleUncaughtError(UncaughtErrorPhase.CONTEXT_LOSS, error);
		});
	}

	private function onWindowRenderContextRestored(context:LimeRenderContext):Void
	{
		if (runtime == null || runtime.faulted) return;
		try
		{
			activate(true);
			runtime.restoreContext();
		}
		catch (error:Dynamic)
		{
			handleUncaughtError(UncaughtErrorPhase.CONTEXT_RESTORE, error);
		}
	}

	private function onWindowResize(width:Int, height:Int):Void
	{
		runManagedHostCallback(function()
		{
			if (disposed || pendingCloseDispose) return;
			try
			{
				activate(true);
				if (runtime != null && !runtime.faulted)
				{
					updateViewport();
				}
				if (nativeWindow != null && !nativeWindow.fullscreen) captureWindowedFullscreenSizingState();
				dispatchWindowResize(width, height);
			}
			catch (error:Dynamic)
			{
				handleUncaughtError(UncaughtErrorPhase.RESIZE, error);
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
			resolved = new GraphaxeConfig(stageWidth, stageHeight, resolveClearColor(), 1.0, nativeWindow != null ? nativeWindow.scale : 1.0, true,
				resolveCurrentAntialiasing());
		}

		if (resolved.stageWidth <= 0)
		{
			resolved.stageWidth = measureStageWidth();
		}

		if (resolved.stageHeight <= 0)
		{
			resolved.stageHeight = measureStageHeight();
		}

		if (resolved.contentScaleFactor <= 0.0 && nativeWindow != null)
		{
			resolved.contentScaleFactor = nativeWindow.scale;
		}

		if (resolved.antialiasing <= 0)
		{
			resolved.antialiasing = resolveCurrentAntialiasing();
		}

		if (resolved.mainLoop == null)
		{
			resolved.mainLoop = new MainLoopSettings();
		}

		return resolved;
	}

	private function resolveInheritedAssetCatalog():AssetCatalog
	{
		if (assetCatalogValue != null) return assetCatalogValue;

		var graphaxeApplication:GraphaxeApplication = Std.isOfType(application, GraphaxeApplication) ? cast application : null;
		if (graphaxeApplication != null)
		{
			var projectCatalog = graphaxeApplication.getProjectAssetCatalog();
			if (projectCatalog != null) return projectCatalog;
		}

		var activeRuntime = GraphaxeRuntime.current;
		if (activeRuntime != null && activeRuntime.assets != null && (activeRuntime.window == null || activeRuntime.window.application == application))
		{
			var currentCatalog = activeRuntime.assets.catalog;
			if (currentCatalog != null) return currentCatalog;
		}

		return null;
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private function __setInheritedAssetCatalog(value:AssetCatalog):Void
	{
		assetCatalogValue = value;
		if (runtime != null) runtime.assets.setCatalog(value);
	}

	private function applyMainLoopSettings():Void
	{
		var settings = runtime != null ? runtime.mainLoop : (config != null ? config.mainLoop : new MainLoopSettings());
		MainLoopBridge.apply(application, nativeWindow, settings);
		MainLoopBridge.applyMetrics(device, runtime, settings);
		if (mainLoopDriver != null) mainLoopDriver.reset();
	}

	private function measureStageWidth():Int
	{
		var measured = root != null ? Math.ceil(root.getLocalBoundsWidth()) : 0;
		if (measured <= 0 && nativeWindow != null) measured = nativeWindow.width;
		return measured > 0 ? measured : 320;
	}

	private function measureStageHeight():Int
	{
		var measured = root != null ? Math.ceil(root.getLocalBoundsHeight()) : 0;
		if (measured <= 0 && nativeWindow != null) measured = nativeWindow.height;
		return measured > 0 ? measured : 480;
	}

	private function resolveClearColor():Int
	{
		if (nativeWindow != null && nativeWindow.context != null && nativeWindow.context.attributes != null && nativeWindow.context.attributes.background != null)
		{
			return nativeWindow.context.attributes.background;
		}

		return 0x101820;
	}

	private function resolveCurrentAntialiasing():Int
	{
		if (nativeWindow != null && nativeWindow.context != null && nativeWindow.context.attributes != null && nativeWindow.context.attributes.antialiasing != null)
		{
			return normalizeAntialiasing(nativeWindow.context.attributes.antialiasing);
		}

		return 0;
	}

	private function prepareWindowAttributes(?attributes:WindowAttributes):WindowAttributes
	{
		var resolved = cloneWindowAttributes(attributes);
		if (resolved == null) resolved = {};
		if (resolved.context == null) resolved.context = {};
		if (config != null)
		{
			var requestedContextType = RenderBackendTools.toContextType(config.renderBackend);
			if (requestedContextType != null) resolved.context.type = requestedContextType;
		}
		if (resolved != null && resolved.context != null && resolved.context.antialiasing != null)
		{
			if (config != null) config.antialiasing = normalizeAntialiasing(resolved.context.antialiasing);
			return resolved;
		}

		var requested = config != null ? normalizeAntialiasing(config.antialiasing) : 0;
		if (requested <= 0) return resolved != null ? resolved : {};

		resolved.context.antialiasing = requested;
		return resolved;
	}

	private function updateViewport():Void
	{
		if (runtime == null || nativeWindow == null) return;

		var layout = stageViewLayout.configure(nativeWindow.width, nativeWindow.height, nativeWindow.scale, config.stageWidth, config.stageHeight, config.scaleMode,
			config.stageAlign);
		__syncManagedLayout(layout.viewX, layout.viewY, layout.viewWidth, layout.viewHeight, layout.stageScaleX, layout.stageScaleY, layout.renderX, layout.renderY,
			layout.renderScaleX, layout.renderScaleY);
		runtime.applyViewLayout(layout.stageWidth, layout.stageHeight, layout.viewWidth, layout.viewHeight, layout.viewportX, layout.viewportY, layout.viewportWidth,
			layout.viewportHeight, nativeWindow.scale, layout.contentScaleFactor);
	}

	private function createHostTransform():Matrix
	{
		return new Matrix(renderScaleX, 0, 0, renderScaleY, renderX, renderY);
	}

	private inline function dispatchWindowResize(width:Int, height:Int):Void
	{
		dispatchEvent(new ResizeEvent(width, height, nativeWindow != null ? nativeWindow.scale : 1.0));
	}

	private function handlePointer(x:Float, y:Float, phase:PointerPhase, button:Int):Void
	{
		if (runtime == null || nativeWindow == null) return;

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
		if (runtime == null || nativeWindow == null) return;
		var normalized = touch.x >= 0.0 && touch.x <= 1.0 && touch.y >= 0.0 && touch.y <= 1.0;
		var touchX = normalized ? touch.x * nativeWindow.width : touch.x;
		var touchY = normalized ? touch.y * nativeWindow.height : touch.y;
		// Only a touch's start is turned away outside the view. One that began on the stage still moves and ends out there,
		// in a letterbox bar: without its end, whatever it holds would stay held.
		var outside = touchX < viewX || touchY < viewY || touchX > viewX + stageViewWidth || touchY > viewY + stageViewHeight;
		if (outside && phase == TouchPhase.BEGAN) return;

		var stageX = (touchX - viewX) / viewScaleX;
		var stageY = (touchY - viewY) / viewScaleY;
		runtime.touchProcessor.enqueue(touch.id, cancelled ? TouchPhase.CANCELLED : phase, stageX, stageY, touch.pressure, 1.0, 1.0, false, false, false, false,
			cancelled);
	}

	private inline function refreshCursor():Void
	{
		cursorStale = false;
		__refreshMouseCursor();
	}

	private inline function resetCursor():Void
	{
		cursor = Mouse.resolveWindowCursor(null);
	}

	@:allow(gx.ui.Mouse)
	private inline function __refreshMouseCursor():Void
	{
		cursor = Mouse.resolveWindowCursor(runtime);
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

	private static function ensureGlobalDeviceListeners():Void
	{
		if (!globalDeviceListenersAttached)
		{
			globalDeviceListenersAttached = true;
			Gamepad.onConnect.add(onGlobalGamepadConnect);
			Joystick.onConnect.add(onGlobalJoystickConnect);
			for (gamepad in Gamepad.devices)
			{
				attachGamepadListeners(gamepad);
			}
			for (joystick in Joystick.devices)
			{
				attachJoystickListeners(joystick);
			}
		}

		if (!globalTouchListenersAttached)
		{
			globalTouchListenersAttached = true;
			Touch.onCancel.add(onGlobalTouchCancel);
			Touch.onEnd.add(onGlobalTouchEnd);
			Touch.onMove.add(onGlobalTouchMove);
			Touch.onStart.add(onGlobalTouchStart);
		}
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private static function __refreshGlobalSensorListeners():Void
	{
		for (sensor in Sensor.getSensors())
		{
			if (sensor != null && !sensorListeners.exists(sensor.id))
			{
				attachSensorListeners(sensor);
			}
		}
	}

	private static function onGlobalTouchCancel(touch:Touch):Void
	{
		dispatchGlobalTouch(touch, TouchPhase.ENDED, true);
	}

	private static function onGlobalTouchEnd(touch:Touch):Void
	{
		dispatchGlobalTouch(touch, TouchPhase.ENDED, false);
	}

	private static function onGlobalTouchMove(touch:Touch):Void
	{
		dispatchGlobalTouch(touch, TouchPhase.MOVED, false);
	}

	private static function onGlobalTouchStart(touch:Touch):Void
	{
		dispatchGlobalTouch(touch, TouchPhase.BEGAN, false);
	}

	private static function dispatchGlobalTouch(touch:Touch, phase:TouchPhase, cancelled:Bool):Void
	{
		runManagedHostCallback(function()
		{
			var targetWindow = resolveHostEventWindow();
			if (targetWindow == null || targetWindow.managedExternally || targetWindow.runtime == null || targetWindow.runtime.faulted) return;
			try
			{
				targetWindow.activate(true);
				targetWindow.ensureInitialized();
				targetWindow.handleTouch(touch, phase, cancelled);
			}
			catch (error:Dynamic)
			{
				targetWindow.handleUncaughtError(UncaughtErrorPhase.INPUT, error);
			}
		});
	}

	private static function onGlobalGamepadConnect(gamepad:Gamepad):Void
	{
		attachGamepadListeners(gamepad);
		dispatchHostWindowEvent(new GamepadEvent(GamepadEvent.CONNECT, gamepad.id, gamepad.guid, gamepad.name));
	}

	private static function attachGamepadListeners(gamepad:Gamepad):Void
	{
		if (gamepad == null || gamepadListeners.exists(gamepad.id)) return;
		var listeners = new GamepadListenerSet();
		listeners.onAxisMove = function(axis:GamepadAxis, value:Float):Void
		{
			dispatchHostWindowEvent(new GamepadEvent(GamepadEvent.AXIS_MOVE, gamepad.id, gamepad.guid, gamepad.name, cast axis, -1, value));
		};
		listeners.onButtonDown = function(button:GamepadButton):Void
		{
			dispatchHostWindowEvent(new GamepadEvent(GamepadEvent.BUTTON_DOWN, gamepad.id, gamepad.guid, gamepad.name, -1, cast button));
		};
		listeners.onButtonUp = function(button:GamepadButton):Void
		{
			dispatchHostWindowEvent(new GamepadEvent(GamepadEvent.BUTTON_UP, gamepad.id, gamepad.guid, gamepad.name, -1, cast button));
		};
		listeners.onDisconnect = function():Void
		{
			dispatchHostWindowEvent(new GamepadEvent(GamepadEvent.DISCONNECT, gamepad.id, gamepad.guid, gamepad.name));
			detachGamepadListeners(gamepad);
		};
		gamepad.onAxisMove.add(listeners.onAxisMove);
		gamepad.onButtonDown.add(listeners.onButtonDown);
		gamepad.onButtonUp.add(listeners.onButtonUp);
		gamepad.onDisconnect.add(listeners.onDisconnect);
		gamepadListeners.set(gamepad.id, listeners);
	}

	private static function detachGamepadListeners(gamepad:Gamepad):Void
	{
		if (gamepad == null) return;
		var listeners = gamepadListeners.get(gamepad.id);
		if (listeners == null) return;
		gamepad.onAxisMove.remove(listeners.onAxisMove);
		gamepad.onButtonDown.remove(listeners.onButtonDown);
		gamepad.onButtonUp.remove(listeners.onButtonUp);
		gamepad.onDisconnect.remove(listeners.onDisconnect);
		gamepadListeners.remove(gamepad.id);
	}

	private static function onGlobalJoystickConnect(joystick:Joystick):Void
	{
		attachJoystickListeners(joystick);
		dispatchHostWindowEvent(new JoystickEvent(JoystickEvent.CONNECT, joystick.id, joystick.guid, joystick.name));
	}

	private static function attachJoystickListeners(joystick:Joystick):Void
	{
		if (joystick == null || joystickListeners.exists(joystick.id)) return;
		var listeners = new JoystickListenerSet();
		listeners.onAxisMove = function(axis:Int, value:Float):Void
		{
			dispatchHostWindowEvent(new JoystickEvent(JoystickEvent.AXIS_MOVE, joystick.id, joystick.guid, joystick.name, axis, -1, value));
		};
		listeners.onButtonDown = function(button:Int):Void
		{
			dispatchHostWindowEvent(new JoystickEvent(JoystickEvent.BUTTON_DOWN, joystick.id, joystick.guid, joystick.name, -1, button));
		};
		listeners.onButtonUp = function(button:Int):Void
		{
			dispatchHostWindowEvent(new JoystickEvent(JoystickEvent.BUTTON_UP, joystick.id, joystick.guid, joystick.name, -1, button));
		};
		listeners.onHatMove = function(hat:Int, position:JoystickHatPosition):Void
		{
			dispatchHostWindowEvent(new JoystickEvent(JoystickEvent.HAT_MOVE, joystick.id, joystick.guid, joystick.name, -1, -1, 0.0, hat, cast position));
		};
		listeners.onDisconnect = function():Void
		{
			dispatchHostWindowEvent(new JoystickEvent(JoystickEvent.DISCONNECT, joystick.id, joystick.guid, joystick.name));
			detachJoystickListeners(joystick);
		};
		joystick.onAxisMove.add(listeners.onAxisMove);
		joystick.onButtonDown.add(listeners.onButtonDown);
		joystick.onButtonUp.add(listeners.onButtonUp);
		joystick.onHatMove.add(listeners.onHatMove);
		joystick.onDisconnect.add(listeners.onDisconnect);
		joystickListeners.set(joystick.id, listeners);
	}

	private static function detachJoystickListeners(joystick:Joystick):Void
	{
		if (joystick == null) return;
		var listeners = joystickListeners.get(joystick.id);
		if (listeners == null) return;
		joystick.onAxisMove.remove(listeners.onAxisMove);
		joystick.onButtonDown.remove(listeners.onButtonDown);
		joystick.onButtonUp.remove(listeners.onButtonUp);
		joystick.onHatMove.remove(listeners.onHatMove);
		joystick.onDisconnect.remove(listeners.onDisconnect);
		joystickListeners.remove(joystick.id);
	}

	private static function attachSensorListeners(sensor:Sensor):Void
	{
		if (sensor == null || sensorListeners.exists(sensor.id)) return;
		var listeners = new SensorListenerSet();
		listeners.onUpdate = function(x:Float, y:Float, z:Float):Void
		{
			dispatchHostWindowEvent(new SensorEvent(sensor.id, Std.string(sensor.type), x, y, z));
		};
		sensor.onUpdate.add(listeners.onUpdate);
		sensorListeners.set(sensor.id, listeners);
	}

	private static function dispatchHostWindowEvent(event:Event):Void
	{
		runManagedHostCallback(function()
		{
			var targetWindow = resolveHostEventWindow();
			if (targetWindow != null)
			{
				targetWindow.dispatchEvent(event);
			}
		});
	}

	private static function resolveHostEventWindow():Window
	{
		if (current != null && !current.disposed) return current;
		return windows.length > 0 ? windows[0] : null;
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private function __syncManagedLayout(viewX:Float, viewY:Float, viewWidth:Float, viewHeight:Float, viewScaleX:Float, viewScaleY:Float, renderX:Float, renderY:Float,
			renderScaleX:Float, renderScaleY:Float):Void
	{
		this.viewX = viewX;
		this.viewY = viewY;
		stageViewWidth = viewWidth;
		stageViewHeight = viewHeight;
		this.viewScaleX = viewScaleX;
		this.viewScaleY = viewScaleY;
		this.renderX = renderX;
		this.renderY = renderY;
		this.renderScaleX = renderScaleX;
		this.renderScaleY = renderScaleY;
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private inline function __dispatchManagedResize(width:Int, height:Int):Void
	{
		runManagedHostCallback(function()
		{
			dispatchWindowResize(width, height);
		});
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private inline function __dispatchManagedEvent(type:String):Void
	{
		runManagedHostCallback(function()
		{
			dispatchEventWith(type);
		});
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private static inline function __runGraphaxeHostCallback(action:Void->Void):Void
	{
		runManagedHostCallback(action);
	}

	@:allow(gx._internal.lime.GraphaxeApplication)
	private inline function __applyManagedMainLoopSettings():Void
	{
		applyMainLoopSettings();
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

	private function __makeNativeContextCurrent():Void
	{
		#if (!js && !html5)
		if (nativeWindow != null && nativeWindow.context != null && nativeWindow.__backend != null)
		{
			nativeWindow.__backend.render();
		}
		#end
	}

	private static function runOrDeferHostAction(action:Void->Void):Void
	{
		if (action == null) return;
		if (managedHostCallbackDepth > 0)
		{
			queueDeferredHostAction(action);
			return;
		}
		action();
	}

	private static function queueDeferredHostAction(action:Void->Void):Void
	{
		if (action == null) return;
		deferredHostActions.push(action);
		scheduleDeferredHostActionFlush();
	}

	private static function scheduleDeferredHostActionFlush():Void
	{
		if (deferredHostActionFlushScheduled || deferredHostActions.length == 0) return;
		deferredHostActionFlushScheduled = true;
		Timer.delay(flushDeferredHostActions, 0);
	}

	private static function flushDeferredHostActions():Void
	{
		deferredHostActionFlushScheduled = false;
		if (managedHostCallbackDepth > 0)
		{
			scheduleDeferredHostActionFlush();
			return;
		}
		if (deferredHostActions.length == 0) return;

		var pending = deferredHostActions;
		deferredHostActions = [];
		for (action in pending)
		{
			if (action != null) action();
		}
		if (deferredHostActions.length > 0) scheduleDeferredHostActionFlush();
	}

	private static function runManagedHostCallback(action:Void->Void):Void
	{
		if (action == null) return;
		managedHostCallbackDepth++;
		var caughtError:Dynamic = null;
		try
		{
			action();
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}
		managedHostCallbackDepth--;
		if (managedHostCallbackDepth < 0) managedHostCallbackDepth = 0;
		if (managedHostCallbackDepth == 0 && deferredHostActions.length > 0)
		{
			scheduleDeferredHostActionFlush();
		}
		if (caughtError != null) throw caughtError;
	}

	private function get_id():Int
	{
		return nativeWindow != null ? nativeWindow.id : -1;
	}

	private function get_nativeWidth():Int
	{
		return nativeWindow != null ? nativeWindow.width : 0;
	}

	private function get_nativeHeight():Int
	{
		return nativeWindow != null ? nativeWindow.height : 0;
	}

	private function get_pixelRatio():Float
	{
		var viewport = runtime != null ? runtime.__getViewportUnsafe() : null;
		if (viewport != null) return viewport.pixelRatio;
		return nativeWindow != null ? nativeWindow.scale : 1.0;
	}

	private function get_stageViewScale():Float
	{
		return Math.min(viewScaleX, viewScaleY);
	}

	private function get_stageViewScaleX():Float
	{
		return viewScaleX;
	}

	private function get_stageViewScaleY():Float
	{
		return viewScaleY;
	}

	private function get_borderless():Bool
	{
		return nativeWindow != null ? nativeWindow.borderless : false;
	}

	private function set_borderless(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_borderless(value));
			return value;
		}
		nativeWindow.borderless = value;
		return nativeWindow.borderless;
	}

	private function get_display():Display
	{
		return nativeWindow != null ? nativeWindow.display : null;
	}

	private function get_displayMode():DisplayMode
	{
		return nativeWindow != null ? nativeWindow.displayMode : null;
	}

	private function set_displayMode(value:DisplayMode):DisplayMode
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_displayMode(value));
			return value;
		}
		nativeWindow.displayMode = value;
		if (value != null)
		{
			var desktopMode = resolveDesktopDisplayMode(nativeWindow);
			if (desktopMode != null) desktopDisplayModeValue = cloneDisplayMode(desktopMode);
			if (desktopDisplayModeValue != null && displayModesEqual(value, desktopDisplayModeValue))
			{
				fullscreenModeValue = FullScreenMode.DESKTOP;
				exclusiveDisplayModeExplicit = false;
			}
			else
			{
				fullscreenModeValue = FullScreenMode.EXCLUSIVE;
				exclusiveDisplayModeValue = cloneDisplayMode(value);
				exclusiveDisplayModeExplicit = true;
			}
		}
		return nativeWindow.displayMode;
	}

	private function get_fullscreen():Bool
	{
		return nativeWindow != null ? nativeWindow.fullscreen : false;
	}

	private function set_fullscreen(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_fullscreen(value));
			return value;
		}
		if (!value)
		{
			nativeWindow.fullscreen = false;
			captureWindowedFullscreenSizingState();
			return nativeWindow.fullscreen;
		}
		captureWindowedFullscreenSizingState();
		applyFullscreenModePreference(get_fullscreenMode());
		nativeWindow.fullscreen = true;
		return nativeWindow.fullscreen;
	}

	private function get_fullscreenMode():FullScreenMode
	{
		if (!FullScreenMode.isValid(fullscreenModeValue) || fullscreenModeValue == FullScreenMode.WINDOWED) return FullScreenMode.DESKTOP;
		return fullscreenModeValue;
	}

	private function set_fullscreenMode(value:FullScreenMode):FullScreenMode
	{
		return setFullscreenMode(value);
	}

	private function get_scaleMode():ScaleMode
	{
		if (config == null || !ScaleMode.isValid(config.scaleMode)) return ScaleMode.NO_SCALE;
		return config.scaleMode;
	}

	private inline function get_theme():Theme
	{
		return runtime != null ? runtime.theme : (themeValue != null ? themeValue : Theme.current);
	}

	private function set_theme(value:Theme):Theme
	{
		themeValue = value;
		if (runtime != null) return runtime.theme = value;
		return get_theme();
	}

	private inline function getResolvedMainLoopSettings():MainLoopSettings
	{
		if (runtime != null) return runtime.config != null && runtime.config.mainLoop != null ? runtime.config.mainLoop : runtime.mainLoop;
		if (config == null) config = resolveGraphaxeConfig();
		if (config.mainLoop == null) config.mainLoop = new MainLoopSettings();
		return config.mainLoop;
	}

	private inline function get_mainLoop():MainLoopSettings
	{
		return getResolvedMainLoopSettings().clone();
	}

	private function get_cursor():MouseCursor
	{
		return cursorValue != null ? cursorValue : MouseCursor.DEFAULT;
	}

	private function set_cursor(value:MouseCursor):MouseCursor
	{
		cursorValue = value != null ? value : MouseCursor.DEFAULT;
		if (nativeWindow != null)
		{
			Mouse.show(cursorValue, nativeWindow);
		}
		return cursorValue;
	}

	private function get_element():Dynamic
	{
		return nativeWindow != null ? nativeWindow.element : null;
	}

	private function get_height():Int
	{
		return nativeWindow != null ? nativeWindow.height : 0;
	}

	private function set_height(value:Int):Int
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_height(value));
			return value;
		}
		resize(nativeWindow.width, value);
		return nativeWindow.height;
	}

	private function get_scale():Float
	{
		return nativeWindow != null ? nativeWindow.scale : 1.0;
	}

	private function get_width():Int
	{
		return nativeWindow != null ? nativeWindow.width : 0;
	}

	private function set_width(value:Int):Int
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_width(value));
			return value;
		}
		resize(value, nativeWindow.height);
		return nativeWindow.width;
	}

	private function set_mainLoop(value:MainLoopSettings):MainLoopSettings
	{
		if (runtime != null) return runtime.mainLoop = value;
		getResolvedMainLoopSettings().copyFrom(value != null ? value : new MainLoopSettings());
		applyMainLoopSettings();
		return getResolvedMainLoopSettings().clone();
	}

	private inline function get_mainLoopMode():MainLoopMode
	{
		var ret = runtime != null ? runtime.mainLoopMode : getResolvedMainLoopSettings().mode;
		return ret;
	}

	private function set_mainLoopMode(value:MainLoopMode):MainLoopMode
	{
		if (runtime != null) return runtime.mainLoopMode = value;
		var resolved = MainLoopMode.normalize(value);
		var settings = getResolvedMainLoopSettings();
		if (settings.mode == resolved) return resolved;
		settings.mode = resolved;
		applyMainLoopSettings();
		return resolved;
	}

	private inline function get_mainLoopProfile():MainLoopProfile
	{
		var ret = runtime != null ? runtime.mainLoopProfile : getResolvedMainLoopSettings().profile;
		return ret;
	}

	private function set_mainLoopProfile(value:MainLoopProfile):MainLoopProfile
	{
		if (runtime != null) return runtime.mainLoopProfile = value;
		var resolved = MainLoopProfile.isValid(value) ? value : MainLoopProfile.BALANCED;
		var settings = getResolvedMainLoopSettings();
		if (settings.profile == resolved) return resolved;
		settings.profile = resolved;
		applyMainLoopSettings();
		return resolved;
	}

	private inline function get_targetFrameRate():Float
	{
		return runtime != null ? runtime.targetFrameRate : getResolvedMainLoopSettings().targetFrameRate;
	}

	private function set_targetFrameRate(value:Float):Float
	{
		if (runtime != null) return runtime.targetFrameRate = value;
		var resolved = value > 0.0 ? value : MainLoopSettings.INHERIT_TARGET_FRAME_RATE;
		var settings = getResolvedMainLoopSettings();
		if (settings.targetFrameRate == resolved) return resolved;
		settings.targetFrameRate = resolved;
		applyMainLoopSettings();
		return resolved;
	}

	private inline function get_vsyncMode():VSyncMode
	{
		var ret = runtime != null ? runtime.vsyncMode : getResolvedMainLoopSettings().vsyncMode;
		return ret;
	}

		

	private function set_vsyncMode(value:VSyncMode):VSyncMode
	{
		if (runtime != null) return runtime.vsyncMode = value;
		var resolved = VSyncMode.isValid(value) ? value : VSyncMode.OFF;
		var settings = getResolvedMainLoopSettings();
		if (settings.vsyncMode == resolved) return resolved;
		settings.vsyncMode = resolved;
		applyMainLoopSettings();
		return resolved;
	}

	private inline function get_frameMetricsMode():FrameMetricsMode
	{
		var ret = runtime != null ? runtime.frameMetricsMode : getResolvedMainLoopSettings().frameMetricsMode;
		return ret;
	}

	private function set_frameMetricsMode(value:FrameMetricsMode):FrameMetricsMode
	{
		if (runtime != null) return runtime.frameMetricsMode = value;
		var resolved = FrameMetricsMode.isValid(value) ? value : FrameMetricsMode.RENDER;
		var settings = getResolvedMainLoopSettings();
		if (settings.frameMetricsMode == resolved) return resolved;
		settings.frameMetricsMode = resolved;
		applyMainLoopSettings();
		return resolved;
	}

	private function get_antialiasing():Int
	{
		return config != null ? normalizeAntialiasing(config.antialiasing) : resolveCurrentAntialiasing();
	}

	private function set_antialiasing(value:Int):Int
	{
		var resolved = normalizeAntialiasing(value);
		if (config == null) config = resolveGraphaxeConfig();
		config.antialiasing = resolved;
		return resolved;
	}

	private inline function get_currentAntialiasing():Int
	{
		return resolveCurrentAntialiasing();
	}

	private function set_scaleMode(value:ScaleMode):ScaleMode
	{
		var resolved = ScaleMode.isValid(value) ? value : ScaleMode.NO_SCALE;
		if (config == null) config = resolveGraphaxeConfig();
		if (config.scaleMode == resolved) return resolved;
		config.scaleMode = resolved;
		refreshViewport();
		if (nativeWindow != null && !nativeWindow.fullscreen) captureWindowedFullscreenSizingState();
		return resolved;
	}

	private function get_stageAlign():StageAlign
	{
		if (config == null || !StageAlign.isValid(config.stageAlign)) return StageAlign.TOP_LEFT;
		return config.stageAlign;
	}

	private function set_stageAlign(value:StageAlign):StageAlign
	{
		var resolved = StageAlign.isValid(value) ? value : StageAlign.TOP_LEFT;
		if (config == null) config = resolveGraphaxeConfig();
		if (config.stageAlign == resolved) return resolved;
		config.stageAlign = resolved;
		refreshViewport();
		return resolved;
	}

	private function get_maximized():Bool
	{
		return nativeWindow != null ? nativeWindow.maximized : false;
	}

	private function set_maximized(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_maximized(value));
			return value;
		}
		if (value) nativeWindow.minimized = false;
		nativeWindow.maximized = value;
		return nativeWindow.maximized;
	}

	private function get_maxHeight():Int
	{
		if (nativeWindow != null) return nativeWindow.maxHeight;
		return pendingMaxSizeRequested ? pendingMaxSizeHeight : 0;
	}

	private function set_maxHeight(value:Int):Int
	{
		setMaxSize(get_maxWidth(), value);
		return get_maxHeight();
	}

	private function get_maxWidth():Int
	{
		if (nativeWindow != null) return nativeWindow.maxWidth;
		return pendingMaxSizeRequested ? pendingMaxSizeWidth : 0;
	}

	private function set_maxWidth(value:Int):Int
	{
		setMaxSize(value, get_maxHeight());
		return get_maxWidth();
	}

	private function get_minHeight():Int
	{
		if (nativeWindow != null) return nativeWindow.minHeight;
		return pendingMinSizeRequested ? pendingMinSizeHeight : 0;
	}

	private function set_minHeight(value:Int):Int
	{
		setMinSize(get_minWidth(), value);
		return get_minHeight();
	}

	private function get_minimized():Bool
	{
		return nativeWindow != null ? nativeWindow.minimized : false;
	}

	private function set_minimized(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_minimized(value));
			return value;
		}
		if (value) nativeWindow.maximized = false;
		nativeWindow.minimized = value;
		return nativeWindow.minimized;
	}

	private function get_minWidth():Int
	{
		if (nativeWindow != null) return nativeWindow.minWidth;
		return pendingMinSizeRequested ? pendingMinSizeWidth : 0;
	}

	private function set_minWidth(value:Int):Int
	{
		setMinSize(value, get_minHeight());
		return get_minWidth();
	}

	private function get_mouseLock():Bool
	{
		return nativeWindow != null ? nativeWindow.mouseLock : false;
	}

	private function set_mouseLock(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_mouseLock(value));
			return value;
		}
		nativeWindow.mouseLock = value;
		return nativeWindow.mouseLock;
	}

	private function get_opacity():Float
	{
		return nativeWindow != null ? nativeWindow.opacity : 1.0;
	}

	private function set_opacity(value:Float):Float
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_opacity(value));
			return value;
		}
		nativeWindow.opacity = value;
		return nativeWindow.opacity;
	}

	private function get_resizable():Bool
	{
		return nativeWindow != null ? nativeWindow.resizable : false;
	}

	private function set_resizable(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_resizable(value));
			return value;
		}
		nativeWindow.resizable = value;
		return nativeWindow.resizable;
	}

	private function get_title():String
	{
		return nativeWindow != null ? nativeWindow.title : "";
	}

	private function set_title(value:String):String
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_title(value));
			return value;
		}
		nativeWindow.title = value;
		return nativeWindow.title;
	}

	private function get_visible():Bool
	{
		return nativeWindow != null ? nativeWindow.visible : false;
	}

	private function set_visible(value:Bool):Bool
	{
		if (nativeWindow == null)
		{
			// Created hidden too, so that it isn't seen for a moment
			if (pendingNativeWindowCreation) pendingNativeWindowAttributes.hidden = !value;
			whenNativeWindowIsThere(() -> set_visible(value));
			return value;
		}
		if (value) parkedByClose = false;
		nativeWindow.visible = value;
		return nativeWindow.visible;
	}

	private function get_x():Int
	{
		return nativeWindow != null ? nativeWindow.x : 0;
	}

	private function set_x(value:Int):Int
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_x(value));
			return value;
		}
		nativeWindow.x = value;
		return nativeWindow.x;
	}

	private function get_y():Int
	{
		return nativeWindow != null ? nativeWindow.y : 0;
	}

	private function set_y(value:Int):Int
	{
		if (nativeWindow == null)
		{
			whenNativeWindowIsThere(() -> set_y(value));
			return value;
		}
		nativeWindow.y = value;
		return nativeWindow.y;
	}

	private function applyFullscreenModePreference(mode:FullScreenMode, ?exclusiveDisplayMode:DisplayMode):FullScreenMode
	{
		var resolved = mode == FullScreenMode.EXCLUSIVE ? FullScreenMode.EXCLUSIVE : FullScreenMode.DESKTOP;
		fullscreenModeValue = resolved;
		if (nativeWindow == null) return resolved;

		switch (resolved)
		{
			case FullScreenMode.EXCLUSIVE:
				if (exclusiveDisplayMode != null)
				{
					exclusiveDisplayModeValue = cloneDisplayMode(exclusiveDisplayMode);
					exclusiveDisplayModeExplicit = true;
				}
				else if (!exclusiveDisplayModeExplicit || exclusiveDisplayModeValue == null)
				{
					exclusiveDisplayModeValue = createStageSizedDisplayMode(desktopDisplayModeValue, windowedNativeWidthValue, windowedNativeHeightValue,
						windowedContentWidthValue, windowedContentHeightValue);
					exclusiveDisplayModeExplicit = false;
				}
				if (exclusiveDisplayModeValue != null) nativeWindow.displayMode = exclusiveDisplayModeValue;

			case FullScreenMode.DESKTOP, FullScreenMode.WINDOWED:
				// No display mode is desktop fullscreen in Lime; setting the desktop's mode
				// would make it exclusive, which minimizes when a dialog takes focus
				nativeWindow.displayMode = null;
		}

		return resolved;
	}

	private function createStageSizedDisplayMode(?baseMode:DisplayMode, ?targetWidthOverride:Int, ?targetHeightOverride:Int, ?contentWidthOverride:Int,
			?contentHeightOverride:Int):DisplayMode
	{
		var contentWidth = contentWidthOverride != null && contentWidthOverride > 0 ? contentWidthOverride : resolvePreferredContentWidth();
		var contentHeight = contentHeightOverride != null && contentHeightOverride > 0 ? contentHeightOverride : resolvePreferredContentHeight();

		if (contentWidth <= 0 || contentHeight <= 0) return cloneDisplayMode(baseMode != null ? baseMode : resolveDesktopDisplayMode(nativeWindow));

		var resolvedScaleMode = get_scaleMode();
		var targetWidth = contentWidth;
		var targetHeight = contentHeight;
		if (resolvedScaleMode == ScaleMode.NO_SCALE)
		{
			targetWidth = targetWidthOverride != null && targetWidthOverride > 0 ? targetWidthOverride : contentWidth;
			targetHeight = targetHeightOverride != null && targetHeightOverride > 0 ? targetHeightOverride : contentHeight;
		}

		var resolvedBase = baseMode != null ? baseMode : resolveDesktopDisplayMode(nativeWindow);
		if (resolvedBase == null) return null;
		var supported = nativeWindow != null && nativeWindow.display != null ? nativeWindow.display.supportedModes : null;
		var preferredSupported = choosePreferredSupportedDisplayMode(supported, targetWidth, targetHeight, contentWidth, contentHeight, resolvedScaleMode, resolvedBase);
		if (preferredSupported != null) return preferredSupported;
		return @:privateAccess new DisplayMode(targetWidth, targetHeight, resolvedBase.refreshRate, resolvedBase.pixelFormat);
	}

	private function captureWindowedFullscreenSizingState():Void
	{
		if (nativeWindow == null || nativeWindow.fullscreen) return;

		var desktopMode = resolveDesktopDisplayMode(nativeWindow);
		if (desktopMode != null) desktopDisplayModeValue = cloneDisplayMode(desktopMode);

		windowedNativeWidthValue = nativeWindow.width > 0 ? nativeWindow.width : resolvePreferredContentWidth();
		windowedNativeHeightValue = nativeWindow.height > 0 ? nativeWindow.height : resolvePreferredContentHeight();
		windowedContentWidthValue = resolvePreferredContentWidth();
		windowedContentHeightValue = resolvePreferredContentHeight();

		if (!exclusiveDisplayModeExplicit && desktopDisplayModeValue != null)
		{
			exclusiveDisplayModeValue = createStageSizedDisplayMode(desktopDisplayModeValue, windowedNativeWidthValue, windowedNativeHeightValue,
				windowedContentWidthValue, windowedContentHeightValue);
		}
	}

	private function resolvePreferredContentWidth():Int
	{
		if (nativeWindow != null && get_scaleMode() == ScaleMode.NO_SCALE && nativeWindow.width > 0) return nativeWindow.width;
		// An expanding stage's size follows the window; the content is the design size
		if (get_scaleMode() == ScaleMode.EXPAND && config != null && config.stageWidth > 0) return config.stageWidth;
		if (runtime != null && runtime.stage != null && runtime.stage.stageWidth > 0) return runtime.stage.stageWidth;
		if (config != null && config.stageWidth > 0) return config.stageWidth;
		return nativeWindow != null && nativeWindow.width > 0 ? nativeWindow.width : 0;
	}

	private function resolvePreferredContentHeight():Int
	{
		if (nativeWindow != null && get_scaleMode() == ScaleMode.NO_SCALE && nativeWindow.height > 0) return nativeWindow.height;
		if (get_scaleMode() == ScaleMode.EXPAND && config != null && config.stageHeight > 0) return config.stageHeight;
		if (runtime != null && runtime.stage != null && runtime.stage.stageHeight > 0) return runtime.stage.stageHeight;
		if (config != null && config.stageHeight > 0) return config.stageHeight;
		return nativeWindow != null && nativeWindow.height > 0 ? nativeWindow.height : 0;
	}

	private static function cloneDisplayMode(mode:DisplayMode):DisplayMode
	{
		if (mode == null) return null;
		return @:privateAccess new DisplayMode(mode.width, mode.height, mode.refreshRate, mode.pixelFormat);
	}

	private static function displayModesEqual(a:DisplayMode, b:DisplayMode):Bool
	{
		if (a == null || b == null) return a == b;
		return a.width == b.width
			&& a.height == b.height
			&& a.refreshRate == b.refreshRate
			&& a.pixelFormat == b.pixelFormat;
	}

	private static function resolveDesktopDisplayMode(window:LimeWindow):DisplayMode
	{
		if (window == null) return null;
		var display = window.display;
		if (display != null && display.currentMode != null) return display.currentMode;
		return window.displayMode;
	}

	private static function choosePreferredSupportedDisplayMode(modes:Array<DisplayMode>, targetWidth:Int, targetHeight:Int, contentWidth:Int, contentHeight:Int,
			scaleMode:ScaleMode, baseMode:DisplayMode):DisplayMode
	{
		if (modes == null || modes.length == 0) return null;

		var exactBest:DisplayMode = null;
		var policyBest:DisplayMode = null;
		var policyDistance = 1e20;
		var nearestBest:DisplayMode = null;
		var nearestDistance = 1e20;

		for (mode in modes)
		{
			if (mode == null || mode.width <= 0 || mode.height <= 0) continue;

			if (mode.width == targetWidth && mode.height == targetHeight)
			{
				if (exactBest == null || isBetterExactMode(mode, exactBest, baseMode)) exactBest = mode;
			}

			var policyCompatible = isSupportedModeCompatibleWithScalePolicy(mode, contentWidth, contentHeight, scaleMode);
			if (policyCompatible)
			{
				var compatibleDistance = Math.abs(mode.width - targetWidth) + Math.abs(mode.height - targetHeight);
				if (policyBest == null || compatibleDistance < policyDistance
					|| (compatibleDistance == policyDistance && isBetterExactMode(mode, policyBest, baseMode)))
				{
					policyBest = mode;
					policyDistance = compatibleDistance;
				}
			}

			var anyDistance = Math.abs(mode.width - targetWidth) + Math.abs(mode.height - targetHeight);
			if (nearestBest == null || anyDistance < nearestDistance
				|| (anyDistance == nearestDistance && isBetterExactMode(mode, nearestBest, baseMode)))
			{
				nearestBest = mode;
				nearestDistance = anyDistance;
			}
		}

		var best = exactBest != null ? exactBest : policyBest != null ? policyBest : nearestBest;
		return cloneDisplayMode(best);
	}

	private static function isSupportedModeCompatibleWithScalePolicy(mode:DisplayMode, contentWidth:Int, contentHeight:Int, scaleMode:ScaleMode):Bool
	{
		if (mode == null || contentWidth <= 0 || contentHeight <= 0) return true;
		return switch (scaleMode)
		{
			case ScaleMode.SHOW_ALL, ScaleMode.NO_BORDER:
				mode.width * contentHeight == mode.height * contentWidth;
			case ScaleMode.EXACT_FIT, ScaleMode.NO_SCALE, ScaleMode.EXPAND:
				true;
			default:
				true;
		};
	}

	private static function isBetterExactMode(candidate:DisplayMode, current:DisplayMode, baseMode:DisplayMode):Bool
	{
		if (current == null) return true;
		if (candidate == null) return false;
		if (baseMode == null) return false;

		var candidatePixel = candidate.pixelFormat == baseMode.pixelFormat ? 1 : 0;
		var currentPixel = current.pixelFormat == baseMode.pixelFormat ? 1 : 0;
		if (candidatePixel != currentPixel) return candidatePixel > currentPixel;

		var candidateRefresh = Math.abs(candidate.refreshRate - baseMode.refreshRate);
		var currentRefresh = Math.abs(current.refreshRate - baseMode.refreshRate);
		return candidateRefresh < currentRefresh;
	}

	private static function cloneConfig(config:GraphaxeConfig):GraphaxeConfig
	{
		if (config == null) return null;
		var clone = new GraphaxeConfig(config.stageWidth, config.stageHeight, config.clearColor, config.clearAlpha, config.contentScaleFactor, config.autoClear,
			config.antialiasing, config.graphicsProfile, config.allowGraphicsProfileFallback, config.scaleMode, config.stageAlign, config.mainLoop, config.antialiasMode);
		clone.renderBackend = config.renderBackend;
		return clone;
	}

	private static inline function normalizeAntialiasing(value:Int):Int
	{
		return value > 0 ? value : 0;
	}

	private static function cloneWindowAttributes(attributes:WindowAttributes):WindowAttributes
	{
		if (attributes == null) return null;
		var clone:WindowAttributes = cast cloneAnonymousObject(attributes);
		if (attributes.context != null)
		{
			clone.context = cast cloneAnonymousObject(attributes.context);
		}
		return clone;
	}

	private static function cloneAnonymousObject<T>(value:T):T
	{
		if (value == null) return null;
		var clone:Dynamic = {};
		for (field in Reflect.fields(value))
		{
			Reflect.setField(clone, field, Reflect.field(value, field));
		}
		return cast clone;
	}
}

private class GamepadListenerSet
{
	public var onAxisMove:GamepadAxis->Float->Void;
	public var onButtonDown:GamepadButton->Void;
	public var onButtonUp:GamepadButton->Void;
	public var onDisconnect:Void->Void;

	public function new() {}
}

private class JoystickListenerSet
{
	public var onAxisMove:Int->Float->Void;
	public var onButtonDown:Int->Void;
	public var onButtonUp:Int->Void;
	public var onDisconnect:Void->Void;
	public var onHatMove:Int->JoystickHatPosition->Void;

	public function new() {}
}

private class SensorListenerSet
{
	public var onUpdate:Float->Float->Float->Void;

	public function new() {}
}

private class TextInputListenerSet
{
	public var onTextEdit:String->Int->Int->Void;
	public var onTextInput:String->Void;
	public var onKeyDown:KeyCode->KeyModifier->Void;
	public var onNativeTextInput:String->Void;
	public var onNativeKeyDown:KeyCode->KeyModifier->Void;

	public function new() {}
}
