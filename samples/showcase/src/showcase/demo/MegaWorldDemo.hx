package showcase.demo;

import haxe.ds.IntMap;
import StringTools;
import lime.ui.KeyCode;
import gx.audio.ISound;
import gx.audio.SoundTransform;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.Sprite;
import gx.display.TileFlags;
import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.display.TileMapView;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureTreePolicy;
import gx.textures.DynamicTextureAtlasBuildMode;
import gx.textures.TextureBatchMode;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import gx.ui.CheckBox;
import gx.utils.Align;
import showcase.assets.Assets;
import showcase.assets.Bundles;
import showcase.core.ShowcaseAssetTools;
import showcase.core.ShowcaseTelemetry;
import showcase.core.ShowcaseWarpEffect;

private typedef MegaCritter =
{
	var image:Image;
	var anchorY:Float;
	var kind:Int;
	var phase:Float;
	var patrolMaxX:Float;
	var patrolMinX:Float;
	var spawnColumn:Int;
	var velocityX:Float;
	var velocityY:Float;
	var worldX:Float;
	var worldY:Float;
}

private typedef AutoStep =
{
	var jump:Bool;
	var key:Int;
}

private typedef AutoSearch =
{
	var distance:IntMap<Float>;
	var parent:IntMap<Int>;
	var parentJump:IntMap<Bool>;
}

private typedef AutoPlanResult =
{
	var needsPickupJump:Bool;
	var pickupLaunchNode:Int;
	var route:Array<AutoStep>;
	var targetColumn:Int;
	var targetKey:Int;
}

private typedef BodyVerticalState =
{
	var onGround:Bool;
	var velocityY:Float;
	var y:Float;
}

class MegaWorldDemo extends BaseShowcaseDemo
{
	private static inline final SCENE_SURFACE_HEIGHT:Float = 564.0;
	private static inline final VIEW_WIDTH:Float = 890.0;
	private static inline final VIEW_HEIGHT:Float = 500.0;
	private static inline final TILE_SIZE:Int = 70;
	private static inline final WORLD_ROWS:Int = 9;
	private static inline final BUFFER_COLUMNS:Int = 52;
	private static inline final BACKDROP_LEAD_COLUMNS:Int = 8;
	private static inline final BACKDROP_MARGIN_COLUMNS:Int = 8;
	private static inline final ATLAS_BOOK_PAGE_SIZE:Int = 512;
	private static inline final CAMERA_LEAD:Float = 250.0;
	private static inline final WORLD_VIEW_OFFSET_Y:Float = 0.0;
	private static inline final HERO_SPEED:Float = 280.0;
	private static inline final HERO_JUMP_VELOCITY:Float = -980.0;
	private static inline final HERO_GRAVITY:Float = 1900.0;
	private static inline final HERO_BODY_WIDTH:Float = 34.0;
	private static inline final HERO_BODY_HEIGHT:Float = 64.0;
	private static inline final HERO_COLLISION_INSET_X:Float = 6.0;
	private static inline final HERO_COLLISION_HEAD_Y:Float = 8.0;
	private static inline final HERO_COLLISION_MID_Y:Float = 30.0;
	private static inline final HERO_COLLISION_FOOT_Y:Float = 58.0;
	private static inline final AUTO_TARGET_LOOKBACK:Int = 4;
	private static inline final AUTO_TARGET_LOOKAHEAD:Int = 18;
	private static inline final AUTO_MAX_STEP_UP:Int = 1;
	private static inline final AUTO_MAX_JUMP_UP:Int = 4;
	private static inline final AUTO_MAX_JUMP_SPAN:Int = 4;
	private static inline final AUTO_SIM_DT:Float = 1.0 / 60.0;
	private static inline final AUTO_SIM_MAX_STEPS:Int = 72;
	private static inline final CRITTER_SNAIL:Int = 0;
	private static inline final CRITTER_FLY:Int = 1;
	private static inline final TILE_GRASS_LEFT:Int = 0;
	private static inline final TILE_GRASS_MID:Int = 1;
	private static inline final TILE_GRASS_RIGHT:Int = 2;
	private static inline final TILE_DIRT:Int = 3;
	private static inline final TILE_GRASS_HALF_LEFT:Int = 4;
	private static inline final TILE_GRASS_HALF_MID:Int = 5;
	private static inline final TILE_GRASS_HALF_RIGHT:Int = 6;
	private static inline final TILE_BRIDGE:Int = 7;
	private static inline final TILE_BOX_COIN_A:Int = 8;
	private static inline final TILE_BOX_COIN_B:Int = 9;
	private static inline final TILE_BOX_EMPTY:Int = 10;
	private static inline final TILE_FENCE:Int = 11;
	private static inline final TILE_SIGN_RIGHT:Int = 12;
	private static inline final TILE_WATER_TOP_A:Int = 13;
	private static inline final TILE_WATER_TOP_B:Int = 14;
	private static inline final TILE_WATER_BODY:Int = 15;
	private static inline final TILE_ROCK:Int = 16;
	private static inline final TILE_BUSH:Int = 17;
	private static inline final TILE_GEM_BLUE:Int = 18;
	private static inline final TILE_GEM_YELLOW:Int = 19;
	private static inline final TILE_TORCH:Int = 20;
	private static inline final TILE_TORCH_LIT:Int = 21;
	private static inline final TILE_TORCH_LIT_2:Int = 22;
	private static inline final TILE_MUSHROOM:Int = 23;
	private static inline final TILE_CASTLE_LEFT:Int = 24;
	private static inline final TILE_CASTLE_MID:Int = 25;
	private static inline final TILE_CASTLE_RIGHT:Int = 26;
	private static inline final TILE_CASTLE_HILL_LEFT:Int = 27;
	private static inline final TILE_CASTLE_HILL_RIGHT:Int = 28;
	private static inline final SNAIL_SPEED:Float = 38.0;
	private static inline final SNAIL_GRAVITY:Float = 1600.0;
	private static inline final SNAIL_BODY_HEIGHT:Float = 31.0;
	private static inline final SNAIL_BODY_WIDTH:Float = 57.0;
	private static inline final PICKUP_PANEL_WIDTH:Float = 214.0;

	private var autoRunCheck:CheckBox;
	private var autoJumpCooldown:Float = 0.0;
	private var autoBlockedTime:Float = 0.0;
	private var autoIgnoredPickupUntil:IntMap<Float> = new IntMap();
	private var autoPlannedNextColumn:Int = -1;
	private var autoRecoveryDirection:Int = 0;
	private var autoRecoveryTimer:Float = 0.0;
	private var autoRoute:Array<AutoStep> = [];
	private var autoTargetKey:Int = -1;
	private var autoTargetLaunchNode:Int = -1;
	private var autoTargetNeedsJump:Bool = false;
	private var autoTargetStallTime:Float = 0.0;
	private var backdropCloudBaseColumn:Int = 0;
	private var backdropCloudLayer:TileMapLayer;
	private var backdropFarBaseColumn:Int = 0;
	private var backdropFarLayer:TileMapLayer;
	private var backdropMidBaseColumn:Int = 0;
	private var backdropMidLayer:TileMapLayer;
	private var backdropBook:TextureTree;
	private var backdropClouds:Array<Image> = [];
	private var backdropCloudBaseX:Array<Float> = [];
	private var backdropCloudBaseY:Array<Float> = [];
	private var backdropCloudParallax:Array<Float> = [];
	private var backdropCloudScale:Array<Float> = [];
	private var backdropCloudPhase:Array<Float> = [];
	private var backdropFarPanels:Array<Image> = [];
	private var backdropFarPanelBaseX:Array<Float> = [];
	private var backdropNearPanels:Array<Image> = [];
	private var backdropNearPanelBaseX:Array<Float> = [];
	private var baseColumn:Int = 0;
	private var cameraWorldX:Float = 0.0;
	private var characterBook:TextureTree;
	private var collectedPickups:IntMap<Bool> = new IntMap();
	private var collectSound:ISound;
	private var critterLayer:Sprite;
	private var critters:Array<MegaCritter> = [];
	private var critterLookup:IntMap<MegaCritter> = new IntMap();
	private var decoFrontLayer:TileMapLayer;
	private var groundLayer:TileMapLayer;
	private var hero:Image;
	private var heroFacing:Int = 1;
	private var heroJumpTexture:Texture;
	private var heroOnGround:Bool = false;
	private var heroStandTexture:Texture;
	private var heroVelocityY:Float = 0.0;
	private var heroWalkFrames:Array<Texture> = [];
	private var heroWorldX:Float = TILE_SIZE * 4.0;
	private var heroY:Float = 0.0;
	private var jumpSound:ISound;
	private var keyStates:IntMap<Bool> = new IntMap();
	private var pickupCount:Int = 0;
	private var pickupCountField:TextField;
	private var pickupLayer:TileMapLayer;
	private var ridgeFarPlates:Array<Image> = [];
	private var ridgeFarBaseX:Array<Float> = [];
	private var ridgeNearPlates:Array<Image> = [];
	private var ridgeNearBaseX:Array<Float> = [];
	private var snailFrames:Array<Texture> = [];
	private var flyFrames:Array<Texture> = [];
	private var statusField:TextField;
	private var subtitleField:TextField;
	private var tileMap:TileMap;
	private var tileMapView:TileMapView;
	private var time:Float = 0.0;
	private var viewport:Sprite;
	private var waterLayer:TileMapLayer;
	private var worldBook:TextureTree;
	private var worldTileset:Tileset;

	public function new(runtime:GraphaxeRuntime)
	{
		super(runtime, "world", "MegaWorld", Bundles.world);
	}

