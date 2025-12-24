package showcase;

#if (js && html5)
import js.Browser;
import lime.media.AudioManager;
#end
import lime.app.Application;
import gx.assets.AssetBundleRef;
import gx.assets.PackedTextureVariantFamily;
import gx.audio.ISound;
import gx.display.Image;
import gx.display.RenderView;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.events.MouseEvent;
import gx.events.UncaughtErrorEvent;
import gx.gpu.GPUBackend;
import gx.math.Point;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.system.Clipboard;
import gx.text.AntiAliasType;
import gx.text.Font;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.ui.Theme;
import gx.utils.Align;
import gx.utils.CursorStyle;
import showcase.assets.Assets;
import showcase.assets.Bundles;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseBundleOrchestrator;
import showcase.core.ShowcaseCapabilities;
import showcase.core.ShowcaseTelemetry;
import showcase.core.ShowcaseTheme;
import showcase.demo.CommandUiDemo;
import showcase.demo.FleetConduitDemo;
import showcase.demo.FxReactorDemo;
import showcase.demo.MediaDeckDemo;
import showcase.demo.MegaWorldDemo;
import showcase.demo.NativeRelayDemo;
import showcase.demo.ShowcaseDemo;

class ShowcaseRoot extends Sprite
{
	private static inline final STAGE_WIDTH:Float = 1600.0;
	private static inline final STAGE_HEIGHT:Float = 960.0;
	private static inline final NAV_X:Float = 20.0;
	private static inline final NAV_Y:Float = 152.0;
	private static inline final NAV_HEIGHT:Float = 770.0;
	private static inline final NAV_WIDTH:Float = 340.0;
	private static inline final NAV_CARD_X:Float = 12.0;
	private static inline final NAV_CARD_START_Y:Float = 178.0;
	private static inline final NAV_CARD_WIDTH:Float = 308.0;
	private static inline final NAV_CARD_HEIGHT:Float = 84.0;
	private static inline final NAV_CARD_GAP:Float = 10.0;
	private static inline final VIEWPORT_X:Float = 390.0;
	private static inline final VIEWPORT_Y:Float = 152.0;
	private static inline final VIEWPORT_WIDTH:Float = 932.0;
	private static inline final VIEWPORT_HEIGHT:Float = 690.0;
	private static inline final METRICS_X:Float = 1344.0;
	private static inline final METRICS_Y:Float = 152.0;

