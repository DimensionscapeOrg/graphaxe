package showcase.demo;

import StringTools;
import haxe.io.Bytes;
import gx.assets.AssetBundleRef;
import gx.assets.AssetCatalogEntry;
import gx.assets.AssetKind;
import gx.display.Animation;
import gx.display.BitmapData;
import gx.display.BlendMode;
import gx.display.Canvas;
import gx.display.Image;
import gx.display.Sprite;
import gx.errors.StateError;
import gx.events.Event;
import gx.math.Point;
import gx.math.Rectangle;
import gx.particles.ParticleEmitter;
import gx.particles.ParticleEmitterDrawMode;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureBook;
import gx.textures.TextureBookOptions;
import gx.textures.TextureBatchMode;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureTreePolicy;
import gx.ui.Button;
import gx.ui.CheckBox;
import gx.ui.DataProvider;
import gx.ui.DropDown;
import gx.utils.Align;
import showcase.assets.Bundles;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseTelemetry;

private enum FleetTextureMode
{
	Loose;
	LooseNoMultitexture;
	Atlas;
	Book;
	TreeManaged;
	TreeExplicit;
}

private typedef SceneTextureAsset =
{
	var id:String;
	var path:String;
	var sourceTexture:Texture;
	var width:Int;
	var height:Int;
}

private typedef FleetSceneAssets =
{
	var background:Array<SceneTextureAsset>;
	var celestial:Array<SceneTextureAsset>;
	var trafficShips:Array<SceneTextureAsset>;
	var trafficRockets:Array<SceneTextureAsset>;
	var structures:Array<SceneTextureAsset>;
	var props:Array<SceneTextureAsset>;
	var hazards:Array<SceneTextureAsset>;
	var projectiles:Array<SceneTextureAsset>;
	var effects:Array<SceneTextureAsset>;
}

private typedef LaneConfig =
{
	var id:Int;
	var baseY:Float;
	var amplitude:Float;
	var secondary:Float;
	var frequency:Float;
	var speed:Float;
	var direction:Float;
	var bend:Float;
}

private typedef LanePose =
{
	var x:Float;
	var y:Float;
	var rotation:Float;
}

private typedef BatteryConfig =
{
	var x:Float;
	var y:Float;
	var cadence:Float;
	var laneBias:Int;
}

private typedef ModeResourcePack =
{
	var mode:FleetTextureMode;
	var detail:String;
	var pageCount:Int;
	var textures:Map<String, Texture>;
	var atlases:Array<DynamicTextureAtlas>;
	var books:Array<TextureBook>;
	var standaloneTextures:Array<Texture>;
	var tree:TextureTree;
}

private typedef StaticNodeState =
{
	var image:Image;
	var assetId:String;
	var baseX:Float;
	var baseY:Float;
	var scale:Float;
	var rotationOffset:Float;
	var bobPhase:Float;
	var bobAmount:Float;
	var spinSpeed:Float;
}

private typedef HazardState =
{
	var image:Image;
	var assetId:String;
	var anchorX:Float;
	var anchorY:Float;
	var driftAmplitude:Float;
	var driftSpeed:Float;
	var scale:Float;
	var spinSpeed:Float;
	var phase:Float;
}

private typedef ShipState =
{
	var image:Image;
	var assetId:String;
	var laneIndex:Int;
	var progress:Float;
	var speedScale:Float;
	var scale:Float;
	var wobblePhase:Float;
	var wobbleAmount:Float;
	var rotationBias:Float;
	var alive:Bool;
	var respawn:Float;
	var trafficEnabled:Bool;
	var pulseTag:Int;
	var fireCooldown:Float;
	var rocket:Bool;
	var thruster:ParticleEmitter;
	var thrusterRate:Float;
	var thrusterRearOffset:Float;
}

private typedef SupportTrafficState =
{
	var image:Image;
	var assetId:String;
	var laneIndex:Int;
	var progress:Float;
	var speedScale:Float;
	var scale:Float;
	var wobblePhase:Float;
	var wobbleAmount:Float;
	var rotationBias:Float;
	var trafficEnabled:Bool;
}

private typedef ProjectileState =
{
	var image:Image;
	var assetId:String;
	var active:Bool;
	var friendly:Bool;
	var startX:Float;
	var startY:Float;
	var endX:Float;
	var endY:Float;
	var age:Float;
	var duration:Float;
	var scale:Float;
	var targetShipIndex:Int;
	var killsTarget:Bool;
}

private typedef ExplosionState =
{
	var animation:Animation;
	var active:Bool;
	var age:Float;
	var scale:Float;
}

class FleetConduitDemo extends BaseShowcaseDemo
{
	private static inline final VIEW_WIDTH:Float = 890.0;
	private static inline final VIEW_HEIGHT:Float = 480.0;
	private static inline final SCENE_SURFACE_HEIGHT:Float = VIEW_HEIGHT;
	private static inline final DEFENSE_CENTER_X:Float = 636.0;
	private static inline final DEFENSE_CENTER_Y:Float = 242.0;
	private static inline final TRAFFIC_BASE_COUNT:Int = 168;
	private static inline final TRAFFIC_SURGE_COUNT:Int = 248;
	private static inline final SUPPORT_TRAFFIC_BASE_COUNT:Int = 0;
	private static inline final SUPPORT_TRAFFIC_SURGE_COUNT:Int = 56;
	private static inline final LANE_ENTRY_PROGRESS:Float = -0.18;
	private static inline final LANE_EXIT_PROGRESS:Float = 1.18;
	private static inline final LANE_PROGRESS_RANGE:Float = LANE_EXIT_PROGRESS - LANE_ENTRY_PROGRESS;
	private static inline final STRUCTURE_NODE_COUNT:Int = 28;
	private static inline final PROP_NODE_COUNT:Int = 56;
	private static inline final HAZARD_NODE_COUNT:Int = 24;
	private static inline final PROJECTILE_POOL:Int = 640;
	private static inline final EXPLOSION_POOL:Int = 256;
	private static inline final EXPLOSION_FPS:Float = 30.0;
	private static inline final PULSE_MAX_RADIUS:Float = 620.0;
	private static inline final PULSE_SPEED:Float = 880.0;
	private static inline final PULSE_BASE_RADIUS:Float = 64.0;
	private static inline final TRAFFIC_ATLAS_PAGE:Int = 1024;
	private static inline final STRUCTURE_ATLAS_PAGE:Int = 1024;
	private static inline final PROP_ATLAS_PAGE:Int = 512;
	private static inline final PROJECTILE_ATLAS_PAGE:Int = 512;
	private static inline final EFFECT_ATLAS_PAGE:Int = 512;
	private static inline final BOOK_PADDING:Int = 2;
	private static inline final TREE_PADDING:Int = 2;
	private static final ATLAS_BUILD_MODE:DynamicTextureAtlasBuildMode = DynamicTextureAtlasBuildMode.CPU;
	private static inline final FAMILY_COMBAT_SMALL:String = "combat_small_64x64";
	private static inline final FAMILY_SHIPS_MEDIUM:String = "ships_medium_192x192";
	private static inline final FAMILY_ROCKETS_TALL:String = "rockets_tall_192x384";

	private var atlasPacksByBuildMode:Map<String, ModeResourcePack> = new Map();
	private var backdropImage:Image;
	private var batchedParticlesCheck:CheckBox;
	private var batchedParticlesEnabled:Bool = true;
	private var backgroundLayer:Sprite;
	private var batteries:Array<BatteryConfig> = [];
	private var batteryCooldowns:Array<Float> = [];
	private var bookPack:ModeResourcePack;
	private var celestialLayer:Sprite;
	private var comparisonAssets:Array<SceneTextureAsset> = [];
	private var currentExplosionTextures:Array<Texture> = [];
	private var currentMode:FleetTextureMode = FleetTextureMode.LooseNoMultitexture;
	private var currentPack:ModeResourcePack;
	private var effectAssets:Array<SceneTextureAsset> = [];
	private var explosionStates:Array<ExplosionState> = [];
	private var footerRule:Image;
	private var fxFlash:Image;
	private var fxLayer:Sprite;
	private var generatedSceneTextures:Array<Texture> = [];
	private var hazardAssets:Array<SceneTextureAsset> = [];
	private var hazardLayer:Sprite;
	private var hazardStates:Array<HazardState> = [];
	private var laneConfigs:Array<LaneConfig> = [];
	private var loosePack:ModeResourcePack;
	private var looseNoMultitexturePack:ModeResourcePack;
	private var modeDropDown:DropDown<String>;
	private var planets:Array<StaticNodeState> = [];
	private var projectileAssets:Array<SceneTextureAsset> = [];
	private var projectileLaserAssets:Array<SceneTextureAsset> = [];
	private var projectileMissileAssets:Array<SceneTextureAsset> = [];
	private var projectileLayer:Sprite;
	private var rebuildModesOnSwitchCheck:CheckBox;
	private var rebuildModesOnSwitchEnabled:Bool = true;
	private var projectileOverdriveCheck:CheckBox;
	private var projectileOverdriveEnabled:Bool = false;
	private var projectileStates:Array<ProjectileState> = [];
	private var propAssets:Array<SceneTextureAsset> = [];
	private var propLayer:Sprite;
	private var propStates:Array<StaticNodeState> = [];
	private var pulseAge:Float = 0.0;
	private var pulseButton:Button;
	private var pulseBurstId:Int = 0;
	private var pulseEnergy:Float = 0.0;
	private var pulseFill:Canvas;
	private var pulseRadius:Float = -1.0;
	private var pulseRing:Canvas;
	private var sceneAssets:FleetSceneAssets;
	private var sceneFrame:Image;
	private var shipStates:Array<ShipState> = [];
	private var statusField:TextField;
	private var structureAssets:Array<SceneTextureAsset> = [];
	private var structureLayer:Sprite;
	private var structureStates:Array<StaticNodeState> = [];
	private var subtitleField:TextField;
	private var supportTrafficAssets:Array<SceneTextureAsset> = [];
	private var supportTrafficStates:Array<SupportTrafficState> = [];
	private var time:Float = 0.0;
	private var thrusterParticlesCheck:CheckBox;
	private var thrusterParticlesEnabled:Bool = true;
	private var thrusterAssets:Array<SceneTextureAsset> = [];
	private var thrusterLayer:Sprite;
	private var thrusterTextures:Array<Texture> = [];
	private var trafficAssets:Array<SceneTextureAsset> = [];
	private var trafficLayer:Sprite;
	private var trafficSurgeCheck:CheckBox;
	private var trafficSurgeEnabled:Bool = false;
	private var treeExplicitPacksByBuildMode:Map<String, ModeResourcePack> = new Map();
	private var treeManagedPacksByBuildMode:Map<String, ModeResourcePack> = new Map();
	private var viewRoot:Sprite;

	public function new(runtime:GraphaxeRuntime)
	{
		super(runtime, "swarm", "Fleet Conduit", Bundles.swarm);
	}

	public override function getRequiredBundles():Array<AssetBundleRef>
	{
		return [Bundles.shell, Bundles.ui];
	}

	public override function dispose():Void
	{
		detachThrusterParticles();
		disposePackMap(atlasPacksByBuildMode);
		disposePack(loosePack);
		disposePack(looseNoMultitexturePack);
		disposePack(bookPack);
		disposePackMap(treeManagedPacksByBuildMode);
		disposePackMap(treeExplicitPacksByBuildMode);
		atlasPacksByBuildMode = new Map();
		bookPack = null;
		looseNoMultitexturePack = null;
		treeManagedPacksByBuildMode = new Map();
		treeExplicitPacksByBuildMode = new Map();
		loosePack = null;
		for (texture in generatedSceneTextures)
		{
			if (texture != null) texture.dispose();
		}
		generatedSceneTextures = [];
		currentPack = null;
		clearSceneCaches();
		super.dispose();
	}

	public override function activate():Void
	{
		super.activate();
		attachThrusterParticles();
	}

	public override function deactivate():Void
	{
		detachThrusterParticles();
		super.deactivate();
	}

