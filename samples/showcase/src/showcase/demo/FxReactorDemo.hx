package showcase.demo;

import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.Image;
import gx.display.RenderView;
import gx.display.Sprite;
import gx.events.Event;
import gx.filters.BlurFilter;
import gx.filters.FilterChain;
import gx.filters.FragmentFilter;
import gx.filters.GlowFilter;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.MaterialChain;
import gx.particles.ParticleEmitter;
import gx.rendering.ShaderMaterial;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.textures.RenderTexture;
import gx.textures.TextureSmoothing;
import gx.ui.Button;
import gx.ui.CheckBox;
import gx.ui.DataProvider;
import gx.ui.DropDown;
import gx.utils.Align;
import showcase.assets.Assets;
import showcase.assets.Bundles;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseGodRayMaterialEffect;
import showcase.core.ShowcaseGodRayPlane;
import showcase.core.ShowcaseGravityWellFilter;
import showcase.core.ShowcasePulseEffect;
import showcase.core.ShowcaseShockwaveFilter;
import showcase.core.ShowcaseTelemetry;
import showcase.core.ShowcaseWaterWaveEffect;

class FxReactorDemo extends BaseShowcaseDemo
{
	private static inline final SCENE_SURFACE_HEIGHT:Float = 564.0;
	private static inline final VIEW_WIDTH:Float = 890.0;
	private static inline final VIEW_HEIGHT:Float = 500.0;
	private static inline final FX_PLATE_SIZE:Float = 360.0;
	private static inline final FX_CAPTURE_WIDTH:Float = VIEW_WIDTH;
	private static inline final FX_CAPTURE_HEIGHT:Float = VIEW_HEIGHT;
	private static final MODES:Array<String> = [
		"Live",
		"Source Cache",
		"RenderTexture",
		"Flattened",
		"Reflattened"
	];

	private var beamHorizontal:Image;
	private var beamVertical:Image;
	private var burstParticles:ParticleEmitter;
	private var fieldBackdrop:Image;
	private var fieldGlow:Image;
	private var fieldGrid:Image;
	private var fieldPlateBackdrop:Image;
	private var fieldPlateGrid:Image;
	private var godRayCheck:CheckBox;
	private var godRayBaseAlpha:Array<Float> = [];
	private var godRayLayer:Sprite;
	private var godRayPlanes:Array<ShowcaseGodRayPlane> = [];
	private var gravityCheck:CheckBox;
	private var gravityCore:Image;
	private var gravityFilter:ShowcaseGravityWellFilter;
	private var gravityHalo:Image;
	private var gpuBackdrop:RenderView;
	private var intensityButton:Button;
	private var intensityHigh:Bool = false;
	private var mistParticles:ParticleEmitter;
	private var modeDropDown:DropDown<String>;
	private var offscreenPreview:Image;
	private var orbitParticles:ParticleEmitter;
	private var outerRing:Image;
	private var particlesCheck:CheckBox;
	private var pulseCycle:Float = 2.6;
	private var pulseEffect:ShowcasePulseEffect;
	private var pulseImage:Image;
	private var pulseRing:Image;
	private var pulseSurge:Float = 0.35;
	private var pulseShockwaveAge:Float = -1.0;
	private var pulseShockwaveDuration:Float = 0.85;
	private var pulseShockwaveFilter:ShowcaseShockwaveFilter;
	private var reactorEffectChain:FilterChain;
	private var reactorFxBounds:Image;
	private var reactorFxGroup:Sprite;
	private var reactorGlow:Image;
	private var reactorHost:Sprite;
	private var reactorSource:Sprite;
	private var renderTexture:RenderTexture;
	private var shaderCheck:CheckBox;
	private var shardLayer:Sprite;
	private var shardLastShockwave:Array<Int> = [];
	private var shardOrbitPhase:Array<Float> = [];
	private var shardPosX:Array<Float> = [];
	private var shardPosY:Array<Float> = [];
	private var shardVelX:Array<Float> = [];
	private var shardVelY:Array<Float> = [];
	private var shards:Array<Image> = [];
	private var smokeLayer:Sprite;
	private var sparkImage:Image;
	private var statusField:TextField;
	private var surfaceOverlay:Image;
	private var time:Float = 0.0;
	private var waveCheck:CheckBox;
	private var waveMaterialChain:MaterialChain;
	private var wavePassMaterial:ShaderMaterial;
	private var waveRenderTexture:RenderTexture;
	private var waveRings:Array<Image> = [];
	private var pulseShockwaveSerial:Int = 0;

	public function new(runtime:GraphaxeRuntime)
	{
		super(runtime, "fx", "FX Reactor", Bundles.fx);
	}