	private var activeDemo:ShowcaseDemo;
	private var backgroundStageRoot:Sprite;
	private var backgroundGpu:RenderView;
	private var bundleOrchestrator:ShowcaseBundleOrchestrator;
	private var capabilities:ShowcaseCapabilities;
	private var cardTargets:Map<String, Sprite> = [];
	private var cards:Array<ShowcaseCard> = [];
	private var clickSound:ISound;
	private var demoMap:Map<String, ShowcaseDemo> = [];
	private var demoViewport:Sprite;
	private var errorSound:ISound;
	private var fpsEstimate:Float = 60.0;
	#if (js && html5)
	private var html5AudioUnlockHandler:Dynamic;
	private var html5AudioUnlockInstalled:Bool = false;
	private var html5AudioUnlocked:Bool = false;
	#end
	private var loadingBar:Image;
	private var loadingDetailLabel:TextField;
	private var loadingLabel:TextField;
	private var loadingOverlay:Sprite;
	private var loadingSubtitleLabel:TextField;
	private var metricsField:RichTextField;
	private var metricsFieldHtml:String = null;
	private var navActiveCaption:TextField;
	private var navActiveValue:TextField;
	private var navCardLayer:Sprite;
	private var navHeaderDecor:Sprite;
	private var navHeaderEdge:Image;
	private var navLayer:Sprite;
	private var navPointerGlow:Image;
	private var navPointerNode:Image;
	private var navPointerPing:Image;
	private var navPointerStrip:Image;
	private var navPointerTargetY:Float = NAV_CARD_START_Y + NAV_CARD_HEIGHT * 0.5;
	private var navPointerY:Float = NAV_CARD_START_Y + NAV_CARD_HEIGHT * 0.5;
	private var navSectionRule:Image;
	private var navSpine:Image;
	private var openSound:ISound;
	private var pointHelper:Point = new Point();
	private var proofField:RichTextField;
	private var proofFieldHtml:String = null;
	private var reasonField:RichTextField;
	private var reasonFieldHtml:String = null;
	private var shellReady:Bool = false;
	private var shimmerTime:Float = 0.0;
	private var titleField:TextField;

	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		#if (js && html5)
		removeHtml5AudioUnlockListeners();
		#end
		if (runtime != null) runtime.removeEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onRuntimeUncaughtError);
		if (runtime != null) runtime.antialiasMode = AntialiasMode.OFF;
		if (backgroundStageRoot != null) backgroundStageRoot.removeFromParent(true);
		super.dispose();
	}

	private function onAddedToStage(_):Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		ensureStageSetup();
		#if (js && html5)
		installHtml5AudioUnlock();
		#end
		runtime.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onRuntimeUncaughtError);
		runtime.primeGraphicsCapabilities();
		runtime.theme = new ShowcaseTheme();
		Theme.current = runtime.theme;
		Font.prewarmRequest("_sans", 14, Font.COMMON_UI_PREWARM_CHARACTERS + "Graphaxe Showcase Fleet ConduitMegaWorldFX ReactorCommand UIMedia DeckNative Relay");
		bundleOrchestrator = new ShowcaseBundleOrchestrator(runtime);
		capabilities = buildCapabilities();
		updateHostTitle();
		showLoading("Loading shell...");
		ConsoleBus.log("Booting Graphaxe Showcase.");
		runtime.assets.prepare(Bundles.shell, onShellProgress, onShellReady, onShellError, bundleOrchestrator.prepareConcurrency);
	}

	private function onRuntimeUncaughtError(event:UncaughtErrorEvent):Void
	{
		if (event == null) return;
		event.handle();
		var details = event.error != null ? event.error.details() : "Unknown Graphaxe runtime error.";
		var stack = haxe.CallStack.exceptionStack();
		if (stack != null && stack.length > 0)
		{
			var stackText = haxe.CallStack.toString(stack);
			if (stackText != null && stackText.length > 0 && details.indexOf(stackText) < 0)
			{
				details += "\n" + stackText;
			}
		}
		var message = "Uncaught Graphaxe runtime error during `" + Std.string(event.phase) + "`.\n\n" + details;
		trace(message);
		ConsoleBus.log("Runtime fault captured; see graphaxe-showcase-runtime-errors.log.");
		#if sys
		try
		{
			var output = sys.io.File.append("graphaxe-showcase-runtime-errors.log", false);
			output.writeString("[" + Date.now().toString() + "]\n" + message + "\n\n");
			output.close();
		}
		catch (_:Dynamic) {}
		#end
	}

	private function buildCapabilities():ShowcaseCapabilities
	{
		var profile = runtime.getResolvedGraphicsProfile();
		var profileLabel = profile != null ? profile.getLabel() : "Unknown";
		var rendererLabel = formatRendererLabel(runtime.getGPUBackend());
		var videoSupported = #if (cpp || hl || html5) true #else false #end;
		var multiwindow = #if multiwindow true #else false #end;
		return new ShowcaseCapabilities(
			runtime.getGPUBackend() != GPUBackend.UNKNOWN,
			runtime.supportsTextureArrays(),
			runtime.supportsParticleInstancing(),
			runtime.supportsPackedTextureFamily(PackedTextureVariantFamily.BC7),
			videoSupported,
			multiwindow,
			rendererLabel,
			profileLabel,
			runtime.getGraphicsProfileSummary()
		);
	}

	private function updateHostTitle():Void
	{
		var label = capabilities != null ? capabilities.rendererLabel : formatRendererLabel(runtime != null ? runtime.getGPUBackend() : GPUBackend.UNKNOWN);
		var title = "Graphaxe Showcase - " + label;
		var hostWindow = runtime != null ? runtime.window : null;
		if (hostWindow != null) hostWindow.title = title;
		var app = Application.current;
		if (app != null)
		{
			if (app.window != null) app.window.title = title;
			for (window in app.windows)
			{
				if (window != null) window.title = title;
			}
		}
		#if (js && html5)
		Browser.document.title = title;
		#end
	}

	private static function formatRendererLabel(backend:GPUBackend):String
	{
		return switch (backend)
		{
			case GPUBackend.VULKAN: "Vulkan";
			case GPUBackend.WEBGL: "WebGL";
			case GPUBackend.OPENGL: "OpenGL";
			default: "Unknown GPU";
		};
	}

	private function ensureStageSetup():Void
	{
		if (stage == null || demoViewport != null) return;

		backgroundStageRoot = new Sprite();
		backgroundStageRoot.interactive = false;
		stage.addChildAt(backgroundStageRoot, 0);
		stage.setChildIndex(this, stage.numChildren - 1);

		demoViewport = new Sprite();
		demoViewport.x = VIEWPORT_X;
		demoViewport.y = VIEWPORT_Y;
		demoViewport.clipRect = new Rectangle(0.0, 0.0, VIEWPORT_WIDTH, VIEWPORT_HEIGHT);
		addChild(demoViewport);
	}

	private function showLoading(message:String):Void
	{
		loadingOverlay = new Sprite();
		var veil = solid(STAGE_WIDTH, STAGE_HEIGHT, 0x060B14);
		veil.alpha = 0.98;
		loadingOverlay.addChild(veil);

		loadingLabel = new TextField(620.0, 44.0, message, new TextFormat("_sans", 28, 0xF4FBFF, Align.CENTER, Align.CENTER));
		loadingLabel.x = (STAGE_WIDTH - loadingLabel.width) * 0.5;
		loadingLabel.y = 360.0;
		loadingOverlay.addChild(loadingLabel);

		loadingSubtitleLabel = new TextField(760.0, 32.0, "Preparing the next scene.", new TextFormat("_sans", 14, 0x9BB7CA, Align.CENTER, Align.CENTER));
		loadingSubtitleLabel.x = (STAGE_WIDTH - loadingSubtitleLabel.width) * 0.5;
		loadingSubtitleLabel.y = 410.0;
		loadingOverlay.addChild(loadingSubtitleLabel);

		loadingDetailLabel = new TextField(900.0, 76.0, "", new TextFormat("_sans", 13, 0xFFB8A6, Align.CENTER, Align.TOP));
		loadingDetailLabel.x = (STAGE_WIDTH - loadingDetailLabel.width) * 0.5;
		loadingDetailLabel.y = 438.0;
		loadingDetailLabel.wordWrap = true;
		loadingDetailLabel.visible = false;
		loadingOverlay.addChild(loadingDetailLabel);

		var track = solid(420.0, 12.0, 0x163044);
		track.x = (STAGE_WIDTH - track.width) * 0.5;
		track.y = 486.0;
		loadingOverlay.addChild(track);

		loadingBar = solid(10.0, 12.0, 0x70F0E1);
		loadingBar.x = track.x;
		loadingBar.y = track.y;
		loadingOverlay.addChild(loadingBar);
		addChild(loadingOverlay);
	}

	private function setLoadingSubtitle(value:String):Void
	{
		if (loadingSubtitleLabel == null) return;
		loadingSubtitleLabel.text = value != null && value.length > 0 ? value : "";
	}

	private function setLoadingDetail(value:String, isError:Bool = false):Void
	{
		if (loadingDetailLabel == null) return;
		var resolved = value != null ? StringTools.trim(value) : "";
		if (resolved.length > 420)
		{
			resolved = resolved.substr(0, 417) + "...";
		}
		loadingDetailLabel.text = resolved;
		loadingDetailLabel.visible = resolved.length > 0;
	}

	private function onShellProgress(done:Int, total:Int, ratio:Float):Void
	{
		if (loadingBar != null)
		{
			var resolved = total > 0 ? ratio : 0.0;
			if (resolved < 0.02) resolved = 0.02;
			loadingBar.width = 420.0 * resolved;
		}
		if (loadingLabel != null)
		{
			loadingLabel.text = "Loading shell... " + done + "/" + total;
		}
		setLoadingSubtitle("Preparing Graphaxe shell assets.");
		setLoadingDetail("");
	}

	private function onShellReady():Void
	{
		clickSound = ShowcaseAssetTools.requireSound(runtime, Assets.sound.ui.click);
		openSound = ShowcaseAssetTools.requireSound(runtime, Assets.sound.ui.open);
		errorSound = ShowcaseAssetTools.requireSound(runtime, Assets.sound.ui.error);
		runtime.assets.pin(Bundles.shell);
		buildShell();
		updateHostTitle();
		removeChild(loadingOverlay);
		loadingOverlay = null;
		shellReady = true;
		playSound(openSound);
		ConsoleBus.log("Shell bundle ready.");
		switchDemo("swarm");
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	private function onShellError(error:Dynamic):Void
	{
		if (loadingLabel != null)
		{
			loadingLabel.text = "Couldn't load shell assets";
		}
		setLoadingSubtitle("Shell bootstrap failed.");
		setLoadingDetail(Std.string(error), true);
		ConsoleBus.log("Shell load failed: " + Std.string(error));
	}

	private function buildShell():Void
	{
		var gpuSupported = capabilities.gpuView;
		if (gpuSupported)
		{
			backgroundGpu = new RenderView(STAGE_WIDTH, STAGE_HEIGHT, function(context)
			{
				var t = shimmerTime;
				var red = Std.int(4 + (Math.sin(t * 0.23) * 0.5 + 0.5) * 10);
				var green = Std.int(12 + (Math.sin(t * 0.41 + 1.1) * 0.5 + 0.5) * 26);
				var blue = Std.int(20 + (Math.sin(t * 0.53 + 0.6) * 0.5 + 0.5) * 30);
				context.clear((red << 16) | (green << 8) | blue, 1.0, true, false);
			});
			backgroundGpu.continuous = true;
			backgroundStageRoot.addChild(backgroundGpu);
		}

		var backdrop = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.backdropHorizon));
		backdrop.width = STAGE_WIDTH;
		backdrop.height = STAGE_HEIGHT;
		backdrop.alpha = 0.92;
		backgroundStageRoot.addChild(backdrop);

		var chromeGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		chromeGlow.x = 1090.0;
		chromeGlow.y = -20.0;
		chromeGlow.width = 640.0;
		chromeGlow.height = 640.0;
		chromeGlow.alpha = 0.18;
		chromeGlow.blendMode = gx.display.BlendMode.ADD;
		backgroundStageRoot.addChild(chromeGlow);

		var viewportBacking = solid(VIEWPORT_WIDTH, VIEWPORT_HEIGHT, 0x0B1623);
		viewportBacking.alpha = 0.86;
		demoViewport.addChild(viewportBacking);

		var header = solid(STAGE_WIDTH - 40.0, 102.0, 0x09131F);
		header.x = 20.0;
		header.y = 22.0;
		header.alpha = 0.92;
		addChild(header);

		titleField = new TextField(0.0, 42.0, "Graphaxe Showcase", new TextFormat("_sans", 34, 0xF4FBFF, Align.LEFT, Align.CENTER));
		titleField.autoSize = TextFieldAutoSize.LEFT;
		titleField.x = 38.0;
		titleField.y = 42.0;
		addChild(titleField);

		var strap = new TextField(840.0, 38.0,
			"A live Graphaxe command deck. Pick a scene, push it hard, and watch the numbers move.",
			new TextFormat("_sans", 13, 0xA8C4D8, Align.LEFT, Align.TOP));
		strap.x = 40.0;
		strap.y = 82.0;
		strap.wordWrap = true;
		addChild(strap);

		var snapshotPanel = solid(320.0, 58.0, 0x0E1824);
		snapshotPanel.x = 1240.0;
		snapshotPanel.y = 44.0;
		snapshotPanel.alpha = 0.98;
		addChild(snapshotPanel);

		var snapshotEdge = solid(320.0, 2.0, 0x70F0E1);
		snapshotEdge.x = snapshotPanel.x;
		snapshotEdge.y = snapshotPanel.y;
		snapshotEdge.alpha = 0.62;
		addChild(snapshotEdge);

		var snapshotDivider = solid(1.0, 34.0, 0x2A4258);
		snapshotDivider.x = snapshotPanel.x + 144.0;
		snapshotDivider.y = snapshotPanel.y + 12.0;
		snapshotDivider.alpha = 0.6;
		addChild(snapshotDivider);

		var snapshotLabel = new TextField(118.0, 16.0, "Snapshot", new TextFormat("_sans", 11, 0xEAF6FF, Align.LEFT, Align.CENTER));
		snapshotLabel.x = snapshotPanel.x + 14.0;
		snapshotLabel.y = snapshotPanel.y + 10.0;
		addChild(snapshotLabel);

		var snapshotHint = new TextField(118.0, 24.0, "Copy the active scene readout.", new TextFormat("_sans", 10, 0x7FA7C2, Align.LEFT, Align.TOP));
		snapshotHint.x = snapshotPanel.x + 14.0;
		snapshotHint.y = snapshotPanel.y + 27.0;
		snapshotHint.wordWrap = true;
		addChild(snapshotHint);

		var copyButton = new Button("Copy Snapshot");
		copyButton.setSize(150.0, 36.0);
		copyButton.x = snapshotPanel.x + 156.0;
		copyButton.y = snapshotPanel.y + 11.0;
		copyButton.addEventListener(Event.TRIGGERED, function(_)
		{
			Clipboard.text = buildSnapshot();
			ConsoleBus.log("Copied showcase snapshot.");
			playSound(clickSound);
		});
		addChild(copyButton);

		buildNavigationChrome();

		metricsField = createPanelField(METRICS_X, METRICS_Y, 236.0, 210.0);
		proofField = createPanelField(METRICS_X, METRICS_Y + 226.0, 236.0, 238.0);
		reasonField = createPanelField(METRICS_X, METRICS_Y + 482.0, 236.0, 174.0);
		addChild(metricsField);
		addChild(proofField);
		addChild(reasonField);

		buildDemos();
		buildCards();
		updateProofRail(new ShowcaseTelemetry("Pick a scene.", "Shell ready.", "", []));
	}

	private function buildDemos():Void
	{
		registerDemo(new FleetConduitDemo(runtime));
		registerDemo(new MegaWorldDemo(runtime));
		registerDemo(new FxReactorDemo(runtime));
		registerDemo(new CommandUiDemo(runtime, capabilities));
		registerDemo(new MediaDeckDemo(runtime));
		registerDemo(new NativeRelayDemo(runtime, capabilities));
	}

	private function registerDemo(demo:ShowcaseDemo):Void
	{
		demoMap.set(demo.id, demo);
	}

	private function buildCards():Void
	{
		var entries:Array<ShowcaseCardSeed> = [
			new ShowcaseCardSeed("swarm", "Fleet Conduit", "An orbital-defense bullet storm compares loose textures, atlases, books, and texture trees on one battlefield.", "Batching", 0xFFB55D),
			new ShowcaseCardSeed("world", "MegaWorld", "A cute endless platformer with layered tilemaps, animated water, and a playable hero.", "Traversal", 0x66D9FF),
			new ShowcaseCardSeed("fx", "FX Reactor", "Filters, shader work, offscreen passes, and a very loud reactor.", "Offscreen", 0xFF7A5C),
			new ShowcaseCardSeed("ui", "Command UI", "Inputs, tabs, lists, and runtime controls in the same scene graph.", "UI", 0x7CE89A),
			new ShowcaseCardSeed("media", "Media Deck", "Switch between a live video cube and an audio-reactive visualizer in the same local-3D rig.", "Media", 0x8AA8FF),
			new ShowcaseCardSeed("native", "Native Relay", "Window, loop, and display controls for native builds.", "Native", 0xF0D66F),
		];

		for (index in 0...entries.length)
		{
			var seed = entries[index];
			var card = createCard(seed.id, index, seed.title, seed.summary, seed.category, NAV_CARD_X, NAV_CARD_START_Y + index * (NAV_CARD_HEIGHT + NAV_CARD_GAP),
				NAV_CARD_WIDTH, NAV_CARD_HEIGHT, seed.accentColor);
			cardTargets.set(seed.id, card.sprite);
			cards.push(card);
			navCardLayer.addChild(card.sprite);
		}
	}

	private function createCard(id:String, order:Int, title:String, summary:String, category:String, x:Float, y:Float, width:Float, height:Float,
		accentColor:Int):ShowcaseCard
	{
		var sprite = new Sprite();
		sprite.x = x;
		sprite.y = y;
		sprite.cursor = CursorStyle.POINTER;
		sprite.interactiveChildren = false;

		var hitArea = solid(width, height, 0xFFFFFF, 0.0);
		hitArea.interactive = true;
		sprite.addChild(hitArea);

		var shadow = solid(width - 24.0, height + 10.0, 0x04070D);
		shadow.x = 28.0;
		shadow.y = 4.0;
		shadow.alpha = 0.28;
		shadow.interactive = false;
		sprite.addChild(shadow);

		var bodyLayer = new Sprite();
		bodyLayer.x = 34.0;
		sprite.addChild(bodyLayer);

		var contentLayer = new Sprite();
		contentLayer.x = 34.0;
		sprite.addChild(contentLayer);

		var backLayer = new Sprite();
		bodyLayer.addChild(backLayer);

		var frontLayer = new Sprite();
		bodyLayer.addChild(frontLayer);

		var glow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		glow.x = -86.0;
		glow.y = -46.0;
		glow.width = 392.0;
		glow.height = 182.0;
		glow.color = accentColor;
		glow.alpha = 0.0;
		glow.blendMode = gx.display.BlendMode.ADD;
		glow.interactive = false;
		frontLayer.addChild(glow);

		var ping = solid(24.0, 24.0, accentColor);
		ping.pivotX = 12.0;
		ping.pivotY = 12.0;
		ping.x = -21.0;
		ping.y = 0.0;
		ping.rotation = Math.PI * 0.25;
		ping.alpha = 0.08;
		ping.interactive = false;
		frontLayer.addChild(ping);

		var node = solid(16.0, 16.0, accentColor);
		node.pivotX = 8.0;
		node.pivotY = 8.0;
		node.x = -21.0;
		node.y = 0.0;
		node.rotation = Math.PI * 0.25;
		node.alpha = 0.32;
		node.interactive = false;
		frontLayer.addChild(node);

		var nodeCore = solid(8.0, 8.0, 0xF4FBFF);
		nodeCore.pivotX = 4.0;
		nodeCore.pivotY = 4.0;
		nodeCore.x = -21.0;
		nodeCore.y = 0.0;
		nodeCore.rotation = Math.PI * 0.25;
		nodeCore.alpha = 0.92;
		nodeCore.interactive = false;
		frontLayer.addChild(nodeCore);

		var connector = solid(22.0, 2.0, accentColor);
		connector.x = -18.0;
		connector.y = 0.0;
		connector.alpha = 0.46;
		connector.interactive = false;
		frontLayer.addChild(connector);

		var rearPlate = solid(width - 34.0, height, mixColor(0x050913, accentColor, 0.05));
		rearPlate.x = 4.0;
		rearPlate.y = 4.0;
		rearPlate.alpha = 0.0;
		rearPlate.interactive = false;
		backLayer.addChild(rearPlate);

		var rearInset = solid(width - 52.0, height - 20.0, mixColor(0x09111B, accentColor, 0.05));
		rearInset.x = rearPlate.x + 10.0;
		rearInset.y = rearPlate.y + 8.0;
		rearInset.alpha = 0.0;
		rearInset.interactive = false;
		backLayer.addChild(rearInset);

		var rearRim = solid(6.0, height - 18.0, mixColor(0x183042, accentColor, 0.28));
		rearRim.x = rearPlate.x + rearPlate.width - 8.0;
		rearRim.y = rearPlate.y + 9.0;
		rearRim.alpha = 0.0;
		rearRim.interactive = false;
		backLayer.addChild(rearRim);

		var outer = solid(width - 34.0, height, 0x101A27);
		outer.x = 0.0;
		outer.y = 0.0;
		outer.alpha = 0.98;
		backLayer.addChild(outer);

		var inner = solid(width - 48.0, height - 14.0, 0x0C1724);
		inner.x = outer.x + 8.0;
		inner.y = outer.y + 7.0;
		inner.alpha = 0.94;
		backLayer.addChild(inner);

		var cardGrid = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.gridOverlay));
		cardGrid.x = inner.x;
		cardGrid.y = inner.y;
		cardGrid.width = width - 48.0;
		cardGrid.height = height - 14.0;
		cardGrid.alpha = 0.04;
		cardGrid.color = accentColor;
		cardGrid.interactive = false;
		backLayer.addChild(cardGrid);

		var activeRail = solid(4.0, height - 22.0, accentColor);
		activeRail.x = outer.x + 8.0;
		activeRail.y = outer.y + 11.0;
		activeRail.alpha = 0.18;
		activeRail.interactive = false;
		frontLayer.addChild(activeRail);

		var accent = solid(116.0, 3.0, accentColor);
		accent.x = outer.x + 22.0;
		accent.y = outer.y + 13.0;
		accent.alpha = 0.58;
		accent.interactive = false;
		frontLayer.addChild(accent);

		var orderField = new TextField(0.0, 14.0, StringTools.lpad(Std.string(order + 1), "0", 2), new TextFormat("_sans", 10, accentColor, Align.LEFT, Align.CENTER));
		orderField.autoSize = TextFieldAutoSize.LEFT;
		orderField.x = 22.0;
		orderField.y = 19.0;
		contentLayer.addChild(orderField);

		var orderGhost = new TextField(0.0, 46.0, StringTools.lpad(Std.string(order + 1), "0", 2),
			new TextFormat("_sans", 44, accentColor, Align.RIGHT, Align.CENTER));
		orderGhost.autoSize = TextFieldAutoSize.LEFT;
		orderGhost.x = width - 130.0;
		orderGhost.y = 14.0;
		orderGhost.alpha = 0.08;
		orderGhost.interactive = false;
		contentLayer.addChild(orderGhost);

		var tagField = new TextField(0.0, 14.0, category.toUpperCase(), new TextFormat("_sans", 10, 0xD8EEF9, Align.CENTER, Align.CENTER));
		tagField.autoSize = TextFieldAutoSize.LEFT;
		var badgeWidth = Math.max(66.0, tagField.width + 18.0);
		var badge = solid(badgeWidth, 20.0, mixColor(0x102131, accentColor, 0.24));
		badge.x = outer.width - 18.0 - badgeWidth;
		badge.y = 13.0;
		badge.alpha = 0.9;
		badge.interactive = false;
		frontLayer.addChild(badge);
		tagField.x = badge.x + (badgeWidth - tagField.width) * 0.5;
		tagField.y = 15.0;
		contentLayer.addChild(tagField);

		var titleWidth = Math.max(164.0, badge.x - 36.0);
		var titleField = new TextField(titleWidth, 20.0, title, new TextFormat("_sans", 18, 0xF4FBFF, Align.LEFT, Align.CENTER));
		titleField.x = 18.0;
		titleField.y = 27.0;
		contentLayer.addChild(titleField);

		var summaryField = new TextField(210.0, 18.0, summary, new TextFormat("_sans", 11, 0xA8C4D8, Align.LEFT, Align.TOP));
		summaryField.x = 18.0;
		summaryField.y = 45.0;
		summaryField.wordWrap = true;
		contentLayer.addChild(summaryField);

		var footerRule = solid(width - 118.0, 1.0, 0x23384A);
		footerRule.x = outer.x + 22.0;
		footerRule.y = outer.y + height - 17.0;
		footerRule.alpha = 0.72;
		footerRule.interactive = false;
		frontLayer.addChild(footerRule);

		var meterBars:Array<Image> = [];
		var meterHeights:Array<Float> = [12.0, 18.0, 24.0, 16.0];
		for (index in 0...meterHeights.length)
		{
			var bar = solid(6.0, meterHeights[index], accentColor);
			bar.x = outer.x + width - 106.0 + index * 10.0;
			bar.y = outer.y + height - 12.0;
			bar.pivotY = meterHeights[index];
			bar.alpha = 0.16;
			bar.interactive = false;
			meterBars.push(bar);
			frontLayer.addChild(bar);
		}

		var metaField = new TextField(170.0, 14.0, "Open scene", new TextFormat("_sans", 10, 0x7FA7C2, Align.LEFT, Align.CENTER));
		metaField.x = 18.0;
		metaField.y = height - 15.0;
		contentLayer.addChild(metaField);

		var card = new ShowcaseCard(id, order, category, sprite, bodyLayer, contentLayer, backLayer, frontLayer, x, y, accentColor, shadow, outer, inner, cardGrid, accent, activeRail,
			glow, connector, node, nodeCore, ping, tagField, badge, orderField, orderGhost, titleField, summaryField, metaField, meterBars);
		sprite.addEventListener(MouseEvent.CLICK, function(_)
		{
			switchDemo(id);
		});
		sprite.addEventListener(MouseEvent.MOUSE_OVER, function(_)
		{
			card.hovered = true;
			syncCardVisuals();
		});
		sprite.addEventListener(MouseEvent.MOUSE_OUT, function(_)
		{
			card.hovered = false;
			syncCardVisuals();
		});

		return card;
	}

	private function switchDemo(id:String):Void
	{
		var demo = demoMap.get(id);
		if (demo == null) return;
		if (activeDemo != null && activeDemo.id == id) return;

		playSound(clickSound);

		if (loadingOverlay == null)
		{
			showLoading("Loading " + demo.title + "...");
		}
		else if (loadingLabel != null)
		{
			loadingLabel.text = "Loading " + demo.title + "...";
		}
		setLoadingSubtitle("Preparing " + demo.title + ".");
		setLoadingDetail("");

		var previousDemo = activeDemo;
		var keepBundleIds = collectBundleIdsForDemo(demo);
		keepBundleIds.set(Bundles.shell.id, true);

		demo.prepare(bundleOrchestrator, function()
		{
			if (previousDemo != null)
			{
				previousDemo.deactivate();
				unmountDemo(previousDemo);
				previousDemo.dispose();
				bundleOrchestrator.releaseAll(collectBundlesForDemo(previousDemo), keepBundleIds, true);
			}
			activeDemo = demo;
			mountDemo(activeDemo);
			applyActiveDemoSceneAntialiasMode();
			activeDemo.activate();
			refreshCardSelection();
			updateProofRail(activeDemo.getTelemetry());
			ConsoleBus.log("Activated demo `" + activeDemo.title + "`.");
			if (loadingOverlay != null)
			{
				removeChild(loadingOverlay);
				loadingOverlay = null;
			}
		}, function(error)
		{
			playSound(errorSound);
			ConsoleBus.log("Failed to prepare demo `" + demo.title + "`: " + error);
			if (loadingLabel != null)
			{
				loadingLabel.text = "Couldn't load " + demo.title;
			}
			setLoadingSubtitle("Demo preparation failed.");
			setLoadingDetail(Std.string(error), true);
		}, function(done, total, ratio)
		{
			onShellProgress(done, total, ratio);
			if (loadingLabel != null)
			{
				loadingLabel.text = "Loading " + demo.title + "... " + done + "/" + total;
			}
			setLoadingSubtitle("Preparing " + demo.title + ".");
			setLoadingDetail("");
		});
	}

	private function collectBundlesForDemo(demo:ShowcaseDemo):Array<AssetBundleRef>
	{
		var bundles:Array<AssetBundleRef> = [];
		if (demo == null) return bundles;
		if (demo.bundle.isValid()) bundles.push(demo.bundle);
		var required = demo.getRequiredBundles();
		if (required != null)
		{
			for (bundle in required)
			{
				if (!bundle.isValid()) continue;
				var duplicate = false;
				for (existing in bundles)
				{
					if (existing.id == bundle.id)
					{
						duplicate = true;
						break;
					}
				}
				if (!duplicate) bundles.push(bundle);
			}
		}
		return bundles;
	}

	private function collectBundleIdsForDemo(demo:ShowcaseDemo):Map<Int, Bool>
	{
		var ids:Map<Int, Bool> = [];
		for (bundle in collectBundlesForDemo(demo))
		{
			if (bundle.isValid()) ids.set(bundle.id, true);
		}
		return ids;
	}

	private function mountDemo(demo:ShowcaseDemo):Void
	{
		if (demo == null) return;
		if (!demoViewport.contains(demo.root))
		{
			demo.root.x = 0.0;
			demo.root.y = 0.0;
			demoViewport.addChild(demo.root);
		}
	}

	private function unmountDemo(demo:ShowcaseDemo):Void
	{
		if (demo == null) return;
		if (demoViewport != null && demoViewport.contains(demo.root))
		{
			demoViewport.removeChild(demo.root);
		}
	}

	private function applyActiveDemoSceneAntialiasMode():Void
	{
		if (runtime == null) return;
		runtime.antialiasMode = activeDemo != null ? activeDemo.sceneAntialiasMode : AntialiasMode.OFF;
	}

	private function refreshCardSelection():Void
	{
		syncCardVisuals();
	}

	private function createPanelField(x:Float, y:Float, width:Float, height:Float):RichTextField
	{
		var field = new RichTextField();
		field.antiAliasType = AntiAliasType.SUBPIXEL;
		field.x = x;
		field.y = y;
		field.width = width;
		field.height = height;
		field.background = true;
		field.backgroundColor = 0x0D1724;
		field.border = true;
		field.borderColor = 0x264560;
		field.multiline = true;
		field.wordWrap = true;
		field.selectable = false;
		field.mouseWheelEnabled = false;
		field.interactive = false;
		var format = new RichTextFormat("_sans", 13, 0xEBF7FF);
		format.leading = 4;
		field.defaultTextFormat = format;
		return field;
	}

	private function updateProofRail(telemetry:ShowcaseTelemetry):Void
	{
		var batchSummary = runtime.getSingleTextureBatchDrawCallCount() + "/" + runtime.getMultiTextureBatchDrawCallCount() + "/"
			+ runtime.getArrayTextureBatchDrawCallCount();
		var metricsHtml =
			"<font color='#70F0E1'><b>Live Stats</b></font><br/>"
			+ "fps: <font color='#F4FBFF'>" + ShowcaseAssetTools.formatFloat(fpsEstimate, 1) + "</font><br/>"
			+ "draw calls: <font color='#F4FBFF'>" + runtime.getDrawCallCount() + "</font><br/>"
			+ "batches s/m/a: <font color='#F4FBFF'>" + batchSummary + "</font><br/>"
			+ "priority splits: <font color='#F4FBFF'>" + runtime.getMultiBatchPrioritySplitCount() + "</font><br/>"
			+ "mesh batches: <font color='#F4FBFF'>" + runtime.getMeshBatchDrawCallCount() + "</font><br/>"
			+ "retained replay: <font color='#F4FBFF'>" + runtime.getRetainedReplayDrawCallCount() + "</font><br/>"
			+ "offscreen passes: <font color='#F4FBFF'>" + runtime.lastUpdateMetrics.offscreenPassCount + "</font><br/>"
			+ "update us: <font color='#F4FBFF'>" + Std.int(runtime.lastUpdateMetrics.totalUs) + "</font><br/>"
			+ "video memory: <font color='#F4FBFF'>" + ShowcaseAssetTools.formatBytes(runtime.getVideoMemoryBytes()) + "</font><br/>"
			+ "renderer: <font color='#F4FBFF'>" + capabilities.rendererLabel + "</font><br/>"
			+ "profile: <font color='#F4FBFF'>" + capabilities.graphicsProfileLabel + "</font><br/>"
			+ "packed bc7: <font color='#F4FBFF'>" + capabilities.packedBc7 + "</font><br/>"
			+ "texture arrays: <font color='#F4FBFF'>" + capabilities.textureArrays + "</font><br/>"
			+ "particle instancing: <font color='#F4FBFF'>" + capabilities.particleInstancing + "</font><br/>"
			+ "render recoveries: <font color='" + (runtime.getRenderRecoveryCount() > 0 ? "#FFB55D" : "#F4FBFF") + "'>"
			+ runtime.getRenderRecoveryCount() + "</font><br/>"
			+ "gpu view: <font color='#F4FBFF'>" + capabilities.gpuView + "</font>";
		setPanelHtmlIfChanged(metricsField, metricsHtml, metricsFieldHtml, function(value) metricsFieldHtml = value);

		var proofHtml =
			"<font color='#FFB55D'><b>" + escapeHtml(telemetry.headline) + "</b></font><br/>"
			+ escapeHtml(telemetry.status) + "<br/><br/>"
			+ "<font color='#70F0E1'><b>Notes</b></font><br/>"
			+ formatProofPoints(telemetry.proofPoints);
		setPanelHtmlIfChanged(proofField, proofHtml, proofFieldHtml, function(value) proofFieldHtml = value);

		var reasonHtml =
			"<font color='#70F0E1'><b>About This Scene</b></font><br/>"
			+ escapeHtml(telemetry.whyFast);
		setPanelHtmlIfChanged(reasonField, reasonHtml, reasonFieldHtml, function(value) reasonFieldHtml = value);
	}

	private function setPanelHtmlIfChanged(field:RichTextField, html:String, previous:String, store:String->Void):Void
	{
		if (field == null) return;
		if (previous == html) return;
		field.htmlText = html;
		store(html);
	}

	private function formatProofPoints(items:Array<String>):String
	{
		if (items == null || items.length == 0) return "No notes yet.";
		var lines:Array<String> = [];
		for (item in items)
		{
			lines.push("- " + escapeHtml(item));
		}
		return lines.join("<br/>");
	}

	private function escapeHtml(value:String):String
	{
		if (value == null) return "";
		return StringTools.replace(StringTools.replace(StringTools.replace(value, "&", "&amp;"), "<", "&lt;"), ">", "&gt;");
	}

	private function onEnterFrame(event:Event):Void
	{
		if (!shellReady) return;
		var enterFrame:EnterFrameEvent = cast event;
		shimmerTime += enterFrame.passedTime;
		if (enterFrame.passedTime > 0.0)
		{
			var instantFps = 1.0 / enterFrame.passedTime;
			fpsEstimate += (instantFps - fpsEstimate) * 0.08;
		}
		if (activeDemo != null)
		{
			activeDemo.update(enterFrame.passedTime);
			applyActiveDemoSceneAntialiasMode();
			updateProofRail(activeDemo.getTelemetry());
		}
		syncCardVisuals();
		syncNavigationChrome();
	}

	private function buildNavigationChrome():Void
	{
		navLayer = new Sprite();
		navLayer.x = NAV_X;
		navLayer.y = NAV_Y;
		addChild(navLayer);

		var navGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		navGlow.x = -58.0;
		navGlow.y = -112.0;
		navGlow.width = 436.0;
		navGlow.height = 420.0;
		navGlow.alpha = 0.14;
		navGlow.blendMode = gx.display.BlendMode.ADD;
		navGlow.interactive = false;
		navLayer.addChild(navGlow);

		var navPanel = solid(NAV_WIDTH, NAV_HEIGHT, 0x09121C);
		navPanel.alpha = 0.95;
		navLayer.addChild(navPanel);

		var navInset = solid(NAV_WIDTH - 12.0, NAV_HEIGHT - 12.0, 0x0C1623);
		navInset.x = 6.0;
		navInset.y = 6.0;
		navInset.alpha = 0.96;
		navLayer.addChild(navInset);

		var navGrid = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.gridOverlay));
		navGrid.x = 8.0;
		navGrid.y = 8.0;
		navGrid.width = NAV_WIDTH - 16.0;
		navGrid.height = NAV_HEIGHT - 16.0;
		navGrid.alpha = 0.08;
		navGrid.interactive = false;
		navLayer.addChild(navGrid);

		var headerBlock = solid(NAV_WIDTH - 24.0, 146.0, 0x101B29);
		headerBlock.x = 12.0;
		headerBlock.y = 12.0;
		headerBlock.alpha = 0.98;
		navLayer.addChild(headerBlock);

		navHeaderEdge = solid(NAV_WIDTH - 24.0, 2.0, 0x70F0E1);
		navHeaderEdge.x = headerBlock.x;
		navHeaderEdge.y = headerBlock.y;
		navHeaderEdge.alpha = 0.6;
		navLayer.addChild(navHeaderEdge);

		navHeaderDecor = new Sprite();
		navHeaderDecor.x = 12.0 + (NAV_WIDTH - 24.0) * 0.5;
		navHeaderDecor.y = 12.0 + 72.0;
		navLayer.addChild(navHeaderDecor);

		var emblemGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		emblemGlow.x = -6.0;
		emblemGlow.y = -8.0;
		emblemGlow.width = 180.0;
		emblemGlow.height = 180.0;
		emblemGlow.alpha = 0.12;
		emblemGlow.blendMode = gx.display.BlendMode.ADD;
		emblemGlow.interactive = false;
		emblemGlow.x -= navHeaderDecor.x;
		emblemGlow.y -= navHeaderDecor.y;
		navHeaderDecor.addChild(emblemGlow);

		var emblem = new Sprite();
		emblem.x = 24.0 - navHeaderDecor.x;
		emblem.y = 30.0 - navHeaderDecor.y;
		emblem.interactive = false;
		navHeaderDecor.addChild(emblem);

		var emblemBack = solid(54.0, 54.0, 0x132131);
		emblemBack.alpha = 0.94;
		emblem.addChild(emblemBack);

		var emblemInset = solid(46.0, 46.0, 0x0D1724);
		emblemInset.x = 4.0;
		emblemInset.y = 4.0;
		emblemInset.alpha = 0.96;
		emblem.addChild(emblemInset);

		var emblemPulse = solid(22.0, 22.0, 0x70F0E1);
		emblemPulse.pivotX = 11.0;
		emblemPulse.pivotY = 11.0;
		emblemPulse.x = 27.0;
		emblemPulse.y = 27.0;
		emblemPulse.rotation = Math.PI * 0.25;
		emblemPulse.alpha = 0.24;
		emblem.addChild(emblemPulse);

		var emblemCore = solid(10.0, 10.0, 0xF4FBFF);
		emblemCore.pivotX = 5.0;
		emblemCore.pivotY = 5.0;
		emblemCore.x = 27.0;
		emblemCore.y = 27.0;
		emblemCore.rotation = Math.PI * 0.25;
		emblemCore.alpha = 0.95;
		emblem.addChild(emblemCore);

		for (offset in [12.0, 22.0, 32.0])
		{
			var horizontal = solid(26.0, 2.0, 0x70F0E1);
			horizontal.x = 14.0;
			horizontal.y = offset;
			horizontal.alpha = offset == 22.0 ? 0.82 : 0.46;
			emblem.addChild(horizontal);

			var vertical = solid(2.0, 26.0, 0x7CCBFF);
			vertical.x = offset;
			vertical.y = 14.0;
			vertical.alpha = offset == 22.0 ? 0.42 : 0.2;
			emblem.addChild(vertical);
		}

		var navTitle = new TextField(150.0, 28.0, "Pick a scene", new TextFormat("_sans", 22, 0xF4FBFF, Align.LEFT, Align.CENTER));
		navTitle.x = 88.0;
		navTitle.y = 24.0;
		navLayer.addChild(navTitle);

		var navSubtitle = new TextField(172.0, 62.0,
			"Start with Fleet Conduit, then jump around. Every scene swaps into the same live shell.",
			new TextFormat("_sans", 12, 0xA8C4D8, Align.LEFT, Align.TOP));
		navSubtitle.x = 88.0;
		navSubtitle.y = 52.0;
		navSubtitle.wordWrap = true;
		navLayer.addChild(navSubtitle);

		var countChip = createNavChip("6 scenes", 0x183145, 0x70F0E1);
		countChip.x = 24.0 - navHeaderDecor.x;
		countChip.y = 118.0 - navHeaderDecor.y;
		navHeaderDecor.addChild(countChip);

		var runtimeChip = createNavChip(capabilities.rendererLabel, 0x16324A, 0x7CCBFF);
		runtimeChip.x = 128.0 - navHeaderDecor.x;
		runtimeChip.y = 118.0 - navHeaderDecor.y;
		navHeaderDecor.addChild(runtimeChip);

		navActiveCaption = new TextField(66.0, 14.0, "Active", new TextFormat("_sans", 10, 0x7FA7C2, Align.RIGHT, Align.CENTER));
		navActiveCaption.x = 252.0;
		navActiveCaption.y = 106.0;
		navLayer.addChild(navActiveCaption);

		navActiveValue = new TextField(84.0, 48.0, "Fleet Conduit", new TextFormat("_sans", 13, 0xF4FBFF, Align.RIGHT, Align.TOP));
		navActiveValue.x = 230.0;
		navActiveValue.y = 118.0;
		navActiveValue.wordWrap = true;
		navLayer.addChild(navActiveValue);

		var sectionLabel = new TextField(220.0, 18.0, "Choose a scene", new TextFormat("_sans", 13, 0xEAF6FF, Align.LEFT, Align.CENTER));
		sectionLabel.x = 20.0;
		sectionLabel.y = 160.0;
		navLayer.addChild(sectionLabel);

		navSectionRule = solid(104.0, 2.0, 0x2E4E66);
		navSectionRule.x = 124.0;
		navSectionRule.y = 168.0;
		navSectionRule.alpha = 0.74;
		navLayer.addChild(navSectionRule);

		navPointerStrip = solid(NAV_WIDTH - 40.0, 32.0, 0x70F0E1);
		navPointerStrip.x = 20.0;
		navPointerStrip.y = NAV_CARD_START_Y + NAV_CARD_HEIGHT * 0.5 - 16.0;
		navPointerStrip.alpha = 0.0;
		navPointerStrip.interactive = false;
		navLayer.addChild(navPointerStrip);

		navPointerGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		navPointerGlow.x = -10.0;
		navPointerGlow.y = NAV_CARD_START_Y + NAV_CARD_HEIGHT * 0.5 - 56.0;
		navPointerGlow.width = NAV_WIDTH + 20.0;
		navPointerGlow.height = 112.0;
		navPointerGlow.alpha = 0.0;
		navPointerGlow.blendMode = gx.display.BlendMode.ADD;
		navPointerGlow.interactive = false;
		navLayer.addChild(navPointerGlow);

		navSpine = solid(2.0, 550.0, 0x294459);
		navSpine.x = 19.0;
		navSpine.y = NAV_CARD_START_Y + 8.0;
		navSpine.alpha = 0.78;
		navSpine.interactive = false;
		navLayer.addChild(navSpine);

		for (index in 0...6)
		{
			var tick = solid(10.0, 1.0, 0x3E667E);
			tick.x = 20.0;
			tick.y = NAV_CARD_START_Y + index * (NAV_CARD_HEIGHT + NAV_CARD_GAP) + NAV_CARD_HEIGHT * 0.5;
			tick.alpha = 0.78;
			tick.interactive = false;
			navLayer.addChild(tick);
		}

		navCardLayer = new Sprite();
		navLayer.addChild(navCardLayer);

		navPointerPing = solid(28.0, 28.0, 0x70F0E1);
		navPointerPing.pivotX = 14.0;
		navPointerPing.pivotY = 14.0;
		navPointerPing.x = 19.0;
		navPointerPing.y = NAV_CARD_START_Y + NAV_CARD_HEIGHT * 0.5;
		navPointerPing.rotation = Math.PI * 0.25;
		navPointerPing.alpha = 0.0;
		navPointerPing.interactive = false;
		navLayer.addChild(navPointerPing);

		navPointerNode = solid(12.0, 12.0, 0xF4FBFF);
		navPointerNode.pivotX = 6.0;
		navPointerNode.pivotY = 6.0;
		navPointerNode.x = 19.0;
		navPointerNode.y = NAV_CARD_START_Y + NAV_CARD_HEIGHT * 0.5;
		navPointerNode.rotation = Math.PI * 0.25;
		navPointerNode.alpha = 0.0;
		navPointerNode.interactive = false;
		navLayer.addChild(navPointerNode);

		var footerRule = solid(NAV_WIDTH - 40.0, 1.0, 0x22394D);
		footerRule.x = 20.0;
		footerRule.y = 722.0;
		footerRule.alpha = 0.82;
		navLayer.addChild(footerRule);

		var footerCopy = new TextField(280.0, 34.0, "The center view changes in place. Nothing here reloads.",
			new TextFormat("_sans", 11, 0x7FA7C2, Align.LEFT, Align.TOP));
		footerCopy.x = 20.0;
		footerCopy.y = 734.0;
		footerCopy.wordWrap = true;
		navLayer.addChild(footerCopy);
	}

	private function createNavChip(label:String, fillColor:Int, accentColor:Int):Sprite
	{
		var chip = new Sprite();
		var field = new TextField(0.0, 16.0, label, new TextFormat("_sans", 10, 0xEAF6FF, Align.LEFT, Align.CENTER));
		field.autoSize = TextFieldAutoSize.LEFT;
		var width = Math.max(88.0, field.width + 20.0);

		var backing = solid(width, 22.0, fillColor);
		backing.alpha = 0.92;
		backing.interactive = false;
		chip.addChild(backing);

		var accent = solid(12.0, 2.0, accentColor);
		accent.x = 10.0;
		accent.y = 10.0;
		accent.alpha = 0.82;
		accent.interactive = false;
		chip.addChild(accent);

		field.x = 28.0;
		field.y = 3.0;
		chip.addChild(field);
		return chip;
	}

	private function syncCardVisuals():Void
	{
		var pulse = Math.sin(shimmerTime * 3.4) * 0.5 + 0.5;
		var stageMouseX = stage != null ? stage.mouseX : 0.0;
		var stageMouseY = stage != null ? stage.mouseY : 0.0;
		for (card in cards)
		{
			var selected = activeDemo != null && activeDemo.id == card.id;
			var hovered = card.hovered;
			card.sprite.globalToLocal(stageMouseX, stageMouseY, pointHelper);
			var pointerInside = pointHelper.x >= 34.0 && pointHelper.x <= NAV_CARD_WIDTH && pointHelper.y >= 0.0 && pointHelper.y <= NAV_CARD_HEIGHT;
			var pointerNormX = pointerInside ? (pointHelper.x - 34.0) / (NAV_CARD_WIDTH - 34.0) - 0.5 : 0.0;
			var pointerNormY = pointerInside ? pointHelper.y / NAV_CARD_HEIGHT - 0.5 : 0.0;
			var pointerPush = pointerInside ? 1.0 : 0.0;
			card.background.color = selected ? mixColor(0x101A27, card.accentColor, 0.16) : (hovered ? mixColor(0x101A27, card.accentColor, 0.08) : 0x101A27);
			card.inner.color = selected ? mixColor(0x0C1724, card.accentColor, 0.09) : (hovered ? mixColor(0x0C1724, card.accentColor, 0.04) : 0x0C1724);
			card.grid.alpha = selected ? 0.08 + pulse * 0.04 : (hovered ? 0.07 : 0.035);
			card.activeRail.color = card.accentColor;
			card.activeRail.alpha = selected ? 0.98 : (hovered ? 0.62 : 0.18);
			card.accent.color = card.accentColor;
			card.accent.alpha = selected ? 0.92 : (hovered ? 0.8 : 0.54);
			card.accent.width = selected ? 124.0 + pulse * 26.0 : (hovered ? 136.0 + pointerPush * 18.0 : 116.0);
			card.glow.alpha = selected ? 0.16 + pulse * 0.15 : (hovered ? 0.11 + pointerPush * 0.07 : 0.0);
			card.connector.color = card.accentColor;
			card.connector.alpha = selected ? 0.94 : (hovered ? 0.74 : 0.46);
			card.node.color = card.accentColor;
			card.node.alpha = selected ? 0.42 + pulse * 0.24 : (hovered ? 0.34 + pointerPush * 0.1 : 0.22);
			card.node.scaleX = card.node.scaleY = selected ? 1.02 + pulse * 0.14 : (hovered ? 1.08 + pointerPush * 0.08 : 1.0);
			card.nodeCore.color = selected ? 0xFFF4DE : 0xF4FBFF;
			card.nodeCore.alpha = selected ? 1.0 : 0.92;
			card.ping.color = card.accentColor;
			card.ping.alpha = selected ? 0.16 + pulse * 0.12 : (hovered ? 0.11 : 0.05);
			card.ping.scaleX = card.ping.scaleY = selected ? 1.04 + pulse * 0.22 : (hovered ? 1.08 : 1.0);
			card.badgeBackground.color = selected ? mixColor(0x1C2430, card.accentColor, 0.34) : (hovered ? mixColor(0x112233, card.accentColor, 0.24) : mixColor(0x102131, card.accentColor, 0.18));
			card.badgeField.format.color = selected ? 0xFFF4DE : 0xD8EEF9;
			card.orderField.format.color = selected ? 0xFFF4DE : card.accentColor;
			card.titleField.format.color = selected ? 0xFFFFFF : (hovered ? 0xF7FBFF : 0xF0F7FD);
			card.summaryField.format.color = selected ? 0xDCEFFC : (hovered ? 0xBED8EA : 0xA8C4D8);
			card.metaField.format.color = selected ? 0xFFF4DE : mixColor(0x7FA7C2, card.accentColor, hovered ? 0.3 : 0.12);
			card.metaField.text = selected ? "Running now" : (hovered ? "Open this scene" : "Scene ready");
			card.ghostOrderField.alpha = selected ? 0.18 : (hovered ? 0.12 : 0.07);
			card.shadow.alpha = selected ? 0.42 : (hovered ? 0.34 : 0.24);
			card.shadow.x = 28.0 + (selected ? 4.0 : (hovered ? 2.0 : 0.0)) + pointerNormX * 3.0;
			card.shadow.y = 4.0 + (selected ? 4.0 : (hovered ? 2.0 : 0.0)) + Math.abs(pointerNormY) * 2.0;
			card.sprite.x = card.baseX + (selected ? 10.0 : (hovered ? 5.0 : 0.0)) + pointerNormX * 5.0;
			card.sprite.y = card.baseY + (selected ? -1.0 : 0.0) + pointerNormY * 2.0;
			card.bodyLayer.rotationY = 0.0;
			card.bodyLayer.rotationX = 0.0;
			card.bodyLayer.z = 0.0;
			card.bodyLayer.x = 34.0 + pointerNormX * 2.0 + (selected ? 1.0 : 0.0);
			card.bodyLayer.y = pointerNormY * 1.0;
			card.bodyLayer.scaleX = selected ? 1.015 + pointerPush * 0.008 : (hovered ? 1.008 + pointerPush * 0.006 : 1.0);
			card.bodyLayer.scaleY = selected ? 1.015 + pointerPush * 0.008 : (hovered ? 1.008 + pointerPush * 0.006 : 1.0);
			card.backLayer.z = 0.0;
			card.backLayer.x = 0.0;
			card.backLayer.y = 0.0;
			card.frontLayer.z = 0.0;
			card.frontLayer.x = 0.0;
			card.frontLayer.y = 0.0;
			card.contentLayer.x = 34.0 + pointerNormX * 8.0 + (selected ? 3.0 : (hovered ? 1.0 : 0.0));
			card.contentLayer.y = pointerNormY * 3.0 + (selected ? -1.0 : 0.0);
			card.contentLayer.scaleX = selected ? 1.01 : (hovered ? 1.006 : 1.0);
			card.contentLayer.scaleY = selected ? 1.01 : (hovered ? 1.006 : 1.0);
			card.sprite.scaleX = selected ? 1.014 + pointerPush * 0.008 : (hovered ? 1.008 + pointerPush * 0.006 : 1.0);
			card.sprite.scaleY = selected ? 1.016 + pointerPush * 0.006 : (hovered ? 1.01 + pointerPush * 0.004 : 1.0);
			for (index in 0...card.meterBars.length)
			{
				var bar = card.meterBars[index];
				var wave = Math.sin(shimmerTime * 5.0 + card.orderIndex * 0.45 + index * 0.55) * 0.5 + 0.5;
				bar.color = card.accentColor;
				bar.alpha = selected ? 0.48 + wave * 0.36 : (hovered ? 0.26 + wave * 0.16 : 0.12 + wave * 0.05);
				bar.scaleY = selected ? 0.72 + wave * 0.58 : (hovered ? 0.66 + wave * 0.28 : 0.82);
			}
		}
	}

	private function syncNavigationChrome():Void
	{
		if (navLayer == null || stage == null) return;

		var localMouseX = stage.mouseX - NAV_X;
		var localMouseY = stage.mouseY - NAV_Y;
		var navInside = localMouseX >= 0.0 && localMouseX <= NAV_WIDTH && localMouseY >= 0.0 && localMouseY <= NAV_HEIGHT;
		var hoveredCard = getHoveredCard();
		var activeCard = getActiveCard();
		var focusCard = hoveredCard != null ? hoveredCard : activeCard;
		var focusAccent = focusCard != null ? focusCard.accentColor : 0x70F0E1;
		var targetY = focusCard != null ? focusCard.baseY + NAV_CARD_HEIGHT * 0.5 : navPointerTargetY;

		if (navInside)
		{
			targetY = Math.max(NAV_CARD_START_Y + 8.0,
				Math.min(NAV_CARD_START_Y + (cards.length - 1) * (NAV_CARD_HEIGHT + NAV_CARD_GAP) + NAV_CARD_HEIGHT - 8.0, localMouseY));
			if (hoveredCard != null)
			{
				targetY = targetY * 0.24 + (hoveredCard.baseY + NAV_CARD_HEIGHT * 0.5) * 0.76;
			}
		}

		navPointerTargetY = targetY;
		navPointerY += (navPointerTargetY - navPointerY) * 0.24;

		var pulse = Math.sin(shimmerTime * 4.2) * 0.5 + 0.5;
		navPointerStrip.color = focusAccent;
		navPointerStrip.y = navPointerY - 16.0;
		navPointerStrip.alpha = (navInside ? 0.05 : 0.03) + (focusCard != null ? 0.06 : 0.0);
		navPointerGlow.color = focusAccent;
		navPointerGlow.y = navPointerY - 56.0;
		navPointerGlow.alpha = (navInside ? 0.07 : 0.03) + (focusCard != null ? 0.06 + pulse * 0.04 : 0.0);
		navPointerPing.color = focusAccent;
		navPointerPing.y = navPointerY;
		navPointerPing.alpha = (navInside ? 0.16 : 0.08) + (focusCard != null ? 0.08 + pulse * 0.08 : 0.0);
		navPointerPing.scaleX = navPointerPing.scaleY = 1.0 + pulse * 0.18 + (navInside ? 0.06 : 0.0);
		navPointerNode.color = focusCard != null ? 0xFFF4DE : 0xF4FBFF;
		navPointerNode.y = navPointerY;
		navPointerNode.alpha = navInside || focusCard != null ? 0.92 : 0.42;

		var normalizedX = navInside ? (localMouseX / NAV_WIDTH) - 0.5 : 0.0;
		var normalizedY = navInside ? (localMouseY / NAV_HEIGHT) - 0.5 : 0.0;
		navLayer.x = NAV_X + normalizedX * 8.0;
		navLayer.y = NAV_Y + normalizedY * 6.0;
		navLayer.rotationY = 0.0;
		navLayer.rotationX = 0.0;
		if (navHeaderDecor != null)
		{
			navHeaderDecor.rotationY = 0.0;
			navHeaderDecor.rotationX = 0.0;
			navHeaderDecor.z = 0.0;
			navHeaderDecor.x = 12.0 + (NAV_WIDTH - 24.0) * 0.5 + normalizedX * 8.0;
			navHeaderDecor.y = 12.0 + 66.0 + normalizedY * 6.0;
			navHeaderDecor.scaleX = 1.0 + (navInside ? 0.014 : 0.004);
			navHeaderDecor.scaleY = 1.0 + (navInside ? 0.014 : 0.004);
		}
		navSectionRule.color = mixColor(0x2E4E66, focusAccent, navInside ? 0.45 : 0.22);
		navSectionRule.width = 104.0 + (navInside ? 18.0 : 0.0) + (focusCard != null ? 10.0 : 0.0);
		navHeaderEdge.color = mixColor(0x70F0E1, focusAccent, focusCard != null ? 0.7 : 0.25);
		navHeaderEdge.alpha = 0.5 + (focusCard != null ? 0.2 + pulse * 0.08 : 0.0);
		navSpine.color = mixColor(0x294459, focusAccent, navInside ? 0.5 : 0.24);
		navSpine.alpha = navInside ? 0.92 : 0.78;

		navActiveCaption.text = hoveredCard != null ? "Preview" : "Active";
		navActiveCaption.format.color = mixColor(0x7FA7C2, focusAccent, focusCard != null ? 0.45 : 0.0);
		navActiveValue.text = focusCard != null ? focusCard.titleField.text : "Fleet Conduit";
		navActiveValue.format.color = focusCard != null ? mixColor(0xF4FBFF, focusAccent, 0.18) : 0xF4FBFF;
	}

	private function getHoveredCard():ShowcaseCard
	{
		for (card in cards)
		{
			if (card.hovered) return card;
		}
		return null;
	}

	private function getActiveCard():ShowcaseCard
	{
		if (activeDemo == null) return null;
		for (card in cards)
		{
			if (card.id == activeDemo.id) return card;
		}
		return null;
	}

	private static function mixColor(base:Int, target:Int, amount:Float):Int
	{
		if (amount <= 0.0) return base;
		if (amount >= 1.0) return target;

		var baseR = (base >> 16) & 0xFF;
		var baseG = (base >> 8) & 0xFF;
		var baseB = base & 0xFF;
		var targetR = (target >> 16) & 0xFF;
		var targetG = (target >> 8) & 0xFF;
		var targetB = target & 0xFF;

		var mixedR = Std.int(baseR + (targetR - baseR) * amount);
		var mixedG = Std.int(baseG + (targetG - baseG) * amount);
		var mixedB = Std.int(baseB + (targetB - baseB) * amount);
		return (mixedR << 16) | (mixedG << 8) | mixedB;
	}

	private function buildSnapshot():String
	{
		var telemetry = activeDemo != null ? activeDemo.getTelemetry() : new ShowcaseTelemetry();
		return "Graphaxe Showcase Snapshot\n"
			+ "Active demo: " + (activeDemo != null ? activeDemo.title : "none") + "\n"
			+ "Headline: " + telemetry.headline + "\n"
			+ "Status: " + telemetry.status + "\n"
			+ "About this scene: " + telemetry.whyFast + "\n"
			+ "Draw calls: " + runtime.getDrawCallCount() + "\n"
			+ "Batches s/m/a: " + runtime.getSingleTextureBatchDrawCallCount() + "/" + runtime.getMultiTextureBatchDrawCallCount() + "/"
			+ runtime.getArrayTextureBatchDrawCallCount() + "\n"
			+ "Mesh batches: " + runtime.getMeshBatchDrawCallCount() + "\n"
			+ "Offscreen passes: " + runtime.lastUpdateMetrics.offscreenPassCount + "\n"
			+ "Video memory: " + ShowcaseAssetTools.formatBytes(runtime.getVideoMemoryBytes()) + "\n"
			+ "Render recoveries: " + runtime.getRenderRecoveryCount() + "\n"
			+ "Renderer: " + capabilities.rendererLabel + "\n"
			+ "Graphics profile: " + capabilities.graphicsProfileLabel + "\n"
			+ "Graphics summary: " + capabilities.graphicsSummary + "\n"
			+ "Texture arrays: " + capabilities.textureArrays + "\n"
			+ "Particle instancing: " + capabilities.particleInstancing + "\n"
			+ "RenderView: " + capabilities.gpuView + "\n";
	}

	private function playSound(sound:ISound):Void
	{
		#if (js && html5)
		if (!html5AudioUnlocked) return;
		#end
		if (sound != null) sound.play();
	}

	#if (js && html5)
	private function installHtml5AudioUnlock():Void
	{
		if (html5AudioUnlocked || html5AudioUnlockInstalled) return;
		AudioManager.init();
		html5AudioUnlockInstalled = true;
		html5AudioUnlockHandler = function(_)
		{
			tryUnlockHtml5Audio();
			removeHtml5AudioUnlockListeners();
		};
		Browser.document.addEventListener("pointerdown", html5AudioUnlockHandler, true);
		Browser.document.addEventListener("mousedown", html5AudioUnlockHandler, true);
		Browser.document.addEventListener("touchstart", html5AudioUnlockHandler, true);
		Browser.document.addEventListener("keydown", html5AudioUnlockHandler, true);
	}

	private function removeHtml5AudioUnlockListeners():Void
	{
		if (!html5AudioUnlockInstalled || html5AudioUnlockHandler == null) return;
		Browser.document.removeEventListener("pointerdown", html5AudioUnlockHandler, true);
		Browser.document.removeEventListener("mousedown", html5AudioUnlockHandler, true);
		Browser.document.removeEventListener("touchstart", html5AudioUnlockHandler, true);
		Browser.document.removeEventListener("keydown", html5AudioUnlockHandler, true);
		html5AudioUnlockHandler = null;
		html5AudioUnlockInstalled = false;
	}

	private function tryUnlockHtml5Audio():Void
	{
		if (html5AudioUnlocked) return;
		AudioManager.init();
		var context = AudioManager.context;
		if (context != null && context.web != null)
		{
			try
			{
				context.web.resume();
			}
			catch (_:Dynamic) {}
		}
		html5AudioUnlocked = true;
	}
	#end

	private inline function solid(width:Float, height:Float, color:Int, alpha:Float = 1.0):Image
	{
		return ShowcaseAssetTools.solid(width, height, color, alpha, runtime);
	}
}