	public override function buildOnce():Void
	{
		resetLayers();
		setSceneBounds(930.0, 690.0);

		sceneAssets = loadSceneAssets();
		trafficAssets = sceneAssets.trafficShips.concat(sceneAssets.trafficRockets);
		structureAssets = sceneAssets.structures.copy();
		propAssets = sceneAssets.props.copy();
		hazardAssets = sceneAssets.hazards.copy();
		projectileAssets = sceneAssets.projectiles.copy();
		projectileLaserAssets = filterAssetsByPrefix(projectileAssets, "baseline_raw/swarm/projectiles/lasers/");
		projectileMissileAssets = filterAssetsByPrefix(projectileAssets, "baseline_raw/swarm/projectiles/missiles/");
		effectAssets = sceneAssets.effects.copy();
		thrusterAssets = buildThrusterAssets();
		supportTrafficAssets = buildSupportTrafficAssets();
		comparisonAssets = trafficAssets.concat(structureAssets).concat(propAssets).concat(hazardAssets).concat(projectileAssets).concat(effectAssets)
			.concat(thrusterAssets);
		thrusterTextures = resolveThrusterTextures();

		buildModePacks();
		buildChrome();
		buildLayers();
		buildBackground();
		buildStructureAssembly();
		buildProps();
		buildHazards();
		buildTraffic();
		buildProjectilePool();
		buildExplosionPool();
		buildPulseFx();
		buildControls();
		attachThrusterParticles();
		applyMode(FleetTextureMode.LooseNoMultitexture);
		update(0.0);
	}

	public override function update(dt:Float):Void
	{
		time += dt;
		updatePlanets(dt);
		updateStructureNodes(dt);
		updatePropNodes(dt);
		updateHazards(dt);
		updateShips(dt);
		updateSupportTraffic(dt);
		updateBatteries(dt);
		updateProjectiles(dt);
		updateExplosions(dt);
		updatePulse(dt);
		refreshStatus();
	}

	private function buildChrome():Void
	{
		var backing = ShowcaseAssetTools.solid(930.0, 690.0, 0x060E17, 1.0, runtime);
		backing.alpha = 0.92;
		sceneRoot.addChild(backing);

		var title = new TextField(0.0, 36.0, "Fleet Conduit", new TextFormat("_sans", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.autoSize = TextFieldAutoSize.LEFT;
		title.x = 20.0;
		title.y = 16.0;
		hudRoot.addChild(title);

		subtitleField = new TextField(820.0, 44.0,
			"An orbital-defense bullet storm that keeps the scene fixed while Loose, Texture Atlas, TextureBook, and two TextureTree paths reorganize the same art underneath.",
			new TextFormat("_sans", 13, 0xAAC5D9, Align.LEFT, Align.TOP));
		subtitleField.x = 20.0;
		subtitleField.y = 54.0;
		subtitleField.wordWrap = true;
		hudRoot.addChild(subtitleField);

		sceneFrame = ShowcaseAssetTools.solid(VIEW_WIDTH, SCENE_SURFACE_HEIGHT, 0x07111C, 1.0, runtime);
		sceneFrame.x = 20.0;
		sceneFrame.y = 124.0;
		sceneFrame.alpha = 0.98;
		sceneRoot.addChild(sceneFrame);

		footerRule = ShowcaseAssetTools.solid(VIEW_WIDTH, 1.0, 0x20384D, 1.0, runtime);
		footerRule.x = 20.0;
		footerRule.y = 604.0;
		footerRule.alpha = 0.64;
		hudRoot.addChild(footerRule);

		statusField = new TextField(VIEW_WIDTH, 24.0, "", new TextFormat("_sans", 12, 0x8FAFC6, Align.LEFT, Align.TOP));
		statusField.x = 20.0;
		statusField.y = 666.0;
		statusField.wordWrap = true;
		hudRoot.addChild(statusField);
	}

	private function buildLayers():Void
	{
		viewRoot = new Sprite();
		viewRoot.x = 20.0;
		viewRoot.y = 124.0;
		viewRoot.clipRect = new Rectangle(0.0, 0.0, VIEW_WIDTH, VIEW_HEIGHT);
		sceneRoot.addChild(viewRoot);

		backgroundLayer = new Sprite();
		viewRoot.addChild(backgroundLayer);
		celestialLayer = new Sprite();
		viewRoot.addChild(celestialLayer);
		hazardLayer = new Sprite();
		viewRoot.addChild(hazardLayer);
		structureLayer = new Sprite();
		viewRoot.addChild(structureLayer);
		propLayer = new Sprite();
		viewRoot.addChild(propLayer);
		thrusterLayer = new Sprite();
		viewRoot.addChild(thrusterLayer);
		trafficLayer = new Sprite();
		viewRoot.addChild(trafficLayer);
		projectileLayer = new Sprite();
		viewRoot.addChild(projectileLayer);
		fxLayer = new Sprite();
		viewRoot.addChild(fxLayer);
	}

	private function buildBackground():Void
	{
		var backgroundTexture = resolveBackgroundTexture();
		backdropImage = new Image(backgroundTexture);
		backdropImage.width = VIEW_WIDTH;
		backdropImage.height = VIEW_HEIGHT;
		backgroundLayer.addChild(backdropImage);

		planets = [];
		var placements = [
			{x: 146.0, y: 84.0, scale: 0.58, tint: 0xFFFFFF},
			{x: 748.0, y: 78.0, scale: 0.34, tint: 0xD7E7FF},
			{x: 556.0, y: 112.0, scale: 0.22, tint: 0xD2F1F4},
			{x: 284.0, y: 372.0, scale: 0.18, tint: 0xEBD2FF},
		];
		for (index in 0...placements.length)
		{
			var asset = sceneAssets.celestial[index % sceneAssets.celestial.length];
			var image = new Image(asset.sourceTexture);
			image.alignPivot();
			image.x = placements[index].x;
			image.y = placements[index].y;
			image.scaleX = placements[index].scale;
			image.scaleY = placements[index].scale;
			image.color = placements[index].tint;
			celestialLayer.addChild(image);
			planets.push({
				image: image,
				assetId: asset.id,
				baseX: placements[index].x,
				baseY: placements[index].y,
				scale: placements[index].scale,
				rotationOffset: index * 0.24,
				bobPhase: index * 0.91,
				bobAmount: 5.0 + index * 2.0,
				spinSpeed: 0.01 + index * 0.006,
			});
		}
	}

	private function buildStructureAssembly():Void
	{
		structureStates = [];
		for (index in 0...STRUCTURE_NODE_COUNT)
		{
			var asset = structureAssets[index % structureAssets.length];
			var image = new Image(asset.sourceTexture);
			image.alignPivot();
			structureLayer.addChild(image);

			var ring = index % 3;
			var slot = Std.int(index / 3);
			var slotsPerRing = ring == 0 ? 10 : 9;
			var angle = -1.38 + (slot / slotsPerRing) * Math.PI * 2.0 + ring * 0.11;
			var radiusX = ring == 0 ? 132.0 : (ring == 1 ? 204.0 : 286.0);
			var radiusY = ring == 0 ? 92.0 : (ring == 1 ? 144.0 : 196.0);
			var scale = StringTools.startsWith(asset.path, "baseline_raw/swarm/structures/station/")
				? (ring == 2 ? 0.82 : 0.9)
				: (ring == 0 ? 1.1 : 0.96);
			var x = DEFENSE_CENTER_X + Math.cos(angle) * radiusX + ((index % 3) - 1) * 6.0;
			var y = DEFENSE_CENTER_Y + Math.sin(angle) * radiusY + (ring == 0 ? -4.0 : (ring == 1 ? 6.0 : 12.0));
			image.x = x;
			image.y = y;
			image.rotation = angle * 0.32;
			image.scaleX = scale;
			image.scaleY = scale;
			structureStates.push({
				image: image,
				assetId: asset.id,
				baseX: x,
				baseY: y,
				scale: scale,
				rotationOffset: angle * 0.32,
				bobPhase: index * 0.31,
				bobAmount: 2.0 + (index % 4),
				spinSpeed: (index % 3 == 0 ? 1.0 : -1.0) * 0.008,
			});
		}

		for (hubIndex in 0...3)
		{
			var hubAsset = structureAssets[(hubIndex + 7) % structureAssets.length];
			var hub = new Image(hubAsset.sourceTexture);
			hub.alignPivot();
			hub.x = DEFENSE_CENTER_X + (hubIndex - 1) * 34.0;
			hub.y = DEFENSE_CENTER_Y + (hubIndex == 1 ? 12.0 : -18.0);
			hub.scaleX = 1.08 + hubIndex * 0.05;
			hub.scaleY = 1.08 + hubIndex * 0.05;
			hub.rotation = (hubIndex - 1) * 0.18;
			structureLayer.addChild(hub);
			structureStates.push({
				image: hub,
				assetId: hubAsset.id,
				baseX: hub.x,
				baseY: hub.y,
				scale: hub.scaleX,
				rotationOffset: hub.rotation,
				bobPhase: 1.7 + hubIndex * 0.42,
				bobAmount: 1.6,
				spinSpeed: 0.0,
			});
		}

		batteries = [
			{x: DEFENSE_CENTER_X - 148.0, y: DEFENSE_CENTER_Y - 122.0, cadence: 0.22, laneBias: 0},
			{x: DEFENSE_CENTER_X - 112.0, y: DEFENSE_CENTER_Y - 74.0, cadence: 0.18, laneBias: 0},
			{x: DEFENSE_CENTER_X - 66.0, y: DEFENSE_CENTER_Y - 18.0, cadence: 0.16, laneBias: 1},
			{x: DEFENSE_CENTER_X - 26.0, y: DEFENSE_CENTER_Y + 42.0, cadence: 0.17, laneBias: 1},
			{x: DEFENSE_CENTER_X + 18.0, y: DEFENSE_CENTER_Y - 116.0, cadence: 0.20, laneBias: 0},
			{x: DEFENSE_CENTER_X + 58.0, y: DEFENSE_CENTER_Y - 56.0, cadence: 0.18, laneBias: 2},
			{x: DEFENSE_CENTER_X + 96.0, y: DEFENSE_CENTER_Y + 6.0, cadence: 0.18, laneBias: 2},
			{x: DEFENSE_CENTER_X + 132.0, y: DEFENSE_CENTER_Y + 70.0, cadence: 0.22, laneBias: 3},
			{x: DEFENSE_CENTER_X + 152.0, y: DEFENSE_CENTER_Y + 18.0, cadence: 0.19, laneBias: 2},
			{x: DEFENSE_CENTER_X - 102.0, y: DEFENSE_CENTER_Y + 108.0, cadence: 0.23, laneBias: 3},
			{x: DEFENSE_CENTER_X - 42.0, y: DEFENSE_CENTER_Y + 138.0, cadence: 0.24, laneBias: 3},
			{x: DEFENSE_CENTER_X + 44.0, y: DEFENSE_CENTER_Y + 126.0, cadence: 0.21, laneBias: 3},
		];
		batteryCooldowns = [];
		for (index in 0...batteries.length)
		{
			batteryCooldowns.push(batteries[index].cadence * (0.35 + (index % 4) * 0.16));
		}
	}

	private function buildProps():Void
	{
		propStates = [];
		for (index in 0...PROP_NODE_COUNT)
		{
			var asset = propAssets[index % propAssets.length];
			var image = new Image(asset.sourceTexture);
			image.alignPivot();
			propLayer.addChild(image);

			var band = index % 3;
			var angle = (index / PROP_NODE_COUNT) * Math.PI * 2.0;
			var radiusX = band == 0 ? 174.0 : (band == 1 ? 236.0 : 314.0);
			var radiusY = band == 0 ? 110.0 : (band == 1 ? 156.0 : 210.0);
			var scale = StringTools.startsWith(asset.path, "baseline_raw/swarm/props/astronauts/")
				? 0.62
				: (StringTools.startsWith(asset.path, "baseline_raw/swarm/props/powerups/")
					? 0.72
					: (StringTools.startsWith(asset.path, "baseline_raw/swarm/props/rigging/")
						? 0.82
						: (asset.height > 72 ? 0.72 : 0.86)));
			var x = DEFENSE_CENTER_X + Math.cos(angle) * radiusX + ((index % 5) - 2) * 8.0;
			var y = DEFENSE_CENTER_Y + Math.sin(angle * 1.18) * radiusY + (band == 0 ? -16.0 : (band == 1 ? 12.0 : 28.0));
			image.x = x;
			image.y = y;
			image.scaleX = scale;
			image.scaleY = scale;
			image.rotation = angle * 0.34;
			propStates.push({
				image: image,
				assetId: asset.id,
				baseX: x,
				baseY: y,
				scale: scale,
				rotationOffset: image.rotation,
				bobPhase: index * 0.47,
				bobAmount: 4.0 + (index % 3),
				spinSpeed: ((index & 1) == 0 ? 1.0 : -1.0) * 0.028,
			});
		}
	}

	private function buildHazards():Void
	{
		hazardStates = [];
		for (index in 0...HAZARD_NODE_COUNT)
		{
			var asset = hazardAssets[index % hazardAssets.length];
			var image = new Image(asset.sourceTexture);
			image.alignPivot();
			hazardLayer.addChild(image);
			var flank = Std.int(index / 8);
			var side = (index & 1) == 0 ? -1.0 : 1.0;
			var x = side < 0
				? 70.0 + (index % 4) * (flank == 2 ? 40.0 : 52.0)
				: VIEW_WIDTH - 84.0 - (index % 4) * (flank == 2 ? 36.0 : 46.0);
			var y = 64.0 + (index % 8) * 44.0 + flank * 10.0 + ((index * 17) % 18);
			var scale = 0.28 + (index % 5) * 0.05;
			image.x = x;
			image.y = y;
			image.scaleX = scale;
			image.scaleY = scale;
			hazardStates.push({
				image: image,
				assetId: asset.id,
				anchorX: x,
				anchorY: y,
				driftAmplitude: 24.0 + (index % 4) * 8.0,
				driftSpeed: 0.12 + (index % 5) * 0.03,
				scale: scale,
				spinSpeed: ((index % 3) - 1) * 0.07,
				phase: index * 0.63,
			});
		}
	}

	private function buildTraffic():Void
	{
		laneConfigs = [
			{id: 0, baseY: 92.0, amplitude: 26.0, secondary: 16.0, frequency: 1.14, speed: 0.12, direction: 1.0, bend: 36.0},
			{id: 1, baseY: 172.0, amplitude: 34.0, secondary: 18.0, frequency: 1.42, speed: 0.14, direction: 1.0, bend: 58.0},
			{id: 2, baseY: 278.0, amplitude: 30.0, secondary: 16.0, frequency: 1.26, speed: 0.13, direction: -1.0, bend: -54.0},
			{id: 3, baseY: 364.0, amplitude: 24.0, secondary: 14.0, frequency: 1.08, speed: 0.11, direction: -1.0, bend: -28.0},
		];

		shipStates = [];
		supportTrafficStates = [];
		for (index in 0...TRAFFIC_SURGE_COUNT)
		{
			var rocket = index % 9 == 0;
			var asset = rocket ? sceneAssets.trafficRockets[Std.int(index / 9) % sceneAssets.trafficRockets.length] : sceneAssets.trafficShips[index % sceneAssets.trafficShips.length];
			var laneIndex = index % laneConfigs.length;
			var image = new Image(asset.sourceTexture);
			var thruster = createShipThruster(rocket);
			image.alignPivot();
			var scale = rocket ? 0.42 + laneIndex * 0.02 : 0.48 + laneIndex * 0.02;
			image.scaleX = scale;
			image.scaleY = scale;
			image.visible = index < TRAFFIC_BASE_COUNT;
			if (supportTrafficAssets.length > 0 && index < SUPPORT_TRAFFIC_SURGE_COUNT)
			{
				var support = createSupportTrafficState(index);
				supportTrafficStates.push(support);
				trafficLayer.addChild(support.image);
			}
			thrusterLayer.addChild(thruster);
			trafficLayer.addChild(image);
			shipStates.push({
				image: image,
				assetId: asset.id,
				laneIndex: laneIndex,
				progress: wrapLaneProgress(LANE_ENTRY_PROGRESS + ((index * 0.071) % LANE_PROGRESS_RANGE)),
				speedScale: 0.92 + (index % 6) * 0.08,
				scale: scale,
				wobblePhase: index * 0.41,
				wobbleAmount: rocket ? 8.0 : 4.0 + laneIndex * 2.0,
				rotationBias: ((index % 5) - 2) * 0.05,
				alive: true,
				respawn: 0.0,
				trafficEnabled: index < TRAFFIC_BASE_COUNT,
				pulseTag: -1,
				fireCooldown: 0.45 + (index % 9) * 0.07,
				rocket: rocket,
				thruster: thruster,
				thrusterRate: rocket ? 34.0 : 24.0,
				thrusterRearOffset: asset.height * scale * (rocket ? 0.46 : 0.4),
			});
		}
	}

	private function createSupportTrafficState(index:Int):SupportTrafficState
	{
		var asset = supportTrafficAssets[index % supportTrafficAssets.length];
		var image = new Image(asset.sourceTexture);
		image.alignPivot();

		var laneIndex = (index + 1) % laneConfigs.length;
		var scale = supportTrafficScale(asset);
		image.scaleX = scale;
		image.scaleY = scale;
		image.visible = index < SUPPORT_TRAFFIC_BASE_COUNT;

		return {
			image: image,
			assetId: asset.id,
			laneIndex: laneIndex,
			progress: wrapLaneProgress(LANE_ENTRY_PROGRESS + ((index * 0.119) % LANE_PROGRESS_RANGE)),
			speedScale: 0.66 + (index % 7) * 0.07,
			scale: scale,
			wobblePhase: index * 0.57 + 0.3,
			wobbleAmount: 2.5 + (index % 4) * 1.6,
			rotationBias: ((index % 7) - 3) * 0.08,
			trafficEnabled: index < SUPPORT_TRAFFIC_BASE_COUNT,
		};
	}

	private function supportTrafficScale(asset:SceneTextureAsset):Float
	{
		if (asset == null) return 0.72;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/projectiles/missiles/")) return 0.72;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/props/rigging/")) return 0.74;
		return asset.height > 72 ? 0.72 : 0.84;
	}