	public override function buildOnce():Void
	{
		resetLayers();
		setSceneBounds(930.0, 690.0);

		var backing = ShowcaseAssetTools.solid(930.0, 690.0, 0x08111A, 1.0, runtime);
		backing.alpha = 0.8;
		sceneRoot.addChild(backing);

		var title = new TextField(0.0, 36.0, "FX Reactor", new TextFormat("_sans", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.autoSize = TextFieldAutoSize.LEFT;
		title.x = 20.0;
		title.y = 16.0;
		hudRoot.addChild(title);

		var subtitle = new TextField(780.0, 46.0,
			"Gravity lensing, particles, live shaders, god rays, and wave passes in one toggle-heavy reactor shot.",
			new TextFormat("_sans", 13, 0xA8C4D8, Align.LEFT, Align.TOP));
		subtitle.x = 20.0;
		subtitle.y = 54.0;
		subtitle.wordWrap = true;
		hudRoot.addChild(subtitle);

		var sceneSurface = ShowcaseAssetTools.solid(VIEW_WIDTH, SCENE_SURFACE_HEIGHT, 0x07111C, 1.0, runtime);
		sceneSurface.x = 20.0;
		sceneSurface.y = 124.0;
		sceneSurface.alpha = 0.94;
		sceneRoot.addChild(sceneSurface);

		gpuBackdrop = new RenderView(VIEW_WIDTH, VIEW_HEIGHT, function(context)
		{
			var t = time;
			var red = Std.int(6 + (Math.sin(t * 0.52) * 0.5 + 0.5) * 22 + (Math.sin(t * 1.6 + 1.8) * 0.5 + 0.5) * 8);
			var green = Std.int(12 + (Math.sin(t * 0.86 + 1.1) * 0.5 + 0.5) * 36);
			var blue = Std.int(24 + (Math.sin(t * 1.14 + 0.4) * 0.5 + 0.5) * 68);
			context.clear((red << 16) | (green << 8) | blue, 1.0, true, false);
		});
		gpuBackdrop.x = 20.0;
		gpuBackdrop.y = 124.0;
		gpuBackdrop.continuous = true;
		sceneRoot.addChild(gpuBackdrop);

		surfaceOverlay = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.gridOverlay));
		applyFxImageSmoothing(surfaceOverlay);
		surfaceOverlay.x = 20.0;
		surfaceOverlay.y = 124.0;
		surfaceOverlay.width = VIEW_WIDTH;
		surfaceOverlay.height = VIEW_HEIGHT;
		surfaceOverlay.alpha = 0.04;
		surfaceOverlay.color = 0x7FAFD0;
		sceneRoot.addChild(surfaceOverlay);

		var footerRule = ShowcaseAssetTools.solid(VIEW_WIDTH, 1.0, 0x304B62, 1.0, runtime);
		footerRule.x = 20.0;
		footerRule.y = 534.0;
		footerRule.alpha = 0.52;
		hudRoot.addChild(footerRule);

		var reactorCenterX = VIEW_WIDTH * 0.5;
		var reactorCenterY = VIEW_HEIGHT * 0.5;

		reactorHost = new Sprite();
		reactorHost.x = 20.0;
		reactorHost.y = 124.0;
		sceneRoot.addChild(reactorHost);

		reactorSource = new Sprite();
		reactorSource.clipRect = new Rectangle(0.0, 0.0, VIEW_WIDTH, VIEW_HEIGHT);
		reactorHost.addChild(reactorSource);

		fieldBackdrop = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.backdropHorizon));
		applyFxImageSmoothing(fieldBackdrop);
		fieldBackdrop.width = VIEW_WIDTH;
		fieldBackdrop.height = VIEW_HEIGHT;
		fieldBackdrop.alpha = 0.28;
		fieldBackdrop.color = 0xA0B9D3;
		reactorSource.addChild(fieldBackdrop);

		fieldGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		applyFxImageSmoothing(fieldGlow);
		fieldGlow.width = 560.0;
		fieldGlow.height = 560.0;
		fieldGlow.alignPivot();
		fieldGlow.x = reactorCenterX;
		fieldGlow.y = reactorCenterY;
		fieldGlow.alpha = 0.18;
		fieldGlow.color = 0x58D6FF;
		fieldGlow.blendMode = BlendMode.ADD;
		reactorSource.addChild(fieldGlow);

		fieldGrid = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.gridOverlay));
		applyFxImageSmoothing(fieldGrid);
		fieldGrid.width = VIEW_WIDTH;
		fieldGrid.height = VIEW_HEIGHT;
		fieldGrid.alignPivot();
		fieldGrid.x = reactorCenterX;
		fieldGrid.y = reactorCenterY;
		fieldGrid.alpha = 0.035;
		fieldGrid.color = 0x5E8FB3;
		reactorSource.addChild(fieldGrid);

		gravityHalo = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		applyFxImageSmoothing(gravityHalo);
		gravityHalo.width = 118.0;
		gravityHalo.height = 118.0;
		gravityHalo.alignPivot();
		gravityHalo.alpha = 0.0;
		gravityHalo.color = 0x2C5C84;
		gravityHalo.blendMode = BlendMode.NORMAL;
		reactorSource.addChild(gravityHalo);

		gravityCore = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		applyFxImageSmoothing(gravityCore);
		gravityCore.width = 36.0;
		gravityCore.height = 36.0;
		gravityCore.alignPivot();
		gravityCore.alpha = 0.0;
		gravityCore.color = 0x000000;
		gravityCore.blendMode = BlendMode.NORMAL;
		reactorSource.addChild(gravityCore);

		godRayLayer = new Sprite();
		godRayLayer.clipRect = new Rectangle(0.0, 0.0, VIEW_WIDTH, VIEW_HEIGHT);
		reactorSource.addChild(godRayLayer);
		buildGodRayLayer(reactorCenterX, reactorCenterY);

		reactorFxGroup = new Sprite();
		reactorFxGroup.x = reactorCenterX;
		reactorFxGroup.y = reactorCenterY;
		reactorFxGroup.clipRect = new Rectangle(-FX_CAPTURE_WIDTH * 0.5, -FX_CAPTURE_HEIGHT * 0.5, FX_CAPTURE_WIDTH, FX_CAPTURE_HEIGHT);
		reactorSource.addChild(reactorFxGroup);

		reactorFxBounds = ShowcaseAssetTools.solid(FX_CAPTURE_WIDTH, FX_CAPTURE_HEIGHT, 0xFFFFFF, 1.0, runtime);
		reactorFxBounds.x = -FX_CAPTURE_WIDTH * 0.5;
		reactorFxBounds.y = -FX_CAPTURE_HEIGHT * 0.5;
		reactorFxBounds.alpha = 0.0;
		reactorFxBounds.interactive = false;
		reactorFxGroup.addChild(reactorFxBounds);

		fieldPlateBackdrop = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		applyFxImageSmoothing(fieldPlateBackdrop);
		fieldPlateBackdrop.width = FX_PLATE_SIZE + 36.0;
		fieldPlateBackdrop.height = FX_PLATE_SIZE + 36.0;
		fieldPlateBackdrop.alignPivot();
		fieldPlateBackdrop.alpha = 0.22;
		fieldPlateBackdrop.color = 0x5AAFD4;
		fieldPlateBackdrop.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(fieldPlateBackdrop);

		fieldPlateGrid = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorRing));
		applyFxImageSmoothing(fieldPlateGrid);
		fieldPlateGrid.width = FX_PLATE_SIZE - 20.0;
		fieldPlateGrid.height = FX_PLATE_SIZE - 20.0;
		fieldPlateGrid.alignPivot();
		fieldPlateGrid.alpha = 0.08;
		fieldPlateGrid.color = 0x7EDFFF;
		fieldPlateGrid.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(fieldPlateGrid);

		smokeLayer = new Sprite();
		reactorFxGroup.addChild(smokeLayer);

		var smokePrimary = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorSmoke));
		applyFxImageSmoothing(smokePrimary);
		smokePrimary.width = 360.0;
		smokePrimary.height = 360.0;
		smokePrimary.alignPivot();
		smokePrimary.x = 0.0;
		smokePrimary.y = -6.0;
		smokePrimary.alpha = 0.44;
		smokePrimary.color = 0xC7F5FF;
		smokeLayer.addChild(smokePrimary);

		var smokeSecondary = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorSmoke));
		applyFxImageSmoothing(smokeSecondary);
		smokeSecondary.width = 250.0;
		smokeSecondary.height = 250.0;
		smokeSecondary.alignPivot();
		smokeSecondary.x = 0.0;
		smokeSecondary.y = 14.0;
		smokeSecondary.alpha = 0.22;
		smokeSecondary.color = 0xFFBC73;
		smokeLayer.addChild(smokeSecondary);

		mistParticles = new ParticleEmitter(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorSmoke), 180);
		applyFxParticleSmoothing(mistParticles);
		mistParticles.emissionRate = 6.0;
		mistParticles.emissionAreaWidth = 42.0;
		mistParticles.emissionAreaHeight = 18.0;
		mistParticles.gravityY = -10.0;
		mistParticles.drag = 0.08;
		mistParticles.speedMin = 14.0;
		mistParticles.speedMax = 40.0;
		mistParticles.scaleMin = 0.09;
		mistParticles.scaleMax = 0.22;
		mistParticles.lifeMin = 0.8;
		mistParticles.lifeMax = 1.6;
		mistParticles.spinMin = -0.4;
		mistParticles.spinMax = 0.4;
		mistParticles.alphaStart = 0.18;
		mistParticles.angle = -Math.PI * 0.5;
		mistParticles.spread = Math.PI * 0.85;
		mistParticles.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(mistParticles);

		beamVertical = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorBeam));
		applyFxImageSmoothing(beamVertical);
		beamVertical.width = 190.0;
		beamVertical.height = 540.0;
		beamVertical.alignPivot();
		beamVertical.x = 0.0;
		beamVertical.y = 0.0;
		beamVertical.alpha = 0.48;
		beamVertical.color = 0x7CF6FF;
		beamVertical.blendMode = BlendMode.ADD;
		beamVertical.filter = new FilterChain([new BlurFilter(6.0, 6.0), new GlowFilter(0x7CF6FF, 0.78, 8.0, 8.0, 1.2)]);
		reactorFxGroup.addChild(beamVertical);

		beamHorizontal = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorBeam));
		applyFxImageSmoothing(beamHorizontal);
		beamHorizontal.width = 170.0;
		beamHorizontal.height = 520.0;
		beamHorizontal.alignPivot();
		beamHorizontal.x = 0.0;
		beamHorizontal.y = 0.0;
		beamHorizontal.rotation = Math.PI * 0.5;
		beamHorizontal.alpha = 0.28;
		beamHorizontal.color = 0xFFC579;
		beamHorizontal.blendMode = BlendMode.ADD;
		beamHorizontal.filter = new FilterChain([new BlurFilter(8.0, 8.0), new GlowFilter(0xFFC579, 0.72, 10.0, 10.0, 1.1)]);
		reactorFxGroup.addChild(beamHorizontal);

		outerRing = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorRing));
		applyFxImageSmoothing(outerRing);
		outerRing.width = 430.0;
		outerRing.height = 430.0;
		outerRing.alignPivot();
		outerRing.x = 0.0;
		outerRing.y = 0.0;
		outerRing.alpha = 0.28;
		outerRing.color = 0x7AE8FF;
		outerRing.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(outerRing);

		orbitParticles = new ParticleEmitter(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorSpark), 360);
		applyFxParticleSmoothing(orbitParticles);
		orbitParticles.addTextureVariant(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorShard));
		orbitParticles.emissionRate = 24.0;
		orbitParticles.emissionAreaWidth = 12.0;
		orbitParticles.emissionAreaHeight = 12.0;
		orbitParticles.gravityY = 0.0;
		orbitParticles.drag = 0.16;
		orbitParticles.speedMin = 44.0;
		orbitParticles.speedMax = 132.0;
		orbitParticles.scaleMin = 0.08;
		orbitParticles.scaleMax = 0.22;
		orbitParticles.lifeMin = 0.28;
		orbitParticles.lifeMax = 0.7;
		orbitParticles.spinMin = -4.0;
		orbitParticles.spinMax = 4.0;
		orbitParticles.alphaStart = 0.76;
		orbitParticles.spread = Math.PI * 0.8;
		orbitParticles.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(orbitParticles);

		pulseRing = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorRing));
		applyFxImageSmoothing(pulseRing);
		pulseRing.width = 340.0;
		pulseRing.height = 340.0;
		pulseRing.alignPivot();
		pulseRing.x = 0.0;
		pulseRing.y = 0.0;
		pulseRing.alpha = 0.82;
		pulseRing.color = 0xFFB96F;
		pulseRing.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(pulseRing);

		for (index in 0...3)
		{
			var waveRing = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorRing));
			applyFxImageSmoothing(waveRing);
			waveRing.width = 280.0;
			waveRing.height = 280.0;
			waveRing.alignPivot();
			waveRing.x = 0.0;
			waveRing.y = 0.0;
			waveRing.alpha = 0.0;
			waveRing.visible = false;
			waveRing.color = index % 2 == 0 ? 0x78EBFF : 0xFFCA80;
			waveRing.blendMode = BlendMode.ADD;
			reactorFxGroup.addChild(waveRing);
			waveRings.push(waveRing);
		}

		reactorGlow = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.cardGlow));
		applyFxImageSmoothing(reactorGlow);
		reactorGlow.width = 340.0;
		reactorGlow.height = 340.0;
		reactorGlow.alignPivot();
		reactorGlow.x = 0.0;
		reactorGlow.y = 0.0;
		reactorGlow.alpha = 0.46;
		reactorGlow.color = 0xFFB864;
		reactorGlow.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(reactorGlow);

		pulseImage = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorCore));
		applyFxImageSmoothing(pulseImage);
		pulseImage.width = 280.0;
		pulseImage.height = 280.0;
		pulseImage.alignPivot();
		pulseImage.x = 0.0;
		pulseImage.y = 0.0;
		pulseImage.alpha = 0.96;
		pulseImage.blendMode = BlendMode.NORMAL;
		pulseImage.filter = new FilterChain([
			new GlowFilter(0xFFB55D, 0.62, 9.0, 9.0, 1.05),
			new GlowFilter(0x70F0E1, 0.42, 7.0, 7.0, 0.95),
			new BlurFilter(0.8, 0.8)
		]);
		reactorFxGroup.addChild(pulseImage);

		sparkImage = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorSpark));
		applyFxImageSmoothing(sparkImage);
		sparkImage.width = 150.0;
		sparkImage.height = 150.0;
		sparkImage.alignPivot();
		sparkImage.x = 0.0;
		sparkImage.y = 0.0;
		sparkImage.alpha = 0.84;
		sparkImage.color = 0xF5FCFF;
		sparkImage.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(sparkImage);

		burstParticles = new ParticleEmitter(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorSpark), 300);
		applyFxParticleSmoothing(burstParticles);
		burstParticles.addTextureVariant(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorShard));
		burstParticles.gravityY = 0.0;
		burstParticles.drag = 0.3;
		burstParticles.blendMode = BlendMode.ADD;
		reactorFxGroup.addChild(burstParticles);

		shardLayer = new Sprite();
		reactorFxGroup.addChild(shardLayer);
		shardLastShockwave = [];
		shardOrbitPhase = [];
		shardPosX = [];
		shardPosY = [];
		shardVelX = [];
		shardVelY = [];
		for (index in 0...16)
		{
			var shard = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.fx.reactorShard));
			applyFxImageSmoothing(shard);
			shard.width = 68.0;
			shard.height = 68.0;
			shard.blendMode = BlendMode.ADD;
			shard.alpha = 0.76;
			shardLayer.addChild(shard);
			shards.push(shard);
			var initialPhase = index * 0.44;
			var initialRadius = 118.0 + (index % 4) * 18.0;
			shardOrbitPhase.push(initialPhase);
			shardPosX.push(Math.cos(initialPhase) * initialRadius * 1.22);
			shardPosY.push(Math.sin(initialPhase * 1.04) * initialRadius * 0.48);
			shardVelX.push(0.0);
			shardVelY.push(0.0);
			shardLastShockwave.push(-1);
		}

		gravityFilter = new ShowcaseGravityWellFilter();
		pulseShockwaveFilter = new ShowcaseShockwaveFilter();
		reactorEffectChain = new FilterChain();
		pulseEffect = new ShowcasePulseEffect("showcase.fx.pulse");

		renderTexture = runtime.createRenderTexture(VIEW_WIDTH, VIEW_HEIGHT, true, true, 1.0);
		waveRenderTexture = runtime.createRenderTexture(VIEW_WIDTH, VIEW_HEIGHT, true, true, 1.0);
		offscreenPreview = new Image(waveRenderTexture);
		applyFxImageSmoothing(offscreenPreview);
		offscreenPreview.x = 20.0;
		offscreenPreview.y = 124.0;
		offscreenPreview.width = VIEW_WIDTH;
		offscreenPreview.height = VIEW_HEIGHT;
		offscreenPreview.visible = false;
		sceneRoot.addChild(offscreenPreview);

		waveMaterialChain = new MaterialChain();
		wavePassMaterial = new ShaderMaterial(null, new ShowcaseWaterWaveEffect("showcase.fx.waterWave"));
		wavePassMaterial.setUniform1("u_time", 0.0);
		wavePassMaterial.setUniform1("u_strength", 0.0);
		wavePassMaterial.setUniform4("u_waveA", 0.012, 24.0, 0.0, 0.55);
		wavePassMaterial.setUniform4("u_waveB", 0.008, 38.0, 0.0, 0.92);
		wavePassMaterial.setUniform4("u_originA", 0.50, 0.44, VIEW_WIDTH / VIEW_HEIGHT, 0.0);
		wavePassMaterial.setUniform4("u_originB", 0.52, 0.62, VIEW_WIDTH / VIEW_HEIGHT, 0.0);

		modeDropDown = applyShowcaseTheme(new DropDown<String>(new DataProvider(MODES.copy())));
		modeDropDown.setSize(190.0, 38.0);
		modeDropDown.x = 20.0;
		modeDropDown.y = 544.0;
		modeDropDown.selectedIndex = 0;
		modeDropDown.addEventListener(Event.CHANGE, function(_)
		{
			applyMode();
		});
		hudRoot.addChild(modeDropDown);

		intensityButton = applyShowcaseTheme(new Button("Intensity: Normal"));
		intensityButton.setSize(190.0, 38.0);
		intensityButton.x = 230.0;
		intensityButton.y = 544.0;
		intensityButton.addEventListener(Event.TRIGGERED, function(_)
		{
			intensityHigh = !intensityHigh;
			intensityButton.text = intensityHigh ? "Intensity: High" : "Intensity: Normal";
			refreshFlattenedSnapshotIfNeeded();
		});
		hudRoot.addChild(intensityButton);

		var surgeButton = applyShowcaseTheme(new Button("Pulse Surge"));
		surgeButton.setSize(150.0, 38.0);
		surgeButton.x = 430.0;
		surgeButton.y = 544.0;
		surgeButton.addEventListener(Event.TRIGGERED, function(_)
		{
			triggerSurge();
			refreshFlattenedSnapshotIfNeeded();
		});
		hudRoot.addChild(surgeButton);

		gravityCheck = createFeatureToggle("Gravity", 604.0, 544.0, true, function()
		{
			applyEffectFilters();
			refreshFlattenedSnapshotIfNeeded();
		});

		particlesCheck = createFeatureToggle("Particles", 712.0, 544.0, true, function()
		{
			syncParticleSystems(true);
			refreshFlattenedSnapshotIfNeeded();
		});

		godRayCheck = createFeatureToggle("God Rays", 816.0, 544.0, true, function()
		{
			applyEffectFilters();
			refreshFlattenedSnapshotIfNeeded();
		});

		waveCheck = createFeatureToggle("Waves", 604.0, 572.0, true, function()
		{
			applyEffectFilters();
			refreshFlattenedSnapshotIfNeeded();
		});

		shaderCheck = createFeatureToggle("Core Shader", 712.0, 572.0, true, function()
		{
			applyCoreShader();
			refreshFlattenedSnapshotIfNeeded();
		});

		statusField = new TextField(890.0, 72.0, "", new TextFormat("_sans", 13, 0xEAF6FF, Align.LEFT, Align.TOP));
		statusField.x = 20.0;
		statusField.y = 616.0;
		statusField.wordWrap = true;
		hudRoot.addChild(statusField);

		applyCoreShader();
		applyEffectFilters();
		syncParticleSystems(true);
		applyMode();
	}

	private inline function applyFxImageSmoothing(image:Image):Void
	{
		if (image != null) image.textureSmoothing = TextureSmoothing.BILINEAR;
	}

	private inline function applyFxParticleSmoothing(system:ParticleEmitter):Void
	{
		if (system != null) system.textureSmoothing = TextureSmoothing.BILINEAR;
	}

	public override function activate():Void
	{
		super.activate();
		attachParticleSystems();
		syncParticleSystems(true);
	}

	public override function deactivate():Void
	{
		super.deactivate();
		syncParticleSystems(false);
		detachParticleSystems();
		pulseSurge = 0.0;
		pulseShockwaveAge = -1.0;
	}

	public override function dispose():Void
	{
		detachParticleSystems();
		if (renderTexture != null)
		{
			renderTexture.dispose();
			renderTexture = null;
		}
		if (waveRenderTexture != null)
		{
			waveRenderTexture.dispose();
			waveRenderTexture = null;
		}
		if (waveMaterialChain != null)
		{
			waveMaterialChain.dispose();
			waveMaterialChain = null;
		}
		super.dispose();
	}

	public override function update(dt:Float):Void
	{
		time += dt;
		if (currentMode() != "Flattened")
		{
			pulseCycle += dt;
			if (pulseCycle >= 3.6)
			{
				triggerSurge();
			}
		}
		pulseSurge = Math.max(0.0, pulseSurge - dt * 0.72);
		if (pulseShockwaveAge >= 0.0)
		{
			pulseShockwaveAge += dt;
			if (pulseShockwaveAge > pulseShockwaveDuration)
			{
				pulseShockwaveAge = -1.0;
				applyEffectFilters();
			}
		}

		var intensityLevel = intensityHigh ? 1.0 : 0.0;
		var intensityBoost = 1.0 + intensityLevel * 0.42;
		var intensity = (intensityHigh ? 1.55 : 1.0) + pulseSurge * 0.72;
		var fxCenterX = 0.0;
		var fxCenterY = 0.0;
		var gravityEnabled = gravityCheck != null && gravityCheck.selected;
		var gravityCenterX = 0.5 + Math.sin(time * 0.43 + 0.8) * 0.12 + Math.sin(time * 1.14) * 0.02;
		var gravityCenterY = 0.5 + Math.cos(time * 0.37 + 1.9) * 0.09 + Math.sin(time * 0.86 + 0.4) * 0.025;
		gravityCenterX = Math.max(0.18, Math.min(0.82, gravityCenterX));
		gravityCenterY = Math.max(0.18, Math.min(0.82, gravityCenterY));
		var gravityOrbitCenterX = gravityCenterX * VIEW_WIDTH - VIEW_WIDTH * 0.5;
		var gravityOrbitCenterY = gravityCenterY * VIEW_HEIGHT - VIEW_HEIGHT * 0.5;
		var shardOrbitCenterX = gravityEnabled ? gravityOrbitCenterX : fxCenterX;
		var shardOrbitCenterY = gravityEnabled ? gravityOrbitCenterY : fxCenterY;

		fieldBackdrop.alpha = 0.28 + intensityLevel * 0.06 + Math.sin(time * 0.34) * 0.04 + pulseSurge * 0.08;
		fieldGlow.rotation -= dt * 0.04;
		fieldGlow.scaleX = 0.92 + intensityLevel * 0.08 + Math.sin(time * 0.58) * 0.04 + pulseSurge * 0.18;
		fieldGlow.scaleY = fieldGlow.scaleX;
		fieldGlow.alpha = 0.18 + intensityLevel * 0.12 + Math.sin(time * 0.8) * 0.04 + pulseSurge * 0.24;
		fieldGrid.rotation = Math.sin(time * 0.12) * 0.02;
		fieldGrid.scaleX = 1.0 + intensityLevel * 0.02 + Math.sin(time * 0.42) * 0.01;
		fieldGrid.scaleY = 1.0 + intensityLevel * 0.02 + Math.cos(time * 0.37) * 0.01;
		fieldPlateBackdrop.rotation += dt * 0.018;
		fieldPlateBackdrop.alpha = 0.12 + intensityLevel * 0.08 + Math.sin(time * 0.66) * 0.02 + pulseSurge * 0.08;
		fieldPlateGrid.rotation = Math.sin(time * 0.18) * 0.05;
		fieldPlateGrid.scaleX = 1.0 + intensityLevel * 0.05 + Math.sin(time * 0.52) * 0.03;
		fieldPlateGrid.scaleY = 1.0 + intensityLevel * 0.05 + Math.cos(time * 0.45) * 0.03;

		smokeLayer.rotation -= dt * (0.022 + pulseSurge * 0.04);
		smokeLayer.scaleX = 0.96 + intensityLevel * 0.08 + Math.sin(time * 0.52) * 0.04 + pulseSurge * 0.1;
		smokeLayer.scaleY = 0.98 + intensityLevel * 0.08 + Math.cos(time * 0.46) * 0.04 + pulseSurge * 0.12;

		var godRaysEnabled = godRayCheck != null && godRayCheck.selected;
		beamVertical.visible = true;
		beamHorizontal.visible = true;
		beamVertical.alpha = 0.24 + intensityLevel * 0.22 + pulseSurge * 0.24;
		beamHorizontal.alpha = 0.12 + intensityLevel * 0.18 + pulseSurge * 0.2;
		beamVertical.scaleX = 0.94 + intensityLevel * 0.1 + Math.sin(time * 1.8) * 0.04 + pulseSurge * 0.14;
		beamVertical.scaleY = 1.0 + intensityLevel * 0.14 + pulseSurge * 0.26;
		beamHorizontal.scaleX = 0.88 + intensityLevel * 0.12 + Math.cos(time * 1.24) * 0.06 + pulseSurge * 0.18;
		beamHorizontal.scaleY = 0.92 + intensityLevel * 0.08 + Math.sin(time * 1.52) * 0.04;
		updateGodRayLayer(godRaysEnabled, pulseSurge, dt, intensityLevel);

		outerRing.rotation += dt * (0.16 + pulseSurge * 0.24);
		outerRing.scaleX = 0.98 + intensityLevel * 0.08 + Math.sin(time * 0.9) * 0.03 + pulseSurge * 0.16;
		outerRing.scaleY = outerRing.scaleX;
		outerRing.alpha = 0.22 + intensityLevel * 0.16 + Math.sin(time * 1.2) * 0.04 + pulseSurge * 0.14;

		pulseRing.rotation -= dt * (0.26 + pulseSurge * 0.52);
		pulseRing.scaleX = 0.94 + intensityLevel * 0.12 + Math.sin(time * 1.7) * 0.07 + pulseSurge * 0.34;
		pulseRing.scaleY = pulseRing.scaleX;
		pulseRing.alpha = 0.58 + intensityLevel * 0.18 + Math.sin(time * 1.4) * 0.08 + pulseSurge * 0.18;

		reactorGlow.rotation += dt * 0.08;
		reactorGlow.scaleX = 0.92 + intensityLevel * 0.12 + Math.sin(time * 0.92) * 0.06 + pulseSurge * 0.24;
		reactorGlow.scaleY = reactorGlow.scaleX;
		reactorGlow.alpha = 0.34 + intensityLevel * 0.22 + Math.sin(time * 1.1) * 0.06 + pulseSurge * 0.18;

		pulseImage.rotation += dt * (0.18 + pulseSurge * 0.34);
		pulseImage.scaleX = 0.88 + intensityLevel * 0.08 + Math.sin(time * 1.9) * 0.05 + pulseSurge * 0.24;
		pulseImage.scaleY = pulseImage.scaleX;
		if (pulseImage.material != null && pulseImage.material.isShaderMaterial())
		{
			var shaderMaterial:gx.rendering.ShaderMaterial = cast pulseImage.material;
			shaderMaterial.setUniform1("u_time", time);
			shaderMaterial.setUniform1("u_glow", intensity);
			shaderMaterial.setUniform1("u_surge", pulseSurge);
		}

		sparkImage.rotation += dt * (1.4 + pulseSurge * 2.0);
		sparkImage.scaleX = 0.92 + intensityLevel * 0.14 + pulseSurge * 0.7;
		sparkImage.scaleY = sparkImage.scaleX;
		sparkImage.alpha = 0.68 + intensityLevel * 0.18 + Math.sin(time * 2.2) * 0.12 + pulseSurge * 0.28;

		for (index in 0...shards.length)
		{
			var shard = shards[index];
			var posX = shardPosX[index];
			var posY = shardPosY[index];
			var velX = shardVelX[index];
			var velY = shardVelY[index];
			var angularSpeed = gravityEnabled
				? 1.12 + index * 0.05
				: 0.82 + index * 0.04;
			var angle = time * angularSpeed + shardOrbitPhase[index];
			var radiusBase = gravityEnabled
				? 92.0 + (index % 4) * 16.0 + Math.sin(time * 1.6 + index) * 9.0
				: 118.0 + (index % 4) * 18.0 + Math.sin(time * 1.35 + index) * 10.0;
			var orbitPhase = angle * (gravityEnabled ? 1.0 : 1.04);
			var depthPhase = Math.sin(orbitPhase);
			var depth01 = depthPhase * 0.5 + 0.5;
			var radiusX = gravityEnabled ? radiusBase * 1.34 : radiusBase * 1.22;
			var radiusY = gravityEnabled ? radiusBase * 0.38 : radiusBase * 0.48;
			var lateralDrift = gravityEnabled ? 0.0 : Math.sin(time * 0.9 + index * 1.3) * 10.0;
			var verticalDrift = gravityEnabled ? 0.0 : Math.cos(time * 1.1 + index * 0.8) * 7.0;
			var anchorX = shardOrbitCenterX + Math.cos(angle) * radiusX + lateralDrift;
			var anchorY = shardOrbitCenterY + depthPhase * radiusY + verticalDrift;
			var anchorPull = (gravityEnabled ? 8.8 : 5.6) * intensityBoost;
			velX += (anchorX - posX) * anchorPull * dt;
			velY += (anchorY - posY) * anchorPull * dt;
			if (gravityEnabled)
			{
				velX += (gravityOrbitCenterX - posX) * 2.4 * dt;
				velY += (gravityOrbitCenterY - posY) * 2.4 * dt;
			}
			if (pulseShockwaveAge >= 0.0)
			{
				var shockProgress = pulseShockwaveAge / pulseShockwaveDuration;
				var shockRadius = 34.0 + shockProgress * 290.0;
				var shockWidth = 72.0;
				var shardDistance = Math.sqrt(posX * posX + posY * posY);
				var shockBand = 1.0 - Math.min(1.0, Math.abs(shardDistance - shockRadius) / shockWidth);
				if (shockBand > 0.0 && shardDistance > 0.001 && shardLastShockwave[index] != pulseShockwaveSerial)
				{
					var push = 94.0 * Math.max(0.35, shockBand);
					velX += (posX / shardDistance) * push;
					velY += (posY / shardDistance) * push;
					shardLastShockwave[index] = pulseShockwaveSerial;
				}
			}
			var drag = Math.exp(-dt * (gravityEnabled ? 4.8 : 3.8));
			velX *= drag;
			velY *= drag;
			posX += velX * dt;
			posY += velY * dt;
			shardPosX[index] = posX;
			shardPosY[index] = posY;
			shardVelX[index] = velX;
			shardVelY[index] = velY;
			shard.x = posX - shard.width * 0.5;
			shard.y = posY - shard.height * 0.5;
			shard.rotation = gravityEnabled ? angle * 2.05 + depthPhase * 0.35 : -angle * 1.72 + depthPhase * 0.22;
			var baseScale = (gravityEnabled ? 0.54 : 0.58) + (index % 3) * 0.08 + intensityLevel * 0.04;
			var depthScale = 0.72 + depth01 * 0.52;
			shard.scaleX = baseScale * depthScale;
			shard.scaleY = shard.scaleX * (0.92 + depth01 * 0.12);
			shard.alpha = (gravityEnabled ? 0.34 : 0.36) + intensityLevel * 0.12 + depth01 * 0.38;
		}
		if (shardLayer != null)
		{
			shardLayer.sortChildren(function(a, b)
			{
				return a.y < b.y ? -1 : (a.y > b.y ? 1 : 0);
			});
		}

		var wavesEnabled = waveCheck != null && waveCheck.selected;
		updateWavePreview(wavesEnabled, pulseSurge);
		for (index in 0...waveRings.length)
		{
			var ring = waveRings[index];
			ring.visible = false;
			ring.alpha = 0.0;
		}

		syncParticleAnimation(fxCenterX, fxCenterY, pulseSurge, intensityLevel);

		if (gravityHalo != null)
		{
			gravityHalo.visible = gravityEnabled;
			gravityHalo.x = gravityCenterX * VIEW_WIDTH;
			gravityHalo.y = gravityCenterY * VIEW_HEIGHT;
			gravityHalo.alpha = gravityEnabled ? 0.14 + intensityLevel * 0.12 + pulseSurge * 0.08 : 0.0;
			gravityHalo.scaleX = 0.82 + intensityLevel * 0.08 + Math.sin(time * 1.2) * 0.05 + pulseSurge * 0.1;
			gravityHalo.scaleY = 0.78 + intensityLevel * 0.08 + Math.cos(time * 1.05) * 0.05 + pulseSurge * 0.08;
			gravityHalo.rotation += dt * 0.22;
		}
		if (gravityCore != null)
		{
			gravityCore.visible = gravityEnabled;
			gravityCore.x = gravityCenterX * VIEW_WIDTH;
			gravityCore.y = gravityCenterY * VIEW_HEIGHT;
			gravityCore.alpha = gravityEnabled ? 0.82 + intensityLevel * 0.12 : 0.0;
			gravityCore.scaleX = 0.68 + intensityLevel * 0.06 + Math.sin(time * 2.1) * 0.03;
			gravityCore.scaleY = 0.68 + intensityLevel * 0.06 + Math.cos(time * 1.8) * 0.03;
			gravityCore.rotation -= dt * 0.4;
		}

		gravityFilter.centerX = gravityCenterX;
		gravityFilter.centerY = gravityCenterY;
		gravityFilter.time = time;
		gravityFilter.radius = 0.115 + intensityLevel * 0.015 + pulseSurge * 0.02;
		gravityFilter.strength = 1.08 + intensityLevel * 0.34 + pulseSurge * 0.36;
		gravityFilter.setRequiresRedraw();
		if (pulseShockwaveFilter != null)
		{
			var shockActive = pulseShockwaveAge >= 0.0;
			var shockProgress = shockActive ? pulseShockwaveAge / pulseShockwaveDuration : 0.0;
			pulseShockwaveFilter.centerX = 0.5;
			pulseShockwaveFilter.centerY = 0.5;
			pulseShockwaveFilter.radius = shockActive ? 0.04 + shockProgress * 0.72 : 0.0;
			pulseShockwaveFilter.width = shockActive ? 0.10 + (1.0 - shockProgress) * 0.03 : 0.12;
			pulseShockwaveFilter.strength = shockActive ? (0.018 + (1.0 - shockProgress) * 0.012) * (1.0 + intensityLevel * 0.45) : 0.0;
			pulseShockwaveFilter.setRequiresRedraw();
		}

		renderScenePreviews(wavesEnabled, gravityEnabled);
		refreshReflattenedSnapshotIfNeeded();

		statusField.text = "Mode: " + currentMode() + " | intensity " + (intensityHigh ? "high" : "normal") + " | fx " + formatFeatureSummary()
			+ "\nGravity lensing, wave refraction, particle wakes, and reactor rays can be toggled in every render mode.";

		telemetry = new ShowcaseTelemetry(
			"Reactive reactor field.",
			currentMode() + " | " + formatFeatureSummary(),
			switch (currentMode())
			{
				case "Source Cache": "Source caching preserves the full reactor stack while reducing redraw work.";
				case "RenderTexture": "The full reactor stack is rendered to an offscreen texture, then displayed as one surface.";
				case "Flattened": "Flattened mode captures the current reactor state so you can compare the visual tradeoff.";
				case "Reflattened": "Reflattened mode rebuilds the flattened snapshot every tick so the motion keeps updating.";
				default: "Live mode keeps the orb, particles, and post effects fully reactive.";
			},
			[
				"gravity well: " + toggleState(gravityCheck),
				"particles: " + toggleState(particlesCheck),
				"god rays: " + toggleState(godRayCheck),
				"wave pass: " + toggleState(waveCheck),
				"core shader: " + toggleState(shaderCheck),
				"offscreen bundle: " + (currentMode() == "RenderTexture" ? "live" : "idle"),
			]
		);
	}

	private function applyMode():Void
	{
		var mode = currentMode();
		reactorSource.unflatten();
		reactorSource.cacheMode = CacheMode.NONE;
		switch (mode)
		{
			case "Source Cache":
				reactorSource.cacheMode = CacheMode.SOURCE;
			case "Flattened":
				reactorSource.flatten();
			case "Reflattened":
				reactorSource.flatten();
			default:
		}

		var wavesEnabled = waveCheck != null && waveCheck.selected;
		var gravityEnabled = gravityCheck != null && gravityCheck.selected;
		renderScenePreviews(wavesEnabled, gravityEnabled);
		syncPreviewVisibility(wavesEnabled, gravityEnabled);
	}

	private function currentMode():String
	{
		return modeDropDown != null && modeDropDown.selectedItem != null ? modeDropDown.selectedItem : MODES[0];
	}

	private function attachParticleSystems():Void
	{
		if (orbitParticles != null && !runtime.juggler.contains(orbitParticles))
		{
			runtime.juggler.add(orbitParticles);
		}
		if (mistParticles != null && !runtime.juggler.contains(mistParticles))
		{
			runtime.juggler.add(mistParticles);
		}
		if (burstParticles != null && !runtime.juggler.contains(burstParticles))
		{
			runtime.juggler.add(burstParticles);
		}
	}

	private function detachParticleSystems():Void
	{
		if (orbitParticles != null && runtime.juggler.contains(orbitParticles))
		{
			runtime.juggler.remove(orbitParticles);
		}
		if (mistParticles != null && runtime.juggler.contains(mistParticles))
		{
			runtime.juggler.remove(mistParticles);
		}
		if (burstParticles != null && runtime.juggler.contains(burstParticles))
		{
			runtime.juggler.remove(burstParticles);
		}
	}

	private function syncParticleAnimation(centerX:Float, centerY:Float, surge:Float, intensityLevel:Float):Void
	{
		var enabled = particlesCheck != null && particlesCheck.selected;
		if (!enabled || orbitParticles == null || mistParticles == null)
		{
			return;
		}

		orbitParticles.emissionRate = 24.0 + intensityLevel * 16.0;
		orbitParticles.speedMin = 44.0 + intensityLevel * 18.0;
		orbitParticles.speedMax = 132.0 + intensityLevel * 48.0;
		mistParticles.emissionRate = 6.0 + intensityLevel * 6.0;
		mistParticles.speedMin = 14.0 + intensityLevel * 10.0;
		mistParticles.speedMax = 40.0 + intensityLevel * 18.0;

		var orbitRadiusX = 98.0 + intensityLevel * 12.0 + surge * 56.0;
		var orbitRadiusY = 74.0 + intensityLevel * 8.0 + surge * 34.0;
		orbitParticles.emitterX = centerX + Math.cos(time * 1.7) * orbitRadiusX;
		orbitParticles.emitterY = centerY + Math.sin(time * 2.4) * orbitRadiusY;
		orbitParticles.angle = time * (2.08 + intensityLevel * 0.22) + Math.PI * 0.15;
		orbitParticles.alpha = 0.74 + intensityLevel * 0.16 + surge * 0.24;

		mistParticles.emitterX = centerX + Math.sin(time * 0.7) * 18.0;
		mistParticles.emitterY = centerY + 46.0 + Math.cos(time * 0.9) * 10.0;
		mistParticles.alpha = 0.18 + intensityLevel * 0.08 + surge * 0.08;
	}

	private function syncParticleSystems(prewarm:Bool):Void
	{
		if (orbitParticles == null || mistParticles == null || burstParticles == null)
		{
			return;
		}

		var enabled = particlesCheck != null && particlesCheck.selected && root.visible;
		if (enabled)
		{
			if (!orbitParticles.isEmitting) orbitParticles.start(prewarm ? 0.42 : 0.0);
			if (!mistParticles.isEmitting) mistParticles.start(prewarm ? 0.9 : 0.0);
		}
		else
		{
			orbitParticles.stop(true);
			mistParticles.stop(true);
			burstParticles.stop(true);
		}
	}

	private function triggerSurge():Void
	{
		pulseSurge = 1.0;
		pulseCycle = 0.0;
		pulseShockwaveAge = 0.0;
		pulseShockwaveSerial++;
		applyEffectFilters();

		if (particlesCheck != null && particlesCheck.selected && burstParticles != null)
		{
			burstParticles.emitBurst(0.0, 0.0, 36, 0xFFB55D, 100.0, 240.0, 0.18, 0.48, 0.12, 0.28, 0.96);
			burstParticles.emitBurst(0.0, 0.0, 24, 0x70F0E1, 120.0, 280.0, 0.2, 0.52, 0.08, 0.22, 0.82);
			burstParticles.emitBurst(0.0, 0.0, 10, 0xF4FBFF, 180.0, 320.0, 0.08, 0.16, 0.06, 0.18, 0.66);
		}
	}

	private function applyCoreShader():Void
	{
		if (pulseImage == null) return;

		if (shaderCheck != null && shaderCheck.selected)
		{
			var material = pulseImage.useShaderEffect(pulseEffect);
			material.setUniform1("u_time", time);
			material.setUniform1("u_glow", intensityHigh ? 1.24 : 1.0);
			material.setUniform1("u_surge", pulseSurge);
		}
		else if (pulseImage.material != null && pulseImage.material.isShaderMaterial())
		{
			pulseImage.clearShaderEffect();
		}
	}

	private function applyEffectFilters():Void
	{
		if (reactorEffectChain == null)
		{
			reactorEffectChain = new FilterChain();
		}

		while (reactorEffectChain.numFilters > 0)
		{
			reactorEffectChain.removeFilterAt(reactorEffectChain.numFilters - 1);
		}

		var enabledFilters:Array<FragmentFilter> = [];
		if (gravityCheck != null && gravityCheck.selected) enabledFilters.push(gravityFilter);
		if (pulseShockwaveAge >= 0.0 && pulseShockwaveFilter != null) enabledFilters.push(pulseShockwaveFilter);
		for (filter in enabledFilters)
		{
			reactorEffectChain.addFilter(filter);
		}

		if (reactorSource != null) reactorSource.filter = null;
		if (offscreenPreview != null) offscreenPreview.filter = reactorEffectChain.numFilters > 0 ? reactorEffectChain : null;
	}

	private function buildGodRayLayer(centerX:Float, centerY:Float):Void
	{
		if (godRayLayer == null) return;
		var configs = [
			{x: 0.0, y: 0.0, width: VIEW_WIDTH, height: VIEW_HEIGHT, alpha: 0.78, color: 0xD8F6FF, skew: -0.26, fade: 1.0, shear: 0.5, contrast: 2.0, speed: 0.1, size: 0.065, offset: 0.18}
		];

		for (index in 0...configs.length)
		{
			var config = configs[index];
			var shaft = new ShowcaseGodRayPlane(config.width, config.height);
			shaft.x = config.x;
			shaft.y = config.y;
			shaft.alpha = 0.0;
			shaft.blendMode = BlendMode.ADD;
			shaft.color = config.color;
			shaft.interactive = false;
			shaft.size = config.size;
			shaft.skew = config.skew;
			shaft.fade = config.fade;
			shaft.shear = config.shear;
			shaft.contrast = config.contrast;
			shaft.speed = config.speed;
			shaft.textureOffset = config.offset;
			shaft.visible = false;

			godRayLayer.addChild(shaft);
			godRayPlanes.push(shaft);
			godRayBaseAlpha.push(config.alpha);
		}
	}

	private function updateGodRayLayer(enabled:Bool, surge:Float, dt:Float, intensityLevel:Float):Void
	{
		if (godRayLayer == null) return;
		godRayLayer.visible = enabled;

		for (index in 0...godRayPlanes.length)
		{
			var shaft = godRayPlanes[index];
			if (shaft == null) continue;

			shaft.advanceTime(dt);
			shaft.visible = enabled;
			shaft.alpha = enabled ? (index < godRayBaseAlpha.length ? godRayBaseAlpha[index] : 0.24) + intensityLevel * 0.22 + surge * 0.08 : 0.0;
			shaft.scaleX = 1.0 + intensityLevel * 0.08;
			shaft.scaleY = 1.0 + intensityLevel * 0.16;
		}
	}

	private function createFeatureToggle(label:String, x:Float, y:Float, selected:Bool, onChange:Void->Void):CheckBox
	{
		var check = applyShowcaseTheme(new CheckBox(label));
		check.x = x;
		check.y = y;
		check.selected = selected;
		check.addEventListener(Event.CHANGE, function(_)
		{
			if (onChange != null) onChange();
		});
		hudRoot.addChild(check);
		return check;
	}

	private function syncPreviewVisibility(wavesEnabled:Bool, gravityEnabled:Bool):Void
	{
		var renderTextureMode = currentMode() == "RenderTexture";
		var useCapturedPreview = wavesEnabled || gravityEnabled || pulseShockwaveAge >= 0.0 || renderTextureMode;
		if (reactorHost != null) reactorHost.visible = !useCapturedPreview;
		if (offscreenPreview != null) offscreenPreview.visible = useCapturedPreview;
	}

	private function updateWavePreview(enabled:Bool, surge:Float):Void
	{
		if (wavePassMaterial == null) return;
		wavePassMaterial.setUniform1("u_time", time);
		wavePassMaterial.setUniform1("u_strength", enabled ? 1.0 + surge * 0.18 : 0.0);
		syncPreviewVisibility(enabled, gravityCheck != null && gravityCheck.selected);
	}

	private function renderScenePreviews(wavesEnabled:Bool, gravityEnabled:Bool):Void
	{
		var useCapturedPreview = wavesEnabled || gravityEnabled || pulseShockwaveAge >= 0.0 || currentMode() == "RenderTexture";
		if (useCapturedPreview && renderTexture != null && waveRenderTexture != null)
		{
			drawSceneIntoPreview(renderTexture);
			if (waveMaterialChain != null)
			{
				waveMaterialChain.clearPasses();
				if (wavesEnabled && wavePassMaterial != null) waveMaterialChain.addPass(wavePassMaterial);
				waveMaterialChain.render(runtime, renderTexture, waveRenderTexture, VIEW_WIDTH, VIEW_HEIGHT, 0x07111C, 0.94);
			}
		}
	}

	private function drawSceneIntoPreview(target:RenderTexture):Void
	{
		if (target == null) return;

		var sceneSpaceMatrix = new Matrix();
		sceneSpaceMatrix.translate(-20.0, -124.0);
		target.drawBundled(function()
		{
			if (gpuBackdrop != null) target.draw(gpuBackdrop, sceneSpaceMatrix, 1.0, false);
			if (reactorSource != null) target.draw(reactorSource, null, 1.0, false);
			if (surfaceOverlay != null) target.draw(surfaceOverlay, sceneSpaceMatrix, 1.0, false);
		}, true, 0x07111C, 0.94);
	}

	private function formatFeatureSummary():String
	{
		var parts:Array<String> = [];
		if (gravityCheck != null && gravityCheck.selected) parts.push("gravity");
		if (particlesCheck != null && particlesCheck.selected) parts.push("particles");
		if (godRayCheck != null && godRayCheck.selected) parts.push("rays");
		if (waveCheck != null && waveCheck.selected) parts.push("waves");
		if (shaderCheck != null && shaderCheck.selected) parts.push("shader");
		return parts.length > 0 ? parts.join(", ") : "minimal";
	}

	private function refreshFlattenedSnapshotIfNeeded():Void
	{
		if (currentMode() != "Flattened")
		{
			return;
		}

		reactorSource.unflatten();
		reactorSource.flatten();
	}

	private function refreshReflattenedSnapshotIfNeeded():Void
	{
		if (currentMode() != "Reflattened")
		{
			return;
		}

		reactorSource.flatten();
	}

	private inline function toggleState(check:CheckBox):String
	{
		return check != null && check.selected ? "on" : "off";
	}
}