private class ShowcaseCardSeed
{
	public var accentColor(default, null):Int;
	public var category(default, null):String;
	public var id(default, null):String;
	public var summary(default, null):String;
	public var title(default, null):String;

	public function new(id:String, title:String, summary:String, category:String, accentColor:Int)
	{
		this.accentColor = accentColor;
		this.category = category;
		this.id = id;
		this.title = title;
		this.summary = summary;
	}
}

private class ShowcaseCard
{
	public var accent(default, null):Image;
	public var accentColor(default, null):Int;
	public var activeRail(default, null):Image;
	public var background(default, null):Image;
	public var badgeBackground(default, null):Image;
	public var badgeField(default, null):TextField;
	public var baseX(default, null):Float;
	public var baseY(default, null):Float;
	public var backLayer(default, null):Sprite;
	public var bodyLayer(default, null):Sprite;
	public var category(default, null):String;
	public var connector(default, null):Image;
	public var contentLayer(default, null):Sprite;
	public var frontLayer(default, null):Sprite;
	public var grid(default, null):Image;
	public var ghostOrderField(default, null):TextField;
	public var glow(default, null):Image;
	public var hovered:Bool = false;
	public var id(default, null):String;
	public var inner(default, null):Image;
	public var meterBars(default, null):Array<Image>;
	public var metaField(default, null):TextField;
	public var node(default, null):Image;
	public var nodeCore(default, null):Image;
	public var orderField(default, null):TextField;
	public var orderIndex(default, null):Int;
	public var ping(default, null):Image;
	public var shadow(default, null):Image;
	public var sprite(default, null):Sprite;
	public var summaryField(default, null):TextField;
	public var titleField(default, null):TextField;