	private function buildProjectilePool():Void
	{
		projectileStates = [];
		for (index in 0...PROJECTILE_POOL)
		{
			var asset = projectileAssets[index % projectileAssets.length];
			var image = new Image(asset.sourceTexture);
			image.alignPivot();
			image.visible = false;
			projectileLayer.addChild(image);
			projectileStates.push({
				image: image,
				assetId: asset.id,
				active: false,
				friendly: true,
				startX: 0.0,
				startY: 0.0,
				endX: 0.0,
				endY: 0.0,
				age: 0.0,
				duration: 0.0,
				scale: 1.0,
				targetShipIndex: -1,
				killsTarget: false,
			});
		}
	}

	private function buildExplosionPool():Void
	{
		explosionStates = [];
		currentExplosionTextures = [];
		for (index in 0...EXPLOSION_POOL)
		{
			var textures:Array<Texture> = [];
			if (effectAssets.length > 0)
			{
				for (asset in effectAssets)
				{
					textures.push(asset.sourceTexture);
				}
			}
			else
			{
				textures.push(Texture.sharedWhitePixel());
			}
			var animation = new Animation(textures, EXPLOSION_FPS);
			animation.loop = false;
			animation.stop();
			animation.alignPivot();
			animation.visible = false;
			fxLayer.addChild(animation);
			explosionStates.push({
				animation: animation,
				active: false,
				age: 0.0,
				scale: 1.0,
			});
		}
	}

	private function buildPulseFx():Void
	{
		pulseFill = new Canvas();
		pulseFill.graphics.beginFill(0x8BEFFF, 0.34).drawCircle(0.0, 0.0, PULSE_BASE_RADIUS).endFill();
		pulseFill.blendMode = BlendMode.ADD;
		pulseFill.visible = false;
		pulseFill.x = DEFENSE_CENTER_X;
		pulseFill.y = DEFENSE_CENTER_Y;
		fxLayer.addChild(pulseFill);

		pulseRing = new Canvas();
		pulseRing.graphics.lineStyle(6.0, 0xC9FBFF, 0.95).drawCircle(0.0, 0.0, PULSE_BASE_RADIUS);
		pulseRing.blendMode = BlendMode.ADD;
		pulseRing.visible = false;
		pulseRing.x = DEFENSE_CENTER_X;
		pulseRing.y = DEFENSE_CENTER_Y;
		fxLayer.addChild(pulseRing);

		fxFlash = ShowcaseAssetTools.solid(VIEW_WIDTH, VIEW_HEIGHT, 0xA4F7FF, 1.0, runtime);
		fxFlash.alpha = 0.0;
		fxFlash.blendMode = BlendMode.ADD;
		fxLayer.addChild(fxFlash);
	}

	private function buildControls():Void
	{
		modeDropDown = applyShowcaseTheme(new DropDown<String>(new DataProvider([
			modeLabel(FleetTextureMode.LooseNoMultitexture),
			modeLabel(FleetTextureMode.Loose),
			modeLabel(FleetTextureMode.Book),
			modeLabel(FleetTextureMode.Atlas),
			modeLabel(FleetTextureMode.TreeExplicit),
			modeLabel(FleetTextureMode.TreeManaged),
		])));
		modeDropDown.setSize(190.0, 38.0);
		modeDropDown.x = 20.0;
		modeDropDown.y = 614.0;
		modeDropDown.selectedIndex = 0;
		modeDropDown.addEventListener(Event.CHANGE, function(_)
		{
			applyMode(modeFromIndex(modeDropDown.selectedIndex));
		});
		hudRoot.addChild(modeDropDown);

		pulseButton = applyShowcaseTheme(new Button("Pulse Burst"));
		pulseButton.setSize(190.0, 38.0);
		pulseButton.x = 230.0;
		pulseButton.y = 614.0;
		pulseButton.addEventListener(Event.TRIGGERED, function(_)
		{
			triggerPulseBurst();
		});
		hudRoot.addChild(pulseButton);

		trafficSurgeCheck = createControlToggle("Traffic Surge", 430.0, 614.0, trafficSurgeEnabled, function()
		{
			trafficSurgeEnabled = trafficSurgeCheck != null && trafficSurgeCheck.selected;
		});

		projectileOverdriveCheck = createControlToggle("Projectile Overdrive", 560.0, 614.0, projectileOverdriveEnabled, function()
		{
			projectileOverdriveEnabled = projectileOverdriveCheck != null && projectileOverdriveCheck.selected;
		});

		thrusterParticlesCheck = createControlToggle("Thruster Particles", 734.0, 614.0, thrusterParticlesEnabled, function()
		{
			thrusterParticlesEnabled = thrusterParticlesCheck != null && thrusterParticlesCheck.selected;
			applyThrusterParticlesEnabled();
		});

		batchedParticlesCheck = createControlToggle("Batched Particles", 430.0, 640.0, batchedParticlesEnabled, function()
		{
			batchedParticlesEnabled = batchedParticlesCheck != null && batchedParticlesCheck.selected;
			applyThrusterParticleDrawMode();
		});

		rebuildModesOnSwitchCheck = createControlToggle("Rebuild On Switch", 560.0, 640.0, rebuildModesOnSwitchEnabled, function()
		{
			rebuildModesOnSwitchEnabled = rebuildModesOnSwitchCheck != null && rebuildModesOnSwitchCheck.selected;
			if (rebuildModesOnSwitchEnabled)
			{
				cleanupInactiveModePacks(currentMode);
			}
		});
	}

	private function buildModePacks():Void
	{
		loosePack = null;
		looseNoMultitexturePack = null;
		bookPack = null;
		atlasPacksByBuildMode = new Map();
		treeManagedPacksByBuildMode = new Map();
		treeExplicitPacksByBuildMode = new Map();
	}

	private function buildLoosePack():ModeResourcePack
	{
		var textures:Map<String, Texture> = new Map();
		for (asset in comparisonAssets)
		{
			textures.set(asset.id, asset.sourceTexture);
		}
		return {
			mode: FleetTextureMode.Loose,
			detail: "Loose textures stay as individual roots and rely on normal multi-texture batching only.",
			pageCount: 0,
			textures: textures,
			atlases: [],
			books: [],
			standaloneTextures: [],
			tree: null,
		};
	}

	private function buildLooseNoMultitexturePack():ModeResourcePack
	{
		var textures:Map<String, Texture> = new Map();
		var standaloneTextures:Array<Texture> = [];
		for (index in 0...comparisonAssets.length)
		{
			var asset = comparisonAssets[index];
			var clone = cloneLooseSourceTexture(asset.sourceTexture);
			clone.multiBatchPriority = index + 1;
			textures.set(asset.id, clone);
			standaloneTextures.push(clone);
		}
		return {
			mode: FleetTextureMode.LooseNoMultitexture,
			detail: "Loose no multitexture duplicates the raw gameplay sprites and assigns one priority band per source so batching stays on single-texture runs.",
			pageCount: 0,
			textures: textures,
			atlases: [],
			books: [],
			standaloneTextures: standaloneTextures,
			tree: null,
		};
	}