	public override function buildOnce():Void
	{
		resetLayers();
		resetWorldState();
		setSceneBounds(930.0, 690.0);

		var backing = ShowcaseAssetTools.solid(930.0, 690.0, 0x06101A, 1.0, runtime);
		backing.alpha = 0.88;
		sceneRoot.addChild(backing);

		var band = ShowcaseAssetTools.solid(930.0, 104.0, 0x08121C, 1.0, runtime);
		band.y = 586.0;
		band.alpha = 0.96;
		sceneRoot.addChild(band);

		var title = new TextField(0.0, 36.0, "MegaWorld", new TextFormat("_sans", 28, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.autoSize = TextFieldAutoSize.LEFT;
		title.x = 20.0;
		title.y = 16.0;
		hudRoot.addChild(title);

		subtitleField = new TextField(760.0, 46.0,
			"An endless platformer vignette showing layered tilemaps, fixed texture-tree pages, managed character atlases, grounded critters, and collectible diamonds in one live scene.",
			new TextFormat("_sans", 13, 0xA8C4D8, Align.LEFT, Align.TOP));
		subtitleField.x = 20.0;
		subtitleField.y = 54.0;
		subtitleField.wordWrap = true;
		hudRoot.addChild(subtitleField);

		var sceneSurface = ShowcaseAssetTools.solid(VIEW_WIDTH, SCENE_SURFACE_HEIGHT, 0x050B14, 1.0, runtime);
		sceneSurface.x = 20.0;
		sceneSurface.y = 124.0;
		sceneSurface.alpha = 0.96;
		sceneRoot.addChild(sceneSurface);

		var frameGrid = new Image(ShowcaseAssetTools.requireTexture(runtime, Assets.shell.gridOverlay));
		frameGrid.x = 20.0;
		frameGrid.y = 124.0;
		frameGrid.width = VIEW_WIDTH;
		frameGrid.height = VIEW_HEIGHT;
		frameGrid.alpha = 0.08;
		sceneRoot.addChild(frameGrid);

		viewport = new Sprite();
		viewport.x = 20.0;
		viewport.y = 124.0;
		viewport.clipRect = new Rectangle(0.0, 0.0, VIEW_WIDTH, VIEW_HEIGHT);
		sceneRoot.addChild(viewport);

		buildBackdropBook();

		backdropFarPanels = [];
		backdropFarPanelBaseX = [];
		for (index in 0...2)
		{
			var dayPanel = new Image(backdropBook.getTexture("backdrop/sky_day"));
			dayPanel.textureSmoothing = TextureSmoothing.BILINEAR;
			dayPanel.width = VIEW_WIDTH;
			dayPanel.height = VIEW_HEIGHT;
			dayPanel.color = 0xD7E7F6;
			dayPanel.alpha = 1.0;
			viewport.addChild(dayPanel);
			backdropFarPanels.push(dayPanel);
			backdropFarPanelBaseX.push(index * VIEW_WIDTH);
		}

		backdropNearPanels = [];
		backdropNearPanelBaseX = [];
		for (index in 0...2)
		{
			var castlePanel = new Image(backdropBook.getTexture("backdrop/sky_castle"));
			castlePanel.textureSmoothing = TextureSmoothing.BILINEAR;
			castlePanel.width = VIEW_WIDTH;
			castlePanel.height = VIEW_HEIGHT;
			castlePanel.color = 0xBACDE4;
			castlePanel.alpha = 1.0;
			castlePanel.y = 0.0;
			viewport.addChild(castlePanel);
			backdropNearPanels.push(castlePanel);
			backdropNearPanelBaseX.push(index * VIEW_WIDTH);
		}

		var horizonWarm = ShowcaseAssetTools.solid(VIEW_WIDTH, 188.0, 0xBFD8EC, 1.0, runtime);
		horizonWarm.y = 204.0;
		horizonWarm.alpha = 0.03;
		viewport.addChild(horizonWarm);

		ridgeFarPlates = [];
		ridgeFarBaseX = [];
		for (index in 0...4)
		{
			var farTextureId = index % 2 == 0 ? "backdrop/hill_large" : "backdrop/hill_large_alt";
			var farRidge = new Image(backdropBook.getTexture(farTextureId));
			farRidge.textureSmoothing = TextureSmoothing.BILINEAR;
			farRidge.scaleX = 2.55;
			farRidge.scaleY = 2.55;
			farRidge.color = 0xD2EDB8;
			farRidge.alpha = 0.96;
			farRidge.y = 238.0;
			viewport.addChild(farRidge);
			ridgeFarPlates.push(farRidge);
			ridgeFarBaseX.push(-120.0 + index * 286.0 + (index % 2) * 34.0);
		}
		ridgeNearPlates = [];
		ridgeNearBaseX = [];
		for (index in 0...4)
		{
			var nearTextureId = index % 2 == 0 ? "backdrop/hill_small" : "backdrop/hill_small_alt";
			var nearRidge = new Image(backdropBook.getTexture(nearTextureId));
			nearRidge.textureSmoothing = TextureSmoothing.BILINEAR;
			nearRidge.scaleX = 3.05;
			nearRidge.scaleY = 3.05;
			nearRidge.color = 0x9CD170;
			nearRidge.alpha = 0.98;
			nearRidge.y = 286.0;
			viewport.addChild(nearRidge);
			ridgeNearPlates.push(nearRidge);
			ridgeNearBaseX.push(-60.0 + index * 258.0 + (index % 2) * 28.0);
		}

		backdropCloudBaseX = [];
		backdropCloudBaseY = [];
		backdropCloudParallax = [];
		backdropCloudScale = [];
		backdropCloudPhase = [];
		for (index in 0...6)
		{
			var textureId = switch (index % 3)
			{
				case 0: "backdrop/cloud_1";
				case 1: "backdrop/cloud_2";
				default: "backdrop/cloud_3";
			};
			var cloud = new Image(backdropBook.getTexture(textureId));
			cloud.textureSmoothing = TextureSmoothing.BILINEAR;
			cloud.alpha = 0.42 + (index % 3) * 0.08;
			cloud.color = 0xE4F1FB;
			var scale = 0.82 + (index % 4) * 0.18;
			cloud.scaleX = scale;
			cloud.scaleY = scale;
			viewport.addChild(cloud);
			backdropClouds.push(cloud);
			backdropCloudBaseX.push(70.0 + index * 170.0 + ((index * 73) % 90));
			backdropCloudBaseY.push(28.0 + (index % 4) * 40.0 + ((index * 17) % 18));
			backdropCloudParallax.push(0.035 + index * 0.016);
			backdropCloudScale.push(scale);
			backdropCloudPhase.push(index * 1.37);
		}

		worldTileset = buildWorldTileset();

		tileMap = new TileMap(TILE_SIZE, TILE_SIZE, 13, 6);
		tileMap.pixelSnapping = false;
		tileMap.textureSmoothing = TextureSmoothing.BILINEAR;
		backdropCloudLayer = tileMap.addLayer("clouds", worldTileset);
		backdropCloudLayer.parallaxX = 0.16;
		backdropCloudLayer.alpha = 0.0;
		backdropFarLayer = tileMap.addLayer("far-back", worldTileset);
		backdropFarLayer.parallaxX = 0.26;
		backdropFarLayer.alpha = 1.0;
		backdropMidLayer = tileMap.addLayer("mid-back", worldTileset);
		backdropMidLayer.parallaxX = 0.42;
		backdropMidLayer.alpha = 1.0;
		waterLayer = tileMap.addLayer("water", worldTileset);
		groundLayer = tileMap.addLayer("ground", worldTileset);
		pickupLayer = tileMap.addLayer("pickups", worldTileset);
		decoFrontLayer = tileMap.addLayer("props", worldTileset);
		decoFrontLayer.offsetY = 0.0;

		tileMapView = tileMap.createView();
		viewport.addChild(tileMapView);

		critterLayer = new Sprite();
		viewport.addChild(critterLayer);

		loadCharacterTextures();
		jumpSound = ShowcaseAssetTools.requireSound(runtime, Assets.sound.ui.open);
		collectSound = ShowcaseAssetTools.requireSound(runtime, Assets.sound.ui.burst);

		hero = new Image(heroStandTexture);
		hero.textureSmoothing = TextureSmoothing.BILINEAR;
		setFootAnchoredTexture(hero, heroStandTexture, 0.0, 0.0);
		hero.scaleX = 0.86;
		hero.scaleY = 0.86;
		critterLayer.addChild(hero);

		autoRunCheck = applyShowcaseTheme(new CheckBox("Auto Run"));
		autoRunCheck.x = 646.0;
		autoRunCheck.y = 26.0;
		autoRunCheck.selected = true;
		hudRoot.addChild(autoRunCheck);

		var pickupPanel = ShowcaseAssetTools.solid(PICKUP_PANEL_WIDTH, 54.0, 0x0F2944, 0.96, runtime);
		pickupPanel.x = 38.0;
		pickupPanel.y = 142.0;
		hudRoot.addChild(pickupPanel);

		var pickupLabel = new TextField(0.0, 20.0, "DIAMONDS", new TextFormat("_sans", 13, 0x95C6E9, Align.LEFT, Align.TOP));
		pickupLabel.autoSize = TextFieldAutoSize.LEFT;
		pickupLabel.x = 54.0;
		pickupLabel.y = 150.0;
		hudRoot.addChild(pickupLabel);

		pickupCountField = new TextField(160.0, 32.0, "000", new TextFormat("_sans", 28, 0xF5FFFE, Align.LEFT, Align.TOP));
		pickupCountField.x = 52.0;
		pickupCountField.y = 166.0;
		hudRoot.addChild(pickupCountField);

		var footerRule = ShowcaseAssetTools.solid(VIEW_WIDTH, 1.0, 0x244158, 1.0, runtime);
		footerRule.x = 20.0;
		footerRule.y = 626.0;
		footerRule.alpha = 0.62;
		hudRoot.addChild(footerRule);

		statusField = new TextField(890.0, 42.0, "", new TextFormat("_sans", 12, 0x8EAAC1, Align.LEFT, Align.TOP));
		statusField.x = 20.0;
		statusField.y = 636.0;
		statusField.wordWrap = true;
		hudRoot.addChild(statusField);

		root.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		root.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);

		cameraWorldX = Math.max(0.0, getHeroCenterX() - CAMERA_LEAD);
		baseColumn = Std.int(Math.max(0, Std.int(Math.floor(cameraWorldX / TILE_SIZE)) - 8));
		syncBackdropTileAnchors(true);
		rebuildVisibleWorld();
		heroY = getGroundTopAt(getHeroCenterX()) - HERO_BODY_HEIGHT;
		heroOnGround = true;
		syncCritters(true);
		updateCameraAndWorld();
		updateBackdrop();
		updateCritters(0.0);
		refreshPickupHud();

		var shader = waterLayer.useShaderEffect(new ShowcaseWarpEffect("showcase.world.water"));
		shader.setUniform1("u_time", 0.0);
		shader.setUniform1("u_intensity", 0.8);
	}

	private function resetWorldState():Void
	{
		time = 0.0;
		baseColumn = 0;
		cameraWorldX = 0.0;
		heroFacing = 1;
		heroOnGround = false;
		heroVelocityY = 0.0;
		heroWorldX = TILE_SIZE * 4.0;
		heroY = 0.0;
		pickupCount = 0;
		autoJumpCooldown = 0.0;
		autoBlockedTime = 0.0;
		autoPlannedNextColumn = -1;
		autoRecoveryDirection = 0;
		autoRecoveryTimer = 0.0;
		autoTargetKey = -1;
		autoTargetLaunchNode = -1;
		autoTargetNeedsJump = false;
		autoTargetStallTime = 0.0;
		autoRoute = [];
		autoIgnoredPickupUntil = new IntMap();
		collectedPickups = new IntMap();
		keyStates = new IntMap();
		critters = [];
		critterLookup = new IntMap();
		backdropClouds = [];
		backdropCloudBaseX = [];
		backdropCloudBaseY = [];
		backdropCloudParallax = [];
		backdropCloudScale = [];
		backdropCloudPhase = [];
		backdropFarPanels = [];
		backdropFarPanelBaseX = [];
		backdropNearPanels = [];
		backdropNearPanelBaseX = [];
		ridgeFarPlates = [];
		ridgeFarBaseX = [];
		ridgeNearPlates = [];
		ridgeNearBaseX = [];
		heroStandTexture = null;
		heroJumpTexture = null;
		heroWalkFrames = [];
		snailFrames = [];
		flyFrames = [];
		hero = null;
		viewport = null;
		tileMap = null;
		tileMapView = null;
		critterLayer = null;
		backdropCloudLayer = null;
		backdropFarLayer = null;
		backdropMidLayer = null;
		waterLayer = null;
		groundLayer = null;
		pickupLayer = null;
		decoFrontLayer = null;
		worldTileset = null;
	}

	public override function update(dt:Float):Void
	{
		time += dt;
		autoJumpCooldown = Math.max(0.0, autoJumpCooldown - dt);
		updateHero(dt);
		updateCameraAndWorld();
		updateBackdrop();
		checkPickupCollection();
		syncCritters();
		updateCritters(dt);
		refreshPickupHud();

		if (waterLayer.shaderMaterial != null)
		{
			waterLayer.shaderMaterial.setUniform1("u_time", time);
			waterLayer.shaderMaterial.setUniform1("u_intensity", autoRunCheck != null && autoRunCheck.selected ? 1.0 : 0.72);
		}

		var tileTravel = Std.int(heroWorldX / TILE_SIZE);
		var modeLabel = autoRunCheck != null && autoRunCheck.selected ? "autorun + steer" : "manual";
		statusField.text = "Use A/D or the arrow keys to steer. Jump with Space, W, or Up. "
			+ "Autorun now hunts reachable diamonds, backs out of bad tunnels, and keeps the tilemap moving."
			+ "\nTravel " + tileTravel + " tiles | diamonds " + pickupCount + " | mode " + modeLabel
			+ " | critters " + critters.length + " | camera scroll " + Std.int(tileMap.scrollX) + "px.";

		telemetry = new ShowcaseTelemetry(
			"Playable endless tilemap platformer.",
			"hero x " + Std.int(heroWorldX) + " | diamonds " + pickupCount + " | camera " + Std.int(tileMap.scrollX),
			"The sample runs fixed world pages through TileMap, fixed backdrop pages through batched images, and managed runtime atlas pages for character animation.",
			[
				"buffer: " + BUFFER_COLUMNS + " x " + WORLD_ROWS + " tiles across 13 x 6 chunks",
				"tile layers: far-back, mid-back, water, ground, pickups, props",
				"tileset: extruded 512 atlas page -> fixed TextureTree -> Tileset.fromTextureTreeEntries(...)",
				"characters: managed 512 TextureTree pages built from loose animation frames",
				"collision: tile hit testing on visible ground cells and raised platform rows",
			]
		);
	}

	private function buildWorldTileset():Tileset
	{
		return buildWorldTilesetFromAtlas(getBundledWorldTilesAtlas());
	}

	private function buildBackdropBook():Void
	{
		if (backdropBook != null)
		{
			backdropBook.dispose();
			backdropBook = null;
		}

		var dayAtlas:TextureAtlas = cast runtime.assets.get(Assets.world.megaworldBackdropDay.toAtlasRef());
		var castleAtlas:TextureAtlas = cast runtime.assets.get(Assets.world.megaworldBackdropCastle.toAtlasRef());
		var sceneryAtlas:TextureAtlas = cast runtime.assets.get(Assets.world.megaworldBackdropScenery.toAtlasRef());
		if (dayAtlas == null || castleAtlas == null || sceneryAtlas == null)
		{
			throw "MegaWorld backdrop atlases are not resident. Run tools/build_megaworld_tile_page.py and rebuild the showcase assets.";
		}

		backdropBook = new TextureTree(runtime.assets,
			new TextureTreeOptions(ATLAS_BOOK_PAGE_SIZE, ATLAS_BOOK_PAGE_SIZE, 1, 1.0, "showcase.megaworld.backdrop", DynamicTextureAtlasBuildMode.AUTO,
				TextureBatchMode.STANDARD,
				TextureTreePolicy.FIXED),
			runtime);
		backdropBook.addAtlas("backdrop-day", dayAtlas, "backdrop/");
		backdropBook.addAtlas("backdrop-castle", castleAtlas, "backdrop/");
		backdropBook.addAtlas("backdrop-scenery", sceneryAtlas, "backdrop/");
	}

	private function getBundledWorldTilesAtlas():TextureAtlas
	{
		var atlas:TextureAtlas = cast runtime.assets.get(Assets.world.megaworldTiles.toAtlasRef());
		if (atlas == null)
		{
			throw "MegaWorld tile atlas is not resident. Run tools/build_megaworld_tile_page.py and rebuild the showcase assets.";
		}
		return atlas;
	}

	private function buildWorldTilesetFromAtlas(atlas:TextureAtlas):Tileset
	{
		if (worldBook != null)
		{
			worldBook.dispose();
			worldBook = null;
		}

		worldBook = new TextureTree(runtime.assets,
			new TextureTreeOptions(ATLAS_BOOK_PAGE_SIZE, ATLAS_BOOK_PAGE_SIZE, 1, 1.0, "showcase.megaworld.tiles", DynamicTextureAtlasBuildMode.AUTO,
				TextureBatchMode.STANDARD, TextureTreePolicy.FIXED),
			runtime);
		worldBook.addAtlas("tiles", atlas, "tiles/");

		var tileset = Tileset.fromTextureTreeEntries(worldBook, [
			"tiles/grass_left",
			"tiles/grass_mid",
			"tiles/grass_right",
			"tiles/dirt_center",
			"tiles/grass_half_left",
			"tiles/grass_half_mid",
			"tiles/grass_half_right",
			"tiles/bridge",
			"tiles/box_coin_a",
			"tiles/box_coin_b",
			"tiles/box_empty",
			"tiles/fence",
			"tiles/sign_right",
			"tiles/water_top_a",
			"tiles/water_top_b",
			"tiles/water_body",
			"tiles/rock",
			"tiles/bush",
			"tiles/gem_blue",
			"tiles/gem_yellow",
			"tiles/torch",
			"tiles/torch_lit",
			"tiles/torch_lit_2",
			"tiles/mushroom_red",
			"tiles/castle_left",
			"tiles/castle_mid",
			"tiles/castle_right",
			"tiles/castle_hill_left",
			"tiles/castle_hill_right",
		]);
		tileset.addAnimation(TILE_BOX_COIN_A, [TILE_BOX_COIN_A, TILE_BOX_COIN_B], 3.0);
		tileset.addAnimation(TILE_WATER_TOP_A, [TILE_WATER_TOP_A, TILE_WATER_TOP_B], 2.6);
		tileset.addAnimation(TILE_TORCH, [TILE_TORCH, TILE_TORCH_LIT, TILE_TORCH_LIT_2, TILE_TORCH_LIT], 7.0);
		return tileset;
	}

	private function applyWorldTileset(tileset:Tileset):Void
	{
		worldTileset = tileset;
		if (tileMap == null) return;

		backdropCloudLayer.tileset = tileset;
		backdropFarLayer.tileset = tileset;
		backdropMidLayer.tileset = tileset;
		waterLayer.tileset = tileset;
		groundLayer.tileset = tileset;
		pickupLayer.tileset = tileset;
		decoFrontLayer.tileset = tileset;
		rebuildVisibleWorld();
	}

	private function loadCharacterTextures():Void
	{
		if (characterBook != null)
		{
			characterBook.dispose();
			characterBook = null;
		}

		characterBook = new TextureTree(runtime.assets,
			new TextureTreeOptions(ATLAS_BOOK_PAGE_SIZE, ATLAS_BOOK_PAGE_SIZE, 2, 1.0, "showcase.megaworld.characters", DynamicTextureAtlasBuildMode.AUTO,
				TextureBatchMode.STANDARD, TextureTreePolicy.MANAGED),
			runtime);

		heroStandTexture = addManagedCharacterTexture("character/hero_stand", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroStand));
		heroJumpTexture = addManagedCharacterTexture("character/hero_jump", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroJump));
		heroWalkFrames = [
			addManagedCharacterTexture("character/hero_walk_01", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk01)),
			addManagedCharacterTexture("character/hero_walk_02", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk02)),
			addManagedCharacterTexture("character/hero_walk_03", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk03)),
			addManagedCharacterTexture("character/hero_walk_04", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk04)),
			addManagedCharacterTexture("character/hero_walk_05", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk05)),
			addManagedCharacterTexture("character/hero_walk_06", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk06)),
			addManagedCharacterTexture("character/hero_walk_07", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk07)),
			addManagedCharacterTexture("character/hero_walk_08", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk08)),
			addManagedCharacterTexture("character/hero_walk_09", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk09)),
			addManagedCharacterTexture("character/hero_walk_10", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk10)),
			addManagedCharacterTexture("character/hero_walk_11", ShowcaseAssetTools.requireTexture(runtime, Assets.world.heroWalk11)),
		];
		snailFrames = [
			addManagedCharacterTexture("character/snail_walk_01", ShowcaseAssetTools.requireTexture(runtime, Assets.world.snailWalk01)),
			addManagedCharacterTexture("character/snail_walk_02", ShowcaseAssetTools.requireTexture(runtime, Assets.world.snailWalk02)),
		];
		flyFrames = [
			addManagedCharacterTexture("character/fly_fly_01", ShowcaseAssetTools.requireTexture(runtime, Assets.world.flyFly01)),
			addManagedCharacterTexture("character/fly_fly_02", ShowcaseAssetTools.requireTexture(runtime, Assets.world.flyFly02)),
		];
	}

	private function addManagedCharacterTexture(id:String, texture:Texture):Texture
	{
		var bitmapData = texture.toBitmapData(true);
		var packed = characterBook.addBitmapData(id, bitmapData);
		bitmapData.dispose();
		return packed;
	}

	private function updateHero(dt:Float):Void
	{
		var manualInput = 0.0;
		if (isKeyDown(KeyCode.LEFT) || isKeyDown(KeyCode.A)) manualInput -= 1.0;
		if (isKeyDown(KeyCode.RIGHT) || isKeyDown(KeyCode.D)) manualInput += 1.0;

		if (manualInput != 0.0 || autoRunCheck == null || !autoRunCheck.selected)
		{
			clearAutoPlan();
		}
		else if (autoRecoveryTimer > 0.0)
		{
			autoRecoveryTimer = Math.max(0.0, autoRecoveryTimer - dt);
			if (autoRecoveryTimer <= 0.0)
			{
				autoRecoveryDirection = 0;
			}
		}

		var moveInput = manualInput != 0.0 ? manualInput : getAutoMoveInput(dt);
		if (moveInput != 0.0)
		{
			heroFacing = moveInput < 0.0 ? -1 : 1;
		}

		if (autoRunCheck != null && autoRunCheck.selected && manualInput == 0.0 && heroOnGround && autoRecoveryTimer <= 0.0)
		{
			maybeAutoJump(moveInput < 0.0 ? -1 : (moveInput > 0.0 ? 1 : heroFacing));
		}

		var intendedDeltaX = moveInput * HERO_SPEED * dt;
		var previousX = heroWorldX;
		moveHeroHorizontally(intendedDeltaX);
		var movedDeltaX = heroWorldX - previousX;
		if (autoRunCheck != null && autoRunCheck.selected && manualInput == 0.0 && heroOnGround && Math.abs(moveInput) > 0.01)
		{
			if (Math.abs(movedDeltaX) <= Math.abs(intendedDeltaX) * 0.25)
			{
				autoBlockedTime += dt;
				if (autoBlockedTime > 0.18)
				{
					var currentColumn = worldColumnForX(getHeroCenterX());
					autoRecoveryDirection = autoPlannedNextColumn >= 0 && autoPlannedNextColumn > currentColumn ? -1 : 1;
					autoRecoveryTimer = 0.72;
					ignoreAutoTarget(5.5);
					autoBlockedTime = 0.0;
				}
			}
			else
			{
				autoBlockedTime = 0.0;
			}
		}
		else
		{
			autoBlockedTime = 0.0;
		}
		moveHeroVertically(dt);

		if (heroOnGround && Math.abs(moveInput) < 0.01)
		{
			setFootAnchoredTexture(hero, heroStandTexture, hero.x, hero.y);
		}
		else if (!heroOnGround)
		{
			setFootAnchoredTexture(hero, heroJumpTexture, hero.x, hero.y);
		}
		else
		{
			var walkIndex = Std.int((time * 13.0) % heroWalkFrames.length);
			setFootAnchoredTexture(hero, heroWalkFrames[walkIndex], hero.x, hero.y);
		}

		hero.scaleX = 0.86 * heroFacing;
		hero.scaleY = 0.86;
	}

	private function getAutoMoveInput(dt:Float):Float
	{
		if (autoRunCheck == null || !autoRunCheck.selected) return 0.0;
		if (autoRecoveryTimer > 0.0 && autoRecoveryDirection != 0)
		{
			autoPlannedNextColumn = -1;
			autoTargetNeedsJump = false;
			autoTargetLaunchNode = -1;
			return autoRecoveryDirection;
		}

		var currentColumn = worldColumnForX(getHeroCenterX());
		var currentNodeKey = heroOnGround ? getCurrentAutoNodeKey() : -1;
		while (heroOnGround && currentNodeKey >= 0 && autoRoute.length > 0 && autoRoute[0].key == currentNodeKey)
		{
			autoRoute.shift();
		}

		if (autoTargetKey >= 0 && !hasPickupKey(autoTargetKey))
		{
			autoTargetKey = -1;
			autoTargetNeedsJump = false;
			autoTargetLaunchNode = -1;
			autoTargetStallTime = 0.0;
			autoRoute = [];
			autoPlannedNextColumn = -1;
		}

		if (heroOnGround && currentNodeKey >= 0 && autoRoute.length > 0 && getAutoTransitionType(currentNodeKey, autoRoute[0].key) == 0)
		{
			autoRoute = [];
			autoPlannedNextColumn = -1;
		}

		if (heroOnGround && currentNodeKey >= 0 && autoRoute.length == 0)
		{
			var plan = getAutoPlan(currentNodeKey);
			autoRoute = plan.route;
			autoPlannedNextColumn = autoRoute.length > 0 ? getAutoNodeColumn(autoRoute[0].key) : -1;
			if (plan.targetKey != autoTargetKey)
			{
				autoTargetStallTime = 0.0;
			}
			autoTargetKey = plan.targetKey;
			autoTargetNeedsJump = plan.needsPickupJump;
			autoTargetLaunchNode = plan.pickupLaunchNode;
		}

		if (autoTargetKey >= 0)
		{
			autoTargetStallTime += dt;
			var stuckOnPickupJump = autoTargetNeedsJump
				&& heroOnGround
				&& currentNodeKey >= 0
				&& autoTargetLaunchNode == currentNodeKey
				&& autoTargetStallTime > 1.6;
			if ((autoTargetStallTime > 1.0 && autoBlockedTime > 0.08) || stuckOnPickupJump)
			{
				ignoreAutoTarget(5.5);
			}
		}
		else
		{
			autoTargetStallTime = 0.0;
		}

		if (heroOnGround && currentNodeKey >= 0 && autoRoute.length == 0 && !autoTargetNeedsJump)
		{
			var minColumn = currentColumn - AUTO_TARGET_LOOKBACK;
			var maxColumn = currentColumn + AUTO_TARGET_LOOKAHEAD;
			var search = buildAutoSearch(currentNodeKey, minColumn, maxColumn);
			autoRoute = getFallbackAutoRoute(search, currentNodeKey, currentColumn, minColumn, maxColumn);
			autoPlannedNextColumn = autoRoute.length > 0 ? getAutoNodeColumn(autoRoute[0].key) : -1;
		}

		if (autoRoute.length > 0)
		{
			var nextColumn = getAutoNodeColumn(autoRoute[0].key);
			autoPlannedNextColumn = nextColumn;
			if (nextColumn < currentColumn) return -1.0;
			if (nextColumn > currentColumn) return 1.0;
		}

		if (autoTargetNeedsJump && autoTargetKey >= 0)
		{
			var pickupColumn = getPickupColumnFromKey(autoTargetKey);
			autoPlannedNextColumn = pickupColumn;
			if (pickupColumn < currentColumn) return -1.0;
			if (pickupColumn > currentColumn) return 1.0;
			return 0.0;
		}

		autoPlannedNextColumn = -1;
		return 1.0;
	}

	private function getAutoPlan(currentNodeKey:Int):AutoPlanResult
	{
		var currentColumn = getAutoNodeColumn(currentNodeKey);
		var currentRow = getAutoNodeRow(currentNodeKey);
		var minColumn = currentColumn - AUTO_TARGET_LOOKBACK;
		var maxColumn = currentColumn + AUTO_TARGET_LOOKAHEAD;
		var search = buildAutoSearch(currentNodeKey, minColumn, maxColumn);
		var bestRoute:Array<AutoStep> = [];
		var bestPickupLaunchNode = -1;
		var bestPickupJump = false;
		var bestTargetKey = -1;
		var bestTargetColumn = -1;
		var bestScore = 999999.0;
		for (absColumn in currentColumn - 2...(currentColumn + AUTO_TARGET_LOOKAHEAD + 1))
		{
			var pickupRow = getPickupRow(absColumn, getSurfaceRow(absColumn), getPlatformRow(absColumn));
			if (pickupRow < 0) continue;
			var pickupKey = makePickupKey(absColumn, pickupRow);
			var ignoreUntil = autoIgnoredPickupUntil.get(pickupKey);
			if (ignoreUntil != null && ignoreUntil > time) continue;

			var candidateNode = -1;
			var candidateJump = false;
			var candidateRoute:Array<AutoStep> = [];
			var candidateScore = 999999.0;
			for (nodeKey in search.distance.keys())
			{
				var nodeColumn = getAutoNodeColumn(nodeKey);
				if (Math.abs(nodeColumn - absColumn) > AUTO_MAX_JUMP_SPAN) continue;
				var standingCollect = doesBodyOverlapPickup(getAutoNodeBodyX(nodeKey), getAutoNodeBodyY(nodeKey), absColumn, pickupRow);
				var needsPickupJump = !standingCollect && canCommittedJumpCollectPickup(getAutoNodeBodyX(nodeKey), getAutoNodeBodyY(nodeKey), absColumn, pickupRow);
				if (!standingCollect && !needsPickupJump) continue;

				var route = reconstructAutoRoute(search.parent, search.parentJump, currentNodeKey, nodeKey);
				if (route.length == 0 && nodeKey != currentNodeKey) continue;

				var routeCost = search.distance.get(nodeKey);
				if (routeCost == null) continue;
				var routeCostValue:Float = routeCost;
				var nodeRow = getAutoNodeRow(nodeKey);
				var columnDelta = Math.abs(nodeColumn - absColumn);
				var verticalCost = Math.abs(pickupRow - nodeRow);
				var score = routeCostValue * 8.0 + columnDelta * 2.0 + verticalCost * 2.4 + (needsPickupJump ? 3.0 : 0.0);
				if (nodeColumn > currentColumn) score -= 2.0;
				if (nodeKey == currentNodeKey && !needsPickupJump) score -= 8.0;
				if (pickupRow < currentRow) score -= 1.2;
				if (score < candidateScore)
				{
					candidateScore = score;
					candidateNode = nodeKey;
					candidateJump = needsPickupJump;
					candidateRoute = route;
				}
			}

			if (candidateNode < 0) continue;
			var distance = Math.abs(absColumn - currentColumn);
			var routeCost = candidateRoute.length + (candidateJump ? 1.2 : 0.0);
			var behindPenalty = absColumn < currentColumn ? (currentColumn - absColumn) * 18.0 : 0.0;
			var score = routeCost * 8.0 + distance * 1.5 + candidateScore + behindPenalty;
			if (absColumn > currentColumn) score -= 6.0;
			if (absColumn == currentColumn) score -= 10.0;
			if (pickupRow < currentRow) score -= 1.5;
			if (bestTargetKey < 0 || score < bestScore)
			{
				bestScore = score;
				bestTargetKey = pickupKey;
				bestTargetColumn = absColumn;
				bestRoute = candidateRoute;
				bestPickupLaunchNode = candidateNode;
				bestPickupJump = candidateJump;
			}
		}

		if (bestTargetKey >= 0)
		{
			return {
				needsPickupJump: bestPickupJump,
				pickupLaunchNode: bestPickupLaunchNode,
				route: bestRoute,
				targetColumn: bestTargetColumn,
				targetKey: bestTargetKey
			};
		}

		var fallbackRoute = getFallbackAutoRoute(search, currentNodeKey, currentColumn, minColumn, maxColumn);
		return {
			needsPickupJump: false,
			pickupLaunchNode: -1,
			route: fallbackRoute,
			targetColumn: -1,
			targetKey: -1
		};
	}

	private function buildAutoSearch(currentNodeKey:Int, minColumn:Int, maxColumn:Int):AutoSearch
	{
		var open:Array<Int> = [currentNodeKey];
		var distance:IntMap<Float> = new IntMap();
		var parent:IntMap<Int> = new IntMap();
		var parentJump:IntMap<Bool> = new IntMap();
		distance.set(currentNodeKey, 0.0);
		parent.set(currentNodeKey, currentNodeKey);
		parentJump.set(currentNodeKey, false);

		while (open.length > 0)
		{
			var bestIndex = 0;
			var bestNode = open[0];
			var bestDistance = distance.get(bestNode);
			if (bestDistance == null) bestDistance = 0.0;
			for (index in 1...open.length)
			{
				var candidateNode = open[index];
				var candidateDistance = distance.get(candidateNode);
				if (candidateDistance != null && candidateDistance < bestDistance)
				{
					bestDistance = candidateDistance;
					bestIndex = index;
					bestNode = candidateNode;
				}
			}
			open.splice(bestIndex, 1);

			var fromColumn = getAutoNodeColumn(bestNode);
			for (nextColumn in maxInt(minColumn, fromColumn - AUTO_MAX_JUMP_SPAN)...minInt(maxColumn, fromColumn + AUTO_MAX_JUMP_SPAN) + 1)
			{
				if (nextColumn == fromColumn) continue;
				for (nextRow in getAutoSupportRows(nextColumn))
				{
					var nextNode = makeAutoNodeKey(nextColumn, nextRow);
					if (nextNode == bestNode) continue;
					var transitionType = getAutoTransitionType(bestNode, nextNode);
					if (transitionType == 0) continue;
					var edgeCost = transitionType == 2 ? 1.45 : 1.0;
					var nextDistance = bestDistance + edgeCost;
					var previousDistance = distance.get(nextNode);
					if (previousDistance == null || nextDistance < previousDistance - 0.001)
					{
						distance.set(nextNode, nextDistance);
						parent.set(nextNode, bestNode);
						parentJump.set(nextNode, transitionType == 2);
						if (open.indexOf(nextNode) < 0)
						{
							open.push(nextNode);
						}
					}
				}
			}
		}

		return {
			distance: distance,
			parent: parent,
			parentJump: parentJump
		};
	}

	private function reconstructAutoRoute(parent:IntMap<Int>, parentJump:IntMap<Bool>, currentNodeKey:Int, targetNodeKey:Int):Array<AutoStep>
	{
		var route:Array<AutoStep> = [];
		if (!parent.exists(targetNodeKey) || targetNodeKey == currentNodeKey) return route;

		var node = targetNodeKey;
		while (node != currentNodeKey)
		{
			route.unshift({jump: parentJump.get(node) == true, key: node});
			var previous = parent.get(node);
			if (previous == null || previous == node)
			{
				return [];
			}
			node = previous;
		}
		return route;
	}

	private function getFallbackAutoRoute(search:AutoSearch, currentNodeKey:Int, currentColumn:Int, minColumn:Int, maxColumn:Int):Array<AutoStep>
	{
		var bestForwardNode = -1;
		var bestForwardScore = -999999.0;
		var currentRow = getAutoNodeRow(currentNodeKey);
		for (nodeKey in search.distance.keys())
		{
			var column = getAutoNodeColumn(nodeKey);
			if (column <= currentColumn || column > maxColumn) continue;
			var route = reconstructAutoRoute(search.parent, search.parentJump, currentNodeKey, nodeKey);
			if (route.length == 0) continue;
			var rowDelta = Math.abs(getAutoNodeRow(nodeKey) - currentRow);
			var forwardDistance = column - currentColumn;
			var routeDistance = search.distance.get(nodeKey);
			if (routeDistance == null) continue;
			var routeDistanceValue:Float = routeDistance;
			var score = forwardDistance * 6.0 - routeDistanceValue * 2.0 - rowDelta * 2.0;
			if (score > bestForwardScore)
			{
				bestForwardScore = score;
				bestForwardNode = nodeKey;
			}
		}

		if (bestForwardNode >= 0)
		{
			return reconstructAutoRoute(search.parent, search.parentJump, currentNodeKey, bestForwardNode);
		}

		var retreatNode = -1;
		for (nodeKey in search.distance.keys())
		{
			var column = getAutoNodeColumn(nodeKey);
			if (column < minColumn || column >= currentColumn) continue;
			var route = reconstructAutoRoute(search.parent, search.parentJump, currentNodeKey, nodeKey);
			if (route.length > 0)
			{
				if (retreatNode < 0 || column > getAutoNodeColumn(retreatNode))
				{
					retreatNode = nodeKey;
				}
			}
		}

		return retreatNode >= 0 ? reconstructAutoRoute(search.parent, search.parentJump, currentNodeKey, retreatNode) : [];
	}

	private function getAutoTransitionType(fromNodeKey:Int, toNodeKey:Int):Int
	{
		if (fromNodeKey < 0 || toNodeKey < 0 || fromNodeKey == toNodeKey) return 0;
		var fromColumn = getAutoNodeColumn(fromNodeKey);
		var toColumn = getAutoNodeColumn(toNodeKey);
		var span = Math.abs(toColumn - fromColumn);
		if (span <= 0 || span > AUTO_MAX_JUMP_SPAN) return 0;
		var fromRow = getAutoNodeRow(fromNodeKey);
		var toRow = getAutoNodeRow(toNodeKey);
		if (fromRow - toRow > AUTO_MAX_JUMP_UP) return 0;
		if (toRow - fromRow > AUTO_MAX_JUMP_UP) return 0;
		if (simulateAutoTraverseToNode(getAutoNodeBodyX(fromNodeKey), getAutoNodeBodyY(fromNodeKey), fromNodeKey, toNodeKey, false)) return 1;
		if (simulateAutoTraverseToNode(getAutoNodeBodyX(fromNodeKey), getAutoNodeBodyY(fromNodeKey), fromNodeKey, toNodeKey, true)) return 2;
		return 0;
	}

	private function simulateAutoTraverseToNode(startX:Float, startY:Float, fromNodeKey:Int, toNodeKey:Int, allowJump:Bool):Bool
	{
		var targetColumn = getAutoNodeColumn(toNodeKey);
		var moveDirection = getDirectionTowardColumn(startX, targetColumn);
		var bodyX = startX;
		var bodyY = startY;
		var velocityY = 0.0;
		var onGround = true;
		var stuckTime = 0.0;
		var jumped = false;

		for (step in 0...AUTO_SIM_MAX_STEPS)
		{
			if (allowJump && !jumped && onGround && canCommittedJumpReachNode(bodyX, bodyY, toNodeKey))
			{
				velocityY = HERO_JUMP_VELOCITY;
				onGround = false;
				jumped = true;
			}

			var previousX = bodyX;
			bodyX = resolveHeroBodyHorizontalX(bodyX, bodyY, moveDirection * HERO_SPEED * AUTO_SIM_DT);
			if (Math.abs(bodyX - previousX) < 0.2 && onGround && moveDirection != 0)
			{
				stuckTime += AUTO_SIM_DT;
			}
			else
			{
				stuckTime = 0.0;
			}

			var verticalState = resolveHeroBodyVerticalState(bodyX, bodyY, velocityY, AUTO_SIM_DT);
			bodyY = verticalState.y;
			velocityY = verticalState.velocityY;
			onGround = verticalState.onGround;

			if (onGround)
			{
				var standingNode = getAutoNodeKeyAtBody(bodyX, bodyY);
				if (standingNode == toNodeKey) return true;
				if (standingNode >= 0 && standingNode != fromNodeKey && step > 1) return false;
			}

			if (stuckTime > 0.12) return false;

			var centerX = bodyX + HERO_BODY_WIDTH * 0.5;
			var targetCenterX = getAutoNodeCenterX(toNodeKey);
			if (moveDirection > 0 && centerX > targetCenterX + TILE_SIZE * 1.2) return false;
			if (moveDirection < 0 && centerX < targetCenterX - TILE_SIZE * 1.2) return false;
		}
		return false;
	}

	private function canCommittedJumpReachNode(startX:Float, startY:Float, toNodeKey:Int):Bool
	{
		var targetColumn = getAutoNodeColumn(toNodeKey);
		var moveDirection = getDirectionTowardColumn(startX, targetColumn);
		if (moveDirection == 0) return false;

		var bodyX = startX;
		var bodyY = startY;
		var velocityY = HERO_JUMP_VELOCITY;
		for (step in 0...AUTO_SIM_MAX_STEPS)
		{
			bodyX = resolveHeroBodyHorizontalX(bodyX, bodyY, moveDirection * HERO_SPEED * AUTO_SIM_DT);
			var verticalState = resolveHeroBodyVerticalState(bodyX, bodyY, velocityY, AUTO_SIM_DT);
			bodyY = verticalState.y;
			velocityY = verticalState.velocityY;
			if (verticalState.onGround)
			{
				return getAutoNodeKeyAtBody(bodyX, bodyY) == toNodeKey;
			}
		}
		return false;
	}

	private function canCommittedJumpCollectPickup(startX:Float, startY:Float, pickupColumn:Int, pickupRow:Int):Bool
	{
		var moveDirection = getDirectionTowardColumn(startX, pickupColumn);
		var bodyX = startX;
		var bodyY = startY;
		var velocityY = HERO_JUMP_VELOCITY;
		if (doesBodyOverlapPickup(bodyX, bodyY, pickupColumn, pickupRow)) return true;
		for (step in 0...AUTO_SIM_MAX_STEPS)
		{
			bodyX = resolveHeroBodyHorizontalX(bodyX, bodyY, moveDirection * HERO_SPEED * AUTO_SIM_DT);
			var verticalState = resolveHeroBodyVerticalState(bodyX, bodyY, velocityY, AUTO_SIM_DT);
			bodyY = verticalState.y;
			velocityY = verticalState.velocityY;
			if (doesBodyOverlapPickup(bodyX, bodyY, pickupColumn, pickupRow)) return true;
			if (verticalState.onGround && step > 1) return false;
		}
		return false;
	}

	private function getAutoJumpLaunchProgress(fromNodeKey:Int, toNodeKey:Int):Float
	{
		if (fromNodeKey < 0 || toNodeKey < 0) return 0.0;
		var fromColumn = getAutoNodeColumn(fromNodeKey);
		var toColumn = getAutoNodeColumn(toNodeKey);
		if (fromColumn == toColumn) return 0.0;
		var centerX = getHeroCenterX();
		var columnLeft = fromColumn * TILE_SIZE;
		var progress = toColumn > fromColumn
			? (centerX - columnLeft) / TILE_SIZE
			: ((columnLeft + TILE_SIZE) - centerX) / TILE_SIZE;
		return Math.max(0.0, Math.min(1.0, progress));
	}

	private function shouldForceAutoJumpStep(fromNodeKey:Int, toNodeKey:Int):Bool
	{
		if (fromNodeKey < 0 || toNodeKey < 0) return false;
		if (getAutoTransitionType(fromNodeKey, toNodeKey) != 2) return false;
		var span = Math.abs(getAutoNodeColumn(toNodeKey) - getAutoNodeColumn(fromNodeKey));
		var rise = maxInt(0, getAutoNodeRow(fromNodeKey) - getAutoNodeRow(toNodeKey));
		var threshold = 0.70 - span * 0.10 - rise * 0.06;
		if (rise > 0) threshold -= 0.04;
		threshold = Math.max(0.26, Math.min(0.68, threshold));
		return getAutoJumpLaunchProgress(fromNodeKey, toNodeKey) >= threshold;
	}

	private function maybeAutoJump(moveDirection:Int):Void
	{
		if (autoJumpCooldown > 0.0) return;
		if (!heroOnGround) return;

		var currentNodeKey = getCurrentAutoNodeKey();

		if (autoRoute.length > 0 && autoRoute[0].jump && currentNodeKey >= 0
			&& (canCommittedJumpReachNode(heroWorldX, heroY, autoRoute[0].key)
				|| shouldForceAutoJumpStep(currentNodeKey, autoRoute[0].key)))
		{
			startHeroJump(Math.abs(getAutoNodeColumn(autoRoute[0].key) - worldColumnForX(getHeroCenterX())) >= 2 ? 0.94 : 0.84);
			return;
		}

		if (autoTargetNeedsJump && autoTargetKey >= 0 && currentNodeKey >= 0 && currentNodeKey == autoTargetLaunchNode)
		{
			var pickupColumn = getPickupColumnFromKey(autoTargetKey);
			var pickupRow = getPickupRowFromKey(autoTargetKey);
			if (canCommittedJumpCollectPickup(heroWorldX, heroY, pickupColumn, pickupRow))
			{
				startHeroJump(Math.abs(pickupColumn - worldColumnForX(getHeroCenterX())) >= 2 ? 0.9 : 0.78);
				return;
			}
		}

		if (moveDirection == 0)
		{
			moveDirection = heroFacing;
		}
	}

	private function startHeroJump(volume:Float = 1.0):Void
	{
		if (!heroOnGround) return;
		heroVelocityY = HERO_JUMP_VELOCITY;
		heroOnGround = false;
		autoJumpCooldown = 0.28;
		playUiSound(jumpSound, volume);
	}

	private function updateCameraAndWorld():Void
	{
		var targetCamera = Math.max(0.0, getHeroCenterX() - CAMERA_LEAD);
		var desiredBase = Std.int(Math.floor(targetCamera / TILE_SIZE)) - 8;
		if (desiredBase < 0) desiredBase = 0;
		cameraWorldX = targetCamera;

		var needsRebuild = false;
		if (desiredBase != baseColumn)
		{
			baseColumn = desiredBase;
			needsRebuild = true;
		}
		if (syncBackdropTileAnchors())
		{
			needsRebuild = true;
		}
		if (needsRebuild)
		{
			rebuildVisibleWorld();
		}

		updateBackdropTileOffsets();
		tileMap.scrollX = targetCamera - baseColumn * TILE_SIZE;
		tileMap.scrollY = WORLD_VIEW_OFFSET_Y;
		hero.x = getHeroCenterX() - targetCamera;
		hero.y = getHeroFeetY() - WORLD_VIEW_OFFSET_Y;
	}

	private function updateBackdrop():Void
	{
		positionWrappedBackdropImages(backdropFarPanels, backdropFarPanelBaseX, 0.028, 0.0, 0.0);
		positionWrappedBackdropImages(backdropNearPanels, backdropNearPanelBaseX, 0.072, 0.0, 0.0);
		positionWrappedBackdropImages(ridgeFarPlates, ridgeFarBaseX, 0.12, 238.0, 220.0);
		positionWrappedBackdropImages(ridgeNearPlates, ridgeNearBaseX, 0.24, 286.0, 180.0);

		for (index in 0...backdropClouds.length)
		{
			var cloud = backdropClouds[index];
			if (cloud == null || cloud.texture == null) continue;
			var parallax = backdropCloudParallax[index];
			var cloudBase = backdropCloudBaseX[index];
			var span = cloud.texture.frameWidth * backdropCloudScale[index];
			var loopWidth = VIEW_WIDTH + span + 260.0 + index * 46.0;
			var wrapped = (cloudBase - cameraWorldX * parallax) % loopWidth;
			if (wrapped < -span - 18.0) wrapped += loopWidth;
			cloud.x = wrapped;
			cloud.y = backdropCloudBaseY[index] + Math.sin(time * (0.18 + index * 0.035) + backdropCloudPhase[index]) * (4.0 + index);
		}
	}

	private function updateCritters(dt:Float):Void
	{
		for (critter in critters)
		{
			switch (critter.kind)
			{
				case CRITTER_SNAIL:
					critter.velocityY += SNAIL_GRAVITY * dt;
					var nextX = critter.worldX + critter.velocityX * dt;
					var nextY = critter.worldY + critter.velocityY * dt;
					var direction = critter.velocityX >= 0.0 ? 1.0 : -1.0;
					var frontProbeX = nextX + (direction > 0.0 ? SNAIL_BODY_WIDTH + 4.0 : -4.0);
					var frontBlocked = isSolidWorld(frontProbeX, critter.worldY + 10.0) || isSolidWorld(frontProbeX, critter.worldY + SNAIL_BODY_HEIGHT * 0.58);
					var supportAhead = getGroundTopAt(nextX + (direction > 0.0 ? SNAIL_BODY_WIDTH + 10.0 : -10.0));
					var sameSurface = Math.abs(supportAhead - getGroundTopAt(nextX + SNAIL_BODY_WIDTH * 0.5)) <= TILE_SIZE * 0.55;
					if (nextX <= critter.patrolMinX || nextX >= critter.patrolMaxX || frontBlocked || !sameSurface)
					{
						critter.velocityX = -critter.velocityX;
						nextX = critter.worldX + critter.velocityX * dt;
					}

					var groundTop = getGroundTopAt(nextX + SNAIL_BODY_WIDTH * 0.5);
					if (nextY + SNAIL_BODY_HEIGHT >= groundTop)
					{
						nextY = groundTop - SNAIL_BODY_HEIGHT;
						critter.velocityY = 0.0;
					}

					critter.worldX = nextX;
					critter.worldY = nextY;

					var snailFrame = snailFrames[Std.int((time * 5.2 + critter.phase * 7.0)) % snailFrames.length];
					setFootAnchoredTexture(critter.image, snailFrame, critter.worldX + SNAIL_BODY_WIDTH * 0.5 - cameraWorldX, critter.worldY + SNAIL_BODY_HEIGHT - WORLD_VIEW_OFFSET_Y);
					critter.image.scaleX = critter.velocityX >= 0.0 ? -1.0 : 1.0;
					critter.image.scaleY = 1.0;
				default:
					var flyFrame = flyFrames[Std.int((time * 8.0 + critter.phase * 11.0)) % flyFrames.length];
					critter.worldX += critter.velocityX * dt;
					if (critter.worldX <= critter.patrolMinX || critter.worldX >= critter.patrolMaxX)
					{
						critter.velocityX = -critter.velocityX;
					}
					setCenteredTexture(critter.image, flyFrame, critter.worldX - cameraWorldX, critter.worldY + Math.sin(time * 2.8 + critter.phase) * 10.0 - WORLD_VIEW_OFFSET_Y);
					critter.image.scaleX = critter.velocityX >= 0.0 ? 1.0 : -1.0;
					critter.image.scaleY = 1.0;
			}
		}
	}

	private function rebuildVisibleWorld():Void
	{
		clearVisibleLayers();
		backdropCloudLayer.beginEdit();
		backdropFarLayer.beginEdit();
		backdropMidLayer.beginEdit();
		groundLayer.beginEdit();
		waterLayer.beginEdit();
		pickupLayer.beginEdit();
		decoFrontLayer.beginEdit();

		for (localColumn in -BACKDROP_MARGIN_COLUMNS...BUFFER_COLUMNS + BACKDROP_MARGIN_COLUMNS)
		{
			populateBackdropCloudColumn(localColumn, backdropCloudBaseColumn + localColumn);
			populateBackdropFarColumn(localColumn, backdropFarBaseColumn + localColumn);
			populateBackdropMidColumn(localColumn, backdropMidBaseColumn + localColumn);
		}

		for (localColumn in 0...BUFFER_COLUMNS)
		{
			populateGameplayColumn(localColumn, baseColumn + localColumn);
		}

		decoFrontLayer.endEdit();
		pickupLayer.endEdit();
		waterLayer.endEdit();
		groundLayer.endEdit();
		backdropMidLayer.endEdit();
		backdropFarLayer.endEdit();
		backdropCloudLayer.endEdit();
		updateBackdropTileOffsets();
	}

	private function clearVisibleLayers():Void
	{
		backdropCloudLayer.clearRect(-BACKDROP_MARGIN_COLUMNS, 0, BUFFER_COLUMNS + BACKDROP_MARGIN_COLUMNS * 2, WORLD_ROWS);
		backdropFarLayer.clearRect(-BACKDROP_MARGIN_COLUMNS, 0, BUFFER_COLUMNS + BACKDROP_MARGIN_COLUMNS * 2, WORLD_ROWS);
		backdropMidLayer.clearRect(-BACKDROP_MARGIN_COLUMNS, 0, BUFFER_COLUMNS + BACKDROP_MARGIN_COLUMNS * 2, WORLD_ROWS);
		groundLayer.clearRect(0, 0, BUFFER_COLUMNS, WORLD_ROWS);
		waterLayer.clearRect(0, 0, BUFFER_COLUMNS, WORLD_ROWS);
		pickupLayer.clearRect(0, 0, BUFFER_COLUMNS, WORLD_ROWS);
		decoFrontLayer.clearRect(0, 0, BUFFER_COLUMNS, WORLD_ROWS);
	}

	private function populateBackdropCloudColumn(localColumn:Int, absColumn:Int):Void
	{
	}

	private function populateBackdropFarColumn(localColumn:Int, absColumn:Int):Void
	{
		var cycle = positiveModulo(absColumn + 3, 24);
		if (cycle == 3 || cycle == 15)
		{
			backdropFarLayer.setTile(localColumn, 5, TILE_CASTLE_HILL_LEFT, TileFlags.NONE, 0xD5E8C6, 1.0);
		}
		else if (cycle == 4 || cycle == 16)
		{
			backdropFarLayer.setTile(localColumn, 4, TILE_CASTLE_LEFT, TileFlags.NONE, 0xD8E7C8, 1.0);
		}
		else if (cycle == 5 || cycle == 17)
		{
			backdropFarLayer.setTile(localColumn, 4, TILE_CASTLE_MID, TileFlags.NONE, 0xD8E7C8, 1.0);
		}
		else if (cycle == 6 || cycle == 18)
		{
			backdropFarLayer.setTile(localColumn, 4, TILE_CASTLE_RIGHT, TileFlags.NONE, 0xD8E7C8, 1.0);
		}
		else if (cycle == 7 || cycle == 19)
		{
			backdropFarLayer.setTile(localColumn, 5, TILE_CASTLE_HILL_RIGHT, TileFlags.NONE, 0xD5E8C6, 1.0);
		}
	}

	private function populateBackdropMidColumn(localColumn:Int, absColumn:Int):Void
	{
		var cycle = positiveModulo(absColumn + 9, 18);
		if (cycle == 4 || cycle == 12)
		{
			backdropMidLayer.setTile(localColumn, 6, TILE_CASTLE_HILL_LEFT, TileFlags.NONE, 0x9ACA78, 1.0);
		}
		else if (cycle == 5 || cycle == 13)
		{
			backdropMidLayer.setTile(localColumn, 5, TILE_CASTLE_LEFT, TileFlags.NONE, 0x8CBF6C, 1.0);
		}
		else if (cycle == 6 || cycle == 14)
		{
			backdropMidLayer.setTile(localColumn, 5, TILE_CASTLE_MID, TileFlags.NONE, 0x8CBF6C, 1.0);
		}
		else if (cycle == 7 || cycle == 15)
		{
			backdropMidLayer.setTile(localColumn, 5, TILE_CASTLE_RIGHT, TileFlags.NONE, 0x8CBF6C, 1.0);
		}
		else if (cycle == 8 || cycle == 16)
		{
			backdropMidLayer.setTile(localColumn, 6, TILE_CASTLE_HILL_RIGHT, TileFlags.NONE, 0x9ACA78, 1.0);
		}
	}

	private function populateGameplayColumn(localColumn:Int, absColumn:Int):Void
	{
		var surfaceRow = getSurfaceRow(absColumn);
		var leftSurface = getSurfaceRow(absColumn - 1);
		var rightSurface = getSurfaceRow(absColumn + 1);
		var capTile = if (leftSurface > surfaceRow) TILE_GRASS_LEFT else if (rightSurface > surfaceRow) TILE_GRASS_RIGHT else TILE_GRASS_MID;
		groundLayer.setTile(localColumn, surfaceRow, capTile);
		for (row in surfaceRow + 1...WORLD_ROWS)
		{
			groundLayer.setTile(localColumn, row, TILE_DIRT, TileFlags.NONE, row == surfaceRow + 1 ? 0xFFFFFF : 0xE9F4EA, 1.0);
		}

		if (isPondColumn(absColumn))
		{
			waterLayer.setTile(localColumn, surfaceRow, TILE_WATER_TOP_A, TileFlags.NONE, 0xFFFFFF, 0.94);
			waterLayer.setAnimationOverride(localColumn, surfaceRow, TILE_WATER_TOP_A, seed01(absColumn) * 1.8, 1.0);
			for (row in surfaceRow + 1...clampInt(surfaceRow + 3, surfaceRow + 1, WORLD_ROWS))
			{
				waterLayer.setTile(localColumn, row, TILE_WATER_BODY, TileFlags.NONE, 0x9FE8FF, row == surfaceRow + 1 ? 0.82 : 0.58);
			}
			if (positiveModulo(absColumn, 4) == 1 && surfaceRow > 1)
			{
				decoFrontLayer.setTile(localColumn, surfaceRow - 1, TILE_BRIDGE, TileFlags.NONE, 0xFFF6E6, 0.92);
			}
		}

		var platformRow = getPlatformRow(absColumn);
		if (platformRow >= 0)
		{
			var phase = getPlatformSegmentPhase(absColumn);
			var platformTile = phase == 0 ? TILE_GRASS_HALF_LEFT : (phase >= 4 ? TILE_GRASS_HALF_RIGHT : TILE_GRASS_HALF_MID);
			groundLayer.setTile(localColumn, platformRow, platformTile);
			if (phase == 2 && absColumn % 12 == 8)
			{
				decoFrontLayer.setTile(localColumn, platformRow - 1, TILE_BOX_COIN_A, TileFlags.NONE, 0xFFFFFF, 1.0);
			}
		}

		var pickupRow = getPickupRow(absColumn, surfaceRow, platformRow);
		if (pickupRow >= 0)
		{
			var pickupTile = positiveModulo(absColumn, 4) < 2 ? TILE_GEM_BLUE : TILE_GEM_YELLOW;
			pickupLayer.setTile(localColumn, pickupRow, pickupTile, positiveModulo(absColumn, 4) < 2 ? TileFlags.NONE : TileFlags.FLIP_X, 0xFFFFFF, 1.0);
		}

		var flatGround = !isPondColumn(absColumn) && platformRow < 0 && leftSurface == surfaceRow && rightSurface == surfaceRow;
		var scenicGround = flatGround && pickupRow < 0;

		if (scenicGround && absColumn % 29 == 18 && surfaceRow > 1)
		{
			groundLayer.setTile(localColumn, surfaceRow - 1, TILE_DIRT, TileFlags.NONE, 0xFFFFFF, 1.0);
			decoFrontLayer.setTile(localColumn, surfaceRow - 1, TILE_TORCH, TileFlags.NONE, 0xFFFFFF, 0.96);
		}
		if (scenicGround && absColumn % 23 == 4 && surfaceRow > 1)
		{
			decoFrontLayer.setTile(localColumn, surfaceRow - 1, TILE_BUSH, TileFlags.NONE, 0xFFFFFF, 0.94);
		}
		if (scenicGround && absColumn % 31 == 11 && surfaceRow > 3)
		{
			decoFrontLayer.setTile(localColumn, surfaceRow - 1, TILE_MUSHROOM, TileFlags.NONE, 0xFFFFFF, 0.96);
		}
	}

	private function refreshPickupHud():Void
	{
		if (pickupCountField == null) return;
		pickupCountField.text = StringTools.lpad(Std.string(pickupCount), "0", 3);
	}

	private function checkPickupCollection():Void
	{
		var left = heroWorldX + 2.0;
		var right = heroWorldX + HERO_BODY_WIDTH - 2.0;
		var top = heroY + 4.0;
		var bottom = heroY + HERO_BODY_HEIGHT - 6.0;
		var startColumn = worldColumnForX(left) - 1;
		var endColumn = worldColumnForX(right) + 1;

		for (absColumn in startColumn...endColumn + 1)
		{
			var surfaceRow = getSurfaceRow(absColumn);
			var platformRow = getPlatformRow(absColumn);
			var pickupRow = getPickupRow(absColumn, surfaceRow, platformRow);
			if (pickupRow < 0) continue;

			var pickupKey = makePickupKey(absColumn, pickupRow);
			if (collectedPickups.exists(pickupKey)) continue;

			var pickupX = absColumn * TILE_SIZE;
			var pickupY = pickupRow * TILE_SIZE;
			if (right >= pickupX + 8.0 && left <= pickupX + TILE_SIZE - 8.0 && bottom >= pickupY + 8.0 && top <= pickupY + TILE_SIZE - 8.0)
			{
				collectedPickups.set(pickupKey, true);
				pickupCount++;
				var localColumn = absColumn - baseColumn;
				if (localColumn >= 0 && localColumn < BUFFER_COLUMNS)
				{
					pickupLayer.clearRect(localColumn, pickupRow, 1, 1);
				}
				playUiSound(collectSound, 0.62);
			}
		}
	}

	private function syncCritters(force:Bool = false):Void
	{
		if (force)
		{
			for (critter in critters)
			{
				if (critter.image.parent == critterLayer)
				{
					critterLayer.removeChild(critter.image, true);
				}
			}
			critters = [];
			critterLookup = new IntMap();
		}

		var activeKeys:IntMap<Bool> = new IntMap();
		for (absColumn in baseColumn...baseColumn + BUFFER_COLUMNS + 2)
		{
			if (shouldSpawnSnail(absColumn))
			{
				var snailKey = makeCritterKey(absColumn, CRITTER_SNAIL);
				activeKeys.set(snailKey, true);
				if (!critterLookup.exists(snailKey))
				{
					spawnSnail(absColumn, snailKey);
				}
			}
			if (shouldSpawnFly(absColumn))
			{
				var flyKey = makeCritterKey(absColumn, CRITTER_FLY);
				activeKeys.set(flyKey, true);
				if (!critterLookup.exists(flyKey))
				{
					spawnFly(absColumn, flyKey);
				}
			}
		}

		var kept:Array<MegaCritter> = [];
		for (critter in critters)
		{
			var key = makeCritterKey(critter.spawnColumn, critter.kind);
			if (activeKeys.exists(key))
			{
				kept.push(critter);
			}
			else
			{
				critterLookup.remove(key);
				if (critter.image.parent == critterLayer)
				{
					critterLayer.removeChild(critter.image, true);
				}
			}
		}
		critters = kept;
	}

	private function spawnSnail(absColumn:Int, key:Int):Void
	{
		var snail = new Image(snailFrames[0]);
		snail.textureSmoothing = TextureSmoothing.BILINEAR;
		var bodyCenterX = absColumn * TILE_SIZE + TILE_SIZE * 0.5;
		var spawnX = bodyCenterX - SNAIL_BODY_WIDTH * 0.5;
		var spawnY = getGroundTopAt(bodyCenterX) - SNAIL_BODY_HEIGHT;
		var direction = seed01(absColumn + 17) < 0.5 ? -1.0 : 1.0;
		var critter:MegaCritter = {
			image: snail,
			anchorY: snailFrames[0].height - SNAIL_BODY_HEIGHT,
			kind: CRITTER_SNAIL,
			phase: seed01(absColumn) * 6.28318,
			patrolMaxX: spawnX + TILE_SIZE * 2.1,
			patrolMinX: spawnX - TILE_SIZE * 2.1,
			spawnColumn: absColumn,
			velocityX: direction * SNAIL_SPEED,
			velocityY: 0.0,
			worldX: spawnX,
			worldY: spawnY,
		};
		snail.blendMode = BlendMode.NORMAL;
		snail.alpha = 0.98;
		critterLayer.addChild(snail);
		critters.push(critter);
		critterLookup.set(key, critter);
	}

	private function spawnFly(absColumn:Int, key:Int):Void
	{
		var fly = new Image(flyFrames[0]);
		fly.textureSmoothing = TextureSmoothing.BILINEAR;
		fly.blendMode = BlendMode.NORMAL;
		fly.alpha = 0.94;
		var centerX = absColumn * TILE_SIZE + TILE_SIZE * 0.5;
		var critter:MegaCritter = {
			image: fly,
			anchorY: flyFrames[0].height * 0.5,
			kind: CRITTER_FLY,
			phase: seed01(absColumn + 41) * 6.28318,
			patrolMaxX: centerX + TILE_SIZE * 1.6,
			patrolMinX: centerX - TILE_SIZE * 1.6,
			spawnColumn: absColumn,
			velocityX: seed01(absColumn + 103) < 0.5 ? -32.0 : 32.0,
			velocityY: 0.0,
			worldX: centerX,
			worldY: 234.0 + seed01(absColumn + 99) * 30.0,
		};
		critterLayer.addChild(fly);
		critters.push(critter);
		critterLookup.set(key, critter);
	}

	private function getSurfaceRow(absColumn:Int):Int
	{
		var wave = Math.sin(absColumn * 0.14) * 0.6 + Math.sin(absColumn * 0.037 + 0.8) * 0.45;
		var row = 5 + Std.int(Math.round(wave * 0.55));
		return clampInt(row, 5, 6);
	}

	private function getPlatformRow(absColumn:Int):Int
	{
		var phase = getPlatformSegmentPhase(absColumn);
		if (phase < 0) return -1;
		var anchorColumn = getPlatformAnchorColumn(absColumn);
		var anchorSurface = getSurfaceRow(anchorColumn);
		var heightOffset = positiveModulo(anchorColumn, 4) < 2 ? 2 : 3;
		return clampInt(anchorSurface - heightOffset, 2, 5);
	}

	private function isPondColumn(absColumn:Int):Bool
	{
		if (absColumn < 10) return false;
		var cycle = positiveModulo(absColumn, 27);
		return cycle >= 11 && cycle <= 13;
	}

	private inline function columnHasGround(absColumn:Int):Bool
	{
		return true;
	}

	private inline function getTopSolidRowAtColumn(absColumn:Int):Int
	{
		var topRow = getSurfaceRow(absColumn);
		var platformRow = getPlatformRow(absColumn);
		if (platformRow >= 0 && platformRow < topRow)
		{
			topRow = platformRow;
		}
		return topRow;
	}

	private inline function getPlatformSegmentPhase(absColumn:Int):Int
	{
		if (isPondColumn(absColumn)) return -1;
		var segment = positiveModulo(absColumn + 3, 26);
		if (segment >= 6 && segment <= 10) return segment - 6;
		if (segment >= 17 && segment <= 21) return segment - 17;
		return -1;
	}

	private inline function getPlatformAnchorColumn(absColumn:Int):Int
	{
		var segment = positiveModulo(absColumn + 3, 26);
		if (segment >= 6 && segment <= 10) return absColumn - (segment - 8);
		if (segment >= 17 && segment <= 21) return absColumn - (segment - 19);
		return absColumn;
	}

	private function getPickupRow(absColumn:Int, surfaceRow:Int, platformRow:Int):Int
	{
		if (platformRow >= 0)
		{
			var phase = getPlatformSegmentPhase(absColumn);
			if (phase >= 1 && phase <= 3)
			{
				var row = platformRow - (phase == 2 ? 2 : 1);
				var key = makePickupKey(absColumn, row);
				return collectedPickups.exists(key) ? -1 : row;
			}
		}

		if (!isPondColumn(absColumn))
		{
			var cycle = positiveModulo(absColumn + 4, 18);
			if (cycle == 6 || cycle == 7)
			{
				var groundRow = surfaceRow - 1;
				var groundKey = makePickupKey(absColumn, groundRow);
				return collectedPickups.exists(groundKey) ? -1 : groundRow;
			}
		}

		return -1;
	}

	private inline function hasPickupAtWorldCell(absColumn:Int, row:Int):Bool
	{
		if (row < 0 || row >= WORLD_ROWS) return false;
		return getPickupRow(absColumn, getSurfaceRow(absColumn), getPlatformRow(absColumn)) == row;
	}

	private function getPickupKeyAtColumn(absColumn:Int):Int
	{
		var pickupRow = getPickupRow(absColumn, getSurfaceRow(absColumn), getPlatformRow(absColumn));
		return pickupRow >= 0 ? makePickupKey(absColumn, pickupRow) : -1;
	}

	private function getSolidObstacleRow(absColumn:Int):Int
	{
		return -1;
	}

	private inline function isSolidCell(absColumn:Int, row:Int):Bool
	{
		if (row < 0 || row >= WORLD_ROWS) return false;
		if (row >= getSurfaceRow(absColumn)) return true;
		if (getPlatformRow(absColumn) == row) return true;
		return false;
	}

	private inline function hasStandingClearance(absColumn:Int, topRow:Int):Bool
	{
		return topRow > 0 && !isSolidCell(absColumn, topRow - 1);
	}

	private inline function hasJumpClearance(absColumn:Int, topRow:Int):Bool
	{
		return hasStandingClearance(absColumn, topRow) && !isSolidCell(absColumn, topRow - 2);
	}

	private inline function shouldSpawnSnail(absColumn:Int):Bool
	{
		return absColumn > 10 && !isPondColumn(absColumn) && getPlatformRow(absColumn) < 0 && positiveModulo(absColumn + 2, 16) == 5;
	}

	private inline function shouldSpawnFly(absColumn:Int):Bool
	{
		return absColumn > 12 && positiveModulo(absColumn + 5, 22) == 11;
	}

	private inline function makePickupKey(absColumn:Int, row:Int):Int
	{
		return absColumn * WORLD_ROWS + row;
	}

	private function hasPickupKey(key:Int):Bool
	{
		if (key < 0) return false;
		var row = positiveModulo(key, WORLD_ROWS);
		var absColumn = Std.int((key - row) / WORLD_ROWS);
		return hasPickupAtWorldCell(absColumn, row);
	}

	private inline function getPickupColumnFromKey(key:Int):Int
	{
		var row = positiveModulo(key, WORLD_ROWS);
		return Std.int((key - row) / WORLD_ROWS);
	}

	private inline function getPickupRowFromKey(key:Int):Int
	{
		return positiveModulo(key, WORLD_ROWS);
	}

	private inline function makeAutoNodeKey(absColumn:Int, row:Int):Int
	{
		return absColumn * WORLD_ROWS + row;
	}

	private inline function getAutoNodeColumn(key:Int):Int
	{
		var row = positiveModulo(key, WORLD_ROWS);
		return Std.int((key - row) / WORLD_ROWS);
	}

	private inline function getAutoNodeRow(key:Int):Int
	{
		return positiveModulo(key, WORLD_ROWS);
	}

	private inline function getAutoNodeCenterX(key:Int):Float
	{
		return getAutoNodeColumn(key) * TILE_SIZE + TILE_SIZE * 0.5;
	}

	private inline function getAutoNodeBodyX(key:Int):Float
	{
		return getAutoNodeCenterX(key) - HERO_BODY_WIDTH * 0.5;
	}

	private inline function getAutoNodeBodyY(key:Int):Float
	{
		return getAutoNodeRow(key) * TILE_SIZE - HERO_BODY_HEIGHT;
	}

	private function getAutoSupportRows(absColumn:Int):Array<Int>
	{
		var rows:Array<Int> = [];
		var platformRow = getPlatformRow(absColumn);
		if (platformRow >= 0 && hasStandingClearance(absColumn, platformRow))
		{
			rows.push(platformRow);
		}
		var surfaceRow = getSurfaceRow(absColumn);
		if (surfaceRow >= 0 && surfaceRow != platformRow && hasStandingClearance(absColumn, surfaceRow))
		{
			rows.push(surfaceRow);
		}
		return rows;
	}

	private inline function isAutoSupportRow(absColumn:Int, row:Int):Bool
	{
		if (row < 0) return false;
		if (row == getPlatformRow(absColumn) && hasStandingClearance(absColumn, row)) return true;
		return row == getSurfaceRow(absColumn) && hasStandingClearance(absColumn, row);
	}

	private function getAutoNodeKeyAtBody(bodyX:Float, bodyY:Float):Int
	{
		var centerX = bodyX + HERO_BODY_WIDTH * 0.5;
		var absColumn = worldColumnForX(centerX);
		var row = worldRowForY(bodyY + HERO_BODY_HEIGHT + 1.0);
		if (row < 0 || row >= WORLD_ROWS) return -1;
		if (!isAutoSupportRow(absColumn, row)) return -1;
		var snappedY = row * TILE_SIZE - HERO_BODY_HEIGHT;
		return Math.abs(bodyY - snappedY) <= 1.25 ? makeAutoNodeKey(absColumn, row) : -1;
	}

	private inline function getCurrentAutoNodeKey():Int
	{
		return heroOnGround ? getAutoNodeKeyAtBody(heroWorldX, heroY) : -1;
	}

	private function getDirectionTowardColumn(startX:Float, targetColumn:Int):Int
	{
		var currentColumn = worldColumnForX(startX + HERO_BODY_WIDTH * 0.5);
		if (targetColumn < currentColumn) return -1;
		if (targetColumn > currentColumn) return 1;
		return 0;
	}

	private function doesBodyOverlapPickup(bodyX:Float, bodyY:Float, pickupColumn:Int, pickupRow:Int):Bool
	{
		var left = bodyX + 2.0;
		var right = bodyX + HERO_BODY_WIDTH - 2.0;
		var top = bodyY + 4.0;
		var bottom = bodyY + HERO_BODY_HEIGHT - 6.0;
		var pickupX = pickupColumn * TILE_SIZE;
		var pickupY = pickupRow * TILE_SIZE;
		return right >= pickupX + 8.0 && left <= pickupX + TILE_SIZE - 8.0 && bottom >= pickupY + 8.0 && top <= pickupY + TILE_SIZE - 8.0;
	}

	private function ignoreAutoTarget(duration:Float):Void
	{
		if (autoTargetKey >= 0)
		{
			autoIgnoredPickupUntil.set(autoTargetKey, time + duration);
		}
		autoBlockedTime = 0.0;
		autoTargetKey = -1;
		autoTargetLaunchNode = -1;
		autoTargetNeedsJump = false;
		autoTargetStallTime = 0.0;
		autoRoute = [];
		autoPlannedNextColumn = -1;
	}

	private inline function clearAutoPlan():Void
	{
		autoBlockedTime = 0.0;
		autoPlannedNextColumn = -1;
		autoRecoveryDirection = 0;
		autoRecoveryTimer = 0.0;
		autoRoute = [];
		autoTargetKey = -1;
		autoTargetLaunchNode = -1;
		autoTargetNeedsJump = false;
		autoTargetStallTime = 0.0;
	}

	private inline function makeCritterKey(absColumn:Int, kind:Int):Int
	{
		return absColumn * 8 + kind;
	}

	private function isSolidWorld(worldX:Float, worldY:Float):Bool
	{
		var absColumn = worldColumnForX(worldX);
		var row = worldRowForY(worldY);
		if (row < 0 || row >= WORLD_ROWS) return false;
		return isSolidCell(absColumn, row);
	}

	private function getGroundTopAt(worldX:Float):Float
	{
		return getTopSolidRowAtColumn(worldColumnForX(worldX)) * TILE_SIZE;
	}

	private function resolveHeroBodyHorizontalX(bodyX:Float, bodyY:Float, deltaX:Float):Float
	{
		if (deltaX == 0.0) return bodyX;

		var nextX = Math.max(0.0, bodyX + deltaX);
		if (deltaX > 0.0)
		{
			var sampleX = nextX + HERO_BODY_WIDTH - HERO_COLLISION_INSET_X;
			if (isSolidWorld(sampleX, bodyY + HERO_COLLISION_HEAD_Y)
				|| isSolidWorld(sampleX, bodyY + HERO_COLLISION_MID_Y)
				|| isSolidWorld(sampleX, bodyY + HERO_COLLISION_FOOT_Y))
			{
				var hitColumn = worldColumnForX(sampleX);
				return hitColumn * TILE_SIZE - (HERO_BODY_WIDTH - HERO_COLLISION_INSET_X) - 0.01;
			}
		}
		else
		{
			var sampleX = nextX + HERO_COLLISION_INSET_X;
			if (isSolidWorld(sampleX, bodyY + HERO_COLLISION_HEAD_Y)
				|| isSolidWorld(sampleX, bodyY + HERO_COLLISION_MID_Y)
				|| isSolidWorld(sampleX, bodyY + HERO_COLLISION_FOOT_Y))
			{
				var hitColumn = worldColumnForX(sampleX);
				return (hitColumn + 1) * TILE_SIZE - HERO_COLLISION_INSET_X + 0.01;
			}
		}

		return nextX;
	}

	private function resolveHeroBodyVerticalState(bodyX:Float, previousY:Float, velocityY:Float, dt:Float):BodyVerticalState
	{
		var nextVelocityY = velocityY + HERO_GRAVITY * dt;
		var nextY = previousY + nextVelocityY * dt;
		if (nextVelocityY >= 0.0)
		{
			var landingY = resolveHeroLandingYForBody(bodyX, previousY, nextY);
			if (landingY != null)
			{
				return {
					onGround: true,
					velocityY: 0.0,
					y: landingY
				};
			}
		}
		else
		{
			var ceilingY = resolveHeroCeilingYForBody(bodyX, previousY, nextY);
			if (ceilingY != null)
			{
				return {
					onGround: false,
					velocityY: 40.0,
					y: ceilingY
				};
			}
		}

		return {
			onGround: false,
			velocityY: nextVelocityY,
			y: nextY
		};
	}

	private function moveHeroHorizontally(deltaX:Float):Void
	{
		heroWorldX = resolveHeroBodyHorizontalX(heroWorldX, heroY, deltaX);
	}

	private function moveHeroVertically(dt:Float):Void
	{
		var verticalState = resolveHeroBodyVerticalState(heroWorldX, heroY, heroVelocityY, dt);
		heroY = verticalState.y;
		heroVelocityY = verticalState.velocityY;
		heroOnGround = verticalState.onGround;
	}

	private function resolveHeroLandingY(previousY:Float, nextY:Float):Null<Float>
	{
		return resolveHeroLandingYForBody(heroWorldX, previousY, nextY);
	}

	private function resolveHeroLandingYForBody(bodyX:Float, previousY:Float, nextY:Float):Null<Float>
	{
		var footStart = previousY + HERO_BODY_HEIGHT;
		var footEnd = nextY + HERO_BODY_HEIGHT;
		var best:Null<Float> = null;
		for (sampleX in [bodyX + HERO_COLLISION_INSET_X, bodyX + HERO_BODY_WIDTH * 0.5, bodyX + HERO_BODY_WIDTH - HERO_COLLISION_INSET_X])
		{
			var column = worldColumnForX(sampleX);
			var startRow = clampInt(worldRowForY(footStart), 0, WORLD_ROWS - 1);
			var endRow = clampInt(worldRowForY(footEnd), 0, WORLD_ROWS - 1);
			for (row in startRow...(endRow + 1))
			{
				if (!isSolidCell(column, row)) continue;
				var tileTop = row * TILE_SIZE;
				if (footStart <= tileTop + 1.0 && footEnd >= tileTop)
				{
					var candidate = tileTop - HERO_BODY_HEIGHT;
					if (best == null || candidate < best)
					{
						best = candidate;
					}
				}
			}
		}
		return best;
	}

	private function resolveHeroCeilingY(previousY:Float, nextY:Float):Null<Float>
	{
		return resolveHeroCeilingYForBody(heroWorldX, previousY, nextY);
	}

	private function resolveHeroCeilingYForBody(bodyX:Float, previousY:Float, nextY:Float):Null<Float>
	{
		var headInset = 4.0;
		var headStart = previousY + headInset;
		var headEnd = nextY + headInset;
		var best:Null<Float> = null;
		for (sampleX in [bodyX + HERO_COLLISION_INSET_X, bodyX + HERO_BODY_WIDTH * 0.5, bodyX + HERO_BODY_WIDTH - HERO_COLLISION_INSET_X])
		{
			var column = worldColumnForX(sampleX);
			var startRow = clampInt(worldRowForY(headEnd), 0, WORLD_ROWS - 1);
			var endRow = clampInt(worldRowForY(headStart), 0, WORLD_ROWS - 1);
			for (row in startRow...(endRow + 1))
			{
				if (!isSolidCell(column, row)) continue;
				var tileBottom = (row + 1) * TILE_SIZE;
				if (headStart >= tileBottom - 1.0 && headEnd <= tileBottom)
				{
					var candidate = tileBottom - headInset + 0.01;
					if (best == null || candidate > best)
					{
						best = candidate;
					}
				}
			}
		}
		return best;
	}

	private function syncBackdropTileAnchors(force:Bool = false):Bool
	{
		if (backdropCloudLayer == null || backdropFarLayer == null || backdropMidLayer == null) return false;

		var changed = false;
		var desiredCloudBase = Std.int(Math.floor((cameraWorldX * backdropCloudLayer.parallaxX) / TILE_SIZE)) - BACKDROP_LEAD_COLUMNS;
		var desiredFarBase = Std.int(Math.floor((cameraWorldX * backdropFarLayer.parallaxX) / TILE_SIZE)) - BACKDROP_LEAD_COLUMNS;
		var desiredMidBase = Std.int(Math.floor((cameraWorldX * backdropMidLayer.parallaxX) / TILE_SIZE)) - BACKDROP_LEAD_COLUMNS;
		if (force || desiredCloudBase != backdropCloudBaseColumn)
		{
			backdropCloudBaseColumn = desiredCloudBase;
			changed = true;
		}
		if (force || desiredFarBase != backdropFarBaseColumn)
		{
			backdropFarBaseColumn = desiredFarBase;
			changed = true;
		}
		if (force || desiredMidBase != backdropMidBaseColumn)
		{
			backdropMidBaseColumn = desiredMidBase;
			changed = true;
		}
		return changed;
	}

	private function updateBackdropTileOffsets():Void
	{
		if (backdropCloudLayer == null || backdropFarLayer == null || backdropMidLayer == null) return;
		var baseWorldX = baseColumn * TILE_SIZE;
		backdropCloudLayer.offsetX = backdropCloudBaseColumn * TILE_SIZE - baseWorldX * backdropCloudLayer.parallaxX;
		backdropFarLayer.offsetX = backdropFarBaseColumn * TILE_SIZE - baseWorldX * backdropFarLayer.parallaxX;
		backdropMidLayer.offsetX = backdropMidBaseColumn * TILE_SIZE - baseWorldX * backdropMidLayer.parallaxX;
	}

	private inline function getHeroCenterX():Float
	{
		return heroWorldX + HERO_BODY_WIDTH * 0.5;
	}

	private inline function getHeroFeetY():Float
	{
		return heroY + HERO_BODY_HEIGHT;
	}

	private inline function setFootAnchoredTexture(image:Image, texture:Texture, footX:Float, footY:Float):Void
	{
		if (image == null || texture == null) return;
		image.texture = texture;
		image.pivotX = texture.frameWidth * 0.5;
		image.pivotY = texture.frameHeight;
		image.x = footX;
		image.y = footY;
	}

	private inline function setCenteredTexture(image:Image, texture:Texture, centerX:Float, centerY:Float):Void
	{
		if (image == null || texture == null) return;
		image.texture = texture;
		image.pivotX = texture.frameWidth * 0.5;
		image.pivotY = texture.frameHeight * 0.5;
		image.x = centerX;
		image.y = centerY;
	}

	private function positionWrappedBackdropImages(images:Array<Image>, basePositions:Array<Float>, parallax:Float, baseY:Float, loopPadding:Float, bobAmount:Float = 0.0,
		bobSpeed:Float = 0.0, bobPhaseStride:Float = 0.0):Void
	{
		for (index in 0...images.length)
		{
			var image = images[index];
			if (image == null || image.texture == null) continue;
			var baseX = index < basePositions.length ? basePositions[index] : index * VIEW_WIDTH;
			var span = image.width * Math.abs(image.scaleX);
			if (span <= 0.0) span = image.texture.frameWidth * Math.abs(image.scaleX);
			if (span <= 0.0) continue;
			var loopWidth = VIEW_WIDTH + span + loopPadding;
			var wrapped = (baseX - cameraWorldX * parallax) % loopWidth;
			if (wrapped < -span - 18.0) wrapped += loopWidth;
			image.x = wrapped;
			image.y = baseY + (bobAmount != 0.0 ? Math.sin(time * bobSpeed + index * bobPhaseStride) * bobAmount : 0.0);
		}
	}

	private inline function playUiSound(sound:ISound, volume:Float = 1.0):Void
	{
		if (sound != null) sound.play(0.0, 0, new SoundTransform(volume));
	}

	private inline function worldColumnForX(worldX:Float):Int
	{
		return Std.int(Math.floor(worldX / TILE_SIZE));
	}

	private inline function worldRowForY(worldY:Float):Int
	{
		return Std.int(Math.floor(worldY / TILE_SIZE));
	}

	private function onKeyDown(event:Event):Void
	{
		var keyboardEvent:KeyboardEvent = cast event;
		keyStates.set(keyboardEvent.keyCode, true);

		if ((keyboardEvent.keyCode == KeyCode.SPACE || keyboardEvent.keyCode == KeyCode.W || keyboardEvent.keyCode == KeyCode.UP) && heroOnGround)
		{
			if (autoRunCheck != null)
			{
				autoRunCheck.selected = false;
			}
			startHeroJump(1.0);
			keyboardEvent.stopPropagation();
		}
	}

	private function onKeyUp(event:Event):Void
	{
		var keyboardEvent:KeyboardEvent = cast event;
		keyStates.remove(keyboardEvent.keyCode);
	}

	private inline function isKeyDown(code:Int):Bool
	{
		return keyStates.exists(code);
	}

	private static inline function clampInt(value:Int, minValue:Int, maxValue:Int):Int
	{
		return value < minValue ? minValue : (value > maxValue ? maxValue : value);
	}

	private static inline function minInt(a:Int, b:Int):Int
	{
		return a < b ? a : b;
	}

	private static inline function maxInt(a:Int, b:Int):Int
	{
		return a > b ? a : b;
	}

	private static inline function positiveModulo(value:Int, modulo:Int):Int
	{
		var result = value % modulo;
		return result < 0 ? result + modulo : result;
	}

	private static function seed01(value:Int):Float
	{
		var raw = Math.sin(value * 12.9898 + 78.233) * 43758.5453;
		return raw - Math.floor(raw);
	}

	public override function dispose():Void
	{
		root.removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		root.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
		if (backdropBook != null)
		{
			backdropBook.dispose();
			backdropBook = null;
		}
		if (characterBook != null)
		{
			characterBook.dispose();
			characterBook = null;
		}
		if (worldBook != null)
		{
			worldBook.dispose();
			worldBook = null;
		}
		super.dispose();
	}
}