	public function new(id:String, orderIndex:Int, category:String, sprite:Sprite, bodyLayer:Sprite, contentLayer:Sprite, backLayer:Sprite, frontLayer:Sprite,
		baseX:Float, baseY:Float,
		accentColor:Int, shadow:Image, background:Image,
		inner:Image, grid:Image, accent:Image, activeRail:Image, glow:Image, connector:Image, node:Image, nodeCore:Image, ping:Image, badgeField:TextField,
		badgeBackground:Image, orderField:TextField, ghostOrderField:TextField, titleField:TextField, summaryField:TextField, metaField:TextField,
		meterBars:Array<Image>)
	{
		this.accentColor = accentColor;
		this.activeRail = activeRail;
		this.id = id;
		this.orderIndex = orderIndex;
		this.category = category;
		this.sprite = sprite;
		this.bodyLayer = bodyLayer;
		this.contentLayer = contentLayer;
		this.backLayer = backLayer;
		this.frontLayer = frontLayer;
		this.baseX = baseX;
		this.baseY = baseY;
		this.shadow = shadow;
		this.background = background;
		this.inner = inner;
		this.grid = grid;
		this.accent = accent;
		this.glow = glow;
		this.connector = connector;
		this.node = node;
		this.nodeCore = nodeCore;
		this.ping = ping;
		this.badgeField = badgeField;
		this.badgeBackground = badgeBackground;
		this.orderField = orderField;
		this.ghostOrderField = ghostOrderField;
		this.titleField = titleField;
		this.summaryField = summaryField;
		this.metaField = metaField;
		this.meterBars = meterBars;
	}
}