	private function buildAtlasPack(buildMode:DynamicTextureAtlasBuildMode):ModeResourcePack
	{
		var atlases:Array<DynamicTextureAtlas> = [];
		var textures:Map<String, Texture> = new Map();
		registerLooseCategory(textures, structureAssets);
		registerLooseCategory(textures, hazardAssets);
		registerAtlasCategory(textures, atlases, trafficAssets, TRAFFIC_ATLAS_PAGE, TRAFFIC_ATLAS_PAGE, buildMode);
		registerAtlasCategory(textures, atlases, propAssets, PROP_ATLAS_PAGE, PROP_ATLAS_PAGE, buildMode);
		registerAtlasCategory(textures, atlases, projectileLaserAssets, PROJECTILE_ATLAS_PAGE, PROJECTILE_ATLAS_PAGE, buildMode);
		registerAtlasCategory(textures, atlases, projectileMissileAssets, PROJECTILE_ATLAS_PAGE, PROJECTILE_ATLAS_PAGE, buildMode);
		registerAtlasCategory(textures, atlases, effectAssets.concat(thrusterAssets), EFFECT_ATLAS_PAGE, EFFECT_ATLAS_PAGE, buildMode);
		return {
			mode: FleetTextureMode.Atlas,
			detail: atlasBuildModeDetail(buildMode)
				+ " atlases traffic, props, lasers, missiles, and explosion frames, while the big structure pieces and hazards stay loose the way a more conservative atlas pipeline would usually treat them.",
			pageCount: atlases.length,
			textures: textures,
			atlases: atlases,
			books: [],
			standaloneTextures: [],
			tree: null,
		};
	}

	private function buildBookPack():ModeResourcePack
	{
		var textures:Map<String, Texture> = new Map();
		for (asset in comparisonAssets)
		{
			textures.set(asset.id, asset.sourceTexture);
		}

		var booksByFamily:Map<String, TextureBook> = new Map();
		var books:Array<TextureBook> = [];
		for (family in [FAMILY_COMBAT_SMALL, FAMILY_SHIPS_MEDIUM, FAMILY_ROCKETS_TALL])
		{
			var book = new TextureBook(
				runtime.assets,
				new TextureBookOptions(familyWidth(family), familyHeight(family), 1.0, "showcase.swarm.book." + family, TextureBatchMode.ADVANCED),
				runtime
			);
			booksByFamily.set(family, book);
			books.push(book);
		}

		for (asset in comparisonAssets)
		{
			var family = resolveBookFamily(asset);
			if (family == null) continue;
			var book = booksByFamily.get(family);
			if (book == null) continue;
			textures.set(asset.id, addWholeTextureBookEntry(book, family, asset));
		}

		var pageCount = 0;
		for (book in books)
		{
			pageCount += book.pageCount;
		}

		return {
			mode: FleetTextureMode.Book,
			detail: "Whole-texture books only absorb the compact combat sprites plus the reusable ship and rocket hull families, while structures, props, and hazards stay loose.",
			pageCount: pageCount,
			textures: textures,
			atlases: [],
			books: books,
			standaloneTextures: [],
			tree: null,
		};
	}

	private function addWholeTextureBookEntry(book:TextureBook, family:String, asset:SceneTextureAsset):Texture
	{
		var pageTexture = createWholeTextureBookPage(family, asset);
		book.addTexturePage(asset.id + "/page", pageTexture, asset.id, true);
		return createWholeTextureBookView(pageTexture, family, asset);
	}

	private function buildManagedTreePack(buildMode:DynamicTextureAtlasBuildMode):ModeResourcePack
	{
		var tree = new TextureTree(
			runtime.assets,
			new TextureTreeOptions(512, 512, TREE_PADDING, 1.0, "showcase.swarm.tree.managed." + atlasBuildModeKey(buildMode), buildMode,
				TextureBatchMode.ADVANCED, TextureTreePolicy.MANAGED, true),
			runtime
		);
		for (asset in comparisonAssets)
		{
			tree.addTexture(asset.id, asset.sourceTexture);
		}

		var textures:Map<String, Texture> = new Map();
		for (asset in comparisonAssets)
		{
			textures.set(asset.id, tree.getTexture(asset.id));
		}

		return {
			mode: FleetTextureMode.TreeManaged,
			detail: "One managed advanced tree ingests the loose sources directly and grows " + atlasBuildModeDetail(buildMode).toLowerCase() + " pages automatically.",
			pageCount: tree.pageCount,
			textures: textures,
			atlases: [],
			books: [],
			standaloneTextures: [],
			tree: tree,
		};
	}

	private function buildExplicitTreePack(buildMode:DynamicTextureAtlasBuildMode):ModeResourcePack
	{
		var textures:Map<String, Texture> = new Map();
		registerLooseCategory(textures, hazardAssets);

		var tree = new TextureTree(
			runtime.assets,
			new TextureTreeOptions(1024, 1024, TREE_PADDING, 1.0, "showcase.swarm.tree.explicit.default." + atlasBuildModeKey(buildMode), buildMode,
				TextureBatchMode.ADVANCED, TextureTreePolicy.FIXED, false),
			runtime
		);
		tree.addBook("traffic", new TextureBookOptions(1024, 1024, 1.0, "showcase.swarm.tree.explicit.traffic", TextureBatchMode.ADVANCED));
		tree.addBook("scenery", new TextureBookOptions(1024, 1024, 1.0, "showcase.swarm.tree.explicit.scenery", TextureBatchMode.ADVANCED));

		var ownedAtlases:Array<DynamicTextureAtlas> = [];
		addExplicitTreeCategory(tree, ownedAtlases, "traffic", "traffic/page", trafficAssets, 1024, 1024, buildMode);
		addExplicitTreeCategory(tree, ownedAtlases, "scenery", "scenery/page", structureAssets.concat(propAssets), 1024, 1024, buildMode);
		for (asset in trafficAssets.concat(structureAssets).concat(propAssets))
		{
			textures.set(asset.id, tree.getTexture(asset.id));
		}

		var books:Array<TextureBook> = [];
		var combatBook = new TextureBook(
			runtime.assets,
			new TextureBookOptions(familyWidth(FAMILY_COMBAT_SMALL), familyHeight(FAMILY_COMBAT_SMALL), 1.0, "showcase.swarm.tree.explicit.combat",
				TextureBatchMode.ADVANCED),
			runtime
		);
		books.push(combatBook);
		for (asset in projectileAssets.concat(effectAssets).concat(thrusterAssets))
		{
			textures.set(asset.id, addWholeTextureBookEntry(combatBook, FAMILY_COMBAT_SMALL, asset));
		}
		var pageCount = tree.pageCount + combatBook.pageCount;

		return {
			mode: FleetTextureMode.TreeExplicit,
			detail: atlasBuildModeDetail(buildMode)
				+ " combines a traffic atlas, a scenery atlas, and one compact combat book while oversized hazards stay loose instead of forcing everything into one backing strategy.",
			pageCount: pageCount,
			textures: textures,
			atlases: [],
			books: books,
			standaloneTextures: [],
			tree: tree,
		};
	}

	private function registerLooseCategory(target:Map<String, Texture>, assets:Array<SceneTextureAsset>):Void
	{
		for (asset in assets)
		{
			target.set(asset.id, asset.sourceTexture);
		}
	}

	private function createWholeTextureBookPage(family:String, asset:SceneTextureAsset):Texture
	{
		var paddedWidth = familyWidth(family);
		var paddedHeight = familyHeight(family);
		var sourceBitmap = asset.sourceTexture.toBitmapData(true);
		var sourceWidth = sourceBitmap.width;
		var sourceHeight = sourceBitmap.height;
		var destX = Std.int((paddedWidth - sourceWidth) * 0.5);
		var destY = Std.int((paddedHeight - sourceHeight) * 0.5);
		var padded = new BitmapData(paddedWidth, paddedHeight, true, 0x00000000);
		padded.copyPixels(sourceBitmap, sourceBitmap.rect, new Point(destX, destY), true);
		sourceBitmap.dispose();

		var pageTexture = padded.toTexture(new TextureOptions(1.0, false, padded.premultipliedAlpha));
		padded.dispose();
		return pageTexture;
	}

	private function createWholeTextureBookView(pageTexture:Texture, family:String, asset:SceneTextureAsset):Texture
	{
		var destX = Std.int((familyWidth(family) - asset.width) * 0.5);
		var destY = Std.int((familyHeight(family) - asset.height) * 0.5);
		return Texture.fromTopLeftPageRegion(pageTexture, new Rectangle(destX, destY, asset.width, asset.height));
	}

	private function registerAtlasCategory(target:Map<String, Texture>, ownedAtlases:Array<DynamicTextureAtlas>, assets:Array<SceneTextureAsset>, pageWidth:Int,
		pageHeight:Int, buildMode:DynamicTextureAtlasBuildMode):Void
	{
		for (atlas in buildAtlasPages(assets, pageWidth, pageHeight, buildMode))
		{
			ownedAtlases.push(atlas);
			for (name in atlas.getNames())
			{
				target.set(name, atlas.getTexture(name));
			}
		}
	}

	private function addExplicitTreeCategory(tree:TextureTree, ownedAtlases:Array<DynamicTextureAtlas>, bookId:String, pagePrefix:String,
		assets:Array<SceneTextureAsset>, pageWidth:Int, pageHeight:Int, buildMode:DynamicTextureAtlasBuildMode):Void
	{
		var pages = buildAtlasPages(assets, pageWidth, pageHeight, buildMode);
		for (index in 0...pages.length)
		{
			var atlas = pages[index];
			ownedAtlases.push(atlas);
			// Preserve the atlas region names as the tree entry ids so mode resolution can look up
			// the same logical asset ids across loose, atlas, book, and tree-backed packs.
			tree.addAtlasToBook(bookId, pagePrefix + "/" + index, atlas, "", true);
		}
	}

	private function buildAtlasPages(assets:Array<SceneTextureAsset>, pageWidth:Int, pageHeight:Int, buildMode:DynamicTextureAtlasBuildMode):Array<DynamicTextureAtlas>
	{
		var sorted = assets.copy();
		sorted.sort(function(left:SceneTextureAsset, right:SceneTextureAsset):Int
		{
			var leftArea = left.width * left.height;
			var rightArea = right.width * right.height;
			if (leftArea > rightArea) return -1;
			if (leftArea < rightArea) return 1;
			if (left.path < right.path) return -1;
			if (left.path > right.path) return 1;
			return 0;
		});

		var pages:Array<DynamicTextureAtlas> = [];
		var current:DynamicTextureAtlas = null;
		for (asset in sorted)
		{
			if (current == null)
			{
				current = createDynamicAtlas(pageWidth, pageHeight, buildMode);
				pages.push(current);
			}

			if (!current.canFit(asset.width, asset.height))
			{
				current = createDynamicAtlas(pageWidth, pageHeight, buildMode);
				pages.push(current);
			}

			var added = false;
			try
			{
				current.addTexture(asset.id, asset.sourceTexture);
				added = true;
			}
			catch (_:Dynamic)
			{
				added = false;
			}

			if (!added)
			{
				current = createDynamicAtlas(pageWidth, pageHeight, buildMode);
				pages.push(current);
				current.addTexture(asset.id, asset.sourceTexture);
			}
		}
		return pages;
	}

	private inline function createDynamicAtlas(pageWidth:Int, pageHeight:Int, buildMode:DynamicTextureAtlasBuildMode):DynamicTextureAtlas
	{
		return new DynamicTextureAtlas(runtime, new DynamicTextureAtlasOptions(pageWidth, pageHeight, BOOK_PADDING, 1.0, buildMode));
	}

	private function loadSceneAssets():FleetSceneAssets
	{
		var trafficShips = buildTrafficVariants(loadTextureAssets("baseline_raw/swarm/traffic/ships"), [
			{id: "teal", tint: 0x7EDBFF, mix: 0.62},
			{id: "amber", tint: 0xF2C46E, mix: 0.58},
		]);
		var trafficRockets = buildTrafficVariants(loadTextureAssets("baseline_raw/swarm/traffic/rockets"), [
			{id: "ember", tint: 0xFF8D73, mix: 0.6},
		]);
		return {
			background: loadTextureAssets("baseline_raw/swarm/background"),
			celestial: loadTextureAssets("baseline_raw/swarm/celestial"),
			trafficShips: trafficShips,
			trafficRockets: trafficRockets,
			structures: loadTextureAssets("baseline_raw/swarm/structures"),
			props: loadTextureAssets("baseline_raw/swarm/props"),
			hazards: loadTextureAssets("baseline_raw/swarm/hazards"),
			projectiles: loadTextureAssets("baseline_raw/swarm/projectiles"),
			effects: loadTextureAssets("baseline_raw/swarm/effects/explosion"),
		};
	}

	private function resolveThrusterTextures():Array<Texture>
	{
		if (thrusterAssets.length == 0)
		{
			throw new StateError("Fleet Conduit did not load any thruster texture assets.");
		}

		var textures:Array<Texture> = [];
		var desired = thrusterAssets.length >= 4 ? 4 : thrusterAssets.length;
		for (index in 0...desired)
		{
			var sampleIndex = desired == 1 ? 0 : Std.int(Math.floor(index * (thrusterAssets.length - 1) / (desired - 1)));
			var asset = thrusterAssets[sampleIndex];
			textures.push(requireThrusterTextureAsset(asset));
		}
		if (textures.length == 0)
		{
			throw new StateError("Fleet Conduit could not resolve any thruster textures.");
		}
		return textures;
	}

	private function createShipThruster(rocket:Bool):ParticleEmitter
	{
		if (thrusterTextures.length == 0)
		{
			throw new StateError("Fleet Conduit tried to create a thruster emitter without resolved thruster textures.");
		}
		var baseTexture = thrusterTextures[0];
		var thruster = new ParticleEmitter(baseTexture, rocket ? 28 : 18);
		thruster.drawMode = resolveThrusterParticleDrawMode();
		for (index in 1...thrusterTextures.length)
		{
			thruster.addTextureVariant(thrusterTextures[index]);
		}

		thruster.textureSmoothing = TextureSmoothing.BILINEAR;
		thruster.randomizeTextureVariants = true;
		thruster.blendMode = BlendMode.NORMAL;
		thruster.emissionRate = rocket ? 34.0 : 24.0;
		thruster.emissionAreaWidth = rocket ? 8.0 : 5.0;
		thruster.emissionAreaHeight = rocket ? 3.0 : 2.0;
		thruster.gravityX = 0.0;
		thruster.gravityY = 0.0;
		thruster.drag = rocket ? 0.85 : 0.72;
		thruster.speedMin = rocket ? 68.0 : 42.0;
		thruster.speedMax = rocket ? 132.0 : 84.0;
		thruster.scaleMin = rocket ? 0.9 : 0.8;
		thruster.scaleMax = rocket ? 1.2 : 1.0;
		thruster.lifeMin = rocket ? 0.24 : 0.18;
		thruster.lifeMax = rocket ? 0.52 : 0.38;
		thruster.spinMin = -1.8;
		thruster.spinMax = 1.8;
		thruster.alphaStart = rocket ? 1.0 : 0.92;
		thruster.spread = rocket ? Math.PI * 0.22 : Math.PI * 0.18;
		thruster.emitColor = rocket ? 0xFFB56B : 0x9BE7FF;
		thruster.stop(true);
		return thruster;
	}

	private function buildThrusterAssets():Array<SceneTextureAsset>
	{
		var specs = [
			{id: "plasma_soft_00", size: 48, exponent: 1.45, bias: 0.00},
			{id: "plasma_soft_01", size: 48, exponent: 1.75, bias: 0.08},
			{id: "plasma_soft_02", size: 48, exponent: 2.10, bias: -0.06},
			{id: "plasma_soft_03", size: 48, exponent: 2.45, bias: 0.03},
		];

		var results:Array<SceneTextureAsset> = [];
		for (spec in specs)
		{
			var texture = createThrusterParticleTexture(spec.size, spec.exponent, spec.bias);
			generatedSceneTextures.push(texture);
			results.push({
				id: "baseline_raw/swarm/effects/fire/" + spec.id,
				path: "baseline_raw/swarm/effects/fire/" + spec.id,
				sourceTexture: texture,
				width: texture.nativeWidth,
				height: texture.nativeHeight,
			});
		}
		return results;
	}

	private function createThrusterParticleTexture(size:Int, exponent:Float, bias:Float):Texture
	{
		var bitmap = new BitmapData(size, size, true, 0x00000000);
		var center = (size - 1) * 0.5;
		var radius = Math.max(1.0, center - 1.0);

		for (y in 0...size)
		{
			for (x in 0...size)
			{
				var nx = (x - center) / radius;
				var ny = (y - center) / radius;
				var dist = Math.sqrt(nx * nx + ny * ny);
				if (dist >= 1.0) continue;

				var radial = 1.0 - dist;
				var alpha = Math.pow(radial, exponent);
				var hotspot = Math.max(0.0, 1.0 - Math.sqrt(nx * nx + (ny + bias) * (ny + bias)) * 1.35);
				alpha = Math.min(1.0, alpha * 0.8 + hotspot * 0.35);
				var channel = Std.int(Math.max(0.0, Math.min(255.0, 255.0 * (0.82 + hotspot * 0.18))));
				var alphaByte = Std.int(Math.max(0.0, Math.min(255.0, alpha * 255.0)));
				if (alphaByte <= 0) continue;
				bitmap.setPixel32(x, y, (alphaByte << 24) | (channel << 16) | (channel << 8) | channel);
			}
		}

		var texture = bitmap.toTexture(new TextureOptions(1.0, false, bitmap.premultipliedAlpha));
		bitmap.dispose();
		return texture;
	}

	private function loadTextureAssets(path:String):Array<SceneTextureAsset>
	{
		var entries:Array<AssetCatalogEntry> = runtime.assets.entriesAt(path, true);
		entries.sort(function(left:AssetCatalogEntry, right:AssetCatalogEntry):Int
		{
			if (left.logicalPath < right.logicalPath) return -1;
			if (left.logicalPath > right.logicalPath) return 1;
			return 0;
		});

		var results:Array<SceneTextureAsset> = [];
		for (entry in entries)
		{
			if (entry == null || entry.kind != AssetKind.TEXTURE) continue;
			var texture = ShowcaseAssetTools.requireTexture(runtime, cast entry.id);
			results.push({
				id: entry.logicalPath,
				path: entry.logicalPath,
				sourceTexture: texture,
				width: texture.nativeWidth,
				height: texture.nativeHeight,
			});
		}
		return results;
	}

	private function buildTrafficVariants(baseAssets:Array<SceneTextureAsset>, variants:Array<Dynamic>):Array<SceneTextureAsset>
	{
		var results = baseAssets.copy();
		for (variant in variants)
		{
			for (asset in baseAssets)
			{
				var recolor = createRecoloredTrafficTexture(asset.sourceTexture, variant.tint, variant.mix);
				generatedSceneTextures.push(recolor);
				results.push({
					id: asset.id + "@variant_" + variant.id,
					path: asset.path + "#variant_" + variant.id,
					sourceTexture: recolor,
					width: asset.width,
					height: asset.height,
				});
			}
		}
		return results;
	}

	private function createRecoloredTrafficTexture(sourceTexture:Texture, tint:Int, mix:Float):Texture
	{
		var bitmap = sourceTexture.toBitmapData(true);
		var rect = bitmap.rect;
		var pixels:Bytes = bitmap.getPixels(rect);
		var tintR = (tint >> 16) & 0xFF;
		var tintG = (tint >> 8) & 0xFF;
		var tintB = tint & 0xFF;
		var premultiplied = bitmap.premultipliedAlpha;
		var pixelCount = Std.int(pixels.length / 4);
		for (index in 0...pixelCount)
		{
			var offset = index * 4;
			var r = pixels.get(offset);
			var g = pixels.get(offset + 1);
			var b = pixels.get(offset + 2);
			var a = pixels.get(offset + 3);
			if (a == 0) continue;

			var lum = Std.int((r * 77 + g * 150 + b * 29) >> 8);
			var targetR = Std.int(lum * (tintR / 255.0));
			var targetG = Std.int(lum * (tintG / 255.0));
			var targetB = Std.int(lum * (tintB / 255.0));
			var channelMax = premultiplied ? a : 255;
			pixels.set(offset, clampByte(Std.int(r * (1.0 - mix) + targetR * mix), channelMax));
			pixels.set(offset + 1, clampByte(Std.int(g * (1.0 - mix) + targetG * mix), channelMax));
			pixels.set(offset + 2, clampByte(Std.int(b * (1.0 - mix) + targetB * mix), channelMax));
		}
		bitmap.setPixels(rect, pixels);

		var options = sourceTexture.data != null && sourceTexture.data.options != null
			? sourceTexture.data.options.clone()
			: new TextureOptions(sourceTexture.scale, false, premultiplied);
		var recolor = Texture.fromBitmapData(bitmap, options);
		bitmap.dispose();
		return recolor;
	}

	private function filterAssetsByPrefix(assets:Array<SceneTextureAsset>, prefix:String):Array<SceneTextureAsset>
	{
		var results:Array<SceneTextureAsset> = [];
		for (asset in assets)
		{
			if (asset != null && StringTools.startsWith(asset.path, prefix))
			{
				results.push(asset);
			}
		}
		return results;
	}

	private function buildSupportTrafficAssets():Array<SceneTextureAsset>
	{
		var support:Array<SceneTextureAsset> = [];
		for (asset in propAssets)
		{
			if (asset == null) continue;
			if (StringTools.startsWith(asset.path, "baseline_raw/swarm/props/rigging/"))
			{
				support.push(asset);
			}
		}
		for (asset in projectileMissileAssets)
		{
			if (asset != null) support.push(asset);
		}
		if (support.length > 0) return support;
		return projectileMissileAssets.length > 0 ? projectileMissileAssets.copy() : sceneAssets.trafficRockets.copy();
	}

	private function resolveBackgroundTexture():Texture
	{
		for (asset in sceneAssets.background)
		{
			if (asset != null && asset.id == "baseline_raw/swarm/background/orbital_backdrop")
			{
				return asset.sourceTexture;
			}
		}
		return sceneAssets.background.length > 0 ? sceneAssets.background[0].sourceTexture : Texture.sharedWhitePixel();
	}

	private function updatePlanets(dt:Float):Void
	{
		for (state in planets)
		{
			state.image.y = state.baseY + Math.sin(time * 0.12 + state.bobPhase) * state.bobAmount;
			state.image.rotation = state.rotationOffset + time * state.spinSpeed;
		}
	}

	private function updateStructureNodes(dt:Float):Void
	{
		for (state in structureStates)
		{
			state.image.y = state.baseY + Math.sin(time * 0.28 + state.bobPhase) * state.bobAmount;
			state.image.rotation = state.rotationOffset + Math.sin(time * 0.2 + state.bobPhase) * 0.03 + time * state.spinSpeed;
		}
	}

	private function updatePropNodes(dt:Float):Void
	{
		for (state in propStates)
		{
			state.image.x = state.baseX + Math.sin(time * 0.32 + state.bobPhase) * (state.bobAmount * 0.35);
			state.image.y = state.baseY + Math.cos(time * 0.48 + state.bobPhase) * state.bobAmount;
			state.image.rotation = state.rotationOffset + time * state.spinSpeed;
		}
	}

	private function updateHazards(dt:Float):Void
	{
		for (state in hazardStates)
		{
			state.image.x = state.anchorX + Math.sin(time * state.driftSpeed + state.phase) * state.driftAmplitude;
			state.image.y = state.anchorY + Math.cos(time * (state.driftSpeed * 0.84) + state.phase) * (state.driftAmplitude * 0.55);
			state.image.rotation += dt * state.spinSpeed;
		}
	}

	private function updateShips(dt:Float):Void
	{
		var activeCount = getActiveTrafficCount();
		for (index in 0...shipStates.length)
		{
			var ship = shipStates[index];
			var shouldBeEnabled = index < activeCount;
			if (!ship.trafficEnabled && shouldBeEnabled)
			{
				ship.trafficEnabled = true;
				queueShipAtLaneEntry(index, ship);
			}

			if (!ship.trafficEnabled)
			{
				ship.image.visible = false;
				stopShipThruster(ship);
				continue;
			}

			if (!ship.alive)
			{
				ship.respawn -= dt;
				if (ship.respawn <= 0.0)
				{
					if (shouldBeEnabled)
					{
						respawnShip(index, ship);
					}
					else
					{
						ship.trafficEnabled = false;
						ship.image.visible = false;
						stopShipThruster(ship);
						continue;
					}
				}
				else
				{
					ship.image.visible = false;
					stopShipThruster(ship);
					continue;
				}
			}

			ship.progress += dt * laneConfigs[ship.laneIndex].speed * ship.speedScale;
			if (ship.progress > LANE_EXIT_PROGRESS)
			{
				if (shouldBeEnabled)
				{
					ship.progress = wrapLaneProgress(ship.progress);
				}
				else
				{
					ship.trafficEnabled = false;
					ship.image.visible = false;
					stopShipThruster(ship);
					continue;
				}
			}

			var pose = sampleLanePose(laneConfigs[ship.laneIndex], ship.progress);
			ship.image.x = pose.x;
			ship.image.y = pose.y + Math.sin(time * 0.85 + ship.wobblePhase) * ship.wobbleAmount;
			ship.image.rotation = pose.rotation + ship.rotationBias;
			ship.image.visible = true;
			updateShipThruster(ship);
			ship.fireCooldown -= dt;
			maybeFireShipShot(index, ship);
		}
	}

	private function updateSupportTraffic(dt:Float):Void
	{
		var activeCount = getActiveSupportTrafficCount();
		for (index in 0...supportTrafficStates.length)
		{
			var mover = supportTrafficStates[index];
			var shouldBeEnabled = index < activeCount;
			if (!mover.trafficEnabled && shouldBeEnabled)
			{
				mover.trafficEnabled = true;
				queueSupportTrafficAtLaneEntry(index, mover);
			}

			if (!mover.trafficEnabled)
			{
				mover.image.visible = false;
				continue;
			}

			mover.progress += dt * laneConfigs[mover.laneIndex].speed * mover.speedScale;
			if (mover.progress > LANE_EXIT_PROGRESS)
			{
				if (shouldBeEnabled)
				{
					mover.progress = wrapLaneProgress(mover.progress);
				}
				else
				{
					mover.trafficEnabled = false;
					mover.image.visible = false;
					continue;
				}
			}

			var pose = sampleLanePose(laneConfigs[mover.laneIndex], mover.progress);
			mover.image.x = pose.x;
			mover.image.y = pose.y + Math.sin(time * 1.05 + mover.wobblePhase) * mover.wobbleAmount;
			mover.image.rotation = pose.rotation + mover.rotationBias;
			mover.image.visible = true;
		}
	}

	private function updateShipThruster(ship:ShipState):Void
	{
		var thruster = ship.thruster;
		if (thruster == null)
		{
			return;
		}

		if (!thrusterParticlesEnabled)
		{
			stopShipThruster(ship);
			return;
		}

		var x = ship.image.x;
		var y = ship.image.y;
		if (x < -64.0 || x > VIEW_WIDTH + 64.0 || y < -64.0 || y > VIEW_HEIGHT + 64.0)
		{
			stopShipThruster(ship);
			return;
		}

		var rotation = ship.image.rotation;
		var rearOffset = ship.thrusterRearOffset;
		thruster.emitterX = x - rearOffset * Math.sin(rotation);
		thruster.emitterY = y + rearOffset * Math.cos(rotation);
		thruster.angle = rotation + Math.PI * 0.5;
		thruster.emissionRate = ship.thrusterRate * (0.9 + 0.2 * (0.5 + 0.5 * Math.sin(time * 9.0 + ship.wobblePhase)));
		if (!thruster.isEmitting)
		{
			thruster.start(0.18);
		}
	}

	private function stopShipThruster(ship:ShipState):Void
	{
		if (ship == null || ship.thruster == null)
		{
			return;
		}

		if (ship.thruster.isEmitting)
		{
			ship.thruster.stop(true);
		}
		else
		{
			ship.thruster.clearParticles();
		}
	}

	private function attachThrusterParticles():Void
	{
		if (!thrusterParticlesEnabled || runtime == null)
		{
			return;
		}

		for (ship in shipStates)
		{
			if (ship.thruster != null && !runtime.juggler.contains(ship.thruster))
			{
				runtime.juggler.add(ship.thruster);
			}
		}
	}

	private function detachThrusterParticles():Void
	{
		for (ship in shipStates)
		{
			if (ship.thruster != null)
			{
				ship.thruster.stop(true);
				if (runtime != null && runtime.juggler.contains(ship.thruster))
				{
					runtime.juggler.remove(ship.thruster);
				}
			}
		}
	}

	private function applyThrusterParticlesEnabled():Void
	{
		if (thrusterParticlesEnabled) attachThrusterParticles();
		else detachThrusterParticles();
	}

	private function applyThrusterParticleDrawMode():Void
	{
		var drawMode = resolveThrusterParticleDrawMode();
		for (ship in shipStates)
		{
			if (ship != null && ship.thruster != null)
			{
				ship.thruster.drawMode = drawMode;
			}
		}
	}

	private inline function resolveThrusterParticleDrawMode():ParticleEmitterDrawMode
	{
		return batchedParticlesEnabled ? ParticleEmitterDrawMode.BATCHED : ParticleEmitterDrawMode.AUTO;
	}

	private function updateBatteries(dt:Float):Void
	{
		if (dt < 0.0) return;
	}

	private function updateProjectiles(dt:Float):Void
	{
		for (projectile in projectileStates)
		{
			if (!projectile.active)
			{
				projectile.image.visible = false;
				continue;
			}

			projectile.age += dt;
			if (projectile.age >= projectile.duration)
			{
				if (projectile.killsTarget && projectile.targetShipIndex >= 0 && projectile.targetShipIndex < shipStates.length)
				{
					var target = shipStates[projectile.targetShipIndex];
					if (target.alive) killShip(projectile.targetShipIndex, false);
				}
				projectile.active = false;
				projectile.image.visible = false;
				continue;
			}

			var progress = projectile.age / projectile.duration;
			projectile.image.x = projectile.startX + (projectile.endX - projectile.startX) * progress;
			projectile.image.y = projectile.startY + (projectile.endY - projectile.startY) * progress;
			projectile.image.rotation = Math.atan2(projectile.endY - projectile.startY, projectile.endX - projectile.startX) + Math.PI * 0.5;
			projectile.image.visible = true;
			projectile.image.alpha = 1.0;
		}
	}

	private function updateExplosions(dt:Float):Void
	{
		for (explosion in explosionStates)
		{
			if (!explosion.active)
			{
				explosion.animation.visible = false;
				continue;
			}

			explosion.age += dt;
			explosion.animation.advanceTime(dt);
			explosion.animation.scaleX = explosion.scale;
			explosion.animation.scaleY = explosion.scale;
			explosion.animation.visible = true;
			explosion.animation.alpha = 1.0 - Math.max(0.0, explosion.age - 1.8) * 0.35;
			if (explosion.animation.isComplete)
			{
				explosion.active = false;
				explosion.animation.visible = false;
				continue;
			}
		}
	}

	private function updatePulse(dt:Float):Void
	{
		if (pulseRadius < 0.0)
		{
			pulseFill.visible = false;
			pulseRing.visible = false;
			fxFlash.alpha = 0.0;
			return;
		}

		pulseAge += dt;
		pulseRadius += dt * PULSE_SPEED;
		pulseEnergy = Math.max(0.0, 1.0 - pulseAge * 0.46);
		var scale = pulseRadius / PULSE_BASE_RADIUS;
		pulseFill.visible = true;
		pulseRing.visible = true;
		pulseFill.scaleX = scale;
		pulseFill.scaleY = scale;
		pulseRing.scaleX = scale;
		pulseRing.scaleY = scale;
		pulseFill.alpha = 0.14 + pulseEnergy * 0.18;
		pulseRing.alpha = 0.3 + pulseEnergy * 0.56;
		fxFlash.alpha = 0.08 + pulseEnergy * 0.12;

		for (index in 0...shipStates.length)
		{
			var ship = shipStates[index];
			if (!ship.trafficEnabled || !ship.alive || ship.pulseTag == pulseBurstId) continue;
			if (distance(ship.image.x, ship.image.y, DEFENSE_CENTER_X, DEFENSE_CENTER_Y) <= pulseRadius)
			{
				ship.pulseTag = pulseBurstId;
				killShip(index, true);
			}
		}

		if (pulseRadius >= PULSE_MAX_RADIUS || pulseEnergy <= 0.0)
		{
			pulseRadius = -1.0;
			pulseEnergy = 0.0;
			fxFlash.alpha = 0.0;
			pulseFill.visible = false;
			pulseRing.visible = false;
		}
	}

	private function refreshStatus():Void
	{
		var aliveTraffic = countAliveShips();
		var residentTraffic = countEnabledTraffic();
		var ambientTraffic = countEnabledSupportTraffic();
		var activeProjectiles = countActiveProjectiles();
		var activeExplosions = countActiveExplosions();
		statusField.text = modeLabel(currentMode) + " | traffic " + aliveTraffic + "/" + residentTraffic
			+ " + support " + ambientTraffic
			+ " | projectiles " + activeProjectiles
			+ " | explosions " + activeExplosions
			+ " | pages " + (currentPack != null ? currentPack.pageCount : 0)
			+ " | atlas backing " + atlasBuildModeLabel(ATLAS_BUILD_MODE)
			+ " | " + (currentPack != null ? currentPack.detail : "");

		telemetry = new ShowcaseTelemetry(
			"Orbital-defense batching showcase with one fixed battlefield.",
			modeLabel(currentMode) + " | ships " + aliveTraffic + "/" + residentTraffic + " + support " + ambientTraffic + " | projectiles " + activeProjectiles + " | pages "
				+ (currentPack != null ? currentPack.pageCount : 0),
			modeWhyFast(currentMode),
			[
				"art buckets: " + trafficAssets.length + " traffic, " + supportTrafficAssets.length + " support movers, " + structureAssets.length + " structures, "
					+ propAssets.length + " props, " + hazardAssets.length + " hazards",
				"projectiles/effects: " + projectileAssets.length + " projectile sprites, " + effectAssets.length + " explosion frames",
				"atlas backing: " + atlasBuildModeDetail(ATLAS_BUILD_MODE),
				"scene load: traffic surge " + (trafficSurgeEnabled ? "on" : "off") + ", projectile overdrive " + (projectileOverdriveEnabled ? "on" : "off")
					+ ", thrusters " + (thrusterParticlesEnabled ? "on" : "off") + ", batched particles " + (batchedParticlesEnabled ? "on" : "off"),
				"pulse burst clears ships with one expanding FX-layer wave instead of random per-layer glow work",
				"arrays: " + (runtime.supportsTextureArrays() ? "supported" : "unsupported, advanced modes fall back to standard batching"),
			]
		);
	}

	private function createControlToggle(label:String, x:Float, y:Float, selected:Bool, onChange:Void->Void):CheckBox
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

	private function applyMode(mode:FleetTextureMode):Void
	{
		var previousMode = currentMode;
		if (rebuildModesOnSwitchEnabled && previousMode != mode)
		{
			disposeCachedPackForMode(previousMode);
			currentPack = null;
		}

		currentMode = mode;
		currentPack = getPack(mode);
		if (currentPack == null) currentPack = getOrBuildLoosePack();
		currentExplosionTextures = [];
		for (asset in effectAssets)
		{
			var resolved = currentPack.textures.get(asset.id);
			currentExplosionTextures.push(resolved != null ? resolved : asset.sourceTexture);
		}
		for (explosion in explosionStates)
		{
			for (frameIndex in 0...currentExplosionTextures.length)
			{
				explosion.animation.setFrameTexture(frameIndex, currentExplosionTextures[frameIndex]);
			}
			explosion.animation.alignPivot();
		}

		applyStaticTextures(structureStates);
		applyStaticTextures(propStates);
		applyHazardTextures();
		applyShipTextures();
		applyThrusterTextures();
		applySupportTrafficTextures();
		applyProjectileTextures();
		if (modeDropDown != null)
		{
			modeDropDown.selectedIndex = modeIndex(mode);
		}
		if (rebuildModesOnSwitchEnabled)
		{
			cleanupInactiveModePacks(mode);
		}
	}

	private function applyStaticTextures(states:Array<StaticNodeState>):Void
	{
		for (state in states)
		{
			var resolved = resolveTexture(state.assetId);
			state.image.texture = resolved;
			state.image.alignPivot();
			state.image.scaleX = state.scale;
			state.image.scaleY = state.scale;
		}
	}

	private function applyHazardTextures():Void
	{
		for (state in hazardStates)
		{
			state.image.texture = resolveTexture(state.assetId);
			state.image.alignPivot();
			state.image.scaleX = state.scale;
			state.image.scaleY = state.scale;
		}
	}

	private function applyShipTextures():Void
	{
		for (ship in shipStates)
		{
			ship.image.texture = resolveTexture(ship.assetId);
			ship.image.alignPivot();
			ship.image.scaleX = ship.scale;
			ship.image.scaleY = ship.scale;
		}
	}

	private function applyThrusterTextures():Void
	{
		thrusterTextures = resolveThrusterTextures();
		for (ship in shipStates)
		{
			if (ship == null || ship.thruster == null) continue;

			var thruster = ship.thruster;
			thruster.setTextureVariants(thrusterTextures);
		}
	}

	private function applySupportTrafficTextures():Void
	{
		for (mover in supportTrafficStates)
		{
			mover.image.texture = resolveTexture(mover.assetId);
			mover.image.alignPivot();
			mover.image.scaleX = mover.scale;
			mover.image.scaleY = mover.scale;
		}
	}

	private function applyProjectileTextures():Void
	{
		for (projectile in projectileStates)
		{
			projectile.image.texture = resolveTexture(projectile.assetId);
			projectile.image.alignPivot();
			projectile.image.scaleX = projectile.scale;
			projectile.image.scaleY = projectile.scale;
		}
	}

	private function resolveTexture(assetId:String):Texture
	{
		if (currentPack != null && currentPack.textures != null)
		{
			var resolved = currentPack.textures.get(assetId);
			if (resolved != null) return resolved;
		}
		for (asset in comparisonAssets)
		{
			if (asset.id == assetId) return asset.sourceTexture;
		}
		return Texture.sharedWhitePixel();
	}

	private function requireThrusterTextureAsset(asset:SceneTextureAsset):Texture
	{
		if (asset == null)
		{
			throw new StateError("Fleet Conduit encountered a null thruster texture asset.");
		}

		if (currentPack != null && currentPack.textures != null)
		{
			var packedTexture = currentPack.textures.get(asset.id);
			if (packedTexture != null && packedTexture.data != null && packedTexture.region != null)
			{
				return packedTexture;
			}
		}

		var sourceTexture = asset.sourceTexture;
		if (sourceTexture != null && sourceTexture.data != null && sourceTexture.region != null)
		{
			return sourceTexture;
		}

		throw new StateError("Fleet Conduit could not resolve thruster texture `" + asset.id + "`.");
	}

	private function resolveSceneTextureAsset(asset:SceneTextureAsset):Texture
	{
		if (asset == null) return Texture.sharedWhitePixel();
		if (currentPack != null && currentPack.textures != null)
		{
			var resolved = currentPack.textures.get(asset.id);
			if (resolved != null) return resolved;
		}
		return asset.sourceTexture != null ? asset.sourceTexture : Texture.sharedWhitePixel();
	}

	private function clearSceneCaches():Void
	{
		batteries = [];
		batteryCooldowns = [];
		comparisonAssets = [];
		currentExplosionTextures = [];
		currentMode = FleetTextureMode.LooseNoMultitexture;
		effectAssets = [];
		explosionStates = [];
		generatedSceneTextures = [];
		hazardAssets = [];
		hazardStates = [];
		laneConfigs = [];
		planets = [];
		projectileAssets = [];
		projectileLaserAssets = [];
		projectileMissileAssets = [];
		projectileStates = [];
		propAssets = [];
		propStates = [];
		sceneAssets = null;
		shipStates = [];
		structureAssets = [];
		structureStates = [];
		supportTrafficAssets = [];
		supportTrafficStates = [];
		thrusterAssets = [];
		thrusterTextures = [];
		trafficAssets = [];
	}

	private function sampleLanePose(lane:LaneConfig, progress:Float):LanePose
	{
		var span = VIEW_WIDTH + 360.0;
		var x = lane.direction > 0.0 ? -180.0 + progress * span : VIEW_WIDTH + 180.0 - progress * span;
		var normalized = lane.direction > 0.0 ? progress : 1.0 - progress;
		var wave = Math.sin(normalized * Math.PI * 2.0 * lane.frequency + lane.id * 0.6) * lane.amplitude;
		var secondary = Math.cos(normalized * Math.PI * 1.7 + lane.id * 0.92) * lane.secondary;
		var bend = Math.sin((normalized - 0.5) * Math.PI) * lane.bend;
		var y = lane.baseY + wave + secondary + bend;
		var delta = 0.0035;
		var nextProgress = progress + delta;
		var nextNormalized = lane.direction > 0.0 ? nextProgress : 1.0 - nextProgress;
		var nextX = lane.direction > 0.0 ? -180.0 + nextProgress * span : VIEW_WIDTH + 180.0 - nextProgress * span;
		var nextWave = Math.sin(nextNormalized * Math.PI * 2.0 * lane.frequency + lane.id * 0.6) * lane.amplitude;
		var nextSecondary = Math.cos(nextNormalized * Math.PI * 1.7 + lane.id * 0.92) * lane.secondary;
		var nextBend = Math.sin((nextNormalized - 0.5) * Math.PI) * lane.bend;
		var nextY = lane.baseY + nextWave + nextSecondary + nextBend;
		return {
			x: x,
			y: y,
			rotation: Math.atan2(nextY - y, nextX - x) + Math.PI * 0.5,
		};
	}

	private function queueShipAtLaneEntry(index:Int, ship:ShipState):Void
	{
		var laneSlot = Std.int(index / laneConfigs.length);
		var queueOffset = (laneSlot % 6) * 0.055 + ship.laneIndex * 0.01;
		ship.progress = LANE_ENTRY_PROGRESS - queueOffset;
		ship.image.visible = false;
		stopShipThruster(ship);
	}

	private function queueSupportTrafficAtLaneEntry(index:Int, mover:SupportTrafficState):Void
	{
		var laneSlot = Std.int(index / laneConfigs.length);
		var queueOffset = (laneSlot % 8) * 0.045 + mover.laneIndex * 0.014;
		mover.progress = LANE_ENTRY_PROGRESS - queueOffset;
		mover.image.visible = false;
	}

	private static function wrapLaneProgress(progress:Float):Float
	{
		var wrapped = progress;
		while (wrapped > LANE_EXIT_PROGRESS)
		{
			wrapped -= LANE_PROGRESS_RANGE;
		}
		while (wrapped < LANE_ENTRY_PROGRESS)
		{
			wrapped += LANE_PROGRESS_RANGE;
		}
		return wrapped;
	}

	private function maybeFireShipShot(shipIndex:Int, ship:ShipState):Void
	{
		if (ship.fireCooldown > 0.0) return;
		if (ship.image.x < 120.0 || ship.image.x > VIEW_WIDTH - 120.0) return;
		var targetIndex = findShipCombatTarget(shipIndex, ship);
		if (targetIndex < 0) return;
		var target = shipStates[targetIndex];
		var cadence = projectileOverdriveEnabled
			? (ship.rocket ? 0.34 : 0.42)
			: (ship.rocket ? 1.28 : 1.65);
		var cadenceJitter = projectileOverdriveEnabled ? 0.05 : 0.11;
		ship.fireCooldown = cadence + (shipIndex % 7) * cadenceJitter;
		var projectileAsset = selectShipProjectileAsset(shipIndex, ship);
		var muzzleOffset = ship.image.height * ship.scale * (ship.rocket ? 0.32 : 0.28);
		var muzzleX = ship.image.x + muzzleOffset * Math.sin(ship.image.rotation);
		var muzzleY = ship.image.y - muzzleOffset * Math.cos(ship.image.rotation);
		var acrossSign = isTopLane(ship.laneIndex) ? 1.0 : -1.0;
		fireShipProjectileAt(projectileAsset.id, ship, muzzleX, muzzleY, target.image.x, target.image.y, targetIndex,
			0.34 + distance(muzzleX, muzzleY, target.image.x, target.image.y) / 1080.0, ship.rocket ? 0.84 : 0.64);
		if (projectileOverdriveEnabled)
		{
			var lateralOffset = ship.rocket ? 8.0 : 5.0;
			fireShipProjectileAt(projectileAsset.id, ship, muzzleX + lateralOffset, muzzleY, target.image.x + lateralOffset * 0.4,
				target.image.y + acrossSign * (ship.rocket ? 16.0 : 10.0), targetIndex,
				0.28 + distance(muzzleX, muzzleY, target.image.x, target.image.y) / 1260.0, ship.rocket ? 0.78 : 0.58);
			if (ship.rocket)
			{
				fireShipProjectileAt(projectileAsset.id, ship, muzzleX - lateralOffset, muzzleY, target.image.x - lateralOffset * 0.4,
					target.image.y - acrossSign * 12.0, targetIndex,
					0.3 + distance(muzzleX, muzzleY, target.image.x, target.image.y) / 1320.0, 0.72);
			}
		}
	}

	private function fireShipProjectileAt(assetId:String, ship:ShipState, startX:Float, startY:Float, endX:Float, endY:Float, targetIndex:Int,
		duration:Float, scale:Float):Void
	{
		spawnProjectile(assetId, isTopLane(ship.laneIndex), startX, startY, endX, endY, targetIndex, true, duration, scale);
	}

	private function selectBatteryProjectileAsset(index:Int):SceneTextureAsset
	{
		if (projectileLaserAssets.length > 0)
		{
			return projectileLaserAssets[(index * 3 + Std.int(time * 24.0)) % projectileLaserAssets.length];
		}
		return projectileAssets[(index * 3 + Std.int(time * 24.0)) % projectileAssets.length];
	}

	private function selectShipProjectileAsset(shipIndex:Int, ship:ShipState):SceneTextureAsset
	{
		if (ship != null && ship.rocket && projectileMissileAssets.length > 0)
		{
			return projectileMissileAssets[(shipIndex + Std.int(time * 14.0)) % projectileMissileAssets.length];
		}
		if (projectileLaserAssets.length > 0)
		{
			return projectileLaserAssets[(shipIndex * 5 + Std.int(time * 18.0)) % projectileLaserAssets.length];
		}
		return projectileAssets[(shipIndex * 5 + Std.int(time * 18.0)) % projectileAssets.length];
	}

	private function findBatteryTarget(battery:BatteryConfig):Int
	{
		var bestIndex = -1;
		var bestScore = 1e30;
		var activeCount = getActiveTrafficCount();
		for (index in 0...activeCount)
		{
			var ship = shipStates[index];
			if (!ship.alive) continue;
			if (Math.abs(ship.laneIndex - battery.laneBias) > 1) continue;
			var dx = ship.image.x - battery.x;
			if (dx < -180.0 || dx > 380.0) continue;
			var dy = ship.image.y - battery.y;
			var score = Math.abs(dx) + Math.abs(dy) * 0.8 + ship.progress * 40.0;
			if (score < bestScore)
			{
				bestScore = score;
				bestIndex = index;
			}
		}
		return bestIndex;
	}

	private function spawnProjectile(assetId:String, friendly:Bool, startX:Float, startY:Float, endX:Float, endY:Float, targetShipIndex:Int, killsTarget:Bool,
		duration:Float, scale:Float):Void
	{
		for (projectile in projectileStates)
		{
			if (projectile.active) continue;
			projectile.active = true;
			projectile.friendly = friendly;
			projectile.assetId = assetId;
			projectile.startX = startX;
			projectile.startY = startY;
			projectile.endX = endX;
			projectile.endY = endY;
			projectile.age = 0.0;
			projectile.duration = duration;
			projectile.scale = scale;
			projectile.targetShipIndex = targetShipIndex;
			projectile.killsTarget = killsTarget;
			projectile.image.texture = resolveTexture(assetId);
			projectile.image.alignPivot();
			projectile.image.scaleX = scale;
			projectile.image.scaleY = scale;
			projectile.image.x = startX;
			projectile.image.y = startY;
			projectile.image.visible = true;
			return;
		}
	}

	private function killShip(shipIndex:Int, viaPulse:Bool):Void
	{
		if (shipIndex < 0 || shipIndex >= shipStates.length) return;
		var ship = shipStates[shipIndex];
		if (!ship.alive) return;
		ship.alive = false;
		ship.respawn = viaPulse ? 1.45 + (shipIndex % 4) * 0.12 : 1.12 + (shipIndex % 5) * 0.10;
		ship.image.visible = false;
		stopShipThruster(ship);
		spawnExplosion(ship.image.x, ship.image.y, ship.rocket ? 1.34 : 1.06);
	}

	private function respawnShip(index:Int, ship:ShipState):Void
	{
		ship.alive = true;
		queueShipAtLaneEntry(index, ship);
		ship.fireCooldown = 1.0 + (index % 7) * 0.16;
		ship.pulseTag = -1;
	}

	private function spawnExplosion(x:Float, y:Float, scale:Float):Void
	{
		for (explosion in explosionStates)
		{
			if (explosion.active) continue;
			explosion.active = true;
			explosion.age = 0.0;
			explosion.scale = scale;
			explosion.animation.stop();
			explosion.animation.x = x;
			explosion.animation.y = y;
			explosion.animation.alignPivot();
			explosion.animation.scaleX = scale;
			explosion.animation.scaleY = scale;
			explosion.animation.visible = true;
			explosion.animation.alpha = 1.0;
			explosion.animation.play();
			return;
		}
	}

	private function triggerPulseBurst():Void
	{
		pulseBurstId++;
		pulseAge = 0.0;
		pulseEnergy = 1.0;
		pulseRadius = 0.0;
		pulseFill.visible = true;
		pulseRing.visible = true;
	}

	private function getActiveTrafficCount():Int
	{
		return trafficSurgeEnabled ? TRAFFIC_SURGE_COUNT : TRAFFIC_BASE_COUNT;
	}

	private function getActiveSupportTrafficCount():Int
	{
		return trafficSurgeEnabled ? SUPPORT_TRAFFIC_SURGE_COUNT : SUPPORT_TRAFFIC_BASE_COUNT;
	}

	private function countAliveShips():Int
	{
		var alive = 0;
		for (ship in shipStates)
		{
			if (ship != null && ship.trafficEnabled && ship.alive) alive++;
		}
		return alive;
	}

	private function countEnabledTraffic():Int
	{
		var enabled = 0;
		for (ship in shipStates)
		{
			if (ship != null && ship.trafficEnabled) enabled++;
		}
		return enabled;
	}

	private function countEnabledSupportTraffic():Int
	{
		var enabled = 0;
		for (mover in supportTrafficStates)
		{
			if (mover != null && mover.trafficEnabled) enabled++;
		}
		return enabled;
	}

	private function countActiveProjectiles():Int
	{
		var active = 0;
		for (projectile in projectileStates)
		{
			if (projectile.active) active++;
		}
		return active;
	}

	private function countActiveExplosions():Int
	{
		var active = 0;
		for (explosion in explosionStates)
		{
			if (explosion.active) active++;
		}
		return active;
	}

	private function resolveBookFamily(asset:SceneTextureAsset):String
	{
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/projectiles/missiles/")) return FAMILY_COMBAT_SMALL;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/projectiles/lasers/")) return FAMILY_COMBAT_SMALL;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/effects/explosion/")) return FAMILY_COMBAT_SMALL;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/effects/fire/")) return FAMILY_COMBAT_SMALL;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/traffic/rockets/")) return FAMILY_ROCKETS_TALL;
		if (StringTools.startsWith(asset.path, "baseline_raw/swarm/traffic/ships/")) return FAMILY_SHIPS_MEDIUM;
		return null;
	}

	private static function familyWidth(family:String):Int
	{
		return switch (family)
		{
			case FAMILY_COMBAT_SMALL: 64;
			case FAMILY_SHIPS_MEDIUM: 192;
			case FAMILY_ROCKETS_TALL: 192;
			default: 192;
		};
	}

	private static function familyHeight(family:String):Int
	{
		return switch (family)
		{
			case FAMILY_COMBAT_SMALL: 64;
			case FAMILY_SHIPS_MEDIUM: 192;
			case FAMILY_ROCKETS_TALL: 384;
			default: 192;
		};
	}

	private function getPack(mode:FleetTextureMode):ModeResourcePack
	{
		return switch (mode)
		{
			case FleetTextureMode.Loose: getOrBuildLoosePack();
			case FleetTextureMode.LooseNoMultitexture: getOrBuildLooseNoMultitexturePack();
			case FleetTextureMode.Atlas: getOrBuildAtlasPack(ATLAS_BUILD_MODE);
			case FleetTextureMode.Book: getOrBuildBookPack();
			case FleetTextureMode.TreeManaged: getOrBuildManagedTreePack(ATLAS_BUILD_MODE);
			case FleetTextureMode.TreeExplicit: getOrBuildExplicitTreePack(ATLAS_BUILD_MODE);
		};
	}

	private function getOrBuildLoosePack():ModeResourcePack
	{
		if (loosePack == null)
		{
			loosePack = buildLoosePack();
		}
		return loosePack;
	}

	private function getOrBuildLooseNoMultitexturePack():ModeResourcePack
	{
		if (looseNoMultitexturePack == null)
		{
			looseNoMultitexturePack = buildLooseNoMultitexturePack();
		}
		return looseNoMultitexturePack;
	}

	private function getOrBuildBookPack():ModeResourcePack
	{
		if (bookPack == null)
		{
			bookPack = buildBookPack();
		}
		return bookPack;
	}

	private function getOrBuildAtlasPack(buildMode:DynamicTextureAtlasBuildMode):ModeResourcePack
	{
		var key = atlasBuildModeKey(buildMode);
		var pack = atlasPacksByBuildMode.get(key);
		if (pack == null)
		{
			pack = buildAtlasPack(buildMode);
			atlasPacksByBuildMode.set(key, pack);
		}
		return pack;
	}

	private function getOrBuildManagedTreePack(buildMode:DynamicTextureAtlasBuildMode):ModeResourcePack
	{
		var key = atlasBuildModeKey(buildMode);
		var pack = treeManagedPacksByBuildMode.get(key);
		if (pack == null)
		{
			pack = buildManagedTreePack(buildMode);
			treeManagedPacksByBuildMode.set(key, pack);
		}
		return pack;
	}

	private function getOrBuildExplicitTreePack(buildMode:DynamicTextureAtlasBuildMode):ModeResourcePack
	{
		var key = atlasBuildModeKey(buildMode);
		var pack = treeExplicitPacksByBuildMode.get(key);
		if (pack == null)
		{
			pack = buildExplicitTreePack(buildMode);
			treeExplicitPacksByBuildMode.set(key, pack);
		}
		return pack;
	}

	private function cleanupInactiveModePacks(activeMode:FleetTextureMode):Void
	{
		if (activeMode != FleetTextureMode.Loose)
		{
			disposePack(loosePack);
			loosePack = null;
		}

		if (activeMode != FleetTextureMode.LooseNoMultitexture)
		{
			disposePack(looseNoMultitexturePack);
			looseNoMultitexturePack = null;
		}

		if (activeMode != FleetTextureMode.Book)
		{
			disposePack(bookPack);
			bookPack = null;
		}

		if (activeMode != FleetTextureMode.Atlas)
		{
			disposePackMap(atlasPacksByBuildMode);
			atlasPacksByBuildMode = new Map();
		}

		if (activeMode != FleetTextureMode.TreeManaged)
		{
			disposePackMap(treeManagedPacksByBuildMode);
			treeManagedPacksByBuildMode = new Map();
		}

		if (activeMode != FleetTextureMode.TreeExplicit)
		{
			disposePackMap(treeExplicitPacksByBuildMode);
			treeExplicitPacksByBuildMode = new Map();
		}
	}

	private function disposeCachedPackForMode(mode:FleetTextureMode):Void
	{
		switch (mode)
		{
			case FleetTextureMode.Loose:
				disposePack(loosePack);
				loosePack = null;

			case FleetTextureMode.LooseNoMultitexture:
				disposePack(looseNoMultitexturePack);
				looseNoMultitexturePack = null;

			case FleetTextureMode.Atlas:
				disposePackMap(atlasPacksByBuildMode);
				atlasPacksByBuildMode = new Map();

			case FleetTextureMode.Book:
				disposePack(bookPack);
				bookPack = null;

			case FleetTextureMode.TreeManaged:
				disposePackMap(treeManagedPacksByBuildMode);
				treeManagedPacksByBuildMode = new Map();

			case FleetTextureMode.TreeExplicit:
				disposePackMap(treeExplicitPacksByBuildMode);
				treeExplicitPacksByBuildMode = new Map();
		}
	}

	private static function modeLabel(mode:FleetTextureMode):String
	{
		return switch (mode)
		{
			case FleetTextureMode.Loose: "Loose";
			case FleetTextureMode.LooseNoMultitexture: "Loose No Multitexture";
			case FleetTextureMode.Atlas: "Texture Atlas";
			case FleetTextureMode.Book: "TextureBook";
			case FleetTextureMode.TreeManaged: "TextureTree Managed";
			case FleetTextureMode.TreeExplicit: "TextureTree Explicit";
		};
	}

	private static function modeIndex(mode:FleetTextureMode):Int
	{
		return switch (mode)
		{
			case FleetTextureMode.LooseNoMultitexture: 0;
			case FleetTextureMode.Loose: 1;
			case FleetTextureMode.Book: 2;
			case FleetTextureMode.Atlas: 3;
			case FleetTextureMode.TreeExplicit: 4;
			case FleetTextureMode.TreeManaged: 5;
		};
	}

	private static function modeFromIndex(index:Int):FleetTextureMode
	{
		return switch (index)
		{
			case 1: FleetTextureMode.Loose;
			case 2: FleetTextureMode.Book;
			case 3: FleetTextureMode.Atlas;
			case 4: FleetTextureMode.TreeExplicit;
			case 5: FleetTextureMode.TreeManaged;
			default: FleetTextureMode.LooseNoMultitexture;
		};
	}

	private static function modeWhyFast(mode:FleetTextureMode):String
	{
		return switch (mode)
		{
			case FleetTextureMode.Loose:
				"Loose mode keeps every gameplay sprite on its own root texture and lets the batch processor's regular multi-texture path do as much as it can.";

			case FleetTextureMode.LooseNoMultitexture:
				"Loose no multitexture keeps the same raw sprites but blocks opportunistic multi-texture promotion, so each batch stays on one texture unless identical sprites repeat.";

			case FleetTextureMode.Atlas:
				"Texture Atlas mode folds the gameplay categories into separate runtime atlases while keeping the backdrop and celestial art standalone, so batching improves without pretending every asset belongs in the same atlas.";

			case FleetTextureMode.Book:
				"TextureBook mode pads loose textures into whole-page size families so missiles, astronauts, ships, rockets, and oversized hazards can batch through shared page domains.";

			case FleetTextureMode.TreeManaged:
				"TextureTree Managed shows how much batching the renderer recovers automatically when one advanced managed tree is allowed to repack the loose scene at runtime.";

			case FleetTextureMode.TreeExplicit:
				"TextureTree Explicit hand-builds four family-linked atlas books to show the ceiling when the scene is deliberately authored around atlas-array domains.";
		};
	}

	private static function atlasBuildModeKey(buildMode:DynamicTextureAtlasBuildMode):String
	{
		return switch (buildMode)
		{
			case DynamicTextureAtlasBuildMode.GPU: "gpu";
			case _: "cpu";
		};
	}

	private static function atlasBuildModeLabel(buildMode:DynamicTextureAtlasBuildMode):String
	{
		return switch (buildMode)
		{
			case DynamicTextureAtlasBuildMode.GPU: "GPU";
			case _: "CPU";
		};
	}

	private static function atlasBuildModeDetail(buildMode:DynamicTextureAtlasBuildMode):String
	{
		return switch (buildMode)
		{
			case DynamicTextureAtlasBuildMode.GPU: "GPU-backed atlases";
			case _: "CPU-backed atlases";
		};
	}

	private function disposePackMap(packs:Map<String, ModeResourcePack>):Void
	{
		if (packs == null) return;
		for (pack in packs)
		{
			disposePack(pack);
		}
	}

	private function disposePack(pack:ModeResourcePack):Void
	{
		if (pack == null) return;
		if (pack.tree != null) pack.tree.dispose();
		if (pack.standaloneTextures != null)
		{
			for (texture in pack.standaloneTextures)
			{
				if (texture != null) texture.dispose();
			}
		}
		if (pack.books != null)
		{
			for (book in pack.books)
			{
				if (book != null) book.dispose();
			}
		}
		if (pack.atlases != null)
		{
			for (atlas in pack.atlases)
			{
				if (atlas != null) atlas.dispose();
			}
		}
	}

	private function cloneLooseSourceTexture(sourceTexture:Texture):Texture
	{
		if (sourceTexture == null) return Texture.sharedWhitePixel();

		var bitmap = sourceTexture.toBitmapData(true);
		var options = sourceTexture.data != null && sourceTexture.data.options != null
			? sourceTexture.data.options.clone()
			: new TextureOptions(sourceTexture.scale, false, bitmap.premultipliedAlpha);
		var clone = Texture.fromBitmapData(bitmap, options);
		bitmap.dispose();
		return clone;
	}

	private function findShipCombatTarget(shipIndex:Int, ship:ShipState):Int
	{
		var bestIndex = -1;
		var bestScore = 1e30;
		var topLane = isTopLane(ship.laneIndex);
		for (index in 0...shipStates.length)
		{
			if (index == shipIndex) continue;
			var target = shipStates[index];
			if (!target.alive || !target.trafficEnabled || !target.image.visible) continue;
			if (isTopLane(target.laneIndex) == topLane) continue;

			var dx = target.image.x - ship.image.x;
			if (Math.abs(dx) > 240.0) continue;
			var dy = target.image.y - ship.image.y;
			if (topLane && dy < 28.0) continue;
			if (!topLane && dy > -28.0) continue;
			var score = Math.abs(dx) * 0.9 + Math.abs(dy) * 0.55 + Math.abs(target.progress - ship.progress) * 60.0;
			if (score < bestScore)
			{
				bestScore = score;
				bestIndex = index;
			}
		}
		return bestIndex;
	}

	private static inline function isTopLane(laneIndex:Int):Bool
	{
		return laneIndex < 2;
	}

	private static inline function distance(x1:Float, y1:Float, x2:Float, y2:Float):Float
	{
		var dx = x2 - x1;
		var dy = y2 - y1;
		return Math.sqrt(dx * dx + dy * dy);
	}

	private static inline function clampByte(value:Int, maxValue:Int):Int
	{
		if (value < 0) return 0;
		if (value > maxValue) return maxValue;
		return value;
	}
}
